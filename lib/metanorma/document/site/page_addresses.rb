# frozen_string_literal: true

require "pathname"
require "uri"
require_relative "graph"

module Metanorma
  module Document
    module Site
      # Page addresses derived only from a section's position, so two runs on
      # the same input give the same addresses:
      #   /<document>                     the document's own page
      #   /<document>/clauses/<n>         n-th section of the main body
      #   /<document>/annexes/<A>         annexes, lettered in order
      #   /<document>/foreword            front matter and bibliography, by kind
      #   /<document>/clauses/2-1         a nested section: parent, then position
      class PageAddresses
        FILE_EXTENSION = ".html"

        def initialize(graph)
          @paths = {}
          graph.roots.each do |root|
            @paths[root] = "/#{segment(root.document_key)}"
            assign(root)
          end
        end

        def address(node)
          @paths.fetch(node)
        end

        # Output file for a page, relative to the site root.
        def file(node)
          path = address(node)
          path = "#{path}/index" if node.parent.nil?
          "#{path.delete_prefix('/')}#{FILE_EXTENSION}"
        end

        # Relative URL from one page file to another, so a built site works
        # from any folder and from file:// too.
        def relative(from, to)
          Pathname.new(file(to)).relative_path_from(
            Pathname.new(file(from)).dirname,
          ).to_s
        end

        private

        def segment(key)
          URI.encode_www_form_component(key)
        end

        def assign(root)
          taken = Hash.new(0)
          root.children.each_with_index do |node, index|
            base = top_path(root, node, root.children, index)
            taken[base] += 1
            slug = taken[base] == 1 ? base : "#{base}-#{taken[base]}"
            place(root, node, slug)
          end
        end

        def place(root, node, slug)
          @paths[node] = "#{@paths[root]}/#{slug}"
          node.children.each_with_index do |child, index|
            place(root, child, "#{slug}-#{index + 1}")
          end
        end

        def top_path(root, node, siblings, _index)
          return "annexes/#{letter(siblings.select { |n| annex?(n) }.index(node))}" if annex?(node)
          return "clauses/#{numbered(root, siblings).index(node) + 1}" if numbered?(root, node)
          return "bibliography" if within?(root.model.bibliography, node)

          node.kind.to_s
        end

        def annex?(node)
          node.kind == :annex
        end

        def numbered(root, siblings)
          siblings.select { |n| numbered?(root, n) }
        end

        def numbered?(root, node)
          !annex?(node) && within?(root.model.sections, node)
        end

        def within?(container, node)
          return false if container.nil?

          ModelTree.children(container).any? { |_, child| child.equal?(node.model) }
        end

        def letter(index)
          label = "A"
          index.times { label = label.succ }
          label
        end
      end
    end
  end
end
