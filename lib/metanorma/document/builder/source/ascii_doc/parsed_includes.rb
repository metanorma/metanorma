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

            def self.resolve(document, base_dir, root: base_dir)
              new(base_dir, root: root).resolve_document(document)
            end

            def initialize(base_dir, root: base_dir)
              @base = File.expand_path(base_dir)
              @root = File.expand_path(root)
              @recorder = IncludeTextRecorder.new(@root)
              @active = {}
            end

            def resolve_document(document)
              sections = Array(document.sections).flat_map do |node|
                resolve_node(node, @base)
              end
              attributes = {
                document_attributes: document.document_attributes,
                header: document.header,
                sections: sections,
              }
              attributes[:frontmatter] = document.frontmatter if document.frontmatter
              document.class.new(**attributes)
            end

            private

            def resolve_node(node, base_dir)
              case node
              when Array
                node.flat_map { |child| resolve_node(child, base_dir) }
              when ::Ceradoc::AsciiDoc::Model::Include
                resolve_include(node, base_dir)
              when ::Lutaml::Model::Serializable
                resolve_children(node, base_dir)
                [node]
              else
                [node]
              end
            end

            def resolve_children(node, base_dir)
              WalkableAttributes.names(node.class).each do |name|
                next if SKIP_ATTRIBUTES.include?(name)

                value = node.public_send(name)
                if value.is_a?(Array)
                  updated = value.flat_map do |child|
                    resolve_node(child, base_dir)
                  end
                  node.public_send("#{name}=", updated) unless updated == value
                elsif value.is_a?(::Lutaml::Model::Serializable)
                  resolved = resolve_node(value, base_dir)
                  next if resolved.empty? || resolved.first.equal?(value)

                  node.public_send("#{name}=", resolved.first)
                end
              end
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

              Array(included.sections).flat_map do |section|
                resolve_node(section, File.dirname(full))
              end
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
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| shift_source_lines(child, delta, seen) }
                return
              end
              return unless node.is_a?(Lutaml::Model::Serializable)

              if node.class.attributes.key?(:source_line) && node.source_line
                node.source_line = [node.source_line - delta, 1].max
              end
              WalkableAttributes.names(node.class).each do |name|
                next if SKIP_ATTRIBUTES.include?(name)

                value = node.public_send(name)
                shift_source_lines(value, delta, seen) if
                  value.is_a?(Array) ||
                    value.is_a?(Lutaml::Model::Serializable)
              end
            end
          end
        end
      end
    end
  end
end
