# frozen_string_literal: true

require_relative "graph"

module Metanorma
  module Document
    module Site
      # The order a reader meets a document's sections: front matter, clauses,
      # annexes, bibliography, colophon, index. It follows where each section
      # sits in its document (which container, or its own kind), never the
      # page's file name.
      class ReadingOrder
        GROUP_RANK = { preface: 0, sections: 1, bibliography: 3 }.freeze
        KIND_RANK = { annex: 2, appendix: 2, references: 3, colophon: 4,
                      indexsect: 5, abstract: 0, foreword: 0, introduction: 0,
                      acknowledgements: 0, executivesummary: 0 }.freeze

        def initialize(graph)
          @group = {}.compare_by_identity
          graph.roots.each { |root| record_groups(root.model) }
        end

        def sort(nodes)
          nodes.each_with_index.sort_by { |node, i| [rank(node), i] }.map(&:first)
        end

        private

        def rank(node)
          @group.key?(node.model) ? GROUP_RANK.fetch(@group[node.model]) : KIND_RANK.fetch(node.kind, 1)
        end

        # Sections inside a container take its place; a section nested in
        # another one is ranked with its parent by index order, so only the
        # top level of each document matters here.
        def record_groups(model)
          ModelTree.children(model).each do |name, child|
            next unless Graph::CONTAINERS.include?(name)

            ModelTree.children(child).each do |inner, section|
              @group[section] = name if Graph::SECTIONS.include?(inner)
            end
          end
        end
      end
    end
  end
end
