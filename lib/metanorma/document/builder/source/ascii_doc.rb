# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        # The AsciiDoc source adapter: Ceradoc's AsciiDoc parser to the
        # CoreModel, plus the AsciiDoc source rules the CoreModel leaves to
        # the front end — the authored section ids, the display text of
        # bare cross references, the stem notation a document attribute
        # selects and the typographic substitutions on text runs. Source
        # and CoreModel shapes can diverge after include resolution; the
        # pairing-based rules are then skipped rather than rejecting the
        # document.
        class AsciiDoc < Format
          format_names :asciidoc, :adoc, :ascii_doc

          # The typographic substitutions AsciiDoc applies to text runs.
          autoload :Replacements, "#{__dir__}/ascii_doc/replacements"

          class << self
            def parse(source, format: nil, base_dir: nil,
                      resolve_includes: false)
              parsed = ::Ceradoc::AsciiDoc.parse(source)
              core = ::Ceradoc::AsciiDoc.parse_to_core(source)
              core = resolve(core, base_dir) if resolve_includes && base_dir
              normalize(parsed, core)
              check_frontmatter(parsed, core)
              core
            end

            # The AsciiDoc typographic substitutions over a text run.
            def replacements(text)
              Replacements.apply(text)
            end

            private

            def normalize(parsed, core)
              stem_notation(parsed, core)
              reviewer_annotations(parsed, core)
              authored_ids(parsed, core)
              bare_cross_references(parsed, core)
              bare_link_labels(core)
              typography(core)
            end

            # A reviewer annotation's block attribute list (reviewer, date,
            # from, to): the AsciiDoc parse model keeps it on the reviewer
            # comment block, the CoreModel ReviewerBlock drops it; restore
            # the attributes on the paired nodes.
            def reviewer_annotations(parsed, core)
              originals = collect_nodes(
                parsed, ::Ceradoc::AsciiDoc::Model::Block::ReviewerComment,
              )
              converted = collect_nodes(
                core, ::Ceradoc::CoreModel::ReviewerBlock,
              )
              return if originals.empty? || converted.empty?

              originals.zip(converted).each do |original, node|
                next unless node

                Array(original.attributes&.named).each do |attr|
                  node.set_attr(attr.name.to_s,
                                Array(attr.value).map(&:to_s).join(","))
                end
              end
            end

            # A bare-URL link macro (`url[]`) parses to a link whose content
            # is its target plus the empty-label bracket text left as a
            # sibling text node; the brackets are markup, not content.
            def bare_link_labels(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              kids = node.respond_to?(:children) ? node.children : nil
              if kids.is_a?(Array)
                kids.each_with_index do |child, index|
                  prev = index.positive? ? kids[index - 1] : nil
                  if child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                      child.text.to_s.strip == "[]" &&
                      prev.is_a?(::Ceradoc::CoreModel::LinkElement)
                    child.text = ""
                  end
                  bare_link_labels(child, seen)
                end
              end
              if node.respond_to?(:items)
                Array(node.items).each { |item| bare_link_labels(item, seen) }
              end
            end

            # The AsciiDoc stem styles: [asciimath], [latexmath], and the
            # unqualified [stem], which takes the document's stem
            # attribute (AsciiMath unless set).
            STEM_STYLES = %w[stem asciimath latexmath].freeze
            private_constant :STEM_STYLES

            # The CoreModel block language of an AsciiDoc stem style.
            NOTATIONS = {
              "asciimath" => "asciimath", "latexmath" => "latex"
            }.freeze
            private_constant :NOTATIONS

            # A stem block's style names its notation ([stem] the
            # document's stem attribute); Ceradoc records both [stem] and
            # [latexmath] blocks as "latex", so the style the parse model
            # kept restores the notation. The inline stem:[] macro has the
            # same default.
            def stem_notation(parsed, core)
              default = NOTATIONS.fetch(document_attribute(core, "stem"),
                                        "asciimath")
              stem_block_notation(parsed, core, default)
              collect_nodes(core,
                            ::Ceradoc::CoreModel::StemElement).each do |node|
                node.stem_type = default if node.stem_type.to_s == "stem"
              end
            end

            def stem_block_notation(parsed, core, default)
              styles = stem_block_styles(parsed)
              blocks = collect_nodes(core, ::Ceradoc::CoreModel::StemBlock)
              return if styles.size != blocks.size

              styles.zip(blocks).each do |style, block|
                block.language = style == "stem" ? default : NOTATIONS.fetch(style)
              end
            end

            def stem_block_styles(parsed)
              Array(parsed.sections).filter_map do |block|
                next unless block.is_a?(::Ceradoc::AsciiDoc::Model::Block::Pass)

                style = Array(block.attributes&.positional).first&.value
                style if STEM_STYLES.include?(style)
              end
            end

            def document_attribute(core, name)
              Array(core.attributes&.entries).find do |entry|
                entry.key.to_s == name
              end&.value
            end

            # Ceradoc's parser gives every section an id (the title slug,
            # nested under the parent's id); a section the source gave no
            # id carries none into the CoreModel.
            def authored_ids(source, core)
              source_sections = Array(source.sections)
                .grep(::Ceradoc::AsciiDoc::Model::Section)
              core_sections = Array(core.children)
                .grep(::Ceradoc::CoreModel::SectionElement)
              return if source_sections.size != core_sections.size

              source_sections.zip(core_sections).each do |original, converted|
                converted.id = nil if original.id.nil?
                authored_ids(original, converted)
              end
            end

            # A cross reference the source wrote without display text
            # renders from its target.
            def bare_cross_references(source, core)
              originals = collect_nodes(
                source, ::Ceradoc::AsciiDoc::Model::Inline::CrossReference,
              )
              converted = collect_nodes(core,
                                        ::Ceradoc::CoreModel::CrossReferenceElement)
              return if originals.size != converted.size

              originals.zip(converted).each do |original, node|
                node.content = nil if Array(original.args).empty?
              end
            end

            # The typographic substitutions on the text runs of the source
            # (formatted spans, titles, verbatim and stem content are
            # substituted differently in AsciiDoc and are left alone).
            def typography(core)
              collect_nodes(core,
                            ::Ceradoc::CoreModel::TextContent).each do |node|
                node.text = Replacements.apply(node.text)
              end
            end

            # The source's declared front matter must have reached the
            # CoreModel as front matter entries.
            def check_frontmatter(parsed, core)
              declared = parsed.frontmatter.to_s.strip
              frontmatter = Array(core.children)
                .grep(::Ceradoc::CoreModel::FrontmatterBlock).first
              entries = frontmatter && Array(frontmatter.entries)
              arrived = entries && !(entries.empty? && frontmatter.schema.nil?)
              return if declared.empty? || arrived

              raise UnsupportedNode,
                    "Empty or malformed source frontmatter at document/frontmatter"
            end

            def collect_nodes(node, klass, seen = {}.compare_by_identity)
              return [] if seen[node]

              seen[node] = true
              if node.is_a?(Array)
                return node.flat_map do |child|
                  collect_nodes(child, klass, seen)
                end
              end
              return [] unless node.is_a?(Lutaml::Model::Serializable)

              out = node.is_a?(klass) ? [node] : []
              node.class.attributes.each_key do |name|
                value = node.public_send(name)
                next unless value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)

                out.concat(collect_nodes(value, klass, seen))
              end
              out
            end
          end
        end
      end
    end
  end
end
