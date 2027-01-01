require "moxml"
require "leptris"
require "leptris/xml/relaxng"
require "tempfile"
require "fileutils"
require "pathname"
require_relative "schema_positions"

module Metanorma
  module Standoc
    class Validate
      module Schema
        def schema_location
          self.class.respond_to?(:_file) and ret = self.class::_file
          ret ||= caller_locations(1..1).first.absolute_path
          ret ||= __FILE__
          File.join(File.dirname(ret), schema_file)
        end

        def schema_file
          "standoc-compile.rng"
        end

        def schema_validate(doc, schema)
          schema_validate1(to_xml(doc), schema)
        rescue Leptris::XML::Error => e
          @conv.clean_abort("Schema validation failed with error: #{e}", doc)
        end

        # [{ kind:, line:, column:, message: }]: kind is leptris's
        # failure class ("missing-required-attr", ...), nil when unknown.
        def schema_validate_errors(schema, file_path)
          schema_validate_xml_errors(schema, File.read(file_path))
        end

        def schema_validate_xml_errors(schema, xml)
          rng = compiled_schema_rng(schema)
          doc = Leptris::XML.parse(xml, readonly: true)
          errors = rng.validate_report(doc)
          positions = SchemaPositions.new(xml, doc)
          bookmarks = bookmarks_with_text(doc, xml)
          bookmarks.empty? or errors.reject! { |e| bookmark_text_error?(e) }
          bookmarks.each do |bookmark|
            errors << positions.end_tag(bookmark).merge(
              kind: "text-not-allowed", offender: "bookmark",
              message: BOOKMARK_TEXT_ERROR
            )
          end
          return positions.normalize(errors) unless errors.empty?

          # Leptris can reject a document without collecting a finding,
          # for example when an interleave requires an absent attribute.
          return [] if rng.valid?(doc)

          [{ kind: "invalid", message: "RelaxNG validation failed" }]
        end

        # A bookmark is a point anchor. Early Leptris 1.10 releases reject
        # its text in valid? but omit the finding from both report APIs.
        # Later ones report it, but not at the end tag when the text spans
        # lines, so this finding replaces theirs.
        BOOKMARK_TEXT_ERROR =
          "text not allowed here; expected the element end-tag".freeze

        def bookmark_text_error?(error)
          error[:kind] == "char-content-invalid" &&
            error[:message].to_s.include?('"bookmark"')
        end

        def bookmarks_with_text(doc, xml)
          return [] unless xml.include?("bookmark")

          ns = @conv&.xml_namespace
          return [] if ns.to_s.empty?

          doc.xpath("//m:bookmark[text()[normalize-space(.)]]", { "m" => ns })
        end

        # The packed toolchain serves gem files from a memfs that the
        # native file layer cannot see: parse_file opens the path
        # through libleptris and dies with "cannot open schema file
        # 'A:/...'" (tebako, metanorma-standoc#1416), while bare
        # RelaxNG.parse cannot compile a schema that uses <include>
        # ("include ...: no base URI"). Materialize the schema and its
        # include closure through Ruby IO into a real directory - each
        # href resolves against its own source file's directory, and
        # the staged tree mirrors that geometry - and compile from
        # there.
        #
        # The compiled schema is cached per Ractor Context by the schema
        # path and its include closure's mtimes and sizes, so repeated
        # validations compile once.
        def compiled_schema_rng(schema_path)
          expanded = File.expand_path(schema_path)
          unless File.file?(expanded)
            # A missing or unreadable schema fails the way it always
            # has (the clean-abort contract): parse_file raises on the
            # original path.
            return Leptris::XML::RelaxNG.parse_file(schema_path)
          end

          signature = schema_signature(expanded)
          cache = context_cache(SCHEMA_RNG_CACHE_KEY)
          cache.fetch(signature) do
            Metanorma::Context.current.synchronize(SCHEMA_RNG_CACHE_KEY) do
              cache.fetch(signature) do
                cache[signature] = compile_staged_schema(expanded)
              end
            end
          end
        end

        def compile_staged_schema(expanded)
          Dir.mktmpdir(["metanorma_rng"]) do |dir|
            staged = stage_schema_closure(expanded, dir)
            Leptris::XML::RelaxNG.parse_file(staged)
          end
        end

        SCHEMA_RNG_CACHE_KEY = :metanorma_validation_rng_cache
        SCHEMA_SIGNATURE_CACHE_KEY = :metanorma_validation_schema_signatures
        SCHEMA_DEFINES_CACHE_KEY = :metanorma_validation_schema_defines
        FRAGMENT_SCHEMA_CACHE_KEY = :metanorma_validation_fragment_schemas

        def context_cache(key)
          Metanorma::Context.current.fetch(key) { {} }
        end

        # The schema path and the stat of every file in its include
        # closure; the list itself is cached and revalidated by stat, so
        # unchanged schemas cost no file reads.
        def schema_signature(schema_path)
          expanded = File.expand_path(schema_path)
          cache = context_cache(SCHEMA_SIGNATURE_CACHE_KEY)
          cached = cache[expanded]
          return cached if cached && schema_signature_current?(cached)

          Metanorma::Context.current.synchronize(SCHEMA_SIGNATURE_CACHE_KEY) do
            cached = cache[expanded]
            unless cached && schema_signature_current?(cached)
              cache[expanded] = build_schema_signature(expanded)
            end
          end
          cache[expanded]
        end

        def build_schema_signature(schema_path)
          signature = []
          collect_schema_signature(schema_path, {}, signature)
          signature.sort_by(&:first)
        end

        def collect_schema_signature(schema_path, visited, signature)
          pending = [schema_path]
          until pending.empty?
            path = pending.pop
            next if visited[path]

            visited[path] = true
            entry = schema_signature_entry(path)
            signature << entry
            pending.concat(local_include_paths(path)) if entry[1]
          end
        end

        def schema_signature_entry(path)
          stat = schema_stat(path)
          [path, stat&.mtime&.to_r, stat&.size]
        end

        def local_include_paths(path)
          hrefs(path).filter_map do |href|
            next if href.start_with?("http:", "https:", "file:", "/")

            File.expand_path(href, File.dirname(path))
          end
        end

        def schema_stat(path)
          File.stat(path)
        rescue SystemCallError
          nil
        end

        def schema_signature_current?(signature)
          signature.all? do |path, mtime, size|
            stat = schema_stat(path)
            stat&.mtime&.to_r == mtime && stat&.size == size
          end
        end

        def stage_schema_closure(schema_path, dir)
          top_dir = File.dirname(schema_path)
          staged = File.join(dir, File.basename(schema_path))
          FileUtils.mkdir_p(File.dirname(staged))
          FileUtils.cp(schema_path, staged)
          copy_include_closure(schema_path, top_dir, dir)
          staged
        end

        def copy_include_closure(source, top_dir, dir)
          pending = [source]
          visited = []
          until pending.empty?
            src = pending.pop
            next if visited.include?(src)

            visited << src
            hrefs(src).each do |href|
              next if href.start_with?("http:", "https:", "file:", "/")

              target = File.expand_path(href, File.dirname(src))
              next unless File.file?(target)

              stage_include_target(target, top_dir, dir)
              pending << target
            end
          end
        end

        def stage_include_target(target, top_dir, dir)
          rel = Pathname.new(target).relative_path_from(Pathname.new(top_dir))
          staged = File.join(dir, rel.to_s)
          FileUtils.mkdir_p(File.dirname(staged))
          FileUtils.cp(target, staged) unless File.exist?(staged)
        end

        def hrefs(path)
          File.read(path).scan(/href="([^"]+)"/).flatten
        end

        def schema_validate1(xml, schema)
          errors = schema_validate_xml_errors(schema, xml)
          warn "Syntax Valid!" if errors.none?
          errors.each { |e| @log.emit(rng_diagnostic(e)) }
        end

        # The RNG channel emits a Diagnostic per violation under the
        # STANDOC_7 message (so err.html and every STANDOC_7 filter and
        # suppression rule still apply), with rule_id rng:<failure kind>.
        SCHEMA_MESSAGE = "STANDOC_7".freeze
        RNG_RULE = "rng".freeze

        def rng_diagnostic(error)
          schema_diagnostic("#{RNG_RULE}:#{error[:kind] || 'invalid'}",
                            error[:message], error[:line], error[:column])
        end

        def schema_diagnostic(rule_id, message, line, column)
          if line.to_i.positive?
            span = Metanorma::Diagnostic::SourceSpan
              .new(line: line.to_i, column: column)
          end
          Metanorma::Diagnostic.new(
            rule_id: rule_id, stage: "validation", message: message,
            message_ref: SCHEMA_MESSAGE, source_span: span
          )
        end

        def validate_document_fragment(xml_fragment)
          f = add_ns_to_fragment(xml_fragment) or
            return [true,
                    "Fragment is not well-formed XML, not validating"]
          if bookmarks_with_text(f, xml_fragment).any?
            return [false, [BOOKMARK_TEXT_ERROR]]
          end

          name = f.root.name
          defines = element_defines(name)
          defines.empty? and return [false, "Did not expect element #{name}"]
          validate_fragment_against(f, name, defines)
        rescue SystemCallError
          [false, "Did not expect element #{name}"]
        end

        # leptris does not backtrack between same-named elements in a
        # choice, so try each define alone until one accepts.
        def validate_fragment_against(fragment, name, defines)
          schemas = fragment_schemas(defines)
          first_failure = nil
          defines.each_index do |i|
            result = validate_fragment_as(fragment, name, schemas[i])
            return result if result.first

            first_failure ||= result
          end
          first_failure
        end

        def fragment_schemas(defines)
          signature = schema_signature(schema_location)
          cache = context_cache(FRAGMENT_SCHEMA_CACHE_KEY)
          keys = defines.map { |define| [signature, define] }
          missing = keys.reject { |key| cache.key?(key) }
          compile_missing_fragment_schemas(missing, cache) unless missing.empty?
          keys.map { |key| cache[key] }
        end

        def compile_missing_fragment_schemas(keys, cache)
          Metanorma::Context.current.synchronize(FRAGMENT_SCHEMA_CACHE_KEY) do
            missing = keys.reject { |key| cache.key?(key) }
            compile_fragment_schemas(missing, cache) unless missing.empty?
          end
        end

        def compile_fragment_schemas(keys, cache)
          Dir.mktmpdir("metanorma_fragment") do |dir|
            source = File.expand_path(schema_location)
            staged = stage_schema_closure(source, dir)
            keys.each { |key| cache[key] = fragment_schema(key.last, staged) }
          end
        end

        def validate_fragment_as(fragment, name, schema)
          schema or return [false, "Did not expect element #{name}"]
          errors = schema.validate(fragment)
          [errors.none? { |x| x.to_s.match?(FRAGMENT_REJECTION) }, errors]
        end

        # leptris's wording for an element the grammar does not expect
        FRAGMENT_REJECTION = /element "[^"]*" not allowed/

        RNG_NS = { "r" => "http://relaxng.org/ns/structure/1.0" }.freeze

        # Define names are not element names: <p> is "paragraph" and its
        # variants, <link> is "hyperlink".
        def element_defines(element)
          schema_defines[element] || []
        end

        def schema_defines
          signature = schema_signature(schema_location)
          cache = context_cache(SCHEMA_DEFINES_CACHE_KEY)
          return cache[signature] if cache.key?(signature)

          Metanorma::Context.current.synchronize(SCHEMA_DEFINES_CACHE_KEY) do
            cache[signature] = build_schema_defines unless cache.key?(signature)
          end
          cache[signature]
        end

        def build_schema_defines
          definitions = {}
          schema_grammars.each do |grammar|
            grammar.xpath("//r:define/r:element", RNG_NS).each do |e|
              (definitions[e["name"]] ||= []) << e.parent["name"]
            end
          end
          definitions.transform_values(&:uniq)
        end

        def schema_grammars
          pending = [File.expand_path(schema_location)]
          grammars = {}
          until pending.empty?
            path = pending.pop
            next if grammars.key?(path)

            grammars[path] = Moxml.new(:leptris).parse(File.read(path))
            pending.concat(included_paths(grammars[path], path))
          end
          grammars.values
        end

        def included_paths(grammar, path)
          grammar.xpath("//r:include", RNG_NS).map do |link|
            File.expand_path(link["href"], File.dirname(path))
          end
        end

        def add_ns_to_fragment(xml_fragment)
          f = Moxml.parse(xml_fragment, strict: true)
          f.root.nil? and return nil
          root_tag = f.root.name
          f.root.namespace or
            f = Moxml.parse(xml_fragment
              .sub(/<#{root_tag}([^>]*)>/,
                   "<#{root_tag}\\1 xmlns='#{@conv.xml_namespace}'>"), strict: true)
          f
        rescue StandardError
          nil
        end

        def fragment_schema(root_element, staged)
          xml = <<~SCHEMA
            <grammar xmlns="http://relaxng.org/ns/structure/1.0">
              <include href="#{File.basename(staged)}">
                <start combine="choice">
                  <ref name="#{root_element}"/>
                </start>
              </include>
            </grammar>
          SCHEMA
          Tempfile.create(["fragment", ".rng"], File.dirname(staged)) do |file|
            file.write(xml)
            file.close
            Moxml.new(:leptris).relaxng_file(file.path)
          end
        rescue StandardError # error because root_element is not in schema
          nil
        end

        SVG_NS = "http://www.w3.org/2000/svg".freeze

        # <stem> is no longer stripped: MathML is now explicitly defined in the
        # grammar (basicdoc-models#35), so its attributes (incl.
        # data-metanorma-numberformat) validate directly. metanorma-extension
        # (UnitsML etc.) and <svg> remain any-element and are still stripped.
        WILDCARD_ATTRS = "//metanorma-extension".freeze

        # RelaxNG cannot cope well with wildcard attributes. So we strip
        # any attributes from FormattedString instances (which can contain
        # xs:any markup, and are signalled with @format) before validation.
        def formattedstr_strip(doc)
          doc.xpath(WILDCARD_ATTRS, "m" => SVG_NS).each do |n|
            n.elements.each do |e|
              e.traverse do |e1|
                e1.element? and e1.each { |k, _v| e1.delete(k) } # rubocop:disable Style/HashEachMethods
              end
            end
          end
          doc.xpath("//m:svg", "m" => SVG_NS).each { |n| n.replace("<svg/>") }
          doc
        end

        # Only duplicate the DOM when there is something to strip.
        def formattedstr_strip_for_validation(doc)
          needs_formattedstr_strip?(doc) ? formattedstr_strip(doc.dup) : doc
        end

        def needs_formattedstr_strip?(doc)
          doc.at_xpath(WILDCARD_ATTRS, "m" => SVG_NS) ||
            doc.at_xpath("//m:svg", "m" => SVG_NS)
        end

        include ::Metanorma::Standoc::Utils
      end
    end
  end
end
