require "digest"
require_relative "../../../isodoc"
require "moxml"
require "htmlentities"
require_relative "../../../metanorma/utils"
require "marcel"
require_relative "filelookup_sectionsplit"
require_relative "utils"

module Metanorma
  class Collection
    class FileLookup
      attr_accessor :files_to_delete, :parent

      # Header options that a compile resolves against the document's own
      # directory: the stylesheets isodoc opens through localpath, and the
      # two file parameters Compile anchors at the input's directory.
      HEADER_FILE_OPTIONS =
        %i(htmlstylesheet wordstylesheet standardstylesheet
           htmlstylesheet_override wordstylesheet_override i18nyaml
           relatonrenderconfig).freeze

      # Header options that belong to the collection rather than to one
      # member: how a member is split into sections, and where its assets
      # resolve (the collection relocates them).
      COLLECTION_HEADER_OPTIONS =
        %i(sectionsplit sectionsplit_filename baseassetpath).freeze

      # hash for each document in collection of document identifier to:
      # document reference (fileref or id), type of document reference,
      # and bibdata entry for that file
      # @param path [String] path to collection
      def initialize(path, parent)
        @c = HTMLEntities.new
        @files = {}
        @parent = parent
        @xml = parent.xml
        @isodoc = parent.isodoc
        @isodoc_presxml = parent.isodoc_presxml
        @path = path
        @compile = parent.compile
        @documents = parent.documents
        @files_to_delete = []
        @disambig = Util::DisambigFiles.new
        @manifest = parent.manifest
        # Resolve defaults per render so a later render of this collection
        # can request different formats without changing manifest overrides.
        defaults = %i(xml presentation html)
        parent.word_requested? and defaults << :doc
        read_files(@manifest.entry, derive_format(@manifest, defaults))
      end

      def read_files(entries, inherited_formats, idx = 0)
        Array(entries).each do |e|
          formats = derive_format(e, inherited_formats)
          if e.file
            read_file(e, idx, formats)
            idx += 1
          end
          idx = read_files(e.entry, formats, idx)
        end
        idx
      end

      def derive_format(entry, inherited_formats)
        formats = Array(entry.format).map(&:to_sym)
        entry.attachment and return formats
        formats.empty? and formats = inherited_formats
        formats | %i(xml presentation)
      end

      def read_file(manifest, idx, formats)
        i, k = read_file_idents(manifest)
        entry = file_entry(manifest, k, idx) or return
        entry[:format] = formats
        bibdata_process(entry, i)
        bibitem_process(entry)
        @files[entry_key(i)] = entry
      end

      def read_file_idents(manifest)
        id = manifest.identifier
        sanitised_id =
          entry_key(@isodoc.docid_prefix("", manifest.identifier.dup))
        #       if manifest.bibdata and # NO, DO NOT FISH FOR THE GENUINE IDENTIFIER IN BIBDATA
        #         d = manifest.bibdata.docidentifier.detect { |x| x.primary } ||
        #           manifest.bibdata.docidentifier.first
        #         k = d.id
        #         i = entry_key(@isodoc.docid_prefix(d.type, d.id.dup))
        #       end
        [id, sanitised_id]
      end

      def bibdata_process(entry, ident)
        if entry[:attachment]
          entry[:bibdata] =
            Metanorma::Collection::Document.attachment_bibitem(ident).root
        else
          file, _filename = targetfile(entry, read: true)
          xml = Moxml.parse(file, strict: false)
          add_document_suffix(ident, xml)
          entry.merge!(bibdata_extract(xml))
        end
      end

      def bibdata_extract(xml)
        anchors = read_anchors(xml)
        # bibdata is stored as a serialized string, not a node: the
        # @files index lives for the whole render, and retaining every
        # member's bibdata element keeps tens of millions of tree slots
        # alive for the GC marking passes (metanorma#748). The only
        # consumer round-trips it through a string anyway.
        { anchors: anchors, anchors_lookup: anchors_lookup(anchors),
          ids: read_ids(xml),
          bibdata: xml.at(ns("//bibdata"))&.to_xml,
          document_suffix: xml.root["document_suffix"] }
      end

      def bibitem_process(entry)
        entry[:bibitem] = bibitem_string(entry[:bibdata])
      end

      def bibitem_string(bibdata)
        require "moxml"
        # Attachment members carry their bibdata as a Nokogiri node
        # (Document.attachment_bibitem); regular members store the
        # serialized string. Normalise before the Moxml parse.
        xml = bibdata.is_a?(String) ? bibdata : bibdata.to_xml
        b = Moxml.parse(xml).root or return nil
        b.name = "bibitem"
        b["hidden"] = "true"
        b.at("./*[local-name() = 'ext']")&.remove
        b.to_xml
      end

      # ref is the absolute source file address
      # rel_path is the relative source file address, relative to the YAML location
      # out_path is the destination file address, with any references outside
      # the working directory (../../...) truncated, and based on relative path
      # identifier is the id with only spaces, no nbsp
      # idx is the index of the document in the manifest
      def file_entry(ref, identifier, idx)
        ref.file or return
        abs = @documents[Util::key identifier].file
        # For sectionsplit outputs from YAML manifest, we need to compute the full path
        # by combining sectionsplit_filename directory with ref.file basename
        sso = ref.respond_to?(:sectionsplit_output) && ref.sectionsplit_output
        out_path, rel_path = file_entry_paths(ref, idx, sso)
        adoc = abs.sub(/\.xml$/, ".adoc")
        ret = if ref.file
                { type: "fileref", ref: abs, rel_path: rel_path, url: ref.url,
                  out_path: out_path, idx: idx,
                  output_filename: ref.output_filename,
                  sectionsplit_filename: ref.sectionsplit_filename,
                  pdffile: ref.pdffile,
                  header_options: self.class.header_options(adoc) }
                  .compact
              else { type: "id", ref: ref.id }
              end
        file_entry_copy(ref, ret)
        ret.compact
      end

      # A member is compiled from its XML, which carries no header, so the
      # document attributes that configure its output travel with the member
      # and stand in for the ones the flavour processor would have read from
      # that header. There are none when the file is no adoc.
      def self.header_options(adoc)
        return unless adoc.end_with?(".adoc") && File.exist?(adoc)

        dir = File.dirname(adoc)
        options = Metanorma::Input::Asciidoc.new.extract_options(File.read(adoc))
        options.except(*COLLECTION_HEADER_OPTIONS).to_h do |k, v|
          [k, HEADER_FILE_OPTIONS.include?(k) ? document_file(v, dir) : v]
        end
      end

      def self.document_file(path, dir)
        File.absolute_path?(path) ? path : File.expand_path(path, dir)
      end
      private_class_method :document_file

      def file_entry_paths(ref, idx, sso)
        base = File.basename(ref.file, ".xml")
        if sso && ref.respond_to?(:sectionsplit_filename) &&
            ref.sectionsplit_filename
          # Extract directory from sectionsplit_filename
          dir = File.dirname(ref.sectionsplit_filename)
          if dir == "." # No directory in pattern
            [output_file_path(ref, idx), ref.file]
          else # Pattern has directory, prepend it
            full_path = File.join(dir, base)
            [full_path, "#{full_path}.xml"]
          end
        else [output_file_path(ref, idx), ref.file]
        end
      end

      # Substitute special strings in filename patterns.
      # See Util.substitute_filename_pattern.
      def substitute_filename_pattern(pattern, options = {})
        Util.substitute_filename_pattern(pattern, options)
      end

      # TODO make the output file location reflect source location universally,
      # not just for attachments: no File.basename
      #
      # For files with custom directory structure, construct path with directory
      # For files with output_filename, use that (with substitutions)
      # For others, use basename of ref.file
      def output_file_path(ref, idx)
        has_custom_dir, file_has_dir, params = output_file_path_prep(ref, idx)
        # Apply sectionsplit_filename directory structure if:
        # 1. File has sectionsplit enabled (parent document being split), OR
        # 2. File is a sectionsplit output (from collection or single-file sectionsplit)
        # Regular files that inherit sectionsplit_filename from collection level
        # but are not sectionsplit outputs should NOT use it
        is_sectionsplit_output = ref.respond_to?(:sectionsplit_output) && ref.sectionsplit_output
        use_sectionsplit_dir = ref.sectionsplit_filename && has_custom_dir &&
          (ref.sectionsplit || is_sectionsplit_output || file_has_dir)
        f = if use_sectionsplit_dir
              # For sectionsplit outputs, return just the basename
              # The directory will be applied during file_compile_format
              # via preserve_directory_structure?
              File.basename(ref.file)
            elsif ref.output_filename
              substitute_filename_pattern(ref.output_filename, **params)
            elsif file_has_dir
              ref.file # Preserve directory structure already in ref.file
            elsif ref.attachment
              ref.file
            else File.basename(ref.file)
            end
        ret = @disambig.source2dest_filename(f, preserve_dirs: ref.attachment)
        warn ret
        ret
      end

      def output_file_path_prep(ref, idx)
        b = File.basename(ref.file)
        b_no_ext = File.basename(ref.file, ".*")
        # Check for sectionsplit_filename (for both parent and split output files)
        # or output_filename
        custom_filename = ref.sectionsplit_filename || ref.output_filename
        has_custom_dir = custom_filename && File.dirname(custom_filename) != "."
        # Also check if ref.file itself contains a directory
        file_has_dir = File.dirname(ref.file) != "."
        params = { document_num: idx, basename: b_no_ext, basename_legacy: b }
        [has_custom_dir, file_has_dir, params]
      end

      def file_entry_copy(ref, ret)
        %w(attachment sectionsplit index presentation-xml url
           bare-after-first output_filename sectionsplit_filename
           sectionsplit_output).each do |s|
          ref.respond_to?(s.to_sym) and
            ret[s.delete("-").to_sym] = ref.send(s)
        end
      end

      def add_document_suffix(identifier, doc)
        document_suffix = Metanorma::Utils::to_ncname(identifier)
        ids = doc.xpath("./@id | .//@id").map(&:value)
        Util::anchor_id_attributes.each do |(tag_name, attr_name)|
          Util::add_suffix_to_attrs(doc, document_suffix, tag_name, attr_name,
                                    @isodoc)
        end
        Util::url_in_css_styles(doc, ids, document_suffix)
        doc.root["document_suffix"] ||= ""
        doc.root["document_suffix"] += document_suffix
      end

      # Re-key a stored document's ids from the suffix it was stored under
      # to this render's own suffix. Reinflation renders stored Semantic
      # XMLs whose ids were keyed by the staging build's identifier; a
      # sectionsplit render splits them into pages whose ids must equal
      # the anchors the cross-reference passes compose from this render's
      # identifiers. Mirror of add_document_suffix with the same
      # attribute, CSS and SVG coverage, replacing the stored suffix
      # instead of appending one. The stored file itself is never written.
      def swap_document_suffix(identifier, doc)
        stored = doc.root["document_suffix"]
        if stored.nil? || stored.empty?
          return add_document_suffix(identifier, doc)
        end

        suffix = Metanorma::Utils::to_ncname(identifier)
        stored == suffix and return

        swap_document_suffix_ids(doc, stored, suffix)
        doc.root["document_suffix"] = suffix
      end

      def swap_document_suffix_ids(doc, stored, suffix)
        base_ids = doc.xpath("./@id | .//@id")
          .map { |a| a.value.sub(/_#{Regexp.escape(stored)}\z/, "") }
          .uniq.to_h { |i| [i, true] }
        Util::anchor_id_attributes.each do |(tag_name, attr_name)|
          Util::swap_suffix_to_attrs(doc, [stored, suffix], tag_name,
                                     attr_name, @isodoc)
        end
        Util::swap_ids_css(doc, base_ids, stored, suffix)
        Util::swap_svg_ids(doc, base_ids, stored, suffix)
      end

      # return citation url for file
      # @param doc [Boolean] I am a Metanorma document,
      # so my URL should end with html or pdf or whatever
      def url(ident, options)
        data = get(ident)
        data[:url] || targetfile(data, options)[1]
      end

      # return file contents + output filename for each file in the collection,
      # given a docref entry
      # @param data [Hash] docref entry
      # @param read [Boolean] read the file in and return it
      # @param doc [Boolean] I am a Metanorma document,
      # so my URL should end with html or pdf or whatever
      # @param relative [Boolean] Return output path,
      # formed relative to YAML file, not input path, relative to calling function
      # @return [Array<String, nil>]
      def targetfile(data, options)
        options = { read: false, doc: true, relative: false }.merge(options)
        path = options[:relative] ? data[:rel_path] : data[:ref]
        if data[:type] == "fileref"
          ref_file path, data, options[:read], options[:doc]
        else
          xml_file data[:id], options[:read]
        end
      end

      def targetfile_id(ident, options)
        targetfile(get(ident), options)
      end

      def ref_file(ref, data, read, doc)
        file = File.read(ref, encoding: "utf-8") if read
        # Use the actual output path from :outputs if available (set after compilation)
        # Otherwise fall back to :out_path (set at initialization)
        filename = if doc && data[:outputs] && data[:outputs][:html]
                     data[:outputs][:html].sub(
                       %r{^#{Regexp.escape(@parent.outdir)}/}, ""
                     )
                   else
                     data[:out_path].dup
                   end
        if doc && !data[:outputs]
          filename = ref_file_xml2html(filename)
        end
        [file, filename]
      end

      # Check if file has a recognized MIME type (other than XML)
      # If so, don't append .html (e.g., .svg, .png, .jpg, etc.)
      # Only process if it doesn't have a recognized non-XML extension
      # If filename ends in .xml, replace with .html
      # Otherwise (including sectionsplit files like "file.xml.0" or
      # custom titles), append .html
      def ref_file_xml2html(filename)
        unless Util::mime_file_recognised?(filename) &&
            !filename.end_with?(".xml")
          filename = if filename.end_with?(".xml")
                       filename.sub(/\.xml$/, ".html")
                     else "#{filename}.html"
                     end
        end
        filename
      end

      def xml_file(id, read)
        file = @xml.at(ns("//doc-container[@id = '#{id}']")).to_xml if read
        filename = "#{id}.html"
        [file, filename]
      end

      # map locality type and label (e.g. "clause" "1") to id = anchor for
      # a document
      # Note: will only key clauses, which have unambiguous reference label in
      # locality. Notes, examples etc with containers are just plunked against
      # UUIDs, so that their IDs can at least be registered to be tracked
      # as existing.
      def read_anchors(xml)
        xrefs = @isodoc.xref_init(@lang, @script, @isodoc, @isodoc.i18n,
                                  { locale: @locale })
        xrefs.parse xml
        xrefs.get.each_with_object({}) do |(k, v), ret|
          read_anchors1(k, v, ret)
        end
      end

      def read_anchors1(key, val, ret)
        val[:type] ||= "clause"
        ret[val[:type]] ||= {}
        index = if val[:container] || val[:label].nil? || val[:label].empty?
                  anchor_placeholder(key)
                else val[:label].gsub(%r{<[^>]+>}, "")
                end
        ret[val[:type]][index] = key
        v = val[:value] and ret[val[:type]][v.gsub(%r{<[^>]+>}, "")] = key
      end

      # Anchors without an unambiguous locality label are registered
      # under a placeholder keyed by the SHA-256 of the anchor id,
      # replacing the random UUIDs previously used: the placeholder only
      # needs to track the anchor as existing, and is now deterministic
      # per document
      def anchor_placeholder(key)
        Digest::SHA256.hexdigest("metanorma-anchor-placeholder/#{key}")
      end

      # Also parse all ids in doc (including ones which won't be xref targets)
      def read_ids(xml)
        ret = {}
        xml.traverse do |x|
          x.text? and next
          x["id"] and ret[x["id"]] = true
        end
        ret
      end

      # Check if we should preserve directory structure for an identifier
      # Returns the custom filename if directory structure should be preserved,
      # nil otherwise
      def preserve_directory_structure?(ident)
        ret = if get(ident, :sectionsplit_output)
                # For sectionsplit outputs, use rel_path which has the directory
                get(ident, :rel_path) || get(ident, :out_path)
              elsif get(ident, :sectionsplit)
                get(ident, :sectionsplit_filename)
              else get(ident, :output_filename)
              end
        # Return the custom filename only if it contains a directory
        ret && File.dirname(ret) != "." ? ret : nil
      end
    end
  end
end
