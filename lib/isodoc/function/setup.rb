require "digest"
require "fileutils"
require "pathname"

module IsoDoc
  module Function
    module ToWordHtml
      def note?
        @note
      end

      def init_file(filename, file, debug)
        filepath = Pathname.new(filename)
        filename = filepath.sub_ext("").sub(/\.presentation$/, "").to_s
        init_workdirs(file, debug)
        dir = init_dir(debug)
        @filename = filename
        @output_dir = File.dirname(filename)
        @localdir = "#{@baseassetpath || filepath.parent.to_s}/"
        @sourcedir = @localdir
        @sourcefilename and
          @sourcedir = "#{Pathname.new(@sourcefilename).parent}/"
        [filename, dir]
      end

      # The work root hosts the compile's shared asset store and this
      # converter's scratch directory. It is supplied by the compile
      # driver (Metanorma::Compile), which derives it from the source
      # content and owns its teardown; absent a driver, the root is
      # derived from the source content itself, never from entropy, so
      # identical compiles use identical roots.
      def init_workdirs(file, debug)
        @workdir ||= File.join(
          Dir.tmpdir, "isodoc-work",
          "doc-#{Digest::SHA256.hexdigest(file.to_s)}",
        )
        @asset_store = AssetStore.new(File.join(@workdir, "assets")) unless debug
      end

      # Per-converter scratch under the work root, keyed by the converter
      # class so parallel output legs never share scratch state.
      def init_dir(debug)
        dir = File.join(leg_workdir, "files")
        unless debug
          FileUtils.mkdir_p(dir)
          FileUtils.chmod 0o777, dir
          FileUtils.rm_rf "#{dir}/*"
        end
        dir
      end

      # This converter's leg directory under the work root: hosts its
      # scratch and its transient intermediate artifacts. Removed with the
      # work root, whose teardown belongs to the compile driver (or to
      # this converter, when it derived the root itself).
      def leg_workdir
        File.join(@workdir, converter_work_name)
      end

      def converter_work_name
        self.class.name.split("::").last
          .gsub(/(.)([A-Z])/) { "#{Regexp.last_match(1)}_#{Regexp.last_match(2)}" }
          .downcase
      end

      # The asset store of the compile. Images are ingested here exactly
      # once, under their content address; emitted output resolves them
      # through rel_asset_path.
      def asset_store
        @asset_store
      end

      # The sections the metadata shell omits: every @meta.* lookup runs
      # against the header, so a value that lives in the body is read in
      # the flavor's info override, which receives the full document.
      INFO_EXCLUDED_SECTIONS = %w[
        preface sections annex bibliography colophon indexsect
        fmt-footnote-container
      ].freeze

      # The metadata pass: @meta.* see the header-only shell, so the
      # descendant //bibdata and //metanorma-extension lookups do not walk
      # the body. A flavor's override reads body-derived values from the
      # full isoxml before calling super.
      def info(isoxml, out)
        meta_xml = metadata_only_xml(isoxml)
        @meta.localdir = @localdir
        @meta.presentation meta_xml, out
        @meta.bibdata meta_xml, out
        @meta.code_css meta_xml, out
        @meta.title meta_xml, out
        @meta.subtitle meta_xml, out
        @meta.docstatus meta_xml, out
        @meta.docid meta_xml, out
        @meta.otherid meta_xml, out
        @meta.docnumeric meta_xml, out
        @meta.doctype meta_xml, out
        @meta.author meta_xml, out
        @meta.bibdate meta_xml, out
        @meta.relations meta_xml, out
        @meta.version meta_xml, out
        @meta.url meta_xml, out
        @meta.keywords meta_xml, out
        @meta.note meta_xml, out
        @meta.images meta_xml, out
        @meta.get
      end

      private

      # Build a lightweight header-only Nokogiri document for @meta lookups so
      # descendant //bibdata/... and //metanorma-extension/... XPaths do not
      # walk the entire document body 100+ times per compile.
      def metadata_only_xml(isoxml)
        return isoxml unless isoxml.is_a?(Nokogiri::XML::Document) && isoxml.root

        root = isoxml.root
        has_body = root.children.any? do |el|
          el.element? && INFO_EXCLUDED_SECTIONS.include?(el.name)
        end
        return isoxml unless has_body

        shell = Nokogiri::XML::Document.new
        new_root = Nokogiri::XML::Node.new(root.name, shell)
        root.namespace_definitions.each do |ns_def|
          new_root.add_namespace_definition(ns_def.prefix, ns_def.href)
        end
        root.attributes.each { |name, attr| new_root[name] = attr.value }
        shell.root = new_root
        root.children.each do |el|
          next unless el.element?
          next if INFO_EXCLUDED_SECTIONS.include?(el.name)

          new_root.add_child(el.dup(1))
        end
        shell.root.default_namespace = root.namespace.href if root.namespace
        shell
      end
    end
  end
end
