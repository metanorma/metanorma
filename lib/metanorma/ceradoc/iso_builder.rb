# frozen_string_literal: true

module Metanorma
  module Ceradoc
    # ISO has its own Serializable root and bibliographic vocabulary. Construct
    # those types directly; it is not a Standoc root subclass or an XML cast.
    class IsoBuilder < Builder
      ISO = defined?(::Metanorma::Iso::Document) ? ::Metanorma::Iso::Document : nil

      def build(document)
        root = super
        root.flavor = flavor_name if @root_class.attributes.key?(:flavor)
        root.version = ::Metanorma::Iso::VERSION
        root.schema_version = ::Metanorma::Standoc::Converter.new(:iso, {}).schema_version
        root
      end

      def build_body(root, body)
        @iso_root = root
        @citeas_by_anchor = bibliography_map(body)
        root.preface ||= ISO::Sections::IsoPreface.new
        root.preface.foreword ||= []
        root.sections.clause ||= []
        root.annex ||= []
        root.bibliography ||= ::Metanorma::Standoc::Document::Sections::BibliographySection.new
        root.bibliography.references ||= []

        leading = []
        body.each do |node|
          if node.is_a?(CORE::SectionElement) || node.is_a?(CORE::Bibliography)
            break
          end
          leading << node if node.is_a?(CORE::ParagraphBlock)
        end
        add_foreword(root, leading) unless leading.empty?

        body.each do |node|
          case node
          when CORE::SectionElement
            add_iso_section(root, node)
          when CORE::Bibliography
            add_references(root, node, normative: false)
          end
        end
        root
      end

      private

      def flavor_name
        @root_class.name.to_s[/\AMetanorma::(\w+)::Document::Root\z/,
                              1]&.downcase || "iso"
      end

      def native_root_class?
        self.class.native_root?(@root_class)
      end

      def sections_class
        ISO::Sections::IsoSections
      end

      def clause_class
        ISO::Sections::IsoClauseSection
      end

      def metadata_keys
        super + %w[mn-document-class doctype]
      end

      def bibliography_data(document)
        xml = Metanorma::Ceradoc::Bibdata.build(
          document,
          converter_class: ::Metanorma::Iso::Converter,
          backend: :iso,
        )
        ISO::Metadata::IsoBibliographicItem.from_xml(xml.to_xml)
      end

      def add_iso_section(root, node)
        title = node.title.to_s.strip
        style = attribute_value(node, "style")
        obligation = attribute_value(node, "obligation") || "normative"

        if style == "appendix" && node.level == 1
          add_annex(root, node, obligation)
        elsif title.casecmp("Foreword").zero?
          add_foreword(root, Array(node.children))
        elsif title.casecmp("Introduction").zero?
          add_introduction(root, node, obligation)
        elsif title.casecmp("Scope").zero?
          root.sections.clause << build_clause(node, type: "scope",
                                                        obligation: obligation)
        elsif title.downcase.include?("normative references")
          add_references(root, node, normative: true)
        elsif title.downcase.start_with?("terms")
          root.sections.clause << build_terms_clause(node, obligation)
        elsif title.casecmp("Bibliography").zero?
          add_references(root, node, normative: false)
        else
          root.sections.clause << build_clause(node, obligation: obligation)
        end
      end

      def add_annex(root, node, obligation)
        annex = ISO::Sections::IsoAnnexSection.new
        section_identity(annex, node, obligation: obligation, inline_header: true)
        annex.title = title_element(node.title)
        add_section_content(annex, node)
        root.annex << annex
      end

      def add_introduction(root, node, obligation)
        introduction = ISO::Sections::IsoClauseSection.new
        section_identity(introduction, node, obligation: "informative")
        introduction.title = title_element(node.title)
        add_section_content(introduction, node)
        root.preface.introduction = introduction
      end

      def add_foreword(root, nodes)
        foreword = ISO::Sections::IsoForewordSection.new
        foreword.id = "_#{Metanorma::Utils.random_uuid}"
        foreword.obligation = "informative"
        foreword.title = title_element("Foreword")
        Array(nodes).each_with_index do |node, index|
          block(foreword, node, "document/foreword/#{index}")
        end
        root.preface.foreword << foreword
      end

      def add_references(root, node, normative:)
        references = ::Metanorma::Standoc::Document::Sections::StandardReferencesSection.new
        section_identity(references, node, obligation: "informative")
        references.normative = normative
        references.references = []
        references.title = title_element(node.title)
        if node.is_a?(CORE::Bibliography)
          Array(node.entries).each_with_index do |entry, index|
            references.references << build_bibitem(entry, index)
          end
        else
          add_section_content(references, node)
        end
        root.bibliography.references << references
      end

      def build_terms_clause(node, obligation)
        clause = ISO::Sections::IsoClauseSection.new
        clause.terms = []
        clause.clause = []
        section_identity(clause, node, type: "terms", obligation: obligation)
        clause.title = title_element(node.title)
        Array(node.children).each_with_index do |child, index|
          if child.is_a?(CORE::SectionElement)
            case child.title.to_s.strip.downcase
            when "terms and definitions"
              clause.terms << build_terms_section(child)
            when "abbreviated terms", "abbreviations"
              clause.definitions = build_definitions_section(child)
            else
              clause.clause << build_clause(child)
            end
          else
            block(clause, child, "document/terms/#{index}")
          end
        end
        clause
      end

      def build_terms_section(node)
        terms = ISO::Sections::IsoTermsSection.new
        terms.term = []
        section_identity(terms, node, obligation: "normative")
        terms.title = title_element(node.title)
        Array(node.children).each_with_index do |child, index|
          if child.is_a?(CORE::SectionElement)
            terms.term << build_term(child)
          else
            block(terms, child, "document/terms/#{index}")
          end
        end
        terms
      end

      def build_definitions_section(node)
        definitions = ::Metanorma::Standoc::Document::Sections::DefinitionSection.new
        section_identity(definitions, node, type: "abbreviated_terms",
                                            obligation: "normative")
        definitions.title = title_element(node.title)
        add_section_content(definitions, node)
        definitions
      end

      def build_clause(node, type: nil, obligation: nil)
        clause = ISO::Sections::IsoClauseSection.new
        clause.clause = []
        section_identity(clause, node, type: type,
                                    obligation: obligation || attribute_value(node, "obligation") || "normative",
                                    inline_header: true)
        clause.title = title_element(node.title)
        add_section_content(clause, node)
        clause
      end

      def add_section_content(section, node)
        Array(node.children).each_with_index do |child, index|
          next if comment?(child)

          if child.is_a?(CORE::SectionElement)
            section.clause << build_clause(child)
          else
            block(section, child, "document/#{section.id}/#{index}")
          end
        end
      end

      def build_term(node)
        term = ISO::Terms::IsoTerm.new(id: "_#{Metanorma::Utils.random_uuid}")
        term.anchor = "term-#{slug(node.title)}"
        term.preferred = []
        term.admitted = []
        term.definition = []
        term.source = []
        term.preferred << term_designation(node.title)

        paragraphs = Array(node.children).grep(CORE::ParagraphBlock)
        admitted = []
        definitions = []
        source = nil
        paragraphs.each do |paragraph|
          children = Array(paragraph.children)
          if children.all? { |child| child.is_a?(CORE::TermElement) } && admitted.empty? && definitions.empty?
            children.each { |child| admitted << term_designation(child.content) }
          elsif children.any? { |child| child.is_a?(CORE::CrossReferenceElement) } && source.nil?
            source = paragraph
          else
            definitions << paragraph
          end
        end
        term.admitted = admitted unless admitted.empty?
        term.definition << build_term_definition(definitions) unless definitions.empty?
        term.source << build_term_source(source) if source
        term
      end

      def build_term_definition(paragraphs)
        definition = ISO::Terms::TermDefinition.new(id: "_#{Metanorma::Utils.random_uuid}")
        verbal = ISO::Terms::VerbalDefinition.new(id: "_#{Metanorma::Utils.random_uuid}")
        verbal.p = paragraphs.each_with_index.map do |paragraph, index|
          paragraph_block(paragraph, "document/term/#{index}")
        end
        definition.verbal_definition = verbal
        definition
      end

      def build_term_source(paragraph)
        reference = Array(paragraph.children).find do |child|
          child.is_a?(CORE::CrossReferenceElement)
        end
        text = Array(paragraph.children).grep(CORE::TextContent).map(&:text).join
        citation = ::Metanorma::Document::Components::ReferenceElements::Citation.new(
          bibitemid: reference.target,
          type: "inline",
          citeas: @citeas_by_anchor[reference.target],
          locality_stack: [
            ::Metanorma::Document::Relaton::LocalityStack.new(
              locality: [
                ::Metanorma::Document::Relaton::BibItemLocality.new(
                  type: "clause",
                  reference_from: reference.content.to_s.sub(/\Aclause\s*/i, ""),
                ),
              ],
            ),
          ],
        )
        source = ISO::Terms::TermSource.new(
          status: text.strip.empty? ? "identical" : "modified",
          type: "authoritative",
          origin: citation,
        )
        unless text.strip.empty?
          source.modification = ::Metanorma::Document::Components::ReferenceElements::SourceModification.new(
            p: [paragraph_block(CORE::ParagraphBlock.new(content: text.strip),
                                "document/term/source")],
          )
        end
        source
      end

      def build_bibitem(entry, index)
        item = ::Metanorma::Document::Components::BibData::BibliographicItem.new(
          id: entry.anchor_name || "_#{Metanorma::Utils.random_uuid}",
        )
        if entry.document_id.to_s.strip.empty?
          item.formatted_ref = ::Metanorma::Document::Components::DataTypes::FormattedString.new(
            value: [entry.ref_text],
          ) if entry.ref_text
        else
          item.docidentifier = [
            ::Metanorma::Document::Relaton::DocumentIdentifier.new(
              id: entry.document_id.to_s.strip,
            ),
          ]
          item.formatted_ref = ::Metanorma::Document::Components::DataTypes::FormattedString.new(
            value: [entry.ref_text],
          ) if entry.ref_text
        end
        item
      end

      def term_designation(text)
        name = ::Metanorma::Standoc::Document::Terms::TermNameElement.new
        append(name, "#text", text.to_s)
        expression = ::Metanorma::Standoc::Document::Terms::TermExpression.new(
          name: [name],
        )
        ISO::Terms::TermDesignation.new(expression: expression)
      end

      def paragraph_block(paragraph, path)
        paragraph(paragraph, path)
      end

      def section_identity(section, node, type: nil, obligation: nil, inline_header: false)
        section.id = "_#{Metanorma::Utils.random_uuid}"
        if node.id && !node.id.to_s.empty? && !node.id.to_s.start_with?("_")
          section.anchor = node.id
        end
        section.type = type if type
        section.obligation = obligation.to_s.delete('"') if obligation
        section.inline_header = false if inline_header
        section
      end

      def title_element(text)
        title = C::Inline::TitleWithAnnotationElement.new(
          id: "_#{Metanorma::Utils.random_uuid}",
        )
        append(title, "#text", text.to_s)
        title
      end

      def attribute_value(node, name)
        return unless node.respond_to?(:attributes) && node.attributes

        entry = Array(node.attributes.entries).find { |item| item.key.to_s == name.to_s }
        entry&.value&.to_s
      end

      def bibliography_map(body)
        body.each_with_object({}) do |node, map|
          next unless node.is_a?(CORE::Bibliography)
          Array(node.entries).each do |entry|
            map[entry.anchor_name] = entry.document_id.to_s.strip if entry.anchor_name
          end
        end
      end

      def slug(text)
        text.to_s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, "")
      end
    end
  end
end
