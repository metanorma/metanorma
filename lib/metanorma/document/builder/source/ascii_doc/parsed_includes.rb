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

            def self.resolve(document, base_dir)
              new(base_dir).resolve_document(document)
            end

            def initialize(base_dir)
              @root = File.expand_path(base_dir)
              @recorder = IncludeTextRecorder.new(@root)
              @active = {}
            end

            def resolve_document(document)
              sections = Array(document.sections).flat_map do |node|
                resolve_node(node, @root)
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
              node.class.attributes.each_key do |name|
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
              included = ::Ceradoc::AsciiDoc.parse(content)
              return [] if included.nil?

              Array(included.sections).flat_map do |section|
                resolve_node(section, File.dirname(full))
              end
            rescue StandardError
              []
            ensure
              @active.delete(full) if full
            end
          end
        end
      end
    end
  end
end
