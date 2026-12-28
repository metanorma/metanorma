# frozen_string_literal: true

module Metanorma
  module Document
    module Sts
      module Reverse
        # Visible text of a typed STS node, used for titles, labels and
        # any inline payload that has no dedicated Metanorma slot. Walks
        # the parsed document order through each_mixed_content; when no
        # order was recorded (programmatically built nodes), falls back
        # to the node's text carrier attribute.
        class TextExtractor
          TEXT_ATTRS = %i[text content value].freeze

          def self.text(node)
            new.text(node)
          end

          def text(node)
            return "" if node.nil?
            return node if node.is_a?(String)
            return join_array(node) if node.is_a?(Array)
            return node.to_s unless node.is_a?(Lutaml::Model::Serializable)

            joined = walk(node)
            joined.empty? ? carrier_text(node) : joined
          end

          private

          def join_array(nodes)
            nodes.map { |item| text(item) }.join
          end

          def walk(node)
            pieces = []
            node.each_mixed_content do |item|
              pieces << text(item)
            end
            pieces.join
          end

          def carrier_text(node)
            TEXT_ATTRS.each do |name|
              next unless node.class.attributes.key?(name)

              joined = Array(node.public_send(name)).filter_map do |value|
                text(value) unless value.nil?
              end.join
              return joined unless joined.empty?
            end
            ""
          end
        end
      end
    end
  end
end
