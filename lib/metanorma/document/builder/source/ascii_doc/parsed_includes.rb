# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Resolves the includes of the paired AsciiDoc parse model file by
          # file. Ceradoc's own model resolver aborts the whole resolution
          # when a single included file fails to parse, leaving the model
          # with unresolved include nodes and the pairing-based source rules
          # without their nodes; this resolver keeps the files that parse.
          class ParsedIncludes
            SKIP_ATTRIBUTES = %i[
              attributes attrs document_attributes header element_order
              metadata_entries element_attributes edges
            ].freeze
            private_constant :SKIP_ATTRIBUTES

            def self.resolve(document, base_dir, root: base_dir,
                             parse_cache: nil)
              new(base_dir, root: root,
                  parse_cache: parse_cache).resolve_document(document)
            end

            def initialize(base_dir, root: base_dir, parse_cache: nil)
              @base = File.expand_path(base_dir)
              @root = File.expand_path(root)
              @parse_cache = parse_cache
              @recorder = IncludeTextRecorder.new(@root)
              @active = {}
            end

            def resolve_document(document)
              sections = Array(document.sections)
              changed, resolved = resolve_list(sections, @base)
              attributes = {
                document_attributes: document.document_attributes,
                header: document.header,
                sections: changed ? resolved : sections.dup,
              }
              attributes[:frontmatter] = document.frontmatter if document.frontmatter
              document.class.new(**attributes)
            end

            private

            # Resolve a list of nodes in place: returns [changed, list], the
            # original list when nothing in it contained an include. The
            # previous form flat_mapped every collection in the model into a
            # fresh array and compared it element-wise with the original.
            def resolve_list(list, base_dir)
              changed = false
              out = []
              list.each do |child|
                case child
                when ::Ceradoc::AsciiDoc::Model::Include
                  out.concat(resolve_include(child, base_dir))
                  changed = true
                when Array
                  _child_changed, resolved = resolve_list(child, base_dir)
                  out.concat(resolved)
                  changed = true
                when ::Lutaml::Model::Serializable
                  changed = true if resolve_children(child, base_dir)
                  out << child
                else
                  out << child
                end
              end
              [changed, changed ? out : list]
            end

            def resolve_children(node, base_dir)
              changed = false
              WalkableAttributes.names(node.class).each do |name|
                next if SKIP_ATTRIBUTES.include?(name)

                value = node.public_send(name)
                if value.is_a?(Array)
                  child_changed, updated = resolve_list(value, base_dir)
                  next unless child_changed

                  node.public_send("#{name}=", updated)
                  changed = true
                elsif value.is_a?(::Ceradoc::AsciiDoc::Model::Include)
                  resolved = resolve_include(value, base_dir)
                  next if resolved.empty? || resolved.first.equal?(value)

                  node.public_send("#{name}=", resolved.first)
                  changed = true
                elsif value.is_a?(::Lutaml::Model::Serializable)
                  changed = true if resolve_children(value, base_dir)
                end
              end
              changed
            end

            def resolve_include(node, base_dir)
              path = node.reference_path.to_s
              full = File.expand_path(path, base_dir)
              return [] if @active[full]

              @active[full] = true
              content = @recorder.call(
                target: path, base_dir: base_dir, options: nil, context: {},
              )
              included = parse_included(content)
              return [] if included.nil?

              resolve_list(Array(included.sections), File.dirname(full)).last
            rescue StandardError
              []
            ensure
              @active.delete(full) if full
            end

            # An included section file starts with a level-1 `==` heading
            # and no document title; the AsciiDoc parse model recognizes
            # sections only under a document header, so parse it under a
            # synthetic title and shift its source lines back.
            def parse_included(content)
              if @parse_cache &&
                  ::Ceradoc::AsciiDoc.respond_to?(:parse_included_with_core)
                model, = ::Ceradoc::AsciiDoc.parse_included_with_core(
                  content, cache: @parse_cache,
                )
                return model
              end

              first = content.to_s.lines.find { |line| !line.strip.empty? }
              if first.to_s.match?(/\A=\s/)
                return ::Ceradoc::AsciiDoc.parse(content)
              end

              prefixed = "= Included\n\n#{content}"
              included = ::Ceradoc::AsciiDoc.parse(prefixed)
              shift_source_lines(included, 2) if included
              included
            end

            def shift_source_lines(node, delta, seen = {}.compare_by_identity)
              stack = [node]
              until stack.empty?
                current = stack.pop
                next if current.nil? || seen[current]

                seen[current] = true
                if current.is_a?(Array)
                  current.each { |child| stack << child }
                  next
                end
                next unless current.is_a?(Lutaml::Model::Serializable)

                if current.class.attributes.key?(:source_line) &&
                    current.source_line
                  current.source_line = [current.source_line - delta, 1].max
                end
                WalkableAttributes.names(current.class).each do |name|
                  next if SKIP_ATTRIBUTES.include?(name)

                  value = current.public_send(name)
                  stack << value if value.is_a?(Array) ||
                    value.is_a?(Lutaml::Model::Serializable)
                end
              end
            end
          end
        end
      end
    end
  end
end
