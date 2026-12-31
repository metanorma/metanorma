# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        # The Markdown source adapter: Ceradoc's Markdown parser through
        # the Metanorma semantic transform (the CoreModel shapes Metanorma
        # needs), with the document title carried as the document's title.
        class Markdown < Format
          format_names :markdown, :md

          autoload :Transform, "#{__dir__}/markdown/transform"

          class << self
            def parse(source, format: nil, base_dir: nil,
                      resolve_includes: false, docfile: nil,
                      literal_note_recovery: true)
              core = Transform.transform(::Ceradoc::Markdown.parse(source))
              core = resolve(core, base_dir) if resolve_includes && base_dir
              document_title(core)
            end

            private

            # The document title is a level-1 section in the Markdown
            # front end; the CoreModel document carries it as its title.
            def document_title(core)
              children = Array(core.children)
              title_index = children.index { |node| !node.is_a?(::Ceradoc::CoreModel::FrontmatterBlock) }
              first = title_index && children[title_index]
              titled = first.is_a?(::Ceradoc::CoreModel::SectionElement) &&
                       first.level == 1 && first.title == core.title
              if titled
                core.id ||= first.id
                core.children = children.each_with_index.filter_map do |node, i|
                  node unless i == title_index
                end
              end
              core
            end
          end
        end
      end
    end
  end
end
