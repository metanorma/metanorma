# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Pairs the AsciiDoc parse model's nodes with their CoreModel
          # counterparts. The two parsers usually produce the same nodes in
          # the same order; when one side carries an extra or missing node
          # (a table or block one parser reads differently), the sequences
          # are aligned by source line and text content instead of by index.
          class Pairing
            def self.pair(source, target)
              new(source, target).pair
            end

            # The one-node signature queries carry no list to memoize, so
            # they run without the identity caches: a fresh cache table per
            # call dominated the paragraph attribute pass on large
            # documents.
            def self.source_signature(node)
              new(nil, nil).source_signature(node)
            end

            def self.target_signature(node)
              new(nil, nil).target_signature(node)
            end

            def initialize(source, target)
              @source = source.nil? ? [] : Array(source)
              @target = target.nil? ? [] : Array(target)
              @source_signatures = source.nil? ? nil : {}.compare_by_identity
              @target_signatures = target.nil? ? nil : {}.compare_by_identity
            end

            def source_signature(node)
              signature(node, :source)
            end

            def target_signature(node)
              signature(node, :target)
            end

            def pair
              return [] if @source.empty? || @target.empty?

              return @source.zip(@target) if @source.size == @target.size

              used_source = {}
              used_target = {}
              pairs = pair_by_source_line(used_source, used_target)
              pair_remaining_by_signature(pairs, used_source, used_target)
              pair_remaining_in_order(pairs, used_source, used_target)
              pairs
            end

            private

            def pair_by_source_line(used_source, used_target)
              source_by_line = Hash.new { |hash, key| hash[key] = [] }
              @source.each_with_index do |node, index|
                line = node_line(node)
                source_by_line[line] << index unless line.nil?
              end
              pairs = []
              @target.each_with_index do |node, index|
                line = node_line(node)
                next if line.nil?

                candidates = source_by_line[line]
                next if candidates.nil? || candidates.empty?

                source_index = pick_candidate(candidates, used_source, node)
                next if source_index.nil?

                used_source[source_index] = true
                used_target[index] = true
                pairs << [@source[source_index], node]
              end
              pairs
            end

            def pick_candidate(candidates, used_source, target_node)
              target_signature = signature(target_node, :target)
              preferred = candidates.find do |index|
                !used_source[index] && !target_signature.empty? &&
                  signature(@source[index], :source) == target_signature
              end
              preferred || candidates.find { |index| !used_source[index] }
            end

            def pair_remaining_by_signature(pairs, used_source, used_target)
              queues = Hash.new { |hash, key| hash[key] = [] }
              @source.each_with_index do |node, index|
                next if used_source[index]

                queues[signature(node, :source)] << index
              end
              @target.each_with_index do |node, index|
                next if used_target[index]

                candidates = queues[signature(node, :target)]
                next if candidates.nil? || candidates.empty?

                source_index = candidates.shift
                used_source[source_index] = true
                used_target[index] = true
                pairs << [@source[source_index], node]
              end
            end

            def pair_remaining_in_order(pairs, used_source, used_target)
              source_left = @source.each_index.reject { |index| used_source[index] }
              target_left = @target.each_index.reject { |index| used_target[index] }
              source_left.zip(target_left).each do |source_index, target_index|
                next if source_index.nil? || target_index.nil?

                pairs << [@source[source_index], @target[target_index]]
              end
            end

            def node_line(node)
              return unless node.is_a?(Lutaml::Model::Serializable)
              return unless node.class.attributes.key?(:source_line)

              node.source_line
            end

            def signature(node, side)
              cache = side == :source ? @source_signatures : @target_signatures
              return cache[node] if cache&.key?(node)

              text = side == :source ? source_text(node) : core_text(node)
              result = text.to_s.gsub(/[^\p{Alnum}]/, "")
              cache[node] = result if cache
              result
            end

            def source_text(node)
              case node
              when Array
                node.map { |child| source_text(child) }.join
              when String
                node
              else
                source_model_text(node)
              end
            end

            def source_model_text(node)
              return node.to_s unless node.is_a?(Lutaml::Model::Serializable)

              if node.is_a?(::Ceradoc::AsciiDoc::Model::Table)
                return Array(node.rows).map do |row|
                  Array(row.columns).map do |column|
                    source_text(column.content)
                  end.join
                end.join
              end
              if node.is_a?(::Ceradoc::AsciiDoc::Model::List::Core)
                return Array(node.items).map do |item|
                  source_text(item.content)
                end.join
              end
              if node.is_a?(::Ceradoc::AsciiDoc::Model::List::DefinitionItem)
                return [source_text(node.terms),
                        source_text(node.contents),].join
              end
              if node.is_a?(::Ceradoc::AsciiDoc::Model::Image::BlockImage)
                return [node.src, node.alt, node.title].map(&:to_s).join
              end
              if node.is_a?(::Ceradoc::AsciiDoc::Model::Inline::Macro)
                return node.text.to_s
              end
              if node.is_a?(::Ceradoc::AsciiDoc::Model::Term)
                return node.term.to_s
              end
              if node.is_a?(
                ::Ceradoc::AsciiDoc::Model::Inline::CrossReference,
              )
                return Array(node.args).first.to_s
              end

              fields = node.class.attributes.keys
              return source_text(node.content) if fields.include?(:content)
              return source_text(node.lines) if fields.include?(:lines)

              ""
            end

            def core_text(node)
              case node
              when Array
                node.map { |child| core_text(child) }.join
              when String
                node
              else
                core_model_text(node)
              end
            end

            def core_model_text(node)
              return node.to_s unless node.is_a?(Lutaml::Model::Serializable)

              case node
              when ::Ceradoc::CoreModel::TextContent
                node.text.to_s
              when ::Ceradoc::CoreModel::CrossReferenceElement
                children = Array(node.children)
                if children.empty?
                  node.target.to_s
                else
                  children.map { |child| core_text(child) }.join
                end
              when ::Ceradoc::CoreModel::InlineElement
                children = Array(node.children)
                if children.empty?
                  node.content.to_s
                else
                  children.map { |child| core_text(child) }.join
                end
              when ::Ceradoc::CoreModel::Image
                [node.src, node.alt, node.title].map(&:to_s).join
              when ::Ceradoc::CoreModel::HasChildren
                children = Array(node.children)
                if children.empty? && node.class.attributes.key?(:content)
                  node.content.to_s
                else
                  children.map { |child| core_text(child) }.join
                end
              else
                if node.class.attributes.key?(:content)
                  node.content.to_s
                else
                  ""
                end
              end
            end
          end
        end
      end
    end
  end
end
