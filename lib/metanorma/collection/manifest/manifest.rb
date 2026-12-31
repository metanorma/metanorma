# frozen_string_literal: true

require "digest"
require_relative "../../../metanorma/core"
require "moxml"

module Metanorma
  class Collection
    class Manifest
      # @return [Metanorma::Collection]
      attr_reader :collection, :config, :lang, :script
      # docref identifier replacements made during postprocessing: the
      # original raw identifier (typically a GUID placeholder assigned to
      # docrefs that declared none) mapped to the resolved identifier
      # callers actually see (and that the file lookup keys entries by).
      attr_reader :identifier_aliases

      # @param level [String]
      # @param dir [String]
      # @param title [String, nil]
      # @param docref [Array<Hash{String=>String}>]
      # @param manifest [Array<Metanorma::Collection::Manifest>]
      def initialize(config, collection, dir, novalid: false)
        @collection = collection
        @dir = dir
        @novalid = novalid
        @disambig = ::Metanorma::Collection::Util::DisambigFiles.new
        @identifier_aliases = {}
        @config = manifest_postprocess(config)
      end

      # Ordered pipeline of in-place tree-walks over the manifest; the order is
      # load-bearing. expand_yaml must run early because it grafts nested
      # `fileref` manifests into this tree, so every later pass sees the full
      # entry set; bibdata sets @lang/@script used downstream; compile_adoc
      # turns .adoc sources into .xml before filexist verifies them. Each pass
      # recurses the manifest independently (see the architecture review plan).
      def manifest_postprocess(config)
        manifest_bibdata(config)
        manifest_expand_yaml(config, @dir)
        manifest_output_filenames(config)
        manifest_compile_adoc(config)
        manifest_filexist(config)
        manifest_sectionsplit(config)
        manifest_identifier(config)
        config
      end

      def manifest_bibdata(config)
        b = config.bibdata
        @lang = b&.language&.first || "en"
        @script = b&.script&.first || "Latn"
      end

      GUID = "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"

      def manifest_output_filenames(config, parent = nil)
        config.output_filename ||=
          parent&.output_filename # || "{basename}.{document-num}"
        config.sectionsplit_filename ||= parent&.sectionsplit_filename ||
          "{basename_legacy}.{sectionsplit-num}"
        # "{basename}-{document-num}.{sectionsplit-num}"
        Array(config.entry).each do |f|
          manifest_output_filenames(f, config)
        end
      end

      def manifest_identifier(config)
        # capture before populate_id_from_doc: it replaces GUID identifiers
        # in place, and the alias must map that original raw value.
        original = config.identifier
        no_id = populate_id_from_doc(config)
        # The fingerprint branch manufactures an id for a structural node
        # that never declared one; nothing user-visible maps through it,
        # so it records no alias — consumers reading identifier_aliases
        # expect only meaningful raw→resolved pairs.
        derived = false
        config.identifier =
          if no_id && config.file # make file name be id
            @collection.class.resolve_identifier(File.basename(config.file))
          elsif no_id
            derived = true
            # The random-UUID attribute default is the "no id supplied"
            # sentinel; when nothing anchors a real id (no file, no doc
            # id) the sentinel itself must not leak into collection
            # output. Derive from the manifest's own content, so
            # identical manifests carry identical identifiers across
            # runs (byte-determinism, isodoc#920 acceptance class).
            @collection.class.resolve_identifier(content_fingerprint_id(config))
          else
            @collection.class.resolve_identifier(config.identifier)
          end
        if original && original != config.identifier && !derived
          @identifier_aliases[original] = config.identifier
        end
        Array(config.entry).each do |f|
          manifest_identifier(f)
        end
      end

      # Deterministic stand-in identifier for manifests that declare
      # neither an id nor a file: a UUID (v5-shaped) digest over the raw
      # distinguishing fields of the subtree. UUID-shaped on purpose —
      # the sentinel contract is GUID-shaped ("no id supplied"), and
      # downstream scrubbing and shape checks keep working; the value is
      # just stable across runs now. Never reads derived identifiers —
      # nested entries resolve after their parent in the recursion.
      def content_fingerprint_id(config)
        bytes = Digest::SHA256.digest(fingerprint(config))[0, 16].bytes
        bytes[6] = (bytes[6] & 0x0f) | 0x50 # version 5 (name-based)
        bytes[8] = (bytes[8] & 0x3f) | 0x80 # RFC 4122 variant
        uuid_format(bytes)
      end

      def uuid_format(bytes)
        hex = bytes.pack("C*").unpack1("H*")
        [hex[0, 8], hex[8, 4], hex[12, 4], hex[16, 4], hex[20, 12]].join("-")
      end

      def fingerprint(config)
        [
          config.id, config.title, config.type, config.url,
          Array(config.entry).map do |e|
            [e.id, e.title, e.type, e.url, e.file]
          end
        ].flatten.join(" ")
      end

      def populate_id_from_doc(config)
        no_id = /^#{GUID}$/o.match?(config.identifier)
        # GUID assumed to be no identifier supplied
        if no_id && /\.xml$/.match?(config.file) &&
            (i = retrieve_id_from_doc(config.file))
          config.identifier = i
          no_id = false
        end
        no_id
      end

      def retrieve_id_from_doc(file)
        x = Moxml.parse(File.read(File.join(@dir, file)))
        i = x.at("//xmlns:bibdata/xmlns:docidentifier[@primary = 'true']") ||
          x.at("//xmlns:bibdata/xmlns:docidentifier")
        i or return nil
        @flavor = @collection.flavor
        load_isodoc
        Util::key(@isodoc.docid_prefix(i["type"], i.text))
      end

      def load_isodoc
        @isodoc and return
        @collection.compile.load_flavor(@flavor)
        # The docid surface (#docid_prefix, #i18n_init) is on IsoDoc::Convert;
        # the metadata converter serves it without an HTML engine.
        @isodoc = Util.load_isodoc(@flavor)
        @isodoc.i18n_init(@lang, @script, nil) # for @i18n.all_parts in docid
      end

      def manifest_sectionsplit(config)
        if config.sectionsplit && !config.file
          config.sectionsplit = nil
          Array(config.entry).each do |e|
            e.attachment and next
            e.sectionsplit = true
          end
        end
        Array(config.entry).each do |f|
          manifest_sectionsplit(f)
        end
      end

      def manifest_filexist(config)
        if config.file
          file = @collection.class.resolve_fileref(@dir, config.file)
          @collection.class.check_file_existence(file)
          config.file = Pathname.new(file).relative_path_from(Pathname.new(@dir))
        end
        Array(config.entry).each do |f|
          manifest_filexist(f)
        end
      end

      def manifest_expand_yaml(config, dir)
        Array(config.entry).each do |e|
          currdir = dir
          /\.ya?ml$/.match?(e.file) and
            currdir = manifest_expand_yaml_entry(e, dir)
          manifest_expand_yaml(e, currdir)
        end
        config
      end

      def manifest_expand_yaml_entry(entry, dir)
        f = @collection.class.resolve_fileref(dir, entry.file)
        currdir = File.dirname(f)
        @collection.class.check_file_existence(f)
        entry.file = nil
        entry.entry = ::Lutaml::Model::Config.with_adapter(xml: :leptris) do
          ::Metanorma::Collection::Config::Config
            .from_yaml(File.read(f)).manifest
        end
        if currdir != dir
          prefix = Pathname.new(currdir).relative_path_from(Pathname.new(dir))
          update_filepaths(entry.entry, prefix.to_s)
        end
        currdir
      end

      def update_filepaths(entry, prefix)
        # `manifest_expand_yaml_entry` hands us the loaded sub-manifest's
        # `entry` collection directly, which is an Array of entries.
        if entry.is_a?(Array)
          entry.each { |e| update_filepaths(e, prefix) }
          return
        end
        entry.file && !(Pathname.new entry.file).absolute? and
          entry.file = File.join(prefix, entry.file)
        entry&.entry&.each do |f|
          update_filepaths(f, prefix)
        end
      end

      def manifest_compile_adoc(config)
        if /\.adoc$/.match?(config.file)
          file = @collection.class.resolve_fileref(@dir, config.file)
          config.file = compile_adoc(file, config.file)
        end
        Array(config.entry).each do |f|
          manifest_compile_adoc(f)
        end
      end

      def compile_adoc(resolved_filename, rel_filename)
        compile_adoc_file(resolved_filename)
        set_adoc2xml(rel_filename)
      end

      # @param fileref [String]
      def set_adoc2xml(fileref)
        File.join(
          File.dirname(fileref),
          File.basename(fileref).gsub(/\.adoc$/, ".xml"),
        )
      end

      # param filepath [String]
      # @raise [AdocFileNotFoundException]
      def compile_adoc_file(file)
        f = (Pathname.new file).absolute? ? file : File.join(@dir, file)
        File.exist?(f) or raise AdocFileNotFoundException.new "#{f} not found!"
        compile_adoc_file?(file) or return
        ::Metanorma::Util.log("[metanorma] Info: Compiling #{f}...", :warning)
        options = { agree_to_terms: true, install_fonts: false,
                    extension_keys: [:xml] }.merge(base_dir_options)
        options[:novalid] = true if @novalid
        ::Metanorma::Compile.new.compile(f, options)
        ::Metanorma::Util.log("[metanorma] Info: Compiling #{f}...done!",
                              :warning)
      end

      # Opt-in collection directive `base-dir: collection`: anchor the
      # AsciiDoc include jail at the collection directory instead of the
      # process working directory, so members compile identically from
      # any working directory (metanorma#627). The anchor spans the whole
      # collection, so member includes reaching above the member
      # directory (../../../templates) stay inside the jail. The default
      # (no directive) keeps today's working-directory anchoring, so
      # existing builds stay byte-identical.
      def base_dir_options
        @collection.directives.detect do |d|
          d.key == "base-dir" && d.value == "collection"
        end or return {}
        { base_dir: @collection.dirname }
      end

      def compile_adoc_file?(file)
        !File.exist?(file.sub(/\.adoc$/, ".xml")) and return true
        (cs = @collection.change_set) && !cs.changed?(file) &&
          cs.unresolved(file).empty? and return false
        @collection.directives.detect do |d|
          d.key == "recompile-xml" && d.value == "false"
        end and return false
        true
      end

      def documents(mnf = @config)
        Array(mnf.entry).each_with_object({}) do |dr, m|
          if dr.file
            m[Util::key dr.identifier] = documents_add(dr)
          elsif dr.entry
            m.merge! documents(dr)
          end
          m
        end
      end

      def documents_add(docref)
        ::Metanorma::Collection::Document.parse_file(
          Util::rel_path_resolve(@dir, docref.file),
          docref.attachment, docref.identifier, docref.index
        )
      end

      def to_xml(builder = nil)
        clean_manifest(@config)
        xml = ::Lutaml::Model::Config.with_adapter(xml: :leptris) do
          @config.to_xml
        end
        if builder
          builder.parent.add_child(xml)
        else
          xml
        end
      end

      def clean_manifest_bibdata(mnf)
        if mnf.file && !mnf.attachment && !mnf.sectionsplit && @collection &&
            d = @collection.bibdatas[Util::key mnf.identifier]
          mnf.bibdata = d.bibitem.dup
        end
      end

      def clean_manifest_id(mnf)
        @collection.directives.detect do |d|
          d.key == "documents-inline"
        end or return
        id = @collection.documents.find_index do |k, _|
          k == mnf.identifier
        end
        id and mnf.id = format("doc%<index>09d", index: id)
      end

      def clean_manifest(mnf)
        clean_manifest_bibdata(mnf)
        # mnf.file &&= @disambig.strip_root(mnf.file)
        clean_manifest_id(mnf)
        Array(mnf.entry).each { |e| clean_manifest(e) }
      end

      # @return [Array<Hash{String=>String}>]
      def docrefs
        @config.entry
      end

      def docref_by_id(docid)
        @config.entry.detect { |k| k.identifier == docid } ||
          @config.entry.detect { |k| /^#{k.identifier}/ =~ docid }
      end
    end
  end
end
