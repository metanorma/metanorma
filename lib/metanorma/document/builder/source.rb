# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
    # The Ceradoc front-end parse: AsciiDoc (or Markdown) source to the
    # CoreModel document, with includes resolved and the AsciiDoc
    # normalization applied. This is the step that replaces Asciidoctor.
    class Source
      def self.parse(source, format: :asciidoc, base_dir: nil,
                     resolve_includes: false)
        case format.to_sym
        when :asciidoc, :adoc
          parse_asciidoc(source, base_dir: base_dir,
                                  resolve_includes: resolve_includes)
        when :markdown
          ::Ceradoc::Markdown::MetanormaInput.transform(
            ::Ceradoc.const_get(:Markdown).parse(source),
          ).then { |core| markdown_title(core) }
        else
          raise ArgumentError, "Unsupported source format: #{format}"
        end
      end

      def self.parse_asciidoc(source, base_dir:, resolve_includes:)
        parsed = ::Ceradoc.const_get(:AsciiDoc).parse(source)
        core = ::Ceradoc::AsciiDoc.parse_to_core(source)
        if resolve_includes && base_dir
          core = ::Ceradoc.resolve_includes(
            core, base_dir: File.expand_path(base_dir)
          )
        end
        AsciiDocInput.transform(parsed, core: core).tap do |document|
          frontmatter = Array(document.children).grep(CORE::FrontmatterBlock).first
          if parsed.frontmatter && !parsed.frontmatter.strip.empty? &&
             (!frontmatter ||
              (Array(frontmatter.entries).empty? && frontmatter.schema.nil?))
            raise UnsupportedNode,
                  "Empty or malformed source frontmatter at document/frontmatter"
          end
        end
      end

      # The document title is a level-1 section in the Markdown front end;
      # the CoreModel document carries it as its title instead.
      def self.markdown_title(core)
        children = Array(core.children)
        title_index = children.index { |node| !node.is_a?(CORE::FrontmatterBlock) }
        first = title_index && children[title_index]
        if first.is_a?(CORE::SectionElement) && first.level == 1 &&
           first.title == core.title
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
