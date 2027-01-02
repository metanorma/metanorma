# frozen_string_literal: true

require "kaleidl"
require "roman-numerals"

module Metanorma
  module Html
    # LADL labeling over the parsed document model: projects the
    # document's nodes onto the LADL content tree (the Hash tree
    # Kaleidl::Engine walks: "id", "type", "context", "children")
    # and labels it through the configured profile.
    #
    # The projection is metanorma-document's own node-to-numbering-tree
    # link. It is TYPED: dispatch happens on real model classes (the
    # metanorma-document components, the standoc document models every
    # flavor parses into, and the flavor subclasses of them), never on
    # feature probes.
    #
    # What is numbered follows the document's own structure: body
    # clauses, terms, annexes and the visible normative references
    # number; preface sections, clauses marked unnumbered, hidden
    # sections (isodoc's counter skips them), the informative
    # bibliography and the revision-history clause do not.
    #
    # Elements with labeled descendants declare the context that scopes
    # them (the ISO/IEC-family context names shared by the family
    # profiles); an annex clause declares the annex clause context when
    # the profile has one.
    class Labeller
      # Resolves optional model classes lazily: the standoc and flavor
      # document models are present whenever a flavor document is being
      # labeled.
      # Class lookup by name, remembered once found (the Context memo); a
      # miss is not cached (the flavour's classes may load later).
      def self.model_class(name)
        context = Metanorma::Context.current
        classes = context.fetch(:metanorma_labeller_model_classes) { {} }
        classes[name] || begin
          return nil unless Object.const_defined?(name, false)

          klass = Object.const_get(name, false)
          context.synchronize(:metanorma_labeller_model_classes) do
            classes[name] = klass
          end
        end
      end

      # kaleidl 0.1.22 replaced the native-backed hash-profile API
      # (Kaleidl.load_profile → instance Hash, Kaleidl::Engine) with the
      # pure-Ruby LADL runtime (Kaleidl.load_profile → Kaleidl::Profile,
      # Kaleidl::Runtime::Engine). Both satisfy the gemspec's `~> 0.1`.
      RUNTIME_ENGINE = Kaleidl.const_defined?(:Runtime, false)

      SECTIONS_CONTAINER_NAMES = [
        "Metanorma::Standoc::Document::Sections::Sections",
      ].freeze

      PREFACE_NAMES = [
        "Metanorma::Standoc::Document::Sections::Preface",
      ].freeze

      ANNEX_NAMES = [
        "Metanorma::Standoc::Document::Sections::AnnexSection",
      ].freeze

      # The bibliography wrapper holds the references sections without
      # consuming a numbering level.
      BIBLIOGRAPHY_WRAPPER_NAMES = [
        "Metanorma::Standoc::Document::Sections::BibliographySection",
      ].freeze

      REFERENCES_NAMES = [
        "Metanorma::Document::Components::Sections::ReferencesSection",
        "Metanorma::Standoc::Document::Sections::ReferencesSection",
        "Metanorma::Standoc::Document::Sections::StandardReferencesSection",
      ].freeze

      SECTION_NAMES = [
        *ANNEX_NAMES,
        "Metanorma::Document::Components::Sections::BasicSection",
        "Metanorma::Standoc::Document::Sections::ClauseSection",
        "Metanorma::Standoc::Document::Sections::ContentSection",
        "Metanorma::Standoc::Document::Sections::DefinitionSection",
        "Metanorma::Standoc::Document::Sections::TermsSection",
      ].freeze

      # A term numbers as a subclause of its terms clause ("3.1").
      TERM_NAMES = [
        "Metanorma::Standoc::Document::Terms::Term",
      ].freeze

      # Flavor models that do not subclass the standoc ones are typed by
      # the XML element their class maps (the flavor-free vocabulary of
      # the Metanorma grammar): the harness names no flavor.
      PREFACE_ELEMENTS = %w[preface].freeze

      # Blocks whose figures isodoc leaves unnumbered in the flavors that
      # call labelled_ancestor (isodoc LABELLED_ANCESTOR_ELEMENTS, less
      # figure itself).
      PROVISIONS = %w[requirement recommendation permission].freeze
      LABELLED_BLOCKS = (%w[table note example] + PROVISIONS).freeze
      SECTION_ELEMENTS = %w[terms].freeze
      TERM_ELEMENTS = %w[term].freeze

      # isodoc numbers a source code block outside an example as a figure
      # (isodoc/xref/xref_gen_seq.rb FIGURE_NO_CLASS).
      SOURCECODE_NAME =
        "Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock"

      # A semx wrapper carries a rendered copy of a referenced element:
      # its block children (for example a figure inside a term
      # definition) restate content already present in the document, so
      # numbering must not descend into it.
      SEMX_NAME = "Metanorma::Document::Components::Inline::SemxElement"

      ADMONITION_NAME =
        "Metanorma::Document::Components::MultiParagraph::AdmonitionBlock"

      # These containers gained admonition mappings for box numbering.
      # Other profiles must still see the original asset sequence, including
      # figures in previously supported admonitions (e.g. in a clause).
      BOX_ONLY_PARENTS = [
        "Metanorma::Document::Components::Blocks::NoteBlock",
        "Metanorma::Document::Components::Blocks::RequirementDescription",
        "Metanorma::Document::Components::Lists::DdElement",
        ADMONITION_NAME,
        "Metanorma::Document::Components::MultiParagraph::QuoteBlock",
        "Metanorma::Document::Components::Tables::TableCell",
        "Metanorma::Standoc::Document::Blocks::AmendContentBlock",
        "Metanorma::Standoc::Document::Terms::Term",
      ].freeze

      # The XML elements a running paragraph may be, and those that make a
      # clause a parent of clauses instead (isodoc un/xref.rb
      # leaf_section?).
      PARAGRAPH_HOLDERS = %w[clause references].freeze
      TERM_SECTIONS = %w[term terms definitions].freeze
      NONTERMINAL_ELEMENTS = (PARAGRAPH_HOLDERS + TERM_SECTIONS).freeze
      ANNEX_SECTION_TYPES = %w[paragraph clause].freeze
      PARAGRAPH_ELEMENTS = %w[p bibitem].freeze
      # isodoc un/xref.rb counts these, whatever number the author set.
      SEQUENCE_ONLY_TYPES = %w[paragraph box].freeze
      # Where isodoc prints such an element's own number.
      CAPTION_ATTRIBUTES = { "paragraph" => :fmt_title,
                             "box" => :fmt_name }.freeze
      # An unnumbered UN annex has an empty prefix, as in "Box .1".
      BOX_NUMBER = /(?:[A-Z]*[.。])?\d+(?=[.。]?\s*\z)/
      PARAGRAPH_NUMBER = /\d+(?=\.?\s*\z)/
      REFERENCE_NUMBER = /[.。]?(?:[A-Z0-9]+[.。])*\d+(?=[.。]?\s*\z)/
      FMT_XREF_NAME = "Metanorma::Document::Components::Inline::FmtXrefElement"

      STANDOC_CLAUSE_SECTION =
        "Metanorma::Standoc::Document::Sections::ClauseSection"

      BLOCK_KINDS = {
        "Metanorma::Document::Components::Blocks::NoteBlock" => "note",
        "Metanorma::Document::Components::AncillaryBlocks::ExampleBlock" => "example",
        "Metanorma::Document::Components::AncillaryBlocks::FormulaBlock" => "formula",
        "Metanorma::Document::Components::AncillaryBlocks::FigureBlock" => "figure",
        "Metanorma::Document::Components::AncillaryBlocks::Subfigure" => "subfigure",
        "Metanorma::Document::Components::Tables::TableBlock" => "table",
        "Metanorma::Standoc::Document::Blocks::FigureBlock" => "figure",
        "Metanorma::Standoc::Document::Blocks::TableBlock" => "table",
        "Metanorma::Standoc::Document::Blocks::NoteBlock" => "note",
        "Metanorma::Standoc::Document::Blocks::ExampleBlock" => "example",
        "Metanorma::Standoc::Document::Blocks::FormulaBlock" => "formula",
        "Metanorma::Standoc::Document::Terms::TermNote" => "note",
        "Metanorma::Standoc::Document::Terms::TermExample" => "example",
        "Metanorma::Document::Components::Blocks::RequirementModel" => "requirement",
        "Metanorma::Document::Components::Blocks::RecommendationModel" => "recommendation",
        "Metanorma::Document::Components::Blocks::PermissionModel" => "permission",
      }.freeze

      LIST_NAMES = [
        "Metanorma::Document::Components::Lists::OrderedList",
        "Metanorma::Document::Components::Lists::UnorderedList",
        "Metanorma::Standoc::Document::Lists::OrderedList",
        "Metanorma::Standoc::Document::Lists::UnorderedList",
      ].freeze

      # Context associations per projected node type: elements with
      # labeled descendants declare the context that scopes them.
      CONTEXT_FOR = {
        "document" => "DocumentContext",
        "clause" => "ClauseContext",
        "subclause" => "SubclauseContext",
        "annex" => "AnnexContext",
        "list" => "ListContext",
      }.freeze

      ANNEX_CLAUSE_CONTEXT = "AnnexClauseContext"
      CLAUSE_TYPES = %w[clause subclause nested_subclause].freeze

      # Projected types no labeller numbers.
      UNLABELED_TYPES = %w[unnumbered preface document_control other].freeze

      # Projected types that isodoc counts together.
      SHARED_SEQUENCES = {
        "clause" => %w[clause subclause nested_subclause],
        "subclause" => %w[clause subclause nested_subclause],
        "figure" => %w[figure subfigure], "subfigure" => %w[figure subfigure]
      }.freeze

      SECTIONS_CONTAINER_CHILDREN = %i[introduction clause terms
                                       definitions references floating_title].freeze

      attr_reader :result

      # @param profile_path [String] path to a LADL `.lml` profile
      # @param labels [Hash{String => String}] label vocabulary for the
      #   profile's `{key}` tokens (the host document's i18n table)
      # @param root [Object] the parsed document model root
      # An introduction with subclauses is clause 0, so they number "0.1",
      # "0.2", unless the document marks it unnumbered.
      #
      # @param numbered_preface_introduction [Boolean] the flavor
      #   convention for the preface introduction: IALA guideline
      #   deposits number it as the first body clause, ISO/IEC deposits
      #   leave it unnumbered
      # @param sourcecode_figures [Boolean] the flavor convention for
      #   source code blocks: isodoc numbers one outside an example as a
      #   figure (FIGURE_NO_CLASS), unless the flavor narrows that (OGC)
      # @param figures_in_blocks [Boolean] the flavor convention for a
      #   figure inside a table, note, example or requirement: isodoc
      #   numbers it, except where the flavor skips it with
      #   labelled_ancestor (plateau)
      # @param units_notes [Boolean] whether the flavor numbers a note of
      #   type units
      # @param running_paragraphs [Boolean] the flavor convention (UN) for
      #   a clause holding paragraphs and no subclauses: it takes no clause
      #   number and is projected as a "paragraph", which the profile
      #   numbers in one sequence across clauses (and one per annex)
      # @param boxes [Boolean] the flavor convention (UN) of numbering
      #   every admonition, projected as a "box"

      def initialize(profile_path, root:, labels: {},
                     numbered_preface_introduction: false,
                     sourcecode_figures: true, figures_in_blocks: true,
                     units_notes: true, running_paragraphs: false,
                     boxes: false)
        @running_paragraphs = running_paragraphs
        @next_roman = {}
        @annex_roots = {}
        @boxes = boxes
        @box_ids = {}
        @text_captions = {}.compare_by_identity
        @text_references = {}
        @bibliography_members = {}.compare_by_identity
        @figures_in_blocks = figures_in_blocks
        @units_notes = units_notes
        @numbered_preface_introduction = numbered_preface_introduction
        @sourcecode_figures = sourcecode_figures
        @anchor_ids = {}
        @zero_id = nil
        @appendices = {}.compare_by_identity
        @isodoc_autonum = {}
        @caption_sources = {}.compare_by_identity
        @ids_by_type = {}
        @hand_numbered = []
        @counted_only = []
        profile = Kaleidl.load_profile(profile_path)
        @un_levels = running_paragraphs && un_clause_levels?(profile)
        profile, @context_names, @preface_contexts = prepare_profile(profile)
        @preface_element = {}.compare_by_identity
        @unnamed = 0
        content = project(root, depth: 0, annex: false)
        # Clause 0 itself prints its title alone. (Kaleidl freezes its labels.)
        @labels_by_id = label_document(profile, content, labels)
          .except(@zero_id, *@counted_only)
        # Before the clauses that keep isodoc's numbers lose their labels:
        # the paragraphs' paths are built from them.
        qualify_annex_paragraphs if @un_levels
        @labels_by_id = labels_by_id.except(*isodoc_numbered_ids)
      end

      # Any flavor document root: the class-name convention is that the
      # document root of a model family is the family's Root class.
      def document_root?(element)
        name = element.class.name
        name == "DocumentRoot" || name.end_with?("::Root")
      end

      # The Kaleidl::Label for a model element, looked up by its id or
      # its anchor, or nil when the element is unlabeled.
      def label_for(element)
        %i[id anchor].each do |name|
          next unless element.class.attributes.key?(name)

          label = label_for_id(element.public_send(name))
          return label if label
        end
        nil
      end

      # The Kaleidl::Label for an element id or anchor, or nil.
      def label_for_id(key)
        return nil if key.nil? || key.to_s.empty?

        labels_by_id[key.to_s] || labels_by_id[@anchor_ids[key.to_s]]
      end

      # The element's own number as isodoc writes it inside
      # <semx element="autonum" source="ID">: the sequence segment ("3")
      # normally, or the whole rendered local label when the source sets
      # an explicit branch-number ("A 1.1"). The presentation's autonum
      # marker is the authority: when it matches the label's local
      # value, that value is what isodoc prints and kaleidl substitutes.
      def number_for_id(key)
        label = label_for_id(key) or return nil

        id = labels_by_id.key?(key.to_s) ? key.to_s : @anchor_ids[key.to_s]
        # A box prints its whole number ("A.1"), whatever the presentation
        # marker says: isodoc writes it as one autonum.
        autonum = @isodoc_autonum[id]
        return localized_number(box_number(label), autonum) if @box_ids[id]

        if autonum && squash_text(autonum) == squash_text(label.value)
          return label.value
        end

        label.sequence_value
      end

      # UN writes the number directly in the caption label and in paragraph
      # references. Only replace a reference that repeats the generated label,
      # since the author can supply arbitrary link text.
      def numbered_text(node, text)
        return text if @text_captions.empty? && @text_references.empty?

        id = @text_captions[node]
        return replace_caption_number(id, text) if id

        id = text_reference_id(node, text) or return text
        label = label_for_id(id) or return text
        text.sub(REFERENCE_NUMBER) do |old|
          localized_number(label_reference(label), old)
        end
      end

      def number_for_marker(marker)
        number_for_id(@caption_sources.fetch(marker, marker.source))
      end

      # The local label for a model element, or nil when it is unlabeled.
      def local_for(element)
        label_for(element)&.value
      end

      # The global cross-reference label for a model element, or nil.
      def global_for(element)
        label = label_for(element) or return nil
        label_reference(label)
      end

      private

      def label_reference(label)
        RUNTIME_ENGINE ? label.global_value : label.reference
      end

      attr_reader :labels_by_id

      def box_number(label)
        (label.hierarchical if label.respond_to?(:hierarchical)) ||
          label.sequence_value
      end

      # Like isodoc's CJK localization, keep a period between digits.
      def localized_number(number, original)
        return number unless original.to_s.include?("。")

        number.gsub(/(?<!\d)\.|\.(?!\d)/, "。")
      end

      # JIS list references count from 1 in each subclause. The JIS profile
      # supplies only a clause list labeller, so deeper lists share its counter.
      def scope_jis_lists(instances)
        style = instances.find { |i| i["name"] == "JisLabelStyle" } or return
        # kaleidl hands its properties out frozen; the style's lists grow here.
        style["properties"] = style["properties"].transform_values(&:dup)
        scope_jis_terms(instances, style)
        return if instances.any? { |i| i["name"] == "SubclauseListLabeller" }

        list = instances.find { |i| i["name"] == "ListLabeller" } or return
        properties = list["properties"].merge(
          "id" => "subclause_list_labeller", "context" => { "ref" => "SubclauseContext" },
        )
        instances << list.merge("name" => "SubclauseListLabeller", "properties" => properties)
        style["properties"]["labellers"] << "id:subclause_list_labeller"
      end

      # Terms number as subclauses, but isodoc's list_anchor_names only
      # restarts lists at section boundaries. Keep the other subclause
      # bindings (such as notes) on terms without giving them a list counter.
      def scope_jis_terms(instances, style)
        context = instances.find { |i| i["name"] == "SubclauseContext" } or return
        @term_context = "JisTermContext"
        instances << context.merge("name" => @term_context,
                                   "properties" => context["properties"].merge("name" => "term"))
        style["properties"]["contexts"] << { "ref" => @term_context }
        labellers = instances.select do |instance|
          instance["type"] == "Labeller" &&
            instance.dig("properties", "context", "ref") == "SubclauseContext" &&
            instance.dig("properties", "type") != "list"
        end
        labellers.each do |labeller|
          properties = labeller["properties"].merge(
            "id" => "term_#{labeller['properties']['id']}",
            "context" => { "ref" => @term_context },
          )
          instances << labeller.merge("name" => "Term#{labeller['name']}", "properties" => properties)
          style["properties"]["labellers"] << "id:#{properties['id']}"
        end
      end

      # The Runtime API (kaleidl 0.1.22+) branches of the profile
      # preparation and the engine call.
      def prepare_profile(profile)
        return prepare_runtime_profile(profile) if RUNTIME_ENGINE

        # kaleidl 0.1.24's loaders return a typed Kaleidl::Profile whose
        # to_h is the loader Hash the native engine takes; a 0.1.23
        # loader Hash's to_h is itself.
        profile = profile.to_h
        scope_jis_lists(profile["instances"])
        contexts = Array(profile["instances"]).select do |instance|
          instance["type"] == "LabelContext"
        end
        [profile, contexts.map { |instance| instance["name"] },
         preface_contexts(contexts)]
      end

      def prepare_runtime_profile(profile)
        profile = scope_jis_runtime(profile)
        [profile, profile.context_names, runtime_preface_contexts(profile)]
      end

      def label_document(profile, content, labels)
        if RUNTIME_ENGINE
          Kaleidl::Runtime::Engine.new(profile, labels: labels)
            .label(content_elements(content)).labels_by_element_id
        else
          Kaleidl::Engine.new(profile, labels).label(content)
            .labels_by_element_id
        end
      end

      # The Runtime engine walks typed Kaleidl::ContentElement nodes; the
      # projection builds the hash tree the native engine's API took.
      def content_elements(node)
        Kaleidl::ContentElement.new(
          id: node["id"], type: node["type"],
          label_context: node["context"], number: node["number"],
          children: node["children"].map { |child| content_elements(child) }
        )
      end

      # Profile contexts that scope one kind of preface section, from the
      # Runtime API's typed profile: a LabelContext whose `name` attribute
      # is that section's element name ("executivesummary").
      def runtime_preface_contexts(profile)
        reserved = CONTEXT_FOR.keys + %w[annex_clause]
        profile.context_names.each_with_object({}) do |instance, out|
          name = profile.context(instance).name.to_s
          out[name] = instance unless name.empty? || reserved.include?(name)
        end
      end

      # scope_jis_lists over the Runtime API's typed profile: the same
      # transforms, rebuilt as a new Kaleidl::Profile since the loaded
      # Profile's instance tables are read-only.
      def scope_jis_runtime(profile)
        style = profile.style
        return profile unless style.name.to_s.match?(/\AJis\b/i)

        labellers = named_models(profile.labeller_names) { |n| profile.labeller(n) }
        contexts = named_models(profile.context_names) { |n| profile.context(n) }
        scope_jis_runtime_terms(style, contexts, labellers)
        unless labellers.key?("SubclauseListLabeller")
          list = labellers["ListLabeller"]
          if list
            labellers["SubclauseListLabeller"] = clone_labeller(
              list, id: "subclause_list_labeller", context: "SubclauseContext"
            )
            style.labellers << "id:subclause_list_labeller"
          end
        end
        Kaleidl::Profile.new(
          style: style, labellers: labellers, contexts: contexts,
          templates: named_models(profile.template_names) { |n| profile.template(n) },
          sequences: named_models(profile.sequence_names) { |n| profile.sequence(n) }
        )
      end

      def scope_jis_runtime_terms(style, contexts, labellers)
        subclause = contexts["SubclauseContext"] or return
        @term_context = "JisTermContext"
        contexts[@term_context] = Kaleidl::LabelContext.new(
          name: "term", parent: subclause.parent, element: subclause.element,
          labellers: subclause.labellers, definition: subclause.definition
        )
        style.contexts << @term_context
        labellers.select do |_name, labeller|
          labeller.context == "SubclauseContext" && labeller.type != "list"
        end.each do |name, labeller|
          clone = clone_labeller(labeller, id: "term_#{labeller.id}",
                                           context: @term_context)
          labellers["Term#{name}"] = clone
          style.labellers << "id:#{clone.id}"
        end
      end

      def clone_labeller(labeller, id:, context:)
        Kaleidl::Labeller.new(
          id: id, sequence: labeller.sequence, context: context,
          type: labeller.type, parent: labeller.parent,
          hierarchical_separator: labeller.hierarchical_separator,
          parent_separator: labeller.parent_separator,
          template: labeller.template, global_template: labeller.global_template,
          definition: labeller.definition
        )
      end

      def named_models(names)
        names.to_h { |name| [name, yield(name)] }
      end

      # Projects one model element and its numbered descendants onto the
      # LADL content tree.
      def project(element, depth:, annex:)
        # Before the children, which read it.
        remember_appendices(element) if kind_of_any?(element, ANNEX_NAMES)
        kind, type = classify(element, depth, annex)
        node = { "type" => type }
        # Each bibliography section counts boxes from 1 in document order.
        # Assign the outer box's number before descending into nested boxes.
        if type == "box" && @bibliography
          node["number"] = (@bibliography_boxes += 1).to_s
        end
        child_params = child_params_for(kind, type, depth, annex)
        node["children"] = within_preface(kind) do
          within_unnumbered(type) do
            within_example(element) do
              within_figure(element, type) do
                within_labelled_block(element, type) do
                  within_bibliography(element) do
                    within_skipped(type, annex) do
                      project_children(element, kind, type, child_params)
                    end
                  end
                end
              end
            end
          end
        end
        node["id"] = node_id(element)
        number_nested_clauses(node, **child_params) if @un_levels
        if @un_levels && type == "annex"
          @annex_roots[node["id"]] = annex_section_root(element, node)
        end
        @box_ids[node["id"]] = true if type == "box"
        # Clause 0 takes no place in the clause sequence (kaleidl 0.1.12).
        node["number"] = "0" if @zero_id && node["id"] == @zero_id
        number = explicit_number(element, type, annex)
        # An annex's letter can be set by the document (Directives: "SH").
        # The same holds for the appendices of an annex.
        number ||= attribute_value(element, :autonum) if !annex && kind_of_any?(element, ANNEX_NAMES)
        number ||= attribute_value(element, :autonum) if @appendices.key?(element)
        node["number"] = number if number && !UNLABELED_TYPES.include?(type) &&
          !SEQUENCE_ONLY_TYPES.include?(type)
        # MN 112: "a ContentElement must be associated with a
        # LabelContext object if it has children to be labeled".
        # A running paragraph scopes its own notes as the clause it is.
        context_type = clause_context_type(type, depth)
        context = context_for(context_type, annex, element) ||
          preface_context_for(element, kind) ||
          block_context_for(element, kind)
        node["context"] = context if context && labeled_descendants?(node)
        record_isodoc_autonum(element, node["id"], type)
        record_text_caption(element, type, node["id"])
        remember_sequence(element, node, annex)
        node
      end

      # An author's hand-set number ("3bis", "0") is used verbatim.
      def explicit_number(element, type, annex)
        # isodoc advances the subfigure index by one for every nested
        # figure or listing, regardless of a listing's own number.
        number = attribute_value(element, :number) unless type == "subfigure"
        @un_levels ? un_number(element, number, type, annex) : number
      end

      # UN respects explicit chapter and annex numbers, but uses sibling
      # positions for the clauses below them.
      def un_number(element, number, type, annex)
        return un_annex_number(element, number) if type == "annex"
        return roman_number(type, number) if type == "clause" && !annex

        number unless CLAUSE_TYPES.include?(type)
      end

      # Whether the number comes from the element's position alone, so that
      # one the author set moves no other number.
      def positional?(type, annex)
        return true if SEQUENCE_ONLY_TYPES.include?(type)

        @un_levels && CLAUSE_TYPES.include?(type) && (annex || type != "clause")
      end

      # An empty override keeps the annex as the parent of its own sequences
      # without advancing either the profile's counter or a Roman override.
      def un_annex_number(element, number)
        return "" if attribute_value(element, :unnumbered) == "true"

        roman_number("annex", number)
      end

      # Kaleidl prints a numeric override verbatim, but a Roman override
      # doesn't advance its counter. Continue from the override ourselves.
      def roman_number(type, number)
        return number if number && !number.match?(/\A\d+\z/)

        position = number&.to_i || @next_roman[type] or return
        @next_roman[type] = position + 1
        RomanNumerals.to_roman(position)
      end

      # UN's annex_names gives a sole references, terms or definitions
      # section the annex's own position (single_term_clause?).
      def annex_section_root(element, node)
        sections = child_element_names(element).select do |name|
          NONTERMINAL_ELEMENTS.include?(name)
        end
        return node unless sections.one? && sections.first != "clause"

        node["children"].find { |c| ANNEX_SECTION_TYPES.include?(c["type"]) }
      end

      # UN xref gives each leaf the next clause position without advancing
      # that counter. Kaleidl scopes the running sequence to the annex, so
      # its parent is the annex even several clauses down. Insert the path
      # between that parent and the paragraph's own sequence segment.
      def qualify_annex_paragraphs
        @annex_roots.each do |id, node|
          label = labels_by_id[id] or next
          # The empty prefix belongs only to the descendant labels.
          labels_by_id.delete(id) if label.sequence_value.empty?
          qualify_section(node, [label.sequence_value]) if node
        end
        @annex_roots.clear
      end

      def qualify_section(node, path)
        slot = 1
        node["children"].each do |child|
          if child["type"] == "paragraph"
            qualify_paragraph(child["id"], path, slot)
          elsif numbered_clause?(child)
            position = un_section_number(path.size, slot, annex: true)
            qualify_section(child, path + [position])
            slot += 1
          end
        end
      end

      def numbered_clause?(node)
        CLAUSE_TYPES.include?(node["type"]) && labels_by_id.key?(node["id"])
      end

      def qualify_paragraph(id, path, slot)
        label = labels_by_id[id] or return
        position = un_section_number(path.size, slot, annex: true)
        reference = [*path, position, label.sequence_value].join(".").freeze
        labels_by_id[id] = qualified_label(label, reference)
      end

      def qualified_label(label, reference)
        # The engine freezes labels. Keep the local heading and sequence
        # intact and supply the qualified reference on our own copy.
        copy = label.dup
        copy.hierarchical = reference
        if RUNTIME_ENGINE
          copy.global_value = reference
        else
          copy.reference = reference
        end
        copy.freeze
      end

      # Reusing a labeller after two intervening levels binds to the earlier
      # ancestor. One recursive labeller counts levels 3, 6, 9 and so on.
      # Supply the intervening sequence segments per parent.
      def number_nested_clauses(node, depth:, annex:)
        level = depth + 1
        return if level < 4 || (level % 3).zero?

        slot = 0
        node["children"].each do |child|
          next unless child["type"] == "nested_subclause"

          slot += 1
          child["number"] = un_section_number(level, slot, annex: annex)
        end
      end

      # Level one is Roman in the body and decimal beneath the annex.
      def un_section_number(level, slot, annex:)
        case (annex ? level : level + 1) % 3
        when 1 then slot.to_s
        when 2 then RomanNumerals.to_roman(slot)
        else ("A".ord + slot - 1).chr
        end
      end

      def replace_caption_number(id, text)
        number = number_for_id(id) or return text
        pattern = @box_ids[id] ? BOX_NUMBER : PARAGRAPH_NUMBER
        text.sub(pattern) { |old| localized_number(number, old) }
      end

      def text_reference_id(node, text)
        return unless kind_of_any?(node, [FMT_XREF_NAME])

        id = @anchor_ids[node.target] || node.target
        id if @text_references[id] == text.strip
      end

      def record_text_caption(element, type, id)
        name = CAPTION_ATTRIBUTES[type]
        return unless name && element.class.attributes.key?(name)

        Array(element.public_send(name)).each do |caption|
          record_caption_label(caption, id)
        end
      end

      def record_caption_label(caption, id)
        spans = Array(caption.span)
        spans.each do |span|
          @text_captions[span] = id if span.class_attr == "fmt-caption-label"
        end
      end

      def project_children(element, kind, type, params)
        children_of(element, kind).flat_map do |child|
          node = project(child, **params)
          projected_siblings(node, type, params[:annex])
        end
      end

      def projected_siblings(node, parent_type, annex)
        type = node["type"]
        return [node, *lift_subfigures(node)] if type == "subfigure"
        if provision_context?(parent_type) && provision_context?(type)
          return nested_provision(node)
        end
        return annex_table(node) if annex && type == "table"

        [node]
      end

      # Kaleidl nests a table under its parent table ("A.1.1"). isodoc
      # counts both in the annex ("A.1", "A.2"). Keep the outer table's
      # contents in order and its note context on a separate wrapper.
      def annex_table(node)
        return [node] unless contains_table?(node)

        contents = node.slice("context", "children")
        [node.except("context").merge("children" => []),
         contents.merge("id" => unnamed_id, "type" => "other")]
      end

      def contains_table?(node)
        node["children"].any? do |child|
          child["type"] == "table" || contains_table?(child)
        end
      end

      def provision_context?(type)
        PROVISIONS.include?(type) && @preface_contexts.key?(type)
      end

      # isodoc's nested_examples keeps the outer provision's labels, while
      # nested_notes numbers the notes again inside each nested provision.
      def nested_provision(node)
        context = @preface_contexts["nested_provision"]
        node["context"] = context if context && node["context"]
        counted = provision_notes(node).map do |note|
          id = unnamed_id
          @counted_only << id
          note.merge("id" => id, "children" => [])
        end
        [node, *counted]
      end

      # Count notes through wrappers such as lists. Deeper provisions have
      # already contributed a counter entry for each of their notes.
      def provision_notes(node)
        node["children"].flat_map do |child|
          next [] if provision_context?(child["type"])

          notes = provision_notes(child)
          child["type"] == "note" ? [child, *notes] : notes
        end
      end

      # Takes the subfigures nested in this one out of it, to follow it:
      # isodoc counts all the figures inside a figure in one sequence,
      # whatever their depth (xref_gen_seq.rb subfigure_increment).
      def lift_subfigures(node)
        nested = node["children"].flat_map do |child|
          deeper = lift_subfigures(child)
          child["type"] == "subfigure" ? [child, *deeper] : deeper
        end
        node["children"].reject! { |child| child["type"] == "subfigure" }
        nested
      end

      # Notes the element's id under its type, and whether the author numbers
      # it in a way the profile cannot count on from.
      def remember_sequence(element, node, annex)
        type = node["type"]
        if type == "subfigure" && marked_unnumbered?(element)
          @counted_only << node["id"]
        end
        (@ids_by_type[type] ||= []) << node["id"]
        return if positional?(type, annex)

        @hand_numbered |= [type] if hand_numbered?(element, type)
      end

      # A branch-number is a section's whole number ("7.2.1.5"), a
      # subsequence splits a number ("7a", "7b"), and a number that is not
      # a whole one ("A.5") sets the pattern for those after it. Annexes
      # take isodoc's letter anyway.
      def hand_numbered?(element, type)
        return false if type == "annex" || UNLABELED_TYPES.include?(type)
        return hand_numbered_subfigure?(element) if type == "subfigure"
        return true if attribute_value(element, :branch_number)

        split_or_prefixed_number?(element)
      end

      def split_or_prefixed_number?(element)
        return true if attribute_value(element, :subsequence)

        number = attribute_value(element, :number)
        !number.nil? && !number.match?(/\A(0|[1-9]\d*)\z/)
      end

      def hand_numbered_subfigure?(element)
        return false if sourcecode_figure?(element)

        attribute_value(element, :number) ||
          attribute_value(element, :subsequence)
      end

      # The elements that keep the numbers isodoc gave them: all of a type
      # the author numbers by hand, since one such number moves the rest.
      # A document isodoc has not numbered keeps the profile's.
      def isodoc_numbered_ids
        return [] if @isodoc_autonum.empty?

        @hand_numbered.flat_map { |type| SHARED_SEQUENCES.fetch(type, [type]) }
          .uniq.flat_map { |type| @ids_by_type.fetch(type, []) }
      end

      def remember_appendices(annex)
        return unless annex.class.attributes.key?(:appendix)

        Array(annex.appendix).each { |appendix| @appendices[appendix] = true }
      end

      # isodoc writes a numbered element's own number inside the
      # <semx element="autonum" source="ID"> marker of its own
      # <fmt-xref-label>. The marker text is the sequence segment ("1")
      # normally, and the whole branch number ("A 1.1") when the source
      # sets an explicit branch-number.
      def record_isodoc_autonum(element, id, type)
        label = xref_label(element) or return
        if CAPTION_ATTRIBUTES.key?(type)
          @text_references[id] = mixed_text(label).strip
        end
        autonum = isodoc_autonum(element, label)
        @isodoc_autonum[id] = autonum if autonum
      end

      def xref_label(element)
        return nil unless element.class.attributes.key?(:fmt_xref_label)

        Array(element.fmt_xref_label).find do |l|
          l.is_a?(Metanorma::Document::Components::Inline::FmtXrefLabelElement) &&
            l.container.to_s.empty?
        end
      end

      def isodoc_autonum(element, label)
        keys = autonum_sources(element)
        return nil if keys.empty?

        autonum_text(label, keys)
      end

      def autonum_sources(element)
        %i[id anchor].filter_map { |name| attribute_value(element, name) }
      end

      # The text of the autonum marker whose source is the element itself.
      def autonum_text(node, keys)
        return nil unless node.is_a?(Lutaml::Model::Serializable)

        each_content_child(node) do |child|
          next if child.is_a?(String)

          if child.is_a?(Metanorma::Document::Components::Inline::SemxElement) &&
              child.element_attr == "autonum" && keys.include?(child.source.to_s)
            return squash_text(mixed_text(child))
          end

          found = autonum_text(child, keys)
          return found if found
        end
        nil
      end

      def each_content_child(node, &)
        children = node.each_mixed_content.to_a
        if children.empty? && node.class.attributes.key?(:text)
          children = Array(node.text)
        end
        children.each(&)
      end

      def mixed_text(node)
        return node.to_s unless node.is_a?(Lutaml::Model::Serializable)

        children = node.each_mixed_content.to_a
        if children.empty? && node.class.attributes.key?(:text)
          children = Array(node.text)
        end
        children.map { |child| mixed_text(child) }.join
      end

      def squash_text(text)
        text.to_s.tr(" ", " ").gsub(/\s+/, " ").strip
      end

      # Profile contexts that scope one kind of preface section: a
      # LabelContext whose `name` is that section's element name
      # ("executivesummary"), so its figures and tables can take their
      # own sequence ("Table ES-1"). The contexts the projection already
      # declares by type are not preface contexts.
      def preface_contexts(contexts)
        reserved = CONTEXT_FOR.keys + %w[annex_clause]
        contexts.each_with_object({}) do |instance, out|
          name = instance.dig("properties", "name").to_s
          out[name] = instance["name"] unless name.empty? || reserved.include?(name)
        end
      end

      # A numbered block (a table, say) whose own notes and examples count
      # from 1 inside it: isodoc nested_examples numbers them per
      # container. The profile opts in with a LabelContext named after
      # the block type ("table"). A block without a number of its own scopes
      # them too (isodoc nested_notes).
      def block_context_for(element, kind)
        return nil unless kind == :block

        type = block_type(element)
        # isodoc numbers provisions after tables and figures, replacing
        # their note labels with the enclosing provision's sequence.
        return nil if @in_provision && %w[table figure].include?(type)

        @preface_contexts[type]
      end

      def preface_context_for(element, kind)
        return nil unless kind == :section

        @preface_contexts[@preface_element[element]]
      end

      # Preface sections never number, but the figures and tables in
      # them take their place in the document-wide sequences.
      def within_preface(kind)
        outer = @in_preface
        @in_preface = true if kind == :preface
        yield
      ensure
        @in_preface = outer
      end

      # isodoc numbers no section inside an unnumbered one (section_names1),
      # and the sections after it do not count those either. UN does number
      # them in the body (isodoc un/xref.rb section_names1); within_skipped
      # covers its annexes.
      def within_unnumbered(type)
        outer = @in_unnumbered
        @in_unnumbered = true if type == "unnumbered" && !@running_paragraphs
        yield
      ensure
        @in_unnumbered = outer
      end

      # isodoc numbers a figure inside another figure (for example through
      # the figure's note) as its subfigure (xref_gen_seq.rb
      # subfigure_increment), however deeply it is nested. Its number starts
      # with the outer figure's, so the figures inside one the profile does
      # not number keep isodoc's numbers.
      def within_figure(element, type)
        outer = @outer_figure
        if figure?(element)
          @outer_figure ||= type == "figure" ? element : :unnumbered
          record_subfigure_caption(element) if type == "subfigure" && outer
        end
        yield
      ensure
        @outer_figure = outer
      end

      # In a hierarchical caption ("A.1-2") isodoc can give both the
      # figure and subfigure markers the child's source. Redirect only
      # the first of that pair, leaving the model and xrefs untouched.
      def record_subfigure_caption(element)
        keys = autonum_sources(element)
        Array(element.fmt_name).each do |name|
          name.span.each do |span|
            marker = caption_parent_marker(span, keys)
            @caption_sources[marker] = element_id(@outer_figure) if marker
          end
        end
      end

      def caption_parent_marker(span, keys)
        return unless span.class_attr == "fmt-caption-label"

        markers = span.semx.select do |marker|
          marker.element_attr == "autonum" && keys.include?(marker.source)
        end
        markers.first if markers.size == 2
      end

      # The block is told by its class, not its projected type: a table
      # marked unnumbered projects as "other", and the figures inside it
      # stay unnumbered all the same.
      def within_labelled_block(element, type)
        outer = @in_labelled_block
        outer_provision = @in_provision
        @in_labelled_block = true if labelled_block?(element)
        @in_provision ||= provision_context?(type)
        yield
      ensure
        @in_labelled_block = outer
        @in_provision = outer_provision
      end

      def labelled_block?(element)
        LABELLED_BLOCKS.include?(block_type(element))
      end

      # The LADL type of a numbered block, or nil for any other element.
      def block_type(element)
        return "figure" if sourcecode_figure?(element)

        BLOCK_KINDS.each do |name, type|
          klass = self.class.model_class(name)
          return type if klass && element.is_a?(klass)
        end
        nil
      end

      def figure?(element)
        %w[figure subfigure].include?(block_type(element))
      end

      def unnumbered_nested_figure?(type)
        !@figures_in_blocks && @in_labelled_block && %w[figure subfigure].include?(type)
      end

      # isodoc un/xref.rb skips an unnumbered clause of an annex together
      # with everything under it.
      def within_skipped(type, annex)
        outer = @in_skipped
        @in_skipped = true if @running_paragraphs && annex &&
          type == "unnumbered"
        yield
      ensure
        @in_skipped = outer
      end

      # isodoc un/xref.rb numbers no paragraph of the bibliography, and each
      # of its sections, normative or not, counts its own boxes.
      def within_bibliography(element)
        outer = @bibliography
        if @bibliography_members.key?(element)
          @bibliography = true
          @bibliography_boxes = 0
        end
        yield
      ensure
        @bibliography = outer
      end

      def bibliography?(element)
        @bibliography || @bibliography_members.key?(element)
      end

      # UN's annex_names visits terms and definitions at the annex root.
      # Below it annex_names1 visits only clauses and references. Keep
      # traversing skipped sections for boxes without taking a position.
      def nested_annex_terms?(element, depth, annex)
        @un_levels && annex && depth.positive? &&
          maps_element?(element, TERM_SECTIONS)
      end

      # UN leaves the entire bibliography unnumbered, including normative
      # references, just as it does for preface sections and their terms.
      def excluded_un_section?(element)
        return false unless @running_paragraphs
        return false unless @in_preface || @in_skipped || bibliography?(element)

        section?(element) || term?(element)
      end

      def within_example(element)
        outer = @in_example
        # FIGURE_NO_CLASS excludes source code inside <example> only.
        # Listings inside <termexample> still take a figure number.
        @in_example = true if maps_element?(element, %w[example])
        yield
      ensure
        @in_example = outer
      end

      def context_for(type, annex, element)
        return @term_context if @term_context && term?(element) && type == "subclause"

        if annex && type == "clause" &&
            @context_names.include?(ANNEX_CLAUSE_CONTEXT)
          return ANNEX_CLAUSE_CONTEXT
        end

        CONTEXT_FOR[type]
      end

      # Whether the subtree rooted at this node contains labeled
      # descendants (nodes whose type is a labeled one).
      def labeled_descendants?(node)
        node["children"].any? do |child|
          !UNLABELED_TYPES.include?(child["type"]) || labeled_descendants?(child)
        end
      end

      # The element identifier: the model's `id`, else its `anchor`. Both
      # are recorded so a lookup by either finds the label.
      def element_id(element)
        id = attribute_value(element, :id)
        anchor = attribute_value(element, :anchor)
        @anchor_ids[anchor] = id if id && anchor && anchor != id
        id || anchor
      end

      # Every tree node needs an id; elements without one get a private
      # id no document id can take.
      def node_id(element)
        element_id(element) || unnamed_id
      end

      def unnamed_id
        "kaleidl-unnamed-#{@unnamed += 1}"
      end

      def attribute_value(element, name)
        return nil unless element.class.attributes.key?(name)

        value = element.public_send(name)
        value.nil? || value.to_s.empty? ? nil : value.to_s
      end

      # Classifies a model element to [kind, LADL type].
      def classify(element, depth, annex)
        return [:root, "document"] if document_root?(element)
        return [:root, "document"] if kind_of_any?(element, SECTIONS_CONTAINER_NAMES)
        return [:preface, "preface"] if preface?(element)
        # Nested AnnexSections are clauses and follow the section rules below.
        if !annex && kind_of_any?(element, ANNEX_NAMES)
          return [:section, "annex"]
        end
        if @hoisted_id && element_id(element) == @hoisted_id
          return [:section, clause_type(depth)]
        end
        return [:section, "document_control"] if revision_block?(element)
        return [:section, "unnumbered"] if @in_preface && section?(element)

        if excluded_un_section?(element) ||
            nested_annex_terms?(element, depth, annex)
          return [:section, "unnumbered"]
        end
        return [:section, "paragraph"] if running_paragraph?(element, annex)

        block = block_type(element)
        return [:block, projected_block_type(element, block)] if block
        return [:section, "unnumbered"] if unnumbered?(element, depth)
        if @in_unnumbered && (section?(element) || term?(element))
          return [:section, "unnumbered"]
        end

        if term?(element)
          type = @un_levels ? clause_type(depth) : "subclause"
          return [:section, type]
        end
        if section?(element)
          return [:section, clause_type(depth)]
        end
        return [:list, "list"] if kind_of_any?(element, LIST_NAMES)
        return [:block, box_type(element)] if box?(element)

        [:other, "other"]
      end

      # isodoc un/xref.rb numbers these even when marked unnumbered,
      # except in an annex.
      def running_paragraph?(element, annex)
        return false unless @running_paragraphs && !bibliography?(element)
        return false unless paragraph_holder?(element, annex)

        children = child_element_names(element)
        !children.intersect?(NONTERMINAL_ELEMENTS) &&
          children.intersect?(PARAGRAPH_ELEMENTS)
      end

      def paragraph_holder?(element, annex)
        # An annex's own clauses may share the annex model.
        name = xml_element_name(element)
        name = "clause" if annex && name == "annex"
        return false unless PARAGRAPH_HOLDERS.include?(name)

        !annex || attribute_value(element, :unnumbered) != "true"
      end

      # The XML elements under this one, in a parsed or a built model.
      def child_element_names(element)
        parsed = element.element_order.to_a.select(&:element?).map(&:name)
        return parsed unless parsed.empty?

        element_rules(element).filter_map do |name, attribute|
          name unless Array(element.public_send(attribute)).empty?
        end
      end

      def box?(element)
        @boxes && admonition?(element)
      end

      def admonition?(element)
        @admonition_class ||= self.class.model_class(ADMONITION_NAME)
        @admonition_class && element.is_a?(@admonition_class)
      end

      def box_type(element)
        attribute_value(element, :unnumbered) == "true" ? "other" : "box"
      end

      # A block without a number still scopes and holds blocks that have one.
      # A subfigure marked unnumbered takes its place in the sequence all the
      # same (xref_gen_seq.rb subfigure_increment).
      def projected_block_type(element, type)
        return "other" if unnumbered_block?(element, type)
        unless @outer_figure && figure?(element)
          return marked_unnumbered?(element) ? "other" : type
        end

        @outer_figure == :unnumbered ? "other" : "subfigure"
      end

      # A units note the flavor leaves unnumbered takes no number from the
      # notes that follow it. A figure with a class of its own ("Diagram 1")
      # takes none from the figures (isodoc sequential_figure_class_names),
      # and keeps isodoc's number.
      def unnumbered_block?(element, type)
        (!@units_notes && attribute_value(element, :type_attr) == "units") ||
          unnumbered_nested_figure?(type) || classed_figure?(element)
      end

      def classed_figure?(element)
        ![nil, "pseudocode"].include?(attribute_value(element, :figure_class))
      end

      def preface?(element)
        kind_of_any?(element, PREFACE_NAMES) ||
          maps_element?(element, PREFACE_ELEMENTS)
      end

      def sourcecode_figure?(element)
        klass = self.class.model_class(SOURCECODE_NAME)
        @sourcecode_figures && !@in_example && klass && element.is_a?(klass)
      end

      def term?(element)
        kind_of_any?(element, TERM_NAMES) ||
          maps_element?(element, TERM_ELEMENTS)
      end

      def section?(element)
        kind_of_any?(element, SECTION_NAMES + REFERENCES_NAMES) ||
          maps_element?(element, SECTION_ELEMENTS)
      end

      # Whether the element's model class maps one of the XML elements.
      def maps_element?(element, names)
        names.include?(xml_element_name(element))
      end

      def xml_element_name(element)
        element.class.mappings_for(:xml, element.lutaml_register)
          &.root_element.to_s
      end

      # A caller-supplied style may use just one subclause labeller.
      def un_clause_levels?(profile)
        return profile.labeller("NestedSubclauseLabeller") if
          profile.respond_to?(:labeller)

        profile["instances"].any? do |instance|
          instance["name"] == "NestedSubclauseLabeller"
        end
      end

      def clause_type(depth)
        return "clause" if depth.zero?

        @un_levels && depth > 1 ? "nested_subclause" : "subclause"
      end

      def clause_context_type(type, depth)
        return "subclause" if type == "nested_subclause"
        return type unless type == "paragraph"

        depth.zero? ? "clause" : "subclause"
      end

      def kind_of_any?(element, names)
        names.any? do |name|
          klass = self.class.model_class(name)
          klass && element.is_a?(klass)
        end
      end

      # The document-control (revision-history) clause is not numbered
      # content: deposits render it outside the numbered flow, or omit
      # it entirely.
      def revision_block?(element)
        klass = self.class.model_class(STANDOC_CLAUSE_SECTION)
        return false unless klass && element.instance_of?(klass)

        element.type == "revision"
      end

      # Sections the document marks as unnumbered or hides (isodoc's
      # xref counter leaves a hidden section without a number and does
      # not advance the sequence), and the informative bibliography
      # (top-level references not marked normative; a references section
      # inside a clause numbers as its subclause).
      def unnumbered?(element, depth)
        return true if marked_unnumbered?(element)
        return false unless depth.zero? && kind_of_any?(element, REFERENCES_NAMES)

        attribute_value(element, :normative) != "true"
      end

      # Whether the document marks the element as unnumbered, or hides it.
      def marked_unnumbered?(element)
        %i[unnumbered hidden].any? do |name|
          attribute_value(element, name) == "true"
        end
      end

      def child_params_for(_kind, type, depth, annex)
        case type
        when "document" then { depth: 0, annex: false }
        when "annex" then { depth: 0, annex: true }
        when *CLAUSE_TYPES, "paragraph", "unnumbered"
          { depth: depth + 1, annex: annex }
        else { depth: depth, annex: annex }
        end
      end

      def children_of(element, kind)
        case kind
        when :root then root_children(element)
        when :preface then preface_children(element)
        when :section, :block, :list then section_children(element)
        else []
        end
      end

      # The document's top-level sections in display order: the body
      # clauses, the annexes and the references sections (the Sections
      # container and the bibliography wrapper are transparent), plus
      # the preface, whose introduction is hoisted into the numbered
      # flow when the flavor numbers it.
      def root_children(element)
        members = []
        if kind_of_any?(element, SECTIONS_CONTAINER_NAMES)
          members.concat(ordered_children(element, SECTIONS_CONTAINER_CHILDREN))
        end
        declared_members(element, %i[preface]).each do |preface|
          members.concat(hoisted_preface_introduction(preface))
          members << preface
        end
        declared_members(element, %i[sections]).each do |sections|
          members.concat(ordered_children(sections, SECTIONS_CONTAINER_CHILDREN))
        end
        members.concat(declared_members(element, %i[annex]))
        members.concat(bibliography_members(element))
        sort_by_displayorder(members)
      end

      # Remembered for within_bibliography.
      def bibliography_members(root)
        wrappers = declared_members(root, %i[bibliography])
        members = wrappers.flat_map do |bibliography|
          ordered_children(bibliography, %i[references clause])
        end
        members.each { |member| @bibliography_members[member] = true }
      end

      def hoisted_preface_introduction(preface)
        # isodoc un/xref.rb numbers nothing in the preface as a clause.
        return [] if @running_paragraphs

        introduction = declared_members(preface, %i[introduction]).first
        return [] if introduction.nil?

        unless @numbered_preface_introduction
          return [] unless clause_zero?(introduction)

          @zero_id = element_id(introduction)
        end
        @hoisted_id = element_id(introduction)
        [introduction]
      end

      def clause_zero?(introduction)
        !element_id(introduction).nil? &&
          attribute_value(introduction, :unnumbered) != "true" &&
          section_children(introduction).any? { |child| section?(child) }
      end

      # Stable sort on the presentation display order; members without
      # one keep their collected position.
      def sort_by_displayorder(members)
        members.each_with_index.sort_by do |member, index|
          [display_order(member) || Float::INFINITY, index]
        end.map(&:first)
      end

      # A wrapper without its own display order (the preface) sits where
      # its first member does.
      def display_order(member)
        order = attribute_value(member, :displayorder)
        return order.to_i if order

        declared_children(member).filter_map do |child|
          attribute_value(child, :displayorder)&.to_i
        end.min
      end

      # Declared members, scalar or collection.
      def declared_members(element, accessors)
        accessors.flat_map do |accessor|
          next [] unless element.class.attributes.key?(accessor)

          Array(element.public_send(accessor)).compact
        end
      end

      # The children held in the given collections, in document order
      # (the parse's element order when recorded, else declaration
      # order).
      def ordered_children(element, accessors)
        ordered = document_order(element).filter_map do |attr, object|
          object if accessors.include?(attr)
        end
        ordered.empty? ? declared_members(element, accessors) : ordered
      end

      # The preface members, less an introduction hoisted into the
      # numbered flow.
      def preface_children(element)
        names = element_rules(element).invert
        element.class.attributes.each_key do |attr|
          Array(element.public_send(attr)).each do |child|
            @preface_element[child] = names[attr].to_s
          end
        end
        section_children(element).reject do |child|
          @hoisted_id && element_id(child) == @hoisted_id
        end
      end

      # Section children: nested sections, terms and numbered blocks, in
      # document order.
      def section_children(element)
        ordered_members(element).flat_map do |child|
          next [] if semx_element?(child)
          next [] if skip_nested_admonition?(element, child)

          if relevant?(child) && !provision_layout?(element, child)
            [child]
          else
            section_children(child)
          end
        end
      end

      def skip_nested_admonition?(parent, child)
        !@boxes && admonition?(child) && kind_of_any?(parent, BOX_ONLY_PARENTS)
      end

      # The table a requirement is laid out in (a Modspec box). isodoc makes
      # it after numbering, so it takes no number from the document's own
      # tables.
      def provision_layout?(parent, child)
        parent.is_a?(Metanorma::Document::Components::Blocks::FmtProvision) &&
          child.is_a?(Metanorma::Document::Components::Tables::TableBlock)
      end

      # isodoc's presented copies repeat elements already counted at their
      # source. A flavor may parse a clause's <semx> as a class of its own
      # (ISO, for amendments), so a <svgmap>'s copy is also known by name.
      def semx_element?(element)
        klass = self.class.model_class(SEMX_NAME)
        return true if klass && element.is_a?(klass)

        element.class.attributes.key?(:element) && element.element == "svgmap"
      end

      # A node's model children in document order. Paragraphs, list
      # items and other wrappers are walked through, so a note inside a
      # paragraph or a formula inside a list item is still found.
      def ordered_members(element)
        children = document_order(element).map(&:last)
        children = declared_children(element) if children.empty?
        # Like StandardRenderer#render_term_definitions, use the formatted
        # definition when present. Its blocks repeat the semantic ones.
        if kind_of_any?(element, TERM_NAMES) && element.fmt_definition
          children -= Array(element.definition)
        end
        children.grep(Lutaml::Model::Serializable)
      end

      # [[attribute, object]] in document order, from the block-level
      # element order recorded by the parse.
      def document_order(element)
        order = element.element_order
        return [] unless order.is_a?(Array) && !order.empty?

        rules = element_rules(element)
        indices = Hash.new(0)
        order.filter_map do |entry|
          next unless entry.element?

          attr = rules[entry.name] or next
          value = element.public_send(attr)
          object = if value.is_a?(Array)
                     value[(indices[attr] += 1) - 1]
                   else
                     value
                   end
          [attr, object] if object
        end.uniq { |_, object| object.object_id }
      end

      def element_rules(element)
        mapping = element.class.mappings_for(:xml, element.lutaml_register)
        return {} unless mapping

        Renderers::ElementOrderTraversal.element_to_attr_map(mapping)
      end

      def declared_children(element)
        element.class.attributes.each_key.with_object([]) do |name, children|
          value = element.public_send(name)
          next if value.nil?

          Array(value).each do |child|
            children << child if child.is_a?(Lutaml::Model::Serializable)
          end
        end
      end

      # Label-relevant model classes: the projected nodes and the
      # labelable assets.
      def relevant?(element)
        return false unless element.is_a?(Lutaml::Model::Serializable)

        @relevant_names ||= SECTION_NAMES + REFERENCES_NAMES +
          TERM_NAMES + LIST_NAMES + BLOCK_KINDS.keys + [SOURCECODE_NAME]
        kind_of_any?(element, @relevant_names) || term?(element) ||
          box?(element) ||
          maps_element?(element, SECTION_ELEMENTS)
      end
    end
  end
end
