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
          # The Metanorma `span:role[text]` inline macro expansion.
          autoload :Spans, "#{__dir__}/ascii_doc/spans"
          # The bibliography entry lists the CoreModel leaves as text.
          autoload :Bibliographies, "#{__dir__}/ascii_doc/bibliographies"
          # The table header cells and header rows the CoreModel drops.
          autoload :Tables, "#{__dir__}/ascii_doc/tables"
          # The list item anchors the CoreModel leaves as literal text.
          autoload :ListItems, "#{__dir__}/ascii_doc/list_items"
          # The named footnote reuse `footnote:name[]`.
          autoload :Footnotes, "#{__dir__}/ascii_doc/footnotes"
          # Bare autolink trailing punctuation.
          autoload :Autolinks, "#{__dir__}/ascii_doc/autolinks"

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
              block_roles(parsed, core)
              authored_ids(parsed, core)
              bare_cross_references(parsed, core)
              Tables.apply(parsed, core)
              ListItems.apply(core)
              Footnotes.apply(core)
              Autolinks.apply(core)
              Bibliographies.apply(core)
              Spans.apply(core)
              bare_link_labels(core)
              typography(core)
            end

            # A block role (`[.svgmap]` on an example block, ...): the
            # AsciiDoc parse model keeps the block attribute list, the
            # CoreModel drops the role of an example block; restore it as
            # the block's `role` element attribute.
            def block_roles(parsed, core)
              originals = collect_nodes(
                parsed, ::Ceradoc::AsciiDoc::Model::Block::Example,
              )
              converted = collect_nodes(core,
                                        ::Ceradoc::CoreModel::ExampleBlock)
              return if originals.size != converted.size

              originals.zip(converted).each do |original, node|
                role = attribute_role(original.attributes)
                node.set_attr("role", role) if role
              end
            end

            # The role list of a block attribute list: the `.role`/`#id.role`
            # positional shorthand and a `role=` named attribute.
            def attribute_role(attrs)
              roles = []
              token = Array(attrs&.positional).first&.value.to_s.strip
              if token.start_with?(".", "#")
                before, _, after = token.partition("#")
                roles << (after.empty? ? before.tr(".", " ") : after.partition(".").last.tr(".", " ")).strip
              end
              named = Array(attrs&.named).find { |attr| attr.name.to_s == "role" }
              Array(named&.value).each do |value|
                roles << unquote_attribute(value)
              end
              roles = roles.join(" ").split(/\s+/).reject(&:empty?)
              roles.join(" ") unless roles.empty?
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
                      prev.is_a?(::Ceradoc::CoreModel::LinkElement)
                    child.text =
                      child.text.to_s.sub(/\A\[\]/, "")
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
              pass_blocks(parsed, core, default)
              collect_nodes(core,
                            ::Ceradoc::CoreModel::StemElement).each do |node|
                node.stem_type = default if node.stem_type.to_s == "stem"
              end
            end

            # The AsciiDoc `++++` pass blocks: the parse model keeps every
            # one as a Block::Pass carrying the block attribute list, while
            # the CoreModel reads the plain stem styles as a StemBlock, the
            # `%`-option stem style (`[stem%unnumbered]`) and the tagged
            # pass blocks (`[format=html]`) as a PassBlock, dropping the
            # style, options and named attributes. Pair the two sequences
            # and restore: a stem-styled PassBlock records its notation in
            # the `stem` element attribute, a stem StemBlock its language,
            # and both carry the block options (`unnumbered`) and named
            # attributes (`format`, `number-format`) the builder reads.
            def pass_blocks(parsed, core, default)
              originals = collect_nodes(
                parsed, ::Ceradoc::AsciiDoc::Model::Block::Pass,
              )
              converted = collect_nodes(
                core,
                [::Ceradoc::CoreModel::PassBlock,
                 ::Ceradoc::CoreModel::StemBlock,],
              )
              return if originals.size != converted.size

              originals.zip(converted).each do |original, node|
                restore_pass_attributes(original, node, default)
              end
            end

            def restore_pass_attributes(original, node, default)
              attrs = original.attributes
              token = Array(attrs&.positional).first&.value.to_s
              style, *options = token.split("%")
              style = nil if style.to_s.empty?

              if STEM_STYLES.include?(style)
                restore_stem_style(node, style, default)
              elsif node.is_a?(::Ceradoc::CoreModel::StemBlock)
                return
              end

              options.each do |option|
                next if option.to_s.empty?

                node.set_attr(option.to_s, "true")
              end
              Array(attrs&.named).each do |attr|
                node.set_attr(attr.name.to_s,
                              Array(attr.value)
                                .map { |value| unquote_attribute(value) }
                                .join(","))
              end
            end

            # An attribute list value written in quotes (`format="rfc,html"`)
            # carries the quotes in the parse model; the quoted value is the
            # text inside them.
            def unquote_attribute(value)
              text = value.to_s
              return text[1...-1] if text.length >= 2 &&
                text.start_with?('"') && text.end_with?('"')

              text
            end

            def restore_stem_style(node, style, default)
              notation = style == "stem" ? default : NOTATIONS.fetch(style)
              if node.is_a?(::Ceradoc::CoreModel::StemBlock)
                node.language = notation
              else
                node.set_attr("stem", notation)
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

              klasses = klass.is_a?(Array) ? klass : [klass]
              out = klasses.any? { |k| node.is_a?(k) } ? [node] : []
              node.class.attributes.each_key do |name|
                value = node.public_send(name)
                next unless value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)

                out.concat(collect_nodes(value, klasses, seen))
              end
              out
            end
          end
        end
      end
    end
  end
end
