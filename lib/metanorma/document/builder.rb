# frozen_string_literal: true

require "ceradoc"
require "csv"
require "metanorma/document"
require "metanorma/standoc/document"
require "plurimath"

module Metanorma
  module Document
    # Builds the Metanorma document model from a parsed source document
    # (the Ceradoc CoreModel): sections, blocks, inlines, bibliography and
    # the bibliographic record as Relaton models. There is no intermediate
    # serialization; the model is the single source of truth.
    class Builder
      C = ::Metanorma::Document::Components
      S = ::Metanorma::Standoc::Document::Sections
      CORE = ::Ceradoc::CoreModel
      INLINE = {
        "bold" => ["strong", C::Inline::StrongRawElement],
        "italic" => ["em", C::Inline::EmRawElement],
        "monospace" => ["tt", C::Inline::TtElement],
        "underline" => ["underline", C::TextElements::UnderlineElement],
        "strikethrough" => ["strike", C::TextElements::StrikeElement],
        "subscript" => ["sub", C::Inline::SubElement],
        "superscript" => ["sup", C::Inline::SupElement],
        "link" => ["link", C::Inline::LinkElement],
        "identifier" => ["identifier", C::Inline::IdentifierElement],
      }.freeze

      # The role-quoted span roles that name an element of their own.
      SPAN_ROLES = {
        "strike" => ["strike", C::TextElements::StrikeElement],
        "underline" => ["underline", C::TextElements::UnderlineElement],
        "smallcap" => ["smallcap", C::Inline::SmallCapElement],
        "keyword" => ["keyword", C::Inline::KeywordElement],
      }.freeze

      # The xref attributes a flavor's `%`-suffixed cross-reference tokens
      # select (`<<target,pagenumber%>>`); the flavor declares the names.
      XREF_FLAG_ATTRIBUTES = %w[pagenumber nosee nopage].freeze

      # The legacy `lang:code[text]` macro target: a language and an
      # optional script separated at the first hyphen (`zh-Hant`).
      LANG_VARIANT_TARGET = /\A(?<lang>[^-]*)(?:-(?<script>.*))?\z/.freeze

      # A source construct the builder has no document-model counterpart for.
      class UnsupportedNode < ArgumentError; end

      autoload :Attributes, "#{__dir__}/builder/attributes"
      autoload :Bibliography, "#{__dir__}/builder/bibliography"
      autoload :Blocks, "#{__dir__}/builder/blocks"
      autoload :ExtensionMetadata, "#{__dir__}/builder/extension_metadata"
      autoload :FootnoteBlocks, "#{__dir__}/builder/footnote_blocks"
      autoload :FlavorConverter, "#{__dir__}/builder/flavor_converter"
      autoload :Labels, "#{__dir__}/builder/labels"
      autoload :LinkProtect, "#{__dir__}/builder/link_protect"
      autoload :Locality, "#{__dir__}/builder/locality"
      autoload :MathCleanup, "#{__dir__}/builder/math_cleanup"
      autoload :NumberMacros, "#{__dir__}/builder/number_macros"
      autoload :Source, "#{__dir__}/builder/source"
      autoload :SvgImages, "#{__dir__}/builder/svg_images"
      autoload :TableColumns, "#{__dir__}/builder/table_columns"
      include Blocks
      include ExtensionMetadata
      include FootnoteBlocks
      include MathCleanup
      include NumberMacros

      # The flavor's model root, or the shared Standoc root when the flavor
      # table has no model for the type.
      def self.root_class_for(type)
        flavor = type && Metanorma::Core::Flavors.resolve(type.to_sym)
        flavor&.model_root_class || ::Metanorma::Standoc::Document::Root
      end

      # +converter+ is the flavor's semantic converter and +node+ the
      # attribute node it was initialized with; together they stand in for
      # the Asciidoctor document the legacy front end read.
      def self.build(document, root_class: ::Metanorma::Standoc::Document::Root,
                     converter: nil, node: nil)
        builder_class(root_class).new(root_class, converter: converter, node: node)
          .build(document)
      end

      FLAVOR_ROOT_NAME = /\AMetanorma::\w+::Document::Root\z/

      # A native root is the shared SDK root, any flavor root named
      # Metanorma::<Flavor>::Document::Root (ISO, IEC, generic, ...), or any
      # Lutaml root that declares bibdata and sections.
      def self.native_root?(root_class)
        return false unless root_class.is_a?(Class)

        return true if root_class <= ::Metanorma::Document::Root
        return true if root_class.ancestors.any? do |k|
          FLAVOR_ROOT_NAME.match?(k.name.to_s)
        end

        root_class < Lutaml::Model::Serializable && %i[bibdata sections].all? { |a| root_class.attributes.key?(a) }
      end

      # The flavor's own builder (Metanorma::<Flavor>::Document::Builder),
      # which specializes this builder for the flavor's root model; the
      # shared builder serves the Standoc root.
      def self.builder_class(root_class)
        return self unless root_class.is_a?(Class)

        root_class.ancestors.filter_map do |klass|
          FLAVOR_ROOT_NAME.match?(klass.name.to_s) &&
            flavor_builder(klass.name.delete_suffix("::Root"))
        end.find { |builder| builder.is_a?(Class) } || self
      end

      def self.flavor_builder(document_namespace)
        name = "#{document_namespace}::Builder"
        return unless Object.const_defined?(name)

        Object.const_get(name)
      end

      def self.parse(source, format: :asciidoc, base_dir: nil,
                     resolve_includes: false, **)
        build(Source.parse(source, format: format, base_dir: base_dir,
                                      resolve_includes: resolve_includes), **)
      end

      def initialize(root_class, converter: nil, node: nil)
        @root_class = root_class
        @converter = converter
        @node = node
        @monospace_depth = 0
        @pseudocode_depth = 0
        @smartquotes_default = node.nil? ||
          node.attr("smartquotes") != "false"
        keep_asciimath = node&.attr("mn-keep-asciimath")
        @keep_asciimath = !keep_asciimath.nil? &&
          keep_asciimath.to_s != "false"
      end

      def build(document)
        @ids = {}
        @sequence = Hash.new(0)
        @generated = {}
        @inline_svg_images = []
        @definition_sections = []
        @internal_erefs = {}
        @citation_erefs = []
        @generated_section_ids = generated_section_ids(document)
        unless document.is_a?(CORE::DocumentElement)
          raise ArgumentError,
                "Expected CoreModel::DocumentElement"
        end

        unless native_root_class?
          raise ArgumentError,
                "Expected a native SDK Root class"
        end

        unless document.content.to_s.empty?
          unsupported(document, "document",
                      "string document body; use typed children")
        end
        prefetch_stem_math(document) if StemMathCache.cache_dir
        prepare_footnote_blocks(document)
        reserve_ids(document, "document")
        root = @root_class.new
        root.type = "semantic" if @root_class.attributes.key?(:type)
        if @converter
          root.flavor = @converter.backend.to_s if @root_class.attributes.key?(:flavor)
          root.version = @converter.version
          root.schema_version = @converter.schema_version
        end
        root.bibdata = bibliography_data(document)
        sections = sections_class.new
        root.sections = root_sections_collection? ? [sections] : sections
        @root = root
        @extension_attachments = []
        body = Array(document.children).reject { |node| comment?(node) }
        build_body(root, body)
        if @root_class.attributes.key?(:metanorma_extension)
          root.metanorma_extension = metanorma_extension(root)
        end
        if @root_class.attributes.key?(:boilerplate) &&
           (boilerplate = boilerplate_for(root))
          root.boilerplate = boilerplate
        end
        apply_build_cleanups
        if @inline_svg_images.size <= 1
          SvgImages.cleanup!(root, @inline_svg_images)
        else
          SvgImages.cleanup!(root)
        end
        renumber_footnotes(root)
        root
      end

      def register_definition_section(section)
        (@definition_sections ||= []) << section
      end

      # Legacy section_names cleanup: when a document declares at most one
      # definitions section of each declared variant, each takes the
      # document language's label for its kind (`symbols`, `abbrev` or
      # `symbolsabbrev`), keeping inline footnotes, bookmarks and index
      # terms in the title. The bibliography's numeric labels are also
      # renumbered sequentially in document order (biblio_renumber).
      def apply_build_cleanups
        add_internal_eref_bibliography(@root)
        renumber_bibliography(@root)
        sections = Array(@definition_sections)
        return if sections.empty?

        counts = Hash.new(0)
        sections.each { |section| counts[section.type.to_s] += 1 }
        return if counts["symbols"] > 1 || counts["abbreviated_terms"] > 1 ||
          counts[""] > 1

        sections.each do |section|
          key = case section.type.to_s
                when "symbols" then "symbols"
                when "abbreviated_terms" then "abbrev"
                when "" then "symbolsabbrev"
                end
          next unless key

          label = document_label(key)
          replace_section_title(section, label) if label && !label.empty?
        end
      end

      # Legacy xref_to_internal_eref: a cross-reference target carrying a
      # colon (`ISO_32000-2:2020`) names an internal reference namespace;
      # it becomes an eref to the generated `PREFIX_SUFFIX` anchor and the
      # cleanup adds a hidden references section carrying the internal
      # bibitem (`docidentifier type="repository">PREFIX/SUFFIX`).
      def add_internal_eref_bibliography(root)
        return if @internal_erefs.nil? || @internal_erefs.empty?

        section = ::Metanorma::Standoc::Document::Sections::StandardReferencesSection.new(
          hidden: true, normative: false,
        )
        section.references = @internal_erefs.map do |bibitemid, prefix|
          rest = bibitemid.delete_prefix("#{prefix}_")
          ReferenceItem.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            type: "internal",
            anchor: bibitemid,
            docidentifier: [
              ::Relaton::Bib::Docidentifier.new(
                type: "repository", content: "#{prefix}/#{rest}",
              ),
            ],
          )
        end
        root.bibliography ||=
          ::Metanorma::Standoc::Document::Sections::BibliographySection.new
        append(root.bibliography, "references", section)
      end

      # Legacy biblio_renumber: the numeric metanorma docidentifiers in
      # non-normative, non-hidden references sections are renumbered
      # consecutively across the document. A content citation that was
      # resolved to the entry's identifier before renumbering carries the
      # renumbered identifier afterwards (citeas).
      BIBLIOGRAPHY_CITATION_CLASSES = [
        C::Inline::ErefElement,
        C::ReferenceElements::SourceOrigin,
        C::ReferenceElements::ReferenceToCitationElement,
        C::ReferenceElements::Citation,
      ].freeze
      private_constant :BIBLIOGRAPHY_CITATION_CLASSES

      def renumber_bibliography(root)
        sections = []
        citation_nodes = []
        mml_classes = {}
        skip = ->(node) do
          mml_classes.fetch(node.class) do
            mml_classes[node.class] = node.class.name.to_s.start_with?("Mml::")
          end
        end
        SiteModel::ModelWalker.each_node(root, skip:) do |node|
          if node.is_a?(
            ::Metanorma::Standoc::Document::Sections::StandardReferencesSection,
          )
            sections << node
          elsif node.is_a?(C::Inline::ErefElement) ||
              node.is_a?(C::ReferenceElements::SourceOrigin) ||
              node.is_a?(C::ReferenceElements::ReferenceToCitationElement) ||
              node.is_a?(C::ReferenceElements::Citation)
            citation_nodes << node
          end
        end
        citeas_updates = {}
        counter = 0
        sections.each do |section|
          next if section.hidden || section.normative

          Array(section.references).each do |item|
            next if item.hidden

            counter += 1
            docid = Array(item.docidentifier).find do |candidate|
              candidate.type.to_s == "metanorma" &&
                candidate.content.to_s.match?(/\A\[\d+\]\z/)
            end
            next unless docid

            anchor = SiteModel::ModelWalker.reference_anchor(item).to_s
            old_citeas = anchor.empty? ? nil : reference_citation(anchor)
            docid.content = "[#{counter}]"
            new_citeas = anchor.empty? ? nil : reference_citation(anchor)
            next unless old_citeas && new_citeas && old_citeas != new_citeas

            (citeas_updates[anchor] ||= {})[old_citeas] = new_citeas
          end
        end
        return if citeas_updates.empty?

        update_bibliography_citeas(citation_nodes, citeas_updates)
      end

      # The content citations whose identifier was renumbered: any reference
      # element carrying a bibitemid and a citeas keeps the two in step.
      def update_bibliography_citeas(nodes, updates)
        nodes.each do |node|
          replacements = updates[node.bibitemid.to_s]
          next unless replacements

          replacement = replacements[node.citeas]
          node.citeas = replacement if replacement
        end
      end

      TITLE_PRESERVED_ELEMENTS = {
        C::Inline::FnElement => "fn",
        C::IdElements::Bookmark => "bookmark",
        C::EmptyElements::IndexElement => "index",
      }.freeze

      def replace_section_title(section, label)
        old_title = section.title
        title = C::Inline::TitleWithAnnotationElement.new(
          id: old_title&.id,
          anchor: old_title&.anchor,
          semx_id: old_title&.semx_id,
        )
        OrderedChildren.attach_text(title, label)
        if old_title
          old_title.each_mixed_content do |child|
            next if child.is_a?(String)

            name = TITLE_PRESERVED_ELEMENTS[child.class] or next
            append(title, name, child)
          end
        end
        section.title = title
      end

      def build_body(root, body)
        populate_sections(root.sections, body, "document")
      end

      private

      # The flavor's <boilerplate> section, when it generates one (the
      # legacy front end parses the flavor's boilerplate template).
      def boilerplate_for(_root)
        nil
      end

      # A localized document label (e.g. a references section title) from
      # the isodoc label packs, in the document language.
      def document_label(key, language = nil)
        Labels.default.label(
          key, language: language || @node&.attr("language")
        )
      end

      def comment?(node)
        node.is_a?(CORE::CommentBlock) || node.is_a?(CORE::CommentLine)
      end

      # Generated section ids (Ceradoc marks authored anchors with
      # explicit_id); flavor builders that predate explicit_id read this
      # list when reserving ids.
      def generated_section_ids(document)
        walk = lambda do |node|
          Array(node.children).grep(CORE::SectionElement).each_with_object([]) do |section, ids|
            ids << section.id if section.id && !section.explicit_id
            ids.concat(walk.call(section))
          end
        end
        walk.call(document)
      end

      # The authored anchor of a section, or nil when its id is the
      # parser's generated one. Ceradoc marks authored section anchors with
      # explicit_id; non-section blocks carry only authored ids.
      def authored_anchor(node)
        return unless node
        return unless node.id && !node.id.to_s.empty?
        return if node.is_a?(CORE::SectionElement) && !node.explicit_id

        node.id
      end

      def slug(text)
        text.to_s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, "")
      end

      def reserve_ids(node, path)
        return unless node.is_a?(CORE::Base)

        unless element_attributes_supported?(node)
          unsupported(node, path,
                      "element attributes")
        end
        unless Array(node.metadata_entries).empty?
          unsupported(node, path,
                      "metadata entries")
        end
        if node.is_a?(CORE::HeaderElement) && node.document_title?
          unless Array(node.children).empty?
            unsupported(node, path,
                        "document title has body children")
          end
          return
        end
        unless authored_anchor(node).nil?
          if @ids.key?(node.id)
            raise ArgumentError,
                  "Duplicate authored ID #{node.id.inspect} at #{path}"
          end

          @ids[node.id] = path
        end
        if node.is_a?(CORE::BibliographyEntry) && node.anchor_name && node.anchor_name != node.id
          if @ids.key?(node.anchor_name)
            raise ArgumentError,
                  "Duplicate authored ID #{node.anchor_name.inspect} at #{path}"
          end

          @ids[node.anchor_name] = path
        end
        WalkableAttributes.names(node.class).each do |name|
          next if name == :id

          value = node.public_send(name)
          if value.is_a?(Array)
            value.each_with_index do |child, i|
              reserve_ids(child, "#{path}/#{name}/#{i}") if
                child.is_a?(CORE::Base)
            end
          elsif value.is_a?(CORE::Base)
            reserve_ids(value, "#{path}/#{name}/0")
          end
        end
      end

      # The source adapter marks an AsciiDoc bare URL link with its
      # autolink state; the inline builder consumes that attribute, so the
      # LinkElement's element attributes are supported when they are only
      # this marker.
      def element_attributes_supported?(node)
        return true if Array(node.element_attributes).empty?
        return true if node.is_a?(CORE::SpanElement) ||
          node.is_a?(CORE::Block) ||
          node.is_a?(CORE::BibliographyEntry) ||
          node.is_a?(CORE::DefinitionList) ||
          node.is_a?(CORE::Image) ||
          node.is_a?(CORE::ListBlock) ||
          node.is_a?(CORE::Table) ||
          node.is_a?(CORE::TableCell) ||
          node.is_a?(CORE::TableRow)

        if node.is_a?(CORE::LinkElement)
          return Array(node.element_attributes).all? do |attribute|
            attribute.name.to_s == "link-autolink"
          end
        end

        node.is_a?(CORE::CrossReferenceElement) &&
          Array(node.element_attributes).all? do |attribute|
            attribute.name.to_s == "explicit-display"
          end
      end

      def id(node, path)
        return node.id unless node.id.to_s.empty?
        return @generated[path] if @generated.key?(path)

        candidate = "_#{Metanorma::Utils.random_uuid}"
        @ids[candidate] = path
        @generated[path] = candidate
      end

      # A block's id in the document model: always generated, as the
      # legacy id_attr fixes it. The source block's authored id is the
      # block's anchor (see #identify).
      def block_id(path)
        return @generated[path] if @generated.key?(path)

        candidate = "_#{Metanorma::Utils.random_uuid}"
        @ids[candidate] = path
        @generated[path] = candidate
      end

      # A block's identity in the document model: its generated id, with
      # the source block's authored anchor as the model's `anchor` when
      # the model declares one (the legacy id_attr: the id is generated,
      # the authored id is the anchor).
      def block_identity(model, node, path)
        model.id = block_id(path)
        anchor = authored_anchor(node) if node
        model.anchor = anchor if anchor && model.class.attributes.key?(:anchor)
        model
      end

      # A generated anchor unique in the document: <prefix>-<ncname(text)>,
      # suffixed when already taken (the legacy term/symbol anchors).
      def unique_anchor(prefix, text)
        @anchor_registry ||= {}
        base = "#{prefix}-#{anchor_slug(text)}"
        candidate = base
        index = 1
        while @anchor_registry[candidate]
          candidate = "#{base}-#{index}"
          index += 1
        end
        @anchor_registry[candidate] = true
        candidate
      end

      def anchor_slug(text)
        Metanorma::Utils.to_ncname(text.to_s.gsub(/[[:space:]]+/, "-"))
      end

      # The term designations registered so far, by anchor slug: a term
      # reference resolves against them (its normalized refterm text names a
      # registered designation); an unregistered reference is the generator
      # error message the legacy term lookup emits.
      TermReference = Struct.new(:anchor, :designation)

      def term_lookup
        @term_lookup ||= {}
      end

      # Register a designation against its anchor: +designation+ is what a
      # reference text displays when it resolves through this key (the
      # primary designation when an alias resolves to it).
      def register_term_designation(name, anchor, designation: nil)
        return if anchor.nil? || anchor.to_s.empty?

        term_lookup[anchor_slug(name)] =
          TermReference.new(anchor.to_s, (designation || name).to_s)
      end

      # A term reference resolved to its registered designation: by its own
      # designation key, or by the unique registered designation whose key
      # ends with the reference (a domain-qualified designation named
      # without its domain).
      def term_reference(name)
        key = anchor_slug(name)
        entry = term_lookup[key]
        return entry if entry

        candidates = term_lookup.select { |k, _| k.end_with?("-#{key}") }.values
        return TermReference.new(candidates.first.anchor, name.to_s) if candidates.size == 1

        nil
      end

      # The term macro `{{term, render, options="..."}}` as the legacy
      # macro reads it: CSV-separated term and render text, plus the option
      # tokens after `options=`.
      def term_concept_parts(content)
        text = content.to_s
        options = []
        if (match = /\A(.*?)(,opt(?:ion)?s=.+)\z/m.match(text))
          text = match[1].to_s
          raw = match[2].sub(/\A,opt(?:ion)?s=/, "")
          raw = raw.sub(/\A(["'])(.*)\1\z/m, "\\2")
          options = Array(CSV.parse_line(raw))
        end
        attrs = begin
          Array(CSV.parse_line(text)).map do |item|
            item.to_s.gsub(/\s+/, " ")
          end
        rescue CSV::MalformedCSVError
          text.split(",", 2)
        end
        refterm = attrs[0].to_s
        renderterm = attrs[1] || refterm
        [refterm, renderterm, options]
      end

      def apply_concept_options(concept, options)
        %w[ital bold ref linkmention linkref].each do |name|
          concept.public_send("#{name}=", false) if options.include?("no#{name}")
          concept.public_send("#{name}=", true) if options.include?(name)
        end
      end

      def term_error_message(refterm, renderterm)
        message = C::Inline::ErrorMessage.new
        append(message, "#text", "term ")
        append(message, "tt", C::Inline::TtElement.new(text: [refterm.to_s]))
        if !renderterm.to_s.empty? && renderterm != refterm
          append(message, "#text", ", display ")
          append(message, "tt", C::Inline::TtElement.new(text: [renderterm.to_s]))
        end
        append(message, "#text", " not resolved via ID ")
        append(message, "tt", C::Inline::TtElement.new(text: [anchor_slug(refterm)]))
        message
      end

      # The typographic substitutions the legacy text cleanup applies to
      # every text node (dashes, quotes, apostrophes), over the decoded
      # text content.
      def smart_text(text)
        string = text.to_s
        return cleanup_text_lines(string) if @pseudocode_depth.positive?
        return cleanup_text_lines(string) if @monospace_depth.positive?
        return cleanup_text_lines(dumbquote_typography(string)) unless smartquotes?

        previous = @smart_prev
        trigger = ::Metanorma::Utils::SmartFormat.triggers?(string)
        if previous && (string.start_with?('"') || string.start_with?("'")) &&
            previous.match?(/\S\z/)
          string = string.sub(/\A"/, "”").sub(/\A'/, "‘")
        end
        unless trigger
          @smart_prev = string unless @smart_prev.nil?
          return cleanup_text_lines(string)
        end

        result = ::Metanorma::Utils::SmartFormat.apply(string)
        @smart_prev = result unless @smart_prev.nil?
        cleanup_text_lines(result)
      end

      # The legacy text cleanup replaces source line breaks with spaces
      # after the typographic substitutions.
      def cleanup_text_lines(text)
        text.include?("\n") ? text.gsub("\n", " ") : text
      end

      def with_smartquotes_state(previous = "")
        saved = @smart_prev
        @smart_prev = previous
        yield
      ensure
        @smart_prev = saved
      end

      def with_monospace
        @monospace_depth = @monospace_depth.to_i + 1
        yield
      ensure
        @monospace_depth = @monospace_depth.to_i - 1
      end

      def with_smartquote_prev(previous)
        if @smart_prev.nil?
          with_smartquotes_state(previous) { yield }
        else
          @smart_prev = previous
          yield
        end
      end

      # The document attribute `:smartquotes: false` disables the legacy
      # smart-format cleanup for the whole document: the AsciiDoc
      # substitutions still apply, and the legacy dumb-quote cleanup turns
      # a mid-word closing apostrophe back into a straight one.
      def smartquotes?
        return @smartquotes_override unless @smartquotes_override.nil?

        @smartquotes_default
      end

      # Content outside the legacy smartquotes_cleanup (boilerplate) keeps
      # its straight typography while the document's smartquotes are on.
      def with_smartquotes_disabled
        saved = @smartquotes_override
        @smartquotes_override = false
        yield
      ensure
        @smartquotes_override = saved
      end

      # The document attribute `:smartquotes: false` also runs the legacy
      # dumb-quote cleanup, which turns a mid-word closing apostrophe back
      # into a straight one. A block rendered outside that cleanup (a block
      # caption) keeps its decoded typography.
      def dumbquote_typography(text)
        formatted = Source::AsciiDoc.replacements(text.to_s)
        return formatted unless @smartquotes_override.nil?

        formatted.gsub(/(?<=\p{Alnum})\u2019(?=\p{Alpha})/, "'")
      end

      # The AsciiDoc built-in attributes ({blank}, {empty}, ...) that carry
      # no document attribute entry.
      BUILTIN_ATTRIBUTES = {
        "blank" => "", "empty" => "", "sp" => " ", "nbsp" => " ",
        "zwsp" => "​", "wj" => "⁠", "apos" => "'",
        "quot" => '"', "lt" => "<", "gt" => ">", "amp" => "&",
      }.freeze

      # Attribute references in a text run the source front end does not
      # substitute (a section title): a document attribute entry or an
      # AsciiDoc built-in; an unknown reference stays as written.
      def substitute_attributes(text)
        text.to_s.gsub(/\{([a-zA-Z0-9_][a-zA-Z0-9_-]*)\}/) do |match|
          name = Regexp.last_match(1)
          if @node&.attr?(name)
            @node.attr(name).to_s
          elsif BUILTIN_ATTRIBUTES.key?(name)
            BUILTIN_ATTRIBUTES[name]
          else
            match
          end
        end
      end

      # A title's text: attribute references resolved and the typographic
      # substitutions applied.
      def title_text(text)
        with_smartquotes_state { smart_text(substitute_attributes(text)) }
      end

      # A block name/caption (table, figure, example) parses its block title
      # as AsciiDoc inline content, so emphasis and other inline markup in
      # the title render as inline elements.
      def title_name_element(text, path = "name")
        element = C::Inline::NameWithIdElement.new(
          id: "_#{Metanorma::Utils.random_uuid}",
        )
        value = text.to_s
        return element if value.empty?

        paragraph = inline_title_paragraph(value)
        children = paragraph ? Array(paragraph.children) : []
        if children.empty?
          with_smartquotes_disabled do
            append(element, "#text", title_text(value))
          end
        else
          with_smartquotes_disabled do
            inline_content(element, paragraph, path, children: children)
          end
        end
        element
      end

      def inline_title_paragraph(text)
        @inline_title_cache ||= {}
        @inline_title_cache[text] ||= begin
          core = parse_inline_source(text.to_s)
          find_first_paragraph(core)
        rescue StandardError
          nil
        end
      end

      # Parse a single-line inline run (a table cell's inline content or a
      # title). A single-line text with no block structure and none of the
      # macros whose rendering depends on the paired AsciiDoc parse model
      # (cross references, autolinks, images) takes the CoreModel-only
      # inline path, which skips the second native parse and its
      # materialization.
      def parse_inline_source(text)
        source = text.to_s
        if inline_source?(source)
          ::Metanorma::Document::Builder::Source.parse_inline(source)
        else
          ::Metanorma::Document::Builder::Source.parse(
            source, format: :asciidoc,
          )
        end
      end

      LIST_MARKER_LINE = /\A(?:\*+|-|\.+|\d+\.|[A-Za-z]\.)\s/.freeze
      BLOCK_DELIMITER_LINE = /\A[-=*_+.\/|]{4,}/.freeze
      private_constant :LIST_MARKER_LINE, :BLOCK_DELIMITER_LINE

      def inline_source?(source)
        return false if source.empty?
        return false if source.include?("::") ||
          source.include?("://") || source.include?("mailto:") ||
          source.include?("link:") || source.include?("image:")
        if source.include?("<<")
          return false if source.include?("<<<") ||
            source.include?(":pass:[") ||
            !source.match?(/<<[^<>]+>>/)
        end

        lines = if source.include?("\n") || source.include?("\r")
                  source.lines
                else
                  [source]
                end
        lines.each do |raw|
          line = raw.strip
          next if line.empty?
          return false if line.start_with?("[", ":", "//", "|")

          return false if BLOCK_DELIMITER_LINE.match?(line) ||
            LIST_MARKER_LINE.match?(line) ||
            line.match?(/\A=+\s/) || line.match?(/\A\.+\S/)
        end
        true
      end

      def find_first_paragraph(node)
        return nil if node.nil?
        return node if node.is_a?(CORE::ParagraphBlock)

        Array(node.children).each do |child|
          found = find_first_paragraph(child)
          return found if found
        end
        nil
      end

      def unsupported(node, path, detail = nil)
        raise UnsupportedNode,
              "#{node.class} at #{path}#{": #{detail}" if detail}"
      end

      # Attach a child model to its container, in document order.
      def append(parent, element_name, value)
        if element_name == "#text"
          OrderedChildren.attach_text(parent, value.to_s)
        elsif element_name == "p" && legacy_index_only_paragraph?(value) &&
            place_legacy_index_terms(parent, value)
          return value
        else
          OrderedChildren.attach(parent, element_name, value)
        end
      rescue ArgumentError => e
        raise UnsupportedNode, e.message
      end

      # The legacy index cleanup: a paragraph whose only children are index
      # terms (and elements with no text, such as bookmarks) is removed and
      # its children move into the enclosing container or the preceding
      # block, as Standoc::Index#para_index_cleanup does.
      LEGACY_INDEX_CONTAINERS = [
        C::Lists::ListItem, C::Lists::DtElement, C::Lists::DdElement,
        C::Tables::TextTableCell, C::Tables::HeaderTableCell,
        C::MultiParagraph::QuoteBlock, C::MultiParagraph::AdmonitionBlock,
        C::AncillaryBlocks::ExampleBlock, C::AncillaryBlocks::FigureBlock,
        C::AncillaryBlocks::FormulaBlock, C::AncillaryBlocks::SourcecodeBlock,
        C::Blocks::NoteBlock,
      ].freeze
      LEGACY_INDEX_ELEMENTS = {
        C::EmptyElements::IndexElement => "index",
        C::IdElements::Bookmark => "bookmark",
      }.freeze

      def legacy_index_only_paragraph?(para)
        return false unless para.is_a?(C::Paragraphs::ParagraphBlock)

        # An index-only paragraph must hold an IndexElement; the mixed
        # content walk materializes the paragraph's element map on every
        # call, so skip paragraphs whose order has no index element first.
        order = para.element_order
        return false unless order.is_a?(Array) &&
          order.any? { |el| el.element? && el.name == "index" }

        has_index = false
        para.each_mixed_content do |item|
          if item.is_a?(String)
            return false unless item.strip.empty?
          elsif item.is_a?(C::EmptyElements::IndexElement)
            has_index = true
          elsif item.is_a?(C::IdElements::Bookmark)
            next
          else
            return false
          end
        end
        has_index
      end

      def legacy_index_items(para)
        para.each_mixed_content.filter_map do |item|
          name = LEGACY_INDEX_ELEMENTS[item.class]
          [name, item] if name
        end
      end

      def place_legacy_index_terms(parent, para)
        items = legacy_index_items(para)
        return false if items.empty?

        names = items.map(&:first).uniq
        target = legacy_index_target(parent, names)
        return false unless target

        items.each { |name, item| append(target, name, item) }
        true
      end

      def legacy_index_target(parent, names)
        if LEGACY_INDEX_CONTAINERS.any? { |klass| parent.is_a?(klass) } &&
            names.all? { |name| accepts_model_element?(parent, name) }
          return parent
        end

        previous = ordered_elements(parent).reverse_each.find do |_name, node|
          !node.is_a?(C::IdElements::Image) &&
            !node.is_a?(C::AncillaryBlocks::LiteralBlock) &&
            !node.is_a?(C::AncillaryBlocks::SourcecodeBlock) &&
            names.all? { |child| accepts_model_element?(node, child) }
        end
        previous&.last
      end

      def accepts_model_element?(node, name)
        mapping = node.class.mappings_for(:xml)
        mapping && mapping.elements.any? { |rule| rule.name.to_s == name }
      end

      def native_root_class?
        self.class.native_root?(@root_class)
      end

      def root_sections_collection?
        @root_class.attributes[:sections]&.collection? || false
      end

      def sections_class
        S::Sections
      end

      def clause_class
        S::ClauseSection
      end

      def metadata_keys
        %w[docnumber docidentifier language title copyright-year
           copyright-holder]
      end

      def document_metadata(document)
        title = document.title
        title ||= Array(document.children).find do |n|
          n.is_a?(CORE::HeaderElement) && n.document_title?
        end&.title
        values = Array(document.attributes&.entries).to_h do |entry|
          [entry.key, entry.value]
        end
        Array(document.children).grep(CORE::FrontmatterBlock).each do |frontmatter|
          if frontmatter.schema
            unsupported(frontmatter, "document/frontmatter",
                        "schema-bound frontmatter")
          end
          native = CORE::FrontmatterBlock::Codec.to_hash(frontmatter)
          values = values.merge(native.transform_keys(&:to_s))
        end
        values = values.slice(*metadata_keys)
        values.each do |key, value|
          unless value.is_a?(String) || value.is_a?(Numeric)
            unsupported(document, "document/attributes",
                        "non-scalar #{key}")
          end
        end
        [values["title"]&.to_s || title, values]
      end

      def copyright_data(document, values)
        return nil unless values["copyright-year"] || values["copyright-holder"]

        return nil unless values["copyright-year"] && values["copyright-holder"]

        organization = ::Relaton::Bib::Organization.new(
          name: [::Relaton::Bib::TypedLocalizedString.new(content: values["copyright-holder"].to_s)],
        )
        [::Relaton::Bib::Copyright.new(
          from: values["copyright-year"].to_s,
          owner: [::Relaton::Bib::ContributionInfo.new(organization: organization)],
        )]
      end

      def bibliography_data(document)
        title, values = document_metadata(document)
        ::Relaton::Bib::ItemData.new(
          type: "standard",
          title: (title ? [::Relaton::Bib::Title.new(type: "main", content: title)] : []),
          docnumber: values["docnumber"],
          docidentifier: values["docidentifier"] ? [bibliography_identifier(values["docidentifier"])] : [],
          language: values["language"] ? [values["language"]] : [],
          copyright: copyright_data(document, values) || [],
        )
      end

      def bibliography_identifier(code, type: "ISO")
        ::Relaton::Bib::Docidentifier.new(type: type, content: code.to_s, primary: true)
      end

      def populate_sections(container, nodes, path)
        stack = []
        loose = nil
        consumed = {}.compare_by_identity
        footnotes = figure_footnote_paragraphs(nodes, consumed)
        register_figure_footnotes(footnotes)
        nodes.each_with_index do |node, index|
          next if comment?(node) || consumed[node]

          at = "#{path}/#{index}"
          if node.is_a?(CORE::FrontmatterBlock)
            next
          elsif node.is_a?(CORE::Bibliography)
            bibliography(node, at)
          elsif node.is_a?(CORE::HeaderElement) && node.document_title?
            next
          elsif node.is_a?(CORE::SectionElement) || node.is_a?(CORE::HeaderElement)
            level = node.level || 1
            stack.pop while stack.any? && stack.last[0] >= level
            parent = stack.last&.last || (container if container.is_a?(clause_class))
            section = section_model(node, at, parent)
            append(stack.empty? ? container : stack.last[1], "clause", section)
            populate_sections(section, Array(node.children).reject { |child| comment?(child) },
                              "#{at}/children")
            stack << [level, section]
          elsif node.is_a?(CORE::PreambleElement)
            children = Array(node.children)
            if children.empty? && !node.content.to_s.empty?
              children = [CORE::ParagraphBlock.new(id: node.id,
                                                   content: node.content)]
            end
            populate_sections(container, children, "#{at}/children")
          else
            target = stack.last&.last
            target ||= container if container.is_a?(clause_class)
            unless target
              loose ||= append(container, "clause",
                               clause_class.new(id: id(CORE::SectionElement.new, "#{path}/preamble")))
              target = loose
            end
            block(target, node, at)
          end
        end
      end

      def section_model(node, at, parent)
        section = clause_class.new(id: "_#{Metanorma::Utils.random_uuid}")
        section.anchor = node.id if node.id && !node.id.to_s.empty?
        values = Array(node.attributes&.entries)
          .to_h { |entry| [entry.key.to_s, entry.value.to_s] }
        section.type = values["type"] if values["type"]
        section.obligation = values["obligation"] if values["obligation"]
        section.level = values["level"] if values["level"]
        title_nodes = Array(node.title_children)
        if !title_nodes.empty?
          title = C::Inline::TitleWithAnnotationElement.new
          with_smartquotes_state do
            inline_content(title, node, "#{at}/title", children: title_nodes)
          end
          section.title = title unless empty_title?(title)
        else
          title = title_text(node.title || node.content || "")
          unless title.empty?
            section.title = C::Inline::TitleWithAnnotationElement.new
            append(section.title, "#text", title)
          end
        end
        section
      end

      # A title whose inline content renders to nothing (a blank attribute
      # reference) carries no title, as the legacy title extraction.
      def empty_title?(title)
        Array(title.text).all? { |run| run.to_s.empty? } &&
          ordered_elements(title).empty?
      end

      def inline_content(target, node, path, children: nil)
        if node.is_a?(CORE::TextContent)
          macro_text(target, node.text) unless node.text.nil?
          return
        end

        if children.nil? && node.is_a?(CORE::InlineElement) &&
           !Array(node.nested_elements).empty?
          unless Array(node.children).empty?
            unsupported(node, path,
                        "ambiguous children and nested_elements")
          end
          children = Array(node.nested_elements)
        end
        children ||= Array(node.children)
        if children.empty?
          text = node.content
          unless text.nil? || node.is_a?(CORE::Block)
            # A macro's content string keeps the source's character
            # references (the parser decodes them only in text runs).
            text = ::Metanorma::Utils.unescape_html(text)
          end
          text ||= Array(node.lines).join("\n") if node.is_a?(CORE::Block) && !Array(node.lines).empty?
          append(target, "#text", smart_text(text)) unless text.nil?
        else
          children.each_with_index do |child, i|
            if child.is_a?(CORE::TextContent)
              # The legacy variant_space_cleanup drops the whitespace
              # between adjacent language variants.
              next if lang_variant_spacing?(children, i)

              if (i.positive? && line_break_node?(children[i - 1])) ||
                  footnote_node?(children[i + 1])
                text = child.text.to_s
                if i.positive? && line_break_node?(children[i - 1]) &&
                    !text.empty? &&
                    !text.match?(/\A(?:#{::Metanorma::Utils::CJK})/)
                  text = " #{text}"
                end
                text = text.sub(/\s+\z/, "") if footnote_node?(children[i + 1])
                macro_text(target, text) unless text.empty?
              else
                macro_text(target, child.text) unless child.text.nil?
              end
            else
              @smart_prev = " " if i.positive? &&
                line_break_node?(children[i - 1])
              inline(target, child, "#{path}/#{i}")
            end
          end
        end
      end

      # A hard line break (` +` at the end of an AsciiDoc line): the legacy
      # converter keeps the newline after the break in the following text
      # run, which the line-break cleanup turns into a leading space.
      def line_break_node?(node)
        node.is_a?(CORE::InlineElement) &&
          %w[hard_line_break line_break].include?(node.resolve_format_type)
      end

      # An inline footnote: the legacy text cleanup removes the whitespace
      # immediately before a footnote (`textcleanup` collapses `\s+<fn `).
      def footnote_node?(node)
        node.is_a?(CORE::InlineElement) &&
          node.resolve_format_type == "footnote"
      end

      def lang_variant_node?(node)
        node.is_a?(CORE::InlineElement) &&
          node.resolve_format_type == "lang"
      end

      # The legacy variant_space_cleanup: whitespace between adjacent
      # language variants is dropped (`lang:en[a] lang:fr[b]` renders the
      # spans with no separator).
      def lang_variant_spacing?(children, i)
        return false unless i.positive? && i + 1 < children.length
        return false unless lang_variant_node?(children[i - 1]) &&
          lang_variant_node?(children[i + 1])

        children[i].text.to_s.match?(/\A\s*\z/)
      end

      # The language and script the legacy LangVariantInlineMacro derives
      # from a `lang:code[text]` target.
      def lang_variant_attributes(target)
        match = LANG_VARIANT_TARGET.match(target.to_s)
        return {} unless match

        attributes = { lang: match[:lang] }
        attributes[:script] = match[:script] unless match[:script].nil?
        attributes
      end

      def inline(parent, node, path)
        case node
        when CORE::Image
          if node.link || node.caption
            unsupported(node, path,
                        "linked or captioned inline image")
          end
          source = image_source(node)
          media_type = image_type(source)
          inline = svg_inline_content(
            source, @node&.attr("docdir") || Dir.pwd,
          )
          image = C::IdElements::Image.new(source: image_uri(source, media_type),
                                           type: media_type,
                                           filename: source,
                                           alt: image_alt(node),
                                           title: image_title(node),
                                           width: node.width || "auto",
                                           height: node.height || "auto",
                                           inline_svg: inline)
          @inline_svg_images << image if inline.is_a?(String) && !inline.empty?
          append(parent, "image", image)
        when CORE::TextContent
          macro_text(parent, node.text)
        when CORE::TermElement
          refterm, renderterm, options = term_concept_parts(node.content)
          concept = C::Inline::ConceptElement.new
          apply_concept_options(concept, options)
          lookup_term = refterm.to_s.strip
          if (reference = term_reference(lookup_term))
            element = C::Inline::ConceptReftermElement.new
            Array(node.children).each_with_index do |child, i|
              inline(element, child, "#{path}/refterm/#{i}")
            end
            append(element, "#text", reference.designation.to_s)
            concept.refterm = [element]
            concept.renderterm = [renderterm]
            concept.xref = [C::Inline::XrefElement.new(target: reference.anchor)]
          else
            concept.errormsg = term_error_message(lookup_term, renderterm)
          end
          append(parent, "concept", concept)
        when CORE::InlineElement
          format = node.resolve_format_type
          if format == "text"
            inline_content(parent, node, path)
          elsif format == "attribute_reference"
            append(parent, "#text", smart_text(attribute_reference(node)))
          elsif format == "footnote"
            fn = C::Inline::FnElement.new(id: id(node, path))
            append(fn, "p", paragraph(node, "#{path}/p", authored: false))
            fn.reference = footnote_reference(fn)
            append(parent, "fn", fn)
          elsif %w[hard_line_break line_break].include?(format)
            append(parent, "br", C::Inline::BrElement.new)
          elsif format == "xref"
            element = inline_xref(node)
            if element.is_a?(C::Inline::ErefElement)
              append(parent, "eref", element)
              if (fn = eref_status_footnote(element))
                append(parent, "fn", fn)
              end
            else
              append(parent, "xref", element)
            end
          elsif format == "anchor"
            append(parent, "bookmark",
                   C::IdElements::Bookmark.new(id: id(node, path),
                                               anchor: node.target.to_s))
          elsif format == "stem"
            append(parent, "stem", stem_element(node, "false", path))
          elsif format == "highlight"
            element = C::Inline::SpanElement.new(class_attr: "fmt-hi")
            inline_content(element, node, path)
            append(parent, "span", element)
          elsif format == "span"
            span_element(parent, node, path)
          elsif format == "lang"
            element = C::Inline::SpanElement.new(
              **lang_variant_attributes(node.target),
            )
            inline_content(element, node, path)
            append(parent, "span", element)
          elsif format == "index"
            append(parent, "index-xref", index_xref_element(node))
          elsif format == "raw_inline"
            raw_inline(parent, node)
          elsif %w[index-concealed index-range].include?(format)
            append(parent, "index", index_element(node, path))
          elsif format == "index-visible"
            inline_content(parent, node, path)
            append(parent, "index", index_element(node, path))
          elsif (mapping = INLINE[format])
            tag, klass = mapping
            element = klass.new
            writable = element.class.attributes.key?(:id)
            element.id = node.id if node.id && writable
            if node.id && !writable
              unsupported(node, path,
                          "inline ID cannot be represented")
            end
            element.target = node.target if format == "link"
            if format == "link"
              skip = link_without_visible_text?(node)
              unless skip
                with_smartquote_prev("dummy") do
                  inline_content(element, node, path)
                end
              end
            elsif format == "monospace"
              with_monospace do
                inline_content(element, node, path)
              end
            else
              inline_content(element, node, path)
            end
            append(parent, tag, element)
          else
            unsupported(node, path, "inline format #{format.inspect}")
          end
        else
          unsupported(node, path, "expected inline content")
        end
      end

      # An index term carried as a typed CoreModel inline element: the
      # index term text (with its inline markup) becomes the primary
      # entry; a range target attaches `to` to the index element. A
      # comma-separated term (`primary,secondary`) fills the hierarchy.
      def index_element(node, path)
        index = C::EmptyElements::IndexElement.new
        index.to = node.target unless node.target.to_s.empty?
        parts = index_term_parts(node)
        if parts
          index.primary = index_term_text(parts[0])
          index.secondary = index_term_text(parts[1]) if parts[1]
          index.tertiary = index_term_text(parts[2]) if parts[2]
        else
          primary = C::EmptyElements::IndexTermText.new
          inline_content(primary, node, "#{path}/primary")
          index.primary = primary
        end
        index
      end

      # The comma-separated hierarchy of a plain-text index term, or nil
      # for a term carrying inline markup (kept whole as the primary).
      def index_term_parts(node)
        children = Array(node.children)
        text = if children.empty?
                 node.content.to_s
               elsif children.all?(CORE::TextContent)
                 children.map { |child| child.text.to_s }.join
               end
        return nil unless text && text.include?(",")

        parts = text.split(",", 3).map(&:strip)
        return nil if parts.size < 2 || parts[0].empty?

        parts
      end

      def index_term_text(text)
        term = C::EmptyElements::IndexTermText.new
        append(term, "#text", smart_text(text))
        term
      end

      # An index cross-reference macro (`index:see[primary,target]`,
      # `index:see-also[primary,secondary,target]`): the source front end
      # resolves it to a typed inline element whose target is the macro
      # name. The positional arguments are top-level comma separated; the
      # last is the term pointed at, the earlier ones are the index term
      # hierarchy. A quoted argument keeps its commas.
      def index_xref_element(node)
        xref = C::ReferenceElements::IndexXrefElement.new(
          also: node.target.to_s == "see" ? "false" : "true",
        )
        fields = split_index_xref_fields(node.content.to_s)
          .map { |field| unquote_index_xref_field(field) }
        return xref if fields.empty?

        xref.primary = plain_index_term(fields[0])
        xref.secondary = plain_index_term(fields[1]) if fields.size > 2
        xref.tertiary = plain_index_term(fields[2]) if fields.size > 3
        xref.target = plain_index_term(fields.last)
        xref
      end

      def split_index_xref_fields(text)
        fields = []
        current = +""
        depth = 0
        quote = nil
        text.each_char do |ch|
          if quote
            quote = nil if (quote == '"' && ch == '"') ||
              (quote == "“" && ch == "”")
            current << ch
          elsif ch == '"' || ch == "“"
            quote = ch
            current << ch
          elsif "([{".include?(ch)
            depth += 1
            current << ch
          elsif ")]}".include?(ch)
            depth -= 1 if depth.positive?
            current << ch
          elsif ch == "," && depth.zero?
            fields << current
            current = +""
          else
            current << ch
          end
        end
        fields << current
        fields
      end

      def unquote_index_xref_field(text)
        text.to_s.strip.sub(/\A"(.*)"\z/m, '\1')
      end

      def plain_index_term(text)
        term = C::EmptyElements::IndexTermText.new
        value = text.to_s.strip
        unless value.empty?
          append(term, "#text",
                 smart_text(::Metanorma::Utils.unescape_html(value)))
        end
        term
      end

      # A `pass:[...]` inline passthrough carries Metanorma markup, which the
      # legacy passthrough cleanup injects into the document when it is a
      # well-formed fragment. The tab and break markup become their inline
      # elements; any other content stays text.
      def raw_inline(parent, node)
        content = node.content.to_s
        case content.strip
        when "<tab/>", "<tab />"
          append(parent, "tab", C::Inline::TabElement.new)
        when "<br/>", "<br />"
          append(parent, "br", C::Inline::BrElement.new)
        else
          append(parent, "#text", content)
        end
      end

      # A role-quoted span (`[.role]#text#`): the legacy front end maps
      # the roles that name an element to that element (strike,
      # underline, smallcap, keyword), a css role to a styled span and a
      # custom-charset role to the span's character set; any other role
      # leaves the text alone. A span the source adapter built from the
      # `span:role[text]` macro carries the role as its class `element`
      # attribute and becomes a span with that class.
      def span_element(parent, node, path)
        if (class_attr = span_class(node))
          element = C::Inline::SpanElement.new(class_attr: class_attr)
          inline_content(element, node, path)
          return append(parent, "span", element)
        end

        role = span_role(node)
        if (mapping = SPAN_ROLES[role])
          tag, klass = mapping
          element = klass.new
          inline_content(element, node, path)
          append(parent, tag, element)
        elsif role.to_s.start_with?("css ")
          element = C::Inline::SpanElement.new(style: role.sub(/\Acss /, ""))
          inline_content(element, node, path)
          append(parent, "span", element)
        elsif role.to_s.include?(":")
          element = C::Inline::SpanElement.new(**span_charset(role))
          inline_content(element, node, path)
          append(parent, "span", element)
        else
          inline_content(parent, node, path)
        end
      end

      # The class of a `span:role[text]` macro span, carried as a `class`
      # element attribute by the source adapter; nil for a role-quoted
      # span (which carries a positional attrlist).
      def span_class(node)
        attr = Array(node.element_attributes).find do |item|
          item.name.to_s == "class"
        end
        value = attr&.value.to_s
        value unless value.empty?
      end

      # The role of a role-quoted span as the Asciidoctor shorthand
      # attrlist reads it: ".role" → "role", "#id.role" → role from the
      # id shorthand, any other attrlist spelling → the attrlist value.
      def span_role(node)
        attr = Array(node.element_attributes).find do |item|
          item.name.to_s == "positional"
        end
        return unless attr

        value = attr.value.to_s.strip
        return if value.empty?

        unless value.start_with?(".", "#")
          return value
        end

        before, _, after = value.partition("#")
        if after.empty?
          before.tr(".", " ").lstrip
        else
          _id, _, roles = after.partition(".")
          roles.tr(".", " ")
        end
      end

      def span_charset(role)
        role.split(",").each_with_object({}) do |part, styles|
          key, value = part.split(":", 2).map { |item| item.to_s.strip }
          styles[:custom_charset] = value if key == "custom-charset"
        end
      end

      # A cross-reference as the Asciidoctor front end emits it: the display
      # text only when the source wrote one (a bare reference is rendered
      # from its target), and the target registered so the reference queue
      # can tell cross-reference targets from bibliographic citations.
      def inline_xref(node)
        target = node.target.to_s.strip
        if (internal = internal_eref_target(target))
          element = internal_eref_element(internal)
          add_xref_display(element, node, target, flags: false)
          return element
        end
        if (citeas = reference_citation(target))
          element = C::Inline::ErefElement.new
          element.bibitemid = target
          element.citeas = citeas
          element.type = "inline"
          style = reference_eref_style(target)
          element.style = style if style
          eref_content(element, node, target)
          (@citation_erefs ||= []) << element
          return element
        end

        element = C::Inline::XrefElement.new
        element.target = target
        @converter&.track_xref_target(element.target)
        add_xref_display(element, node, target, flags: true)
        element
      end

      # The display text of a cross-reference, when the source wrote one (a
      # bare reference is rendered from its target): an internal reference
      # keeps its authored label like the legacy eref conversion does.
      def add_xref_display(element, node, target, flags:)
        source_text = node.content.to_s
        source_text = reference_arg_text(node) if source_text.empty?
        content = (flags ? apply_xref_flags(element, source_text) : source_text)
          .strip
        if element.style.to_s.empty?
          xrefstyle = @node&.attr("xrefstyle").to_s
          element.style = xrefstyle unless xrefstyle.empty?
        end
        children = Array(node.children)
        explicit_same = node.attr("explicit-display").to_s == "true"
        return if target.empty? ||
          ((content.empty? ||
            (content == target && !explicit_same)) && children.empty?)

        display = C::Inline::DisplayTextElement.new
        with_smartquote_prev("dummy") do
          if children.empty?
            OrderedChildren.attach_text(display, smart_text(content))
          else
            inline_content(display, node, "document/xref",
                           children: trimmed_display_children(children))
          end
        end
        element.display_text = display
      end

      def internal_eref_target(target)
        return nil if target.empty? || target.include?("://")

        parts = target.split(":", 3)
        return nil if parts.size < 2 || parts[0].to_s.empty? ||
          parts[1].to_s.empty?

        parts
      end

      def internal_eref_element(parts)
        prefix, suffix = parts
        bibitemid = "#{prefix}_#{suffix}"
        @internal_erefs ||= {}
        @internal_erefs[bibitemid] ||= prefix
        element = C::Inline::ErefElement.new
        element.bibitemid = bibitemid
        element.citeas = ""
        element
      end

      # The `%`-suffixed cross-reference tokens a flavor recognizes as
      # xref attributes (e.g. BIPM's `pagenumber%`, `nosee%`, `nopage%`).
      def xref_flag_names
        []
      end

      # Strip the flavor's xref flag tokens from the display text and set
      # the corresponding xref attributes.
      def apply_xref_flags(element, content)
        result = content
        xref_flag_names.each do |name|
          token = "#{name}%"
          next unless result.include?(token)

          result = result.sub(token, "")
          if XREF_FLAG_ATTRIBUTES.include?(name)
            element.public_send("#{name}=", "true")
          end
        end
        result
      end

      # The legacy anchor conversion empties a link's contents when the
      # visible text repeats its target (a bare URL/email autolink, or an
      # explicit link whose text is the target, minus `mailto:` for e-mail).
      def link_without_visible_text?(node)
        return false unless Array(node.children).empty?

        visible = node.content.to_s
        target = node.target.to_s
        visible.empty? || visible == target ||
          visible == target.sub(/\Amailto:/, "")
      end

      # A table's `[cols="..."]` values carry an explicit width only when
      # every column spec names a digit; widthless specs (`<,^`, `~,a`) get
      # no colgroup in the legacy presentation output.
      def explicit_column_widths?(specs)
        values = Array(specs).map(&:to_s)
        values.size > 1 && values.all? { |spec| spec.match?(/\d/) }
      end

      # Refresh the citation labels of the bibliography erefs after a flavor
      # renumbers its bibliography entries.
      def refresh_citation_erefs
        Array(@citation_erefs).each do |element|
          citeas = reference_citation(element.bibitemid.to_s)
          element.citeas = citeas if citeas
        end
      end

      # The citation a cross reference's target resolves to (the bibliography
      # entry's rendered identifier), when the target is a bibliography
      # anchor; nil for an ordinary cross reference.
      def reference_citation(_target)
        nil
      end

      # The docidentifier types the legacy docid_prefix never prefixes with
      # their type name.
      DOCID_PREFIX_OMIT = %w[
        ISO IEC IEV ITU W3C BIPM NIST BSI CEN EASC csd metanorma
        repository metanorma-ordinal author-date title biblio-tag-display
      ].freeze

      # The citeas text of a bibliographic docidentifier: typed identifiers
      # whose content does not already lead with their type get the type
      # prefixed ("OGC 12-019"), and spaces are non-breaking.
      def formatted_citeas_identifier(identifier)
        return nil unless identifier

        text = identifier.content.to_s
        type = identifier.type.to_s
        return text if type == "metanorma"

        if !type.empty? && !DOCID_PREFIX_OMIT.include?(type) &&
            !docid_has_prefix?(text, type)
          text = "#{type} #{text}"
        end
        text.gsub(" ", "\u00a0")
      end

      def docid_has_prefix?(text, prefix)
        return false unless text.start_with?(prefix)

        rest = text[prefix.length]
        rest.nil? || !rest.match?(/[[:alnum:]_]/)
      end

      # The docidentifier the legacy select_docid reads for a citation:
      # an authored metanorma label wins, then the primary identifier, then
      # the first non-DOI identifier.
      def citeas_identifier(item)
        docids = Array(item.docidentifier)
        return nil if docids.empty?

        language = (@node&.attr("language") || @converter&.lang).to_s
        docids.find { |docid| docid.type.to_s == "metanorma" } ||
          docids.find do |docid|
            docid.primary && !docid.language.to_s.empty? &&
              docid.language.to_s == language
          end ||
          docids.find do |docid|
            docid.primary && docid.language.to_s.empty?
          end ||
          docids.find(&:primary) ||
          docids.find do |docid|
            docid.type.to_s != "DOI" && !docid.language.to_s.empty? &&
              docid.language.to_s == language
          end ||
          docids.find do |docid|
            docid.type.to_s != "DOI" && docid.language.to_s.empty?
          end ||
          docids.find { |docid| docid.type.to_s != "DOI" }
      end

      # The legacy empty_docid_to_title cleanup: a normative reference
      # bibitem whose only identifiers are metanorma/DOI ones takes its
      # title as the primary docidentifier.
      def apply_normative_docid_title(item)
        docids = Array(item.docidentifier)
        return if docids.any? do |docid|
          !%w[metanorma DOI metanorma-ordinal].include?(docid.type.to_s)
        end

        title = Array(item.title).last
        id = title&.content
        id = id.map(&:to_s).join if id.is_a?(Array)
        if id.to_s.strip.empty? && item.formattedref
          id = item.formattedref.content.to_s.gsub(/<[^>]*>/, "")
        end
        return if id.to_s.strip.empty?

        title_docid = ::Relaton::Bib::Docidentifier.new(
          type: "title", content: id.to_s, primary: true,
        )
        item.docidentifier = [title_docid] + docids
      end

      def cleanup_references_section(section)
        return section unless section.is_a?(
          ::Metanorma::Standoc::Document::Sections::StandardReferencesSection,
        ) && section.normative

        Array(section.references).each { |item| apply_normative_docid_title(item) }
        section
      end

      # The footnote a flavor inserts after the first citation of an
      # unpublished bibliographic entry (the ISO withdrawn/draft status
      # note); no flavor renders one by default.
      def eref_status_footnote(_element)
        nil
      end

      # The eref rendering style for the target's bibliography entry, when
      # the flavor's citation cleanup names one (e.g. BIPM-long).
      def reference_eref_style(_target)
        nil
      end

      # The display text and locality of a bibliographic cross reference:
      # a locality ("page 54") becomes a locality stack, any remaining
      # text the display text.
      def eref_content(element, node, target)
        content = node.content.to_s
        if (flag = EREF_FOOTNOTE_MODIFIER.match(content))
          element.type = "footnote"
          content = flag[2].to_s
        end

        args = Array(node.reference_args)
        text = if args.empty?
                 content
               else
                 args.map do |arg|
                   arg.name.to_s.empty? ? arg.value.to_s : "#{arg.name}=#{arg.value}"
                 end.join(",")
               end
        text = text.strip
        return if text.empty?
        return if args.empty? && text == target

        locality = Locality.parse(text)
        element.locality_stack = locality.stacks unless locality.stacks.empty?
        return if locality.text.empty?

        display = C::Inline::DisplayTextElement.new
        children = Array(node.children)
        if locality.stacks.empty? && args.empty? && !children.empty?
          inline_content(display, node, "document/xref",
                         children: trimmed_display_children(children))
        else
          OrderedChildren.attach_text(display, smart_text(locality.text))
        end
        element.display_text = display
      end

      def trimmed_display_children(children)
        result = Array(children).dup
        first = result.first
        if first.is_a?(CORE::TextContent)
          text = first.text.to_s.lstrip
          if text.empty?
            result.shift
          else
            result[0] = first.dup.tap { |node| node.text = text }
          end
        end
        last = result.last
        if last.is_a?(CORE::TextContent)
          text = last.text.to_s.rstrip
          if text.empty?
            result.pop
          else
            result[-1] = last.dup.tap { |node| node.text = text }
          end
        end
        result
      end

      # The legacy `fn` cross-reference modifier: `<<anchor,fn>>` renders
      # the citation as a footnote reference with no display text.
      EREF_FOOTNOTE_MODIFIER = /\A(fn:?\s*)(.*)\z/m.freeze

      # The display text of a cross reference whose source wrote named
      # reference arguments (`<<target,clause=4.4>>`): the arguments as
      # written, before the locality cleanup reads them.
      def reference_arg_text(node)
        Array(node.reference_args).map do |arg|
          "#{arg.name}=#{arg.value}"
        end.join(",")
      end

      # The math notations a source stem declares — the CoreModel labels the
      # input formats write (the AsciiDoc stem macros and block styles,
      # Markdown and LaTeX math) — as the stem type the document model
      # records and the notation Plurimath parses the expression in.
      MATH_NOTATIONS = {
        "stem" => %w(AsciiMath asciimath),
        "asciimath" => %w(AsciiMath asciimath),
        "latex" => %w(LaTeX latex),
        "latexmath" => %w(LaTeX latex),
      }.freeze

      MARKUP_MATH = /&lt;([^:>&]+:)?math(\s+[^>&]+)?&gt;|<([^:>&]+:)?math(\s+[^>&]+)?>/x

      # A numeric AsciiMath expression is its own MathML number.
      NUMERIC_MATH = /\A((\+|-)?\d*\.?\d+)([eE](\+|-){1}\d+)?\z/

      # The stem conversions a document will ask the cache for, gathered
      # before the build so cold builds can fill the cache in parallel.
      def prefetch_stem_math(document)
        keys = stem_cache_keys(document)
        return if keys.empty?

        StemMathCache.prefetch(keys) do |key|
          notation, block, text = key
          parsed = begin
            ::Plurimath::Math.parse(text, notation)
          rescue ::Plurimath::Math::ParseError
            next nil
          end
          mathml_fragment(parsed, block, notation, text)
        end
      end

      def stem_cache_keys(document)
        keys = []
        seen = {}.compare_by_identity
        stack = [document]
        until stack.empty?
          node = stack.pop
          if node.is_a?(Array)
            stack.concat(node)
            next
          end
          next unless node.is_a?(Lutaml::Model::Serializable)
          next if seen[node]

          seen[node] = true
          case node
          when CORE::StemElement
            add_stem_cache_key(keys, node.stem_type.to_s.downcase,
                               node.content.to_s, "false")
          when CORE::StemBlock
            text = node.content.to_s
            if text.empty? && !Array(node.lines).empty?
              text = Array(node.lines).join("\n")
            end
            add_stem_cache_key(keys, node.language.to_s.downcase, text, "true")
          when CORE::PassBlock
            style = node.attr("stem").to_s
            unless style.empty?
              notation = %w[latex latexmath].include?(style) ? "latex" : "asciimath"
              add_stem_cache_key(keys, notation, node.content.to_s, "true")
            end
          end
          WalkableAttributes.names(node.class).each do |name|
            value = node.public_send(name)
            stack << value if value.is_a?(Array) ||
              value.is_a?(Lutaml::Model::Serializable)
          end
        end
        keys
      end

      def add_stem_cache_key(keys, label, text, block)
        return if text.empty?
        return if label == "mathml" || MARKUP_MATH.match?(text)

        notation = MATH_NOTATIONS[label]&.last
        return unless notation
        return if notation == "asciimath" && keep_asciimath?
        return if notation == "asciimath" && NUMERIC_MATH.match?(text)

        keys << [notation, block, text]
      end

      def stem_element(node, block, path)
        label = node.is_a?(CORE::StemElement) ? node.stem_type.to_s.downcase : node.language.to_s.downcase
        text = node.content.to_s
        if text.empty? && node.is_a?(CORE::StemBlock) && !Array(node.lines).empty?
          text = Array(node.lines).join("\n")
        end
        if label == "mathml" || MARKUP_MATH.match?(text)
          return C::Inline::StemInlineElement.new(
            block: block, stem_type: "MathML", math: [stem_math_model(text)],
          )
        end

        stem_type, notation = MATH_NOTATIONS[label]
        unsupported(node, path, "math notation #{label.inspect}") unless notation

        # Formulas repeat across a standard (roughly half of the PDF
        # Reference's inline stems are repeats); the Plurimath parse and
        # MathML conversion depend only on the notation, block flag and
        # text, so a repeated formula reuses the converted MathML string
        # and the cleaned model built from it.
        key = [notation, block, text]
        fragment = (@stem_mathml ||= {})[key]
        unless fragment
          if notation == "asciimath" && keep_asciimath?
            begin
              ::Plurimath::Math.parse(text, notation)
            rescue ::Plurimath::Math::ParseError
              unsupported(node, path, "#{stem_type} math Plurimath cannot read")
            end
            return C::Inline::StemInlineElement.new(block: block,
                                                    stem_type: stem_type,
                                                    text: [text])
          end
          fragment = StemMathCache.fetch(key) do
            parsed = begin
              ::Plurimath::Math.parse(text, notation)
            rescue ::Plurimath::Math::ParseError
              unsupported(node, path, "#{stem_type} math Plurimath cannot read")
            end
            mathml_fragment(parsed, block, notation, text)
          end
          @stem_mathml[key] = fragment
        end

        element = C::Inline::StemInlineElement.new(block: block,
                                                   stem_type: "MathML")
        element.math = [stem_math_model(fragment)]
        if notation == "asciimath"
          element.asciimath = [
            C::Inline::AsciimathElement.new(text: text.delete("&")),
          ]
        else
          element.latexmath = [
            C::TextElements::LatexmathElement.new(value: text),
          ]
        end
        element
      end

      # Repeated stems share the parsed, cleaned MathML model; cleanup is
      # deterministic and idempotent within the document (UnitsML extraction
      # keys by id), and later stages work from the serialized XML.
      def stem_math_model(mathml)
        (@stem_models ||= {})[mathml] ||= math_model(mathml)
      end

      def keep_asciimath?
        @keep_asciimath
      end

      # The MathML of a stem expression as the legacy math cleanup stores
      # it: the display attribute is dropped, the displaystyle kept in an
      # <mstyle> wrapper around the content (the MathML 3 shape the
      # published documents carry).
      def mathml_fragment(parsed, block, notation, text)
        if notation == "asciimath" && NUMERIC_MATH.match?(text)
          return %(<math xmlns="http://www.w3.org/1998/Math/MathML" displaystyle="false"><mn>#{text}</mn></math>)
        end

        options = { display_style: block == "true" }
        if notation == "asciimath" && text.include?("unitsml")
          options[:unitsml] = { xml: true, multiplier: :space }
        end
        parsed.to_mathml(**options)
          .gsub(/ xml="http:\/\/www\.w3\.org\/XML\/1998\/namespace"/, "")
          .gsub(/ display="block"/, "")
          .gsub("<mo>&</mo>", "<mo/>")
          .gsub(/&(?!(?:amp|lt|gt|quot|apos|#\d+|#x\h+);)/, "&amp;")
          .sub(/\A<\?[^>]+\?>/, "")
      end

      def math_model(mathml)
        ensure_math_cleanup_ready!
        # The cleaned MathML model depends only on the MathML string;
        # repeated formulas reuse it instead of parsing and cleaning the
        # same XML for every occurrence. Mml::V3 declares the :mml_v3
        # register; direct from_xml without it resolves types through the
        # default register and is ~16x slower.
        (@math_models ||= {})[mathml] ||= begin
          model = C::Inline::SemanticMathElement.from_xml(
            mathml, register: :mml_v3,
          )
          model.display = nil
          cleanup_math_model(model)
        end
      end

      # Footnote numbering of the legacy footnote cleanup: footnotes inside a
      # table or figure are lettered per table/figure (duplicate content
      # shares the reference), all others numbered in document order.
      def footnote_reference(fn)
        signature = footnote_signature(fn)
        seen = (@footnote_seen ||= {})[@footnote_scope || :document] ||= {}
        if @footnote_scope
          seen[signature] ||= (seen.size + "a".ord).chr
        else
          seen[signature] ||= (seen.size + 1).to_s
        end
      end

      def footnote_signature(fn)
        parts = Array(fn.p)
        text = ::Metanorma::Document::PlainText.call(parts)
        return text unless text.empty?

        targets = []
        footnote_targets(parts, targets)
        targets.join("\u001f")
      end

      def footnote_targets(node, out, seen = {}.compare_by_identity)
        return if node.nil? || seen[node]

        seen[node] = true
        if node.is_a?(Array)
          node.each { |child| footnote_targets(child, out, seen) }
          return
        end
        return unless node.is_a?(Lutaml::Model::Serializable)

        if node.class.attributes.key?(:target)
          target = node.target.to_s
          out << target unless target.empty?
        end
        WalkableAttributes.names(node.class).each do |name|

          value = node.public_send(name)
          footnote_targets(value, out, seen) if
            value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
        end
      end

      def with_footnote_scope(scope)
        previous = @footnote_scope
        @footnote_scope = scope
        yield
      ensure
        @footnote_scope = previous
      end

      # Number the document-level footnotes in serialization order: the
      # legacy cleanup assigns references over the assembled document, while
      # blocks are built in flavor assembly order (a preface assembled after
      # the body would otherwise number its footnotes last). Footnotes
      # scoped to a table or figure keep their lettered references.
      def renumber_footnotes(root)
        return root unless @footnote_seen

        numbers = {}
        counter = 0
        walk_serialized(root) do |node|
          next unless node.is_a?(C::Inline::FnElement)

          reference = node.reference.to_s
          next unless reference.match?(/\A\d+\z/)

          signature = footnote_signature(node)
          numbers[signature] ||= (counter += 1)
          node.reference = numbers[signature].to_s
        end
        root
      end

      def walk_serialized(node, seen = {}.compare_by_identity, &block)
        return if node.nil? || seen[node]
        if node.is_a?(Array)
          node.each { |child| walk_serialized(child, seen, &block) }
          return
        end
        return unless node.is_a?(Lutaml::Model::Serializable)
        return if node.class.name.to_s.start_with?("Mml::")

        seen[node] = true
        yield node
        plan = serialized_plan(node.class)
        return if plan[:leaf]

        unless plan[:element_order]
          plan[:child_attrs].each do |attr, _definition, collection|
            value = node.public_send(attr)
            if collection
              if value.is_a?(Array)
                value.each do |child|
                  next unless child.is_a?(Lutaml::Model::Serializable) ||
                    child.is_a?(Array)

                  walk_serialized(child, seen, &block)
                end
              elsif !value.nil?
                Array(value).each do |child|
                  next unless child.is_a?(Lutaml::Model::Serializable) ||
                    child.is_a?(Array)

                  walk_serialized(child, seen, &block)
                end
              end
            elsif value.is_a?(Lutaml::Model::Serializable) ||
                value.is_a?(Array)
              walk_serialized(value, seen, &block)
            end
          end
          return
        end

        serialized_children(node, plan).each do |child|
          walk_serialized(child, seen, &block)
        end
      end

      # Per-class serialisation plan: XML mapping rules, the rule lookup by
      # element name, the unique mapped attributes (in rule order) and the
      # remaining model attributes (in declaration order) appended after
      # them. Built once per class: the footnote numbering walk asks every
      # node for its serialized children.
      def serialized_plan(klass)
        @serialized_plans ||= {}
        @serialized_plans[klass] ||= begin
          rules = begin
            klass.mappings_for(:xml).elements
          rescue StandardError
            []
          end
          attributes = klass.attributes
          by_name = {}
          by_name_attr = {}
          rule_attrs = []
          child_attrs = []
          seen = {}
          rules.each do |rule|
            name = rule.name.to_s
            by_name[name] ||= rule
            attr = rule.to
            next unless attr && attributes.key?(attr)
            next if SKIPPED_SERIALIZED_ATTRIBUTES.include?(attr)

            by_name_attr[name] ||= [attr, attributes[attr]]
            next if seen[attr]

            seen[attr] = true
            rule_attrs << [attr, attributes[attr]]
          end
          extra_attrs = []
          attributes.each_key do |attr|
            next if seen[attr]
            next if SKIPPED_SERIALIZED_ATTRIBUTES.include?(attr)

            extra_attrs << [attr, attributes[attr]]
          end
          (rule_attrs + extra_attrs).each do |attr, definition|
            next unless WalkableAttributes.walkable?(definition)

            child_attrs << [attr, definition, definition.collection?]
          end
          leaf = child_attrs.empty?
          {
            rules: rules,
            by_name: by_name,
            by_name_attr: by_name_attr,
            rule_attrs: rule_attrs,
            extra_attrs: extra_attrs,
            child_attrs: child_attrs.freeze,
            element_order: attributes.key?(:element_order),
            attributes: attributes,
            leaf: leaf,
          }.freeze
        end
      end

      SKIPPED_SERIALIZED_ATTRIBUTES = %i[element_order metadata_entries
                                         element_attributes edges].freeze
      private_constant :SKIPPED_SERIALIZED_ATTRIBUTES

      def serialized_children(node, plan = serialized_plan(node.class))
        if plan[:element_order]
          order = node.element_order
          order = [order] unless order.nil? || order.is_a?(Array)
          if order.is_a?(Array) && !order.empty?
            values = children_from_order(node, plan, order)
            return values if values
          end
        end

        children_from_rules(node, plan)
      end

      def children_from_rules(node, plan)
        values = []
        plan[:child_attrs].each do |attr, _definition, collection|
          value = node.public_send(attr)
          if collection
            values.concat(Array(value))
          elsif value.is_a?(Lutaml::Model::Serializable) ||
              value.is_a?(Array)
            values << value
          end
        end
        values
      end

      # Children in serialization order, or nil when element_order does not
      # cover every child attribute (the caller then reads the declaration
      # order): counts the matches in the same pass that collects them.
      def children_from_order(node, plan, order)
        by_name_attr = plan[:by_name_attr]
        values = []
        consumed = {}
        entries = 0
        order.each do |entry|
          next unless entry.respond_to?(:element?) && entry.element?

          pair = by_name_attr[entry.name.to_s]
          next unless pair

          entries += 1
          attr = pair[0]
          definition = pair[1]
          value = node.public_send(attr)
          if definition&.collection?
            items = Array(value)
            index = consumed[attr] || 0
            values << items[index] if index < items.size
            consumed[attr] = index + 1
          else
            next if (consumed[attr] || 0).positive?

            consumed[attr] = 1
            values << value
          end
        end
        return nil if entries.zero?

        total = 0
        plan[:rule_attrs].each do |attr, definition|
          value = node.public_send(attr)
          if definition&.collection?
            items = Array(value)
            items.each do |item|
              total += 1 if item.is_a?(Lutaml::Model::Serializable) ||
                item.is_a?(Array)
            end
            index = consumed[attr] || 0
            values.concat(items[index..]) if index < items.length
          else
            total += 1 if value.is_a?(Lutaml::Model::Serializable) ||
              value.is_a?(Array)
            values << value if (consumed[attr] || 0).zero?
          end
        end
        entries >= total ? values : nil
      end

      def paragraph(node, path, authored: true, children: nil)
        p = block_identity(
          C::Paragraphs::ParagraphBlock.new,
          authored ? node : nil, path
        )
        apply_paragraph_attributes(p, node)
        with_smartquotes_state do
          inline_content(p, node, path, children: children)
        end
        p
      end

      # The typed CoreModel block attribute list carried by Ceradoc on a
      # paragraph: alignment, class and type attributes the document model
      # maps onto the paragraph element.
      def apply_paragraph_attributes(paragraph, node)
        align = node.attr("align")
        paragraph.alignment = align unless align.to_s.empty?
        klass = node.attr("class")
        paragraph.class_attr = klass unless klass.to_s.empty?
        type = node.attr("type").to_s
        type = "noindent" if type.empty? && node.attr("role").to_s == "noindent"
        paragraph.type_attr = type unless type.empty?
      end

      # A source attribute reference (the AsciiDoc {name} syntax)
      # substitutes the document attribute it names. An undefined attribute
      # is left as written (Asciidoctor's default attribute-missing: skip).
      # The value enters the text before the typographic substitutions, as
      # in AsciiDoc.
      def attribute_reference(node)
        name = node.target.to_s
        unless @node&.attr?(name)
          return BUILTIN_ATTRIBUTES[name] if BUILTIN_ATTRIBUTES.key?(name)

          return node.content.to_s
        end

        Source::AsciiDoc.replacements(@node.attr(name).to_s)
      end

      # A bibliography entry's anchor is a target cross-references cite; the
      # cleanup resolves those into bibliographic references.
      def track_refid(anchor)
        @converter&.track_refid(anchor.to_s)
      end

      def bibliography(node, path)
        section = S::StandardReferencesSection.new(id: id(node, path),
                                                   normative: false)
        title = title_text(node.title) if node.title
        unless title.nil? || title.empty?
          section.title = C::Inline::TitleWithAnnotationElement.new(text: [title])
        end
        section.references = Array(node.entries).each_with_index.map do |entry, i|
          track_refid(entry.anchor_name)
          unsupported(entry, path, "bibliographic URL") if entry.url
          item = ::Relaton::Bib::ItemData.new(
            id: entry.anchor_name || id(entry, "#{path}/#{i}"),
            type: "standard",
            docidentifier: (entry.document_id ? [bibliography_identifier(entry.document_id)] : []),
            formattedref: (entry.ref_text ? ::Relaton::Bib::Formattedref.new(content: entry.ref_text.to_s) : nil),
          )
          # The reference item carries the document-level anchor and the
          # presentation accessors the ReferenceItem serializer maps.
          item.extend(ReferenceAnchor)
          anchor = entry.anchor_name.to_s
          unless anchor.empty?
            item.anchor = anchor
            item.id = "_#{Metanorma::Utils.random_uuid}"
          end
          item
        end
        @root.bibliography ||= S::BibliographySection.new
        append(@root.bibliography, "references", section)
      end

      def table(node, path)
        result = C::Tables::TableBlock.new(
          id: "_#{Metanorma::Utils.random_uuid}", width: node.width,
        )
        result.unnumbered = true if unnumbered_option?(node)
        klass = node.attr("class").to_s
        result.class_attr = klass unless klass.empty?
        result.anchor = node.id if node.id && !node.id.to_s.empty?
        name = node.title.to_s if node.title
        unless name.nil? || name.empty?
          result.name = title_name_element(node.title, "#{path}/name")
        end
        unsupported(node, path, "table grid") if node.grid
        columns = TableColumns.parse(node.cols)
        if columns.size > 1 && explicit_column_widths?(node.cols)
          result.colgroup = C::Tables::ColGroupElement.new(col: columns.map do |column|
            C::Tables::ColElement.new(
              width: TableColumns.width_string(column.percentage),
            )
          end)
        end
        body = C::Tables::TableBodySection.new
        head = nil
        foot = nil
        with_footnote_scope(Object.new) do
          Array(node.rows).each_with_index do |row, i|
            row_style = row.attr("tr-style").to_s
            tr = C::Tables::TextTableRow.new(
              id: "_#{Metanorma::Utils.random_uuid}",
              style: (row_style.empty? ? nil : row_style),
            )
            row_cells = Array(row.cells)
            row_header = row.header
            row_footer = row.attr("footer").to_s == "true"
            row_cells.each_with_index do |cell, j|
              if cell.style && !%w[
                default d asciidoc h
              ].include?(cell.style)
                unsupported(cell, "#{path}/#{i}/#{j}",
                            "table cell style")
              end
              header = cell.header || row_header || cell.style == "h"
              klass = header ? C::Tables::HeaderTableCell : C::Tables::TextTableCell
              cell_style = cell.attr("td-style").to_s
              td = klass.new(id: "_#{Metanorma::Utils.random_uuid}", colspan: cell.colspan,
                             rowspan: cell.rowspan,
                             align: cell.alignment || "left",
                             valign: cell.vertical_alignment || "top",
                             style: (cell_style.empty? ? nil : cell_style))
              table_cell_content(td, cell, "#{path}/#{i}/#{j}")
              append(tr, header ? "th" : "td", td)
            end
            if row_header
              head ||= C::Tables::TableHeadSection.new
              append(head, "tr", tr)
            elsif row_footer
              foot ||= C::Tables::TableFootSection.new
              append(foot, "tr", tr)
            else
              append(body, "tr", tr)
            end
          end
        end
        result.thead = head if head
        result.tbody = body unless Array(body.tr).empty?
        result.tfoot = foot if foot
        result
      end

      # A block's `%unnumbered` style option or `unnumbered=true` named
      # attribute.
      def unnumbered_option?(node)
        node.attr("unnumbered").to_s == "true" ||
          Array(node.element_attributes).any? do |attribute|
            next true if attribute.name.to_s == "unnumbered" &&
              attribute.value.to_s == "true"

            value = attribute.value.to_s
            tokens = value.split(/[,\s]+/)
            tokens.any? { |token| token.split("%").include?("unnumbered") } ||
              (attribute.name.to_s == "options" &&
                tokens.include?("unnumbered"))
          end
      end

      # A table cell's content: inline runs form a paragraph; blocks (an
      # AsciiDoc cell) are attached as blocks. An AsciiDoc-style cell
      # (`a|`) wraps its inline content in a paragraph, as the legacy
      # parser does; other cell styles keep their inline runs direct.
      # The cell model class carries the header role, so a flavor builder
      # overriding this hook with the three positional parameters (as the
      # plateau builder does) keeps the same contract and can forward to
      # +super+.
      def table_cell_content(cell_model, cell, path, header: nil)
        header = cell_model.is_a?(C::Tables::HeaderTableCell) if header.nil?
        children = split_trailing_cell_break(
          table_cell_children(cell, inline_only: header),
        )
        if header && children.all? { |child| inline_child?(child) }
          with_smartquotes_state do
            inline_content(cell_model, cell, path, children: children)
          end
          return
        end
        blocks = children.reject { |child| inline_child?(child) }
        if blocks.empty?
          if cell.style == "asciidoc" && !children.empty?
            append(cell_model, "p",
                   paragraph(cell, "#{path}/p", authored: false,
                                                children: children))
          else
            with_smartquotes_state do
              inline_content(cell_model, cell, path, children: children)
            end
          end
          return
        end
        run = []
        children.each_with_index do |child, index|
          if inline_child?(child)
            run << child
          else
            unless blank_inline_run?(run)
              append(cell_model, "p",
                     paragraph(cell, "#{path}/p#{index}", authored: false,
                                                          children: run))
            end
            run = []
            block(cell_model, child, "#{path}/#{index}")
          end
        end
        return if blank_inline_run?(run)

        if trailing_cell_footnotes?(run) &&
            (target = trailing_cell_list_paragraph(cell_model))
          run.each_with_index do |child, index|
            inline(target, child, "#{path}/p/fn#{index}")
          end
          return
        end

        append(cell_model, "p",
               paragraph(cell, "#{path}/p", authored: false, children: run))
      end

      def trailing_cell_footnotes?(run)
        !run.empty? &&
          run.all? { |child| child.is_a?(CORE::FootnoteElement) }
      end

      # A footnote on the line after a list inside a table cell belongs to
      # the last list item's paragraph (legacy Asciidoctor), not to a
      # sibling paragraph after the list.
      def trailing_cell_list_paragraph(cell_model)
        last = ordered_elements(cell_model).last
        return nil unless last && %w[ul ol].include?(last[0])

        last_list_paragraph(last[1])
      end

      def last_list_paragraph(list)
        item = Array(list.listitem).last or return nil
        elements = ordered_elements(item)
        nested = elements.last
        if nested && %w[ul ol].include?(nested[0])
          return last_list_paragraph(nested[1])
        end

        paragraph = elements.reverse.find do |tag, _value|
          tag == "p"
        end&.last
        paragraph if paragraph.is_a?(C::Paragraphs::ParagraphBlock)
      end

      # Whether an inline run holds only whitespace, as the separators the
      # cell parser places between block children do: such a run is not a
      # paragraph of its own.
      def blank_inline_run?(run)
        run.all? do |child|
          child.is_a?(CORE::TextContent) && child.text.to_s.strip.empty?
        end
      end

      # A ` +` at the end of a table cell (the next cell delimiter on the
      # same line) is a hard line break in AsciiDoc; the CoreModel keeps it
      # as literal text because no line follows it. Split it into the hard
      # line break element the legacy parser emits.
      def split_trailing_cell_break(children)
        last = children.last
        return children unless last.is_a?(CORE::TextContent)

        text = last.text.to_s
        match = /\A(.*?)[ \t]\+[ \t]*\z/m.match(text)
        return children unless match

        updated = children[0...-1]
        prefix = match[1]
        unless prefix.empty?
          node = CORE::TextContent.new(text: prefix)
          node.source_line = last.source_line if last.source_line
          updated << node
        end
        updated << CORE::HardLineBreakElement.new
        updated
      end

      # An AsciiDoc-style cell body that arrives as one multi-line text run
      # (the source front end keeps `a|` cell bodies flat) is parsed into
      # the cell's typed blocks, as the legacy front end does.
      def table_cell_children(cell, inline_only: false)
        children = Array(cell.children)
        if cell.style.to_s == "asciidoc"
          return children if children.any? { |child| !inline_child?(child) }
          if !children.empty? && children.all? { |child| inline_child?(child) } &&
              children.any? { |child| !child.is_a?(CORE::TextContent) }
            result = children.flat_map do |child|
              if child.is_a?(CORE::TextContent) &&
                  !child.text.to_s.empty?
                text = child.text.to_s
                if cell_markup_text?(text)
                  inline = parse_table_cell_inline(text)
                  inline.empty? ? [child] : inline
                else
                  converted =
                    Source::AsciiDoc.replacements(text)
                  if converted == text
                    [child]
                  else
                    node = CORE::TextContent.new(text: converted)
                    node.source_line = child.source_line if child.source_line
                    [node]
                  end
                end
              else
                [child]
              end
            end
            return normalize_cell_footnotes(result)
          end
          text = table_cell_text(cell, children)
          return children if text.nil? || text.empty?

          text = table_cell_inline_source(text)
          if inline_only
            blocks = parse_table_cell_blocks(text)
            if blocks.any? { |block| !block.is_a?(CORE::ParagraphBlock) }
              return blocks
            end

            inline = inline_cell_children(blocks)
            return inline.empty? ? children : inline
          end
          blocks = parse_table_cell_blocks(text)
          return blocks.empty? ? children : blocks
        end
        if children.empty?
          text = cell.content.to_s
          return children if text.empty? || !cell_markup_text?(text)

          inline = parse_table_cell_inline(text)
          return inline.empty? ? children : inline
        end
        if children.size == 1 && children.first.is_a?(CORE::TextContent)
          text = children.first.text.to_s
          return children unless cell_markup_text?(text)

          inline = parse_table_cell_inline(text)
          return inline.empty? ? children : inline
        end
        children.flat_map do |child|
          if child.is_a?(CORE::TextContent) &&
              cell_markup_text?(child.text.to_s)
            inline = parse_table_cell_inline(child.text.to_s)
            inline.empty? ? [child] : inline
          else
            [child]
          end
        end
      end

      def cell_markup_text?(text)
        text.include?("\n") ||
          text.match?(/[*_`]/) ||
          text.include?("footnote:[") ||
          text.include?("identifier:[") ||
          text.include?("<<") ||
          text.match?(/\[[^\]]+\]#/) ||
          text.match?(/\A\s*image::[^\[]+\[/) ||
          text.match?(/\A\s*(?:NOTE|TIP|WARNING|CAUTION|IMPORTANT):/)
      end

      def table_cell_text(cell, children)
        if children.size == 1 &&
            children.first.is_a?(CORE::TextContent)
          children.first.text.to_s
        else
          content = cell.content.to_s
          content.empty? ? nil : content
        end
      end

      def parse_table_cell_blocks(text)
        source = text.to_s
        parsed = if inline_source?(source)
                   ::Metanorma::Document::Builder::Source.parse_inline(source)
                 else
                   ::Metanorma::Document::Builder::Source.parse(
                     protect_inline_equals(source), format: :asciidoc,
                   )
                 end
        Array(parsed.children).reject do |child|
          child.is_a?(CORE::CommentBlock) ||
            child.is_a?(CORE::CommentLine)
        end
      end

      # A cell text fragment can begin mid-inline with `=` (`_U_=500 V`),
      # where the source front end splits the run at the mark inside it:
      # AsciiDoc reads a leading `=` as a section title marker, but a
      # heading marker takes whitespace after it. Escape the `=` of a line
      # like `=500` so the fragment stays a paragraph.
      def protect_inline_equals(text)
        text.gsub(/^=(?=[^\s=])/, "\\\\=")
      end

      def normalize_cell_footnotes(children)
        children.map do |child|
          if child.is_a?(CORE::FootnoteElement)
            existing = Array(child.children)
            raw_text = existing.empty? || existing.all? do |node|
              node.is_a?(CORE::TextContent)
            end
            if raw_text
              content = child.content.to_s
              if content.end_with?("]") &&
                  content.count("[") < content.count("]")
                content = content[0...-1]
              end
              unless content.empty?
                parsed = parse_table_cell_inline(content)
                unless parsed.empty?
                  child.content = content
                  child.children = parsed
                end
              end
            end
          end
          child
        end
      end

      # Legacy AsciiDoc reads a cell line of `**` + a run of `*` + `**` as
      # unconstrained bold around those asterisks (`*****` is a bold `*`),
      # as `**{{ value }}**` expands to when the value is an asterisk.
      # Ceradoc's inline parser leaves the run as plain text and its block
      # parser reads a leading four-asterisk run as a sidebar delimiter, so
      # the inner run is written as numeric character references before the
      # cell text is parsed; the inline parser resolves them to the same
      # literal asterisks.
      BOLD_ASTERISK_RUN = /\A(\*{2})(\*+)\1\z/.freeze

      def parse_table_cell_inline(text)
        inline_cell_children(
          parse_table_cell_blocks(table_cell_inline_source(text)),
        )
      end

      def inline_cell_children(blocks)
        result = []
        blocks.each do |block|
          unless block.is_a?(CORE::ParagraphBlock)
            result << CORE::TextContent.new(text: " ") unless result.empty?
            result << block
            next
          end
          result << CORE::TextContent.new(text: " ") unless result.empty?
          children = Array(block.children)
          if children.empty?
            result << CORE::TextContent.new(text: block.content.to_s)
          else
            result.concat(children)
          end
        end
        result
      end

      def table_cell_inline_source(text)
        match = BOLD_ASTERISK_RUN.match(text.to_s)
        return text unless match

        "#{match[1]}#{'&#42;' * match[2].length}#{match[1]}"
      end
    end
  end
end
