# frozen_string_literal: true

require "liquid"
require "json"
require_relative "../../isodoc-i18n"
require_relative "template_resolver"

module Metanorma
  module Html
    module Renderers
      autoload :InlineRenderer, "metanorma/html/renderers/inline_renderer"
      autoload :BlockRenderer, "metanorma/html/renderers/block_renderer"
      autoload :SectionRenderer, "metanorma/html/renderers/section_renderer"
      autoload :PubidRenderer, "metanorma/html/renderers/pubid_renderer"
      autoload :ElementOrderTraversal,
               "metanorma/html/renderers/element_order_traversal"
      autoload :SemanticRenderer,
               "metanorma/html/renderers/semantic_renderer"
    end

    class BaseRenderer
      include Concerns::MetadataExtraction
      include Concerns::PresentationValidation
      include Concerns::PublisherLogos
      include Concerns::SvgProcessing
      include Concerns::TextExtraction
      include Concerns::TocRegistry

      LOGO_DIR = Theme::LOGO_DIR

      SPAN_ROLE_CLASSES = {
        "boldtitle" => "title-text",
        "nonboldtitle" => "subtitle-text",
        "citeapp" => "xref-app",
        "citefig" => "xref-fig",
        "citesec" => "xref-section",
        "citetbl" => "xref-table",
        "fmt-autonum-delim" => "number-delim",
        "fmt-caption-label" => "caption-label",
        "fmt-caption-delim" => "caption-delim",
        "fmt-element-name" => "element-label",
        "fmt-comma" => "comma",
        "fmt-conn" => "connector",
        "fmt-label-delim" => "label-delim",
        "fmt-obligation" => "obligation-text",
        "fmt-xref-container" => "xref-container",
        "fmt-xref-label" => "xref-label",
        "std_publisher" => "ref-publisher",
        "stdpublisher" => "ref-publisher-name",
        "stddocNumber" => "ref-doc-number",
        "stddocTitle" => "ref-title",
        "stddocPartNumber" => "ref-part-number",
        "stdyear" => "ref-year",
        "date" => "date",
        "smallcap" => "small-caps",
      }.freeze

      METANORMA_LOGO = "metanorma-logo.svg"

      class << self
        EMPTY_REGISTRY = {}.freeze

        def render_registry
          if Ractor.current == Ractor.main
            @render_registry ||= {}
          else
            @ractor_render_registry || EMPTY_REGISTRY
          end
        end

        def register_render(type_class, method_name)
          resolved = resolve_type(type_class)
          render_registry[resolved] = method_name if resolved
          publish_ractor_registries! if Ractor.current == Ractor.main
        end

        def inline_registry
          if Ractor.current == Ractor.main
            @inline_registry ||= {}
          else
            @ractor_inline_registry || EMPTY_REGISTRY
          end
        end

        def register_inline_render(type_class, method_name)
          resolved = resolve_type(type_class)
          inline_registry[resolved] = method_name if resolved
          publish_ractor_registries! if Ractor.current == Ractor.main
        end

        def publish_ractor_registries!
          @ractor_render_registry =
            Ractor.make_shareable((@render_registry || {}).dup.freeze)
          @ractor_inline_registry =
            Ractor.make_shareable((@inline_registry || {}).dup.freeze)
        rescue Ractor::Error
          nil
        end

        # type_class may be a Class or a String constant name. String form
        # requires the owning flavor gem, then resolves; if the gem is not
        # installed the registration is skipped (that flavor cannot be
        # rendered in this process anyway).
        def resolve_type(type_class)
          return type_class unless type_class.is_a?(String)

          flavor = type_class.split("::")[1].to_s.downcase
          begin
            require "metanorma/#{flavor}/document"
          rescue LoadError
            nil
          end
          Object.const_defined?(type_class) ? Object.const_get(type_class) : nil
        end
      end

      attr_reader :inline_renderer, :block_renderer, :section_renderer,
                  :pubid_renderer, :index_term_collector, :footnote_collector
      # While a table renders: table-scoped <fn>s collect here and lift
      # into the table's visible footnotes row instead of endnote popups.
      attr_accessor :table_fn_context
      # While a figure renders: the footnotes its key defines, as
      # footnote id => <fmt-fn-body>.
      attr_accessor :key_footnotes
      private :inline_renderer, :block_renderer, :section_renderer,
              :pubid_renderer

      def initialize
        reset_document_collections

        @inline_renderer = Renderers::InlineRenderer.new(self)
        @block_renderer = Renderers::BlockRenderer.new(self)
        @section_renderer = Renderers::SectionRenderer.new(self)
        @pubid_renderer = Renderers::PubidRenderer.new(self)
      end

      class RendererContext
        include RendererDelegation

        def initialize(renderer)
          @renderer = renderer
        end

        def render_paragraph(...) = @renderer.render_paragraph(...)
        def render_inline_element(...) = @renderer.render_inline_element(...)
        def render_unordered_list(...) = @renderer.render_unordered_list(...)
        def render_ordered_list(...) = @renderer.render_ordered_list(...)
        def render_definition_list(...) = @renderer.render_definition_list(...)
        def render_sourcecode(...) = @renderer.render_sourcecode(...)
        def render_code_body_html(...) = @renderer.render_code_body_html(...)
        def render_table(...)       = @renderer.render_table(...)
        def render_figure(...)      = @renderer.render_figure(...)
        def render_quote(...)       = @renderer.render_quote(...)
        def render_formula(...)     = @renderer.render_formula(...)
        def render_note(...)        = @renderer.render_note(...)
        def render_key(...)         = @renderer.render_key(...)
        def record_render_warning(...) = @renderer.record_render_warning(...)
        def render_image(...) = @renderer.render_image(...)
        def render_figure_svg(...) = @renderer.render_figure_svg(...)
        def render_stem_content(...) = @renderer.render_stem_content(...)
        def register_figure_entry(...) = @renderer.register_figure_entry(...)
        def render_note_children(...) = @renderer.render_note_children(...)
        def render_simple_children(...) = @renderer.render_simple_children(...)
        def render_admonition_children(...) = @renderer.render_admonition_children(...)
        def render_full_block_children(...) = @renderer.render_full_block_children(...)
        def render_label_paragraph(...) = @renderer.render_label_paragraph(...)
        def fmt_name_text(...) = @renderer.fmt_name_text(...)
        def block_label_html(...) = @renderer.block_label_html(...)
        def footnote_label_text(...) = @renderer.footnote_label_text(...)
        def fn_content_html(...) = @renderer.fn_content_html(...)
        def walk_ordered(...) = @renderer.walk_ordered(...)
        def render(...) = @renderer.render(...)
        def amend_figure_label(figure) = @renderer.amend_figure_label(figure)
        def collapsible_examples? = @renderer.collapsible_examples?
      end

      def amend_figure_label(figure)
        @amend_figure_labels&.dig(figure.object_id)
      end

      def renderer_context
        @renderer_context ||= RendererContext.new(self)
      end

      attr_writer :document, :theme

      def collapsible_examples?
        theme.collapsible_examples
      end

      # The LADL labeling result for this document, when a labeling
      # profile is configured (Metanorma::Html::Labeller or nil).
      attr_accessor :labeller, :link_resolver, :citation_localities

      # The labeller whose numbers replace isodoc's: the configured one,
      # or the flavor's own profile when the flavor prints kaleidl's
      # numbers (Metanorma::Html::LabelProfile). Nil keeps isodoc's.
      attr_accessor :numbering

      # The one answer to "where does a link to this id go?", for every
      # renderer path that writes an internal link: the raw URL (the caller
      # escapes it once), or nil when a site has no page with that id.
      def internal_href(target, locality: nil)
        if link_resolver
          if locality
            link_resolver.href_for(target.to_s, locality: locality)
          else
            link_resolver.href_for(target.to_s)
          end
        else
          "##{target}"
        end
      end

      # The document i18n table rides in the options (i18nyaml, script),
      # where the flavor's compile leg leaves it.
      #
      # site_chrome, breadcrumb and alternates are the publisher site-chrome
      # inputs of a standalone document page: site_chrome (a SiteChrome
      # record or Hash, overriding the theme's site_chrome) is the top bar;
      # breadcrumb ([{label:, href:}]) and alternates ([{lang:, href:,
      # label:, current:}]) are per-document and emitted as a breadcrumb
      # trail, hreflang alternate links and an edition switcher.
      def generate_full_document(document, theme: nil, headless: false,
        labeller_profile: nil, labeller_labels: nil, fonts: nil,
        site_chrome: nil, breadcrumb: nil, alternates: nil,
        site_labels: nil, **opts)
        Metanorma::Html.seed_flavors!
        @document = document
        @theme_override = theme
        @theme = nil
        reset_document_collections
        @site_chrome_override = coerce_site_chrome(site_chrome)
        @breadcrumb_entries =
          coerce_chrome_records(SiteChrome::Crumb, breadcrumb)
        @alternate_entries =
          coerce_chrome_records(SiteChrome::Alternate, alternates)
        validate_presentation_xml!
        @i18n = build_i18n(opts[:i18nyaml], opts[:script])
        apply_site_labels(site_labels)
        @labeller = build_labeller(labeller_profile, labeller_labels)
        @numbering = @labeller || flavor_numbering
        apply_document_fonts(fonts)

        body = render(@document) || ""

        assemble_document(body, headless: headless)
      end

      private

      # The site chrome option and the per-document breadcrumb/alternates
      # records: a model instance passes through, a Hash (or array of
      # Hashes) loads into the matching SiteChrome record.
      def coerce_site_chrome(value)
        case value
        when nil then nil
        when SiteChrome then value
        when Hash then SiteChrome.from_hash(value)
        else
          raise ArgumentError,
                "site_chrome must be a Hash or Metanorma::Html::SiteChrome, " \
                "got #{value.class}"
        end
      end

      def coerce_chrome_records(klass, value)
        items = value.is_a?(Hash) ? [value] : Array(value)
        items.map do |item|
          case item
          when klass then item
          when Hash then klass.from_hash(item)
          else
            raise ArgumentError,
                  "#{klass.name.split('::').last} entries must be Hashes, " \
                  "got #{item.class}"
          end
        end
      end

      # The document's label table: the flavor's i18n overlay over the
      # shared vocabulary (isodoc-i18n, the rhoella-backed engine). It
      # feeds both the harness chrome (document.html.liquid, the cover
      # bands) and the LADL labeller's {key} tokens. Absent an i18nyaml,
      # the shared English/German vocabulary applies.
      def build_i18n(i18nyaml, script)
        IsoDoc::I18n.new(language, script || "Latn",
                         i18nyaml: i18nyaml)
      rescue LoadError, StandardError => e
        record_render_warning("i18n unavailable: #{e.class}: #{e.message}")
        nil
      end

      # The loaded label table, or an empty hash when i18n is
      # unavailable.
      def i18n_labels
        @i18n&.get || {}
      end

      # The site-level label layer (the site-chrome file's `labels:` map)
      # merged over the document's loaded label table: the footer credit
      # and any other chrome string a publisher renames.
      def apply_site_labels(labels)
        return unless labels.is_a?(::Hash) && !labels.empty?

        @i18n&.merge_labels(labels)
      end

      # The flat string vocabulary a LADL profile's {key} tokens resolve
      # against: the i18n table minus nested/non-string entries (punct
      # maps and the like), which the engine cannot interpolate.
      def labeller_vocab(labels)
        return labels if labels && !labels.empty?

        i18n_labels.select { |_, value| value.is_a?(String) }
      end

      # Builds the LADL labeller when a profile is configured. Raises on
      # profile errors: a broken labeling profile is a configuration
      # defect and fails the render loudly.
      def build_labeller(profile_path, labels)
        profile_path.nil? || profile_path.empty? and return nil
        return nil if presentation_fragment?

        flavor = numbering_flavor
        Labeller.new(profile_path, labels: labeller_vocab(labels),
                                   root: @document,
                                   running_paragraphs: LabelProfile.running_paragraphs?(flavor),
                                   boxes: LabelProfile.boxes?(flavor))
      end

      # The flavor's own numbering profile, when the flavor prints
      # kaleidl's numbers. The profile's {key} tokens resolve against
      # the document's i18n table, so the printed label texts ("Abb.",
      # "Anhang") are the flavor's own. A profile or projection failure
      # keeps isodoc's numbers and records a warning: the document
      # still renders.
      def flavor_numbering
        flavor = numbering_flavor
        return nil unless flavor && LabelProfile.kaleidl?(flavor)
        return nil if presentation_fragment?

        path = LabelProfile.path_for(flavor) or return nil
        Labeller.new(path, labels: labeller_vocab(nil), root: @document,
                           sourcecode_figures: LabelProfile.sourcecode_figures?(flavor),
                           figures_in_blocks: LabelProfile.figures_in_blocks?(flavor),
                           units_notes: LabelProfile.units_notes?(flavor),
                           running_paragraphs: LabelProfile.running_paragraphs?(flavor),
                           boxes: LabelProfile.boxes?(flavor))
      rescue StandardError => e
        record_render_warning("kaleidl numbering skipped: #{e.class}: #{e.message}")
        nil
      end

      # A section-split page is a slice of a larger document's presentation
      # XML: the collection cross-reference preprocessor restamps the root
      # type with its internal key (not "presentation"), and the page keeps
      # the whole document's isodoc autonums. The LADL profile numbers the
      # fragment alone and would restart at 1, so a fragment keeps isodoc's
      # numbers.
      def presentation_fragment?
        return false unless defined?(@document) && @document

        type = safe_attr(@document, :type).to_s
        !type.empty? && type != "presentation"
      end

      public

      # The kaleidl number for the element with this id or anchor, or
      # nil to keep isodoc's.
      def kaleidl_number(source)
        numbering&.number_for_id(source)
      end

      # isodoc writes every number it assigns inside
      # <semx element="autonum" source="ID">: in titles, captions,
      # notes, examples, terms, cross-references and the contents list
      # alike. With kaleidl numbering on, the number there is kaleidl's.
      def kaleidl_autonum(node)
        return nil unless numbering
        return nil unless node.is_a?(Metanorma::Document::Components::Inline::SemxElement)
        return nil unless node.element_attr == "autonum"
        return nil if numbering.written_as_text?(node.source)

        kaleidl_number(node.source)
      end

      # An element's own number: kaleidl's when numbering is on, else
      # the presentation XML's autonum attribute.
      def element_autonum(element)
        id = safe_attr(element, :id)
        anchor = safe_attr(element, :anchor)
        number = kaleidl_number(id) || kaleidl_number(anchor) if numbering
        number || safe_attr(element, :autonum)
      end

      # Prefixes the LADL label onto an unnumbered title or caption.
      # No-op when no labeller is configured or the text already starts
      # with the label (presentation XML carries baked numbering).
      def prefix_labeller_label(element, text, separator: " ")
        return text unless labeller

        label = labeller.local_for(element) or return text
        text.start_with?(label) ? text : "#{label}#{separator}#{text}"
      end

      def reset_document_collections
        @toc_entries = []
        @figure_entries = []
        @table_entries = []
        @index_term_collector = Component::IndexTermCollector.new
        @footnote_collector = Component::FootnoteCollector.new
        @front_matter_routing = false
        @colophon_rendered = false
        @table_footnote_sequence = 0
        @current_section_id = nil
        @current_section_number = nil
        @chrome_labels = nil
        @site_chrome_override = nil
        @breadcrumb_entries = nil
        @alternate_entries = nil
      end

      def next_table_footnote_scope
        @table_footnote_sequence = (@table_footnote_sequence || 0) + 1
        "table-#{@table_footnote_sequence}"
      end

      # Renders only the document body content (no html/head/styles
      # assembly) — for embedding classic-rendered content into a host page.
      def generate_body(document, theme: nil, site_labels: nil, **opts)
        Metanorma::Html.seed_flavors!
        @document = document
        @theme_override = theme
        @theme = nil
        reset_document_collections
        validate_presentation_xml!
        @i18n = build_i18n(opts[:i18nyaml], opts[:script])
        apply_site_labels(site_labels)
        @numbering = @labeller || flavor_numbering
        render(@document) || ""
      end

      # --- Flavor configuration hooks ---

      def theme
        @theme ||= resolve_theme
      end

      def resolve_theme
        return load_theme_override(@theme_override) if @theme_override

        flavor = flavor_name
        flavor ? Theme.load(flavor) : Theme.new
      end

      # The document's own font declarations (the header attributes the
      # compile passes as `body`/`header`/`monospace`) override the
      # theme's font variables: a document that names its fonts gets
      # them, whatever the theme's stacks are. A bare font name is
      # quoted as the legacy converter quoted it; a value that already
      # carries quotes or a stack (commas) passes through as written.
      def apply_document_fonts(fonts)
        return unless fonts.is_a?(Hash)

        { font_body: fonts[:body], font_sans: fonts[:header],
          font_mono: fonts[:monospace] }.each do |attr, value|
          next if value.nil? || value.to_s.empty?

          theme.public_send("#{attr}=", document_font_value(value.to_s))
        end
      end

      def document_font_value(value)
        value.match?(/[",]/) ? value : %("#{value}")
      end

      # A theme override given to Generator.generate: a Theme instance,
      # a path to a theme directory (theme.yaml with assets/, templates/
      # and custom.css alongside), or a path to a bare theme.yaml file.
      # This is how an organization customizes the output without
      # changing any code.
      def load_theme_override(override)
        return override if override.is_a?(Theme)

        if File.directory?(override)
          Theme.from_theme_dir(override)
        else
          Theme.from_file(override)
        end
      end

      def flavor_name
        return nil unless defined?(@document) && @document

        Metanorma::Core::Flavors.flavor_for(@document)&.name
      end

      # Flavors that ride another flavor's model (plateau rides JIS) cannot
      # be told apart by the flavor table, which then names the most
      # recently registered one for every document of that model. The
      # numbering profile follows the flavor the document declares, when
      # that flavor shares the resolved flavor's model. A taste document
      # declares its base flavor, so the resolved taste keeps its own
      # profile when it prints kaleidl's numbers.
      def numbering_flavor
        return flavor_name unless defined?(@document) && @document.respond_to?(:flavor)

        declared = @document.flavor.to_s
        resolved = Metanorma::Core::Flavors.flavor_for(@document)
        return flavor_name if declared.empty? || resolved.nil? || declared == resolved.name.to_s
        return resolved.name if kaleidl_taste_of?(resolved, declared)

        flavor = Metanorma::Core::Flavors.find(declared.to_sym)
        flavor && flavor.model_root_class == resolved.model_root_class ? flavor.name : flavor_name
      end

      def kaleidl_taste_of?(entry, base)
        entry.base_flavor.to_s == base && LabelProfile.kaleidl?(entry.name)
      end

      # Pubid module for the current document's flavor, or nil if the
      # flavor has no Pubid support. Queries the shared FlavorRegistry.
      def pubid_module
        return nil unless defined?(@document) && @document

        Metanorma::Core::Flavors.flavor_for(@document)&.pubid_module_const
      end

      def flavor_publishers(_doc_id)
        theme.publishers
      end

      def flavor_publisher_name
        theme.publisher_name
      end

      def flavor_font_url
        theme.font_url
      end

      # --- Document Assembly ---

      # Flavor renderers supply gem-owned Liquid directories, most-specific
      # first. A taste can prepend its directory to super without registration
      # or changing the theme. Organization theme templates retain priority.
      def template_directories
        []
      end

      # One resolver per search path: it remembers where each template was
      # found, so a render does not hit the filesystem for every element.
      def template_resolver
        directories = [*theme.theme_template_directories, *template_directories,
                       TEMPLATES_ROOT]
        unless @template_resolver_directories == directories
          @template_resolver_directories = directories
          @template_resolver = TemplateResolver.new(directories)
        end
        @template_resolver
      end

      def render_liquid(template_name, assigns)
        resolver = template_resolver
        template_path = resolver.resolve(template_name)
        template = cached_template(template_path)
        assigns = assigns.transform_keys(&:to_s) if assigns.is_a?(Hash)
        context = Liquid::Context.build(
          environments: assigns,
          registers: { file_system: resolver },
        )
        template.render(context)
      end

      # Parsed Liquid template cache, per Ractor (the Context memo).
      def cached_template(template_path)
        context = Metanorma::Context.current
        cache = context.fetch(:metanorma_html_template_cache) { {} }
        cache[template_path] ||
          context.synchronize(:metanorma_html_template_cache) do
            cache[template_path] ||= Liquid::Template.parse(
              File.read(template_path),
            )
          end
      end

      # Publisher site chrome. A site build mixes Html::SitePage into the
      # renderer: that module supplies the site top bar from the site
      # configuration, the right-hand "on this page" rail and puts the site
      # navigation in the sidebar. A single-document render gets its site
      # chrome from the Generator inputs (site_chrome, breadcrumb,
      # alternates) and the theme's site_chrome record.
      def sidebar_toc_html
        build_toc_html(@toc_entries)
      end

      def site_topbar_html
        config = site_chrome_config
        brand = config&.brand
        nav = Array(config&.nav)
        return nil if brand.nil? && nav.empty?

        render_liquid("_site_topbar.html.liquid", {
                        "brand_name" => brand&.name,
                        "brand_logo" => brand&.logo,
                        "brand_href" => brand&.href.to_s,
                        "nav" => nav.map do |link|
                          { "label" => link.label, "href" => link.href }
                        end,
                        "nav_label" => chrome_string("site_navigation", "Site"),
                      })
      end

      def site_breadcrumb_html
        crumbs = Array(@breadcrumb_entries)
        return nil if crumbs.empty?

        render_liquid("_site_breadcrumb.html.liquid", {
                        "label" => chrome_string("breadcrumb", "Breadcrumb"),
                        "crumbs" => crumbs.map do |crumb|
                          { "label" => crumb.label.to_s,
                            "href" => crumb.href.to_s }
                        end,
                      })
      end

      def site_alternates_html
        entries = site_alternate_records
        return nil if entries.empty?

        render_liquid("_site_alternates.html.liquid", {
                        "label" => chrome_string("language_editions",
                                                 "Language editions"),
                        "alternates" => entries,
                      })
      end

      # The sibling-edition records emitted as `<link rel="alternate"
      # hreflang=…>` in the document head.
      def site_alternate_records
        Array(@alternate_entries).filter_map do |alt|
          lang = alt.lang.to_s
          href = alt.href.to_s
          next if lang.empty? || href.empty?

          label = alt.label.to_s
          { "lang" => lang, "href" => href,
            "label" => label.empty? ? lang : label,
            "current" => alt.current ? true : false }
        end
      end

      # The site chrome record for this render: the Generator option wins
      # over the theme's own `site_chrome` record.
      def site_chrome_config
        @site_chrome_override || theme.site_chrome
      end

      # The site navigation tree placed in the sidebar (SitePage supplies it
      # for a configured site); nil keeps the document's own contents list.
      def site_sidebar_html
        nil
      end

      def site_right_rail_html
        nil
      end

      def site_layout?
        false
      end

      def assemble_document(body, headless: false)
        toc_html = sidebar_toc_html
        header = build_header
        footer = build_footer

        render_liquid("document.html.liquid", {
                        "headless" => headless,
                        "lang" => language,
                        "title" => html_title,
                        "font_url" => flavor_font_url,
                        "styles" => build_styles,
                        "header" => header,
                        "toc" => toc_html,
                        "site_sidebar" => site_sidebar_html,
                        "body" => body,
                        "footer" => footer,
                        "scripts" => build_scripts,
                        "labels" => chrome_labels,
                        "labels_json" => labels_json,
                        "site_topbar" => site_topbar_html,
                        "site_breadcrumb" => site_breadcrumb_html,
                        "site_alternates" => site_alternates_html,
                        "alternates" => site_alternate_records,
                        "site_right_rail" => site_right_rail_html,
                        "site_layout" => site_layout?,
                      })
      end

      # --- Harness chrome labels ---

      # The harness furniture strings (sidebar heading, figure/table
      # list toggles, cover bands, navigation aria labels, reading
      # time). Each resolves from the document's i18n table — the
      # flavor's overlay decides the language — falling back to the
      # shared English string.
      CHROME_I18N_KEYS = {
        "contents" => { key: "table_of_contents", default: "Contents" },
        "figures" => { key: "figures", default: "Figures" },
        "tables" => { key: "tables", default: "Tables" },
        "skip_to_content" => { key: "skip_to_content",
                               default: "Skip to content" },
        "close_menu" => { key: "close_menu", default: "Close menu" },
        "table_of_contents_aria" => { key: "table_of_contents",
                                      default: "Table of contents" },
        "open_table_of_contents" => { key: "open_table_of_contents",
                                      default: "Open table of contents" },
        "back_to_top" => { key: "back_to_top", default: "Back to top" },
        "published" => { key: "published", default: "Published" },
        "search_document" => { key: "search_document",
                               default: "Search document" },
        "reader_settings" => { key: "reader_settings",
                               default: "Reader settings" },
        "settings" => { key: "settings", default: "Settings" },
        "decrease_font_size" => { key: "decrease_font_size",
                                  default: "Decrease font size" },
        "smaller_text" => { key: "smaller_text",
                            default: "Smaller text" },
        "smaller" => { key: "smaller", default: "Smaller" },
        "increase_font_size" => { key: "increase_font_size",
                                  default: "Increase font size" },
        "larger_text" => { key: "larger_text", default: "Larger text" },
        "larger" => { key: "larger", default: "Larger" },
        "toggle_serif" => { key: "toggle_serif", default: "Toggle serif" },
        "serif" => { key: "serif", default: "Serif" },
        "cycle_theme" => { key: "cycle_theme", default: "Cycle theme" },
        "theme" => { key: "theme", default: "Theme" },
        "reading_mode" => { key: "reading_mode",
                            default: "Reading mode" },
        "reading_mode_title" => { key: "reading_mode_title",
                                  default: "Reading mode (r)" },
        "reading" => { key: "reading", default: "Reading" },
        "glossary" => { key: "glossary", default: "Glossary" },
        "glossary_title" => { key: "glossary_title",
                              default: "Glossary (g)" },
        "keyboard_shortcuts" => { key: "keyboard_shortcuts",
                                  default: "Keyboard shortcuts" },
        "shortcuts_title" => { key: "shortcuts_title",
                               default: "Shortcuts (?)" },
        "shortcuts" => { key: "shortcuts", default: "Shortcuts" },
        "reader_mode_prefix" => { key: "reader_mode_prefix",
                                  default: "Reader mode — press" },
        "reader_mode_suffix" => { key: "reader_mode_suffix",
                                  default: "or click" },
        "exit" => { key: "exit", default: "Exit" },
        # Footer credit.
        "generated_by" => {
          key: "generated_by",
          default: "Generated by <strong>Metanorma</strong> &mdash; " \
                   "{{ generated_at }}"
        },
        # JS components (window.MN_LABELS).
        "search_placeholder" => { key: "search_placeholder",
                                  default: "Search…" },
        "search_prev_title" => { key: "search_prev_title",
                                 default: "Previous (Shift+Enter)" },
        "search_prev_label" => { key: "search_prev_label",
                                 default: "Previous match" },
        "search_next_title" => { key: "search_next_title",
                                 default: "Next (Enter)" },
        "search_next_label" => { key: "search_next_label",
                                 default: "Next match" },
        "search_close_title" => { key: "search_close_title",
                                  default: "Close (Escape)" },
        "search_close_label" => { key: "search_close_label",
                                  default: "Close search" },
        "search_no_matches" => { key: "search_no_matches",
                                 default: "No matches" },
        "close" => { key: "close", default: "Close" },
        "filter_terms" => { key: "filter_terms", default: "Filter terms..." },
        "copy" => { key: "copy", default: "Copy" },
        "copy_code" => { key: "copy_code",
                         default: "Copy code to clipboard" },
        "copied" => { key: "copied", default: "Copied!" },
        "source_format" => { key: "source_format", default: "Source format" },
        "copy_stem" => { key: "copy_stem", default: "Copy {{ key }}" },
        "toggle_subsections" => { key: "toggle_subsections",
                                  default: "Toggle subsections" },
        "shortcut_search" => { key: "shortcut_search", default: "Search" },
        "shortcut_next_section" => { key: "shortcut_next_section",
                                     default: "Next section" },
        "shortcut_prev_section" => { key: "shortcut_prev_section",
                                     default: "Previous section" },
        "shortcut_top" => { key: "shortcut_top", default: "Scroll to top" },
        "shortcut_bottom" => { key: "shortcut_bottom",
                               default: "Scroll to bottom" },
        "shortcut_toc_toggle" => {
          key: "shortcut_toc_toggle",
          default: "Toggle table of contents (mobile)"
        },
        "shortcut_theme" => { key: "shortcut_theme",
                              default: "Cycle theme (light/sepia/dark/OLED)" },
        "shortcut_close" => { key: "shortcut_close",
                              default: "Close panel" },
        "shortcut_help" => { key: "shortcut_help", default: "This help" },
        "scrollable_table" => { key: "scrollable_table",
                                default: "Scrollable table" },
        "scrollable_formula" => { key: "scrollable_formula",
                                  default: "Scrollable formula" },
        "scrollable_code" => { key: "scrollable_code",
                               default: "Scrollable code" },
        # Publisher site chrome (site_chrome, breadcrumb, alternates).
        "site_navigation" => { key: "site_navigation", default: "Site" },
        "breadcrumb" => { key: "breadcrumb", default: "Breadcrumb" },
        "language_editions" => { key: "language_editions",
                                 default: "Language editions" },
        # Bilingual reader bar (Metanorma::Document::Bilingual::Chrome):
        # shown on the merged bilingual edition; the defaults are the
        # bilingual (zh/en) wording.
        "bilingual_bar_title" => { key: "bilingual_bar_title",
                                   default: "双语对照" },
        "bilingual_bar_subtitle" => { key: "bilingual_bar_subtitle",
                                      default: "Bilingual edition" },
        "bilingual_bar_aria" => { key: "bilingual_bar_aria",
                                  default: "Language view 语言视图" },
        "bilingual_view_both" => { key: "bilingual_view_both",
                                   default: "对照" },
        "bilingual_view_both_title" => {
          key: "bilingual_view_both_title",
          default: "Side by side · 对照 (1)"
        },
        "bilingual_view_zh" => { key: "bilingual_view_zh", default: "中文" },
        "bilingual_view_zh_title" => { key: "bilingual_view_zh_title",
                                       default: "中文 (2)" },
        "bilingual_view_en" => { key: "bilingual_view_en", default: "EN" },
        "bilingual_view_en_title" => { key: "bilingual_view_en_title",
                                       default: "English (3)" },
        "bilingual_colhead_zh" => { key: "bilingual_colhead_zh",
                                    default: "中文 · Chinese" },
        "bilingual_colhead_en" => { key: "bilingual_colhead_en",
                                    default: "English" },
        "bilingual_solo_zh" => { key: "bilingual_solo_zh",
                                 default: "中文 only" },
        "bilingual_solo_en" => { key: "bilingual_solo_en",
                                 default: "EN only" },
      }.freeze
      Ractor.make_shareable(CHROME_I18N_KEYS)

      def chrome_labels
        @chrome_labels ||= CHROME_I18N_KEYS.each_with_object({}) do |(name, spec), out|
          out[name] = chrome_string(spec[:key], spec[:default])
        end.merge("read_time" => chrome_read_time_template)
      end

      # The label map the reader JS components consult (window.MN_LABELS).
      def labels_json
        JSON.generate(chrome_labels).gsub("</", "<\\/")
      end

      # One chrome string: the i18n table's value for the key, or the
      # English default when absent.
      def chrome_string(key, default)
        value = i18n_labels[key]
        value.is_a?(String) && !value.empty? ? value : default
      end

      # The reading-time badge template: Liquid-style, `{{ minutes }}`
      # is the only variable; mn-toc.js interpolates it client-side.
      def chrome_read_time_template
        chrome_string("read_time", "{{ minutes }} min read")
      end

      # --- Header and Footer ---

      def build_header
        doc_id = extract_primary_doc_id
        pub_logos = build_publisher_logos
        pub_name = flavor_publisher_name
        display_id = if pub_name && doc_id && !doc_id.start_with?(pub_name)
                       "#{pub_name} #{doc_id}"
                     else
                       doc_id
                     end

        render_liquid("_header.html.liquid", {
                        "publisher_logos" => pub_logos,
                        "doc_id" => display_id,
                        "doc_title" => header_title_text,
                        "labels" => chrome_labels,
                      })
      end

      def header_title_text
        raw = html_title.to_s.split(" — ").first.to_s
        raw.length > 60 ? "#{raw[0, 57]}..." : raw
      end

      def build_publisher_logos
        publisher_logo_spans(slot: "header", height: 26,
                             span_class: "brand-logo").join("\n")
      end

      def build_footer
        mn_logo = load_logo_svg(METANORMA_LOGO, height: 20)
        render_liquid("_footer.html.liquid", {
                        "mn_logo" => mn_logo,
                        "generated_at" => generated_at_stamp,
                        "generated_by" =>
                          footer_credit(generated_at_stamp),
                      })
      end

      def footer_credit(stamp)
        chrome_string("generated_by",
                      "Generated by <strong>Metanorma</strong> &mdash; " \
                      "{{ generated_at }}").gsub("{{ generated_at }}", stamp)
      end

      # The footer minute breaks byte-identical builds
      # (metanorma/metanorma-document#358): honor SOURCE_DATE_EPOCH (the
      # reproducible-builds.org convention, seconds since the Unix epoch,
      # interpreted in UTC) when set, so reproducible pipelines pin the
      # stamp and identical inputs render identical footers. Everyone
      # else keeps the live render time.
      def generated_at_stamp
        epoch = ENV.fetch("SOURCE_DATE_EPOCH", nil)
        stamp =
          if epoch&.match?(/\A\d+\z/)
            Time.at(epoch.to_i).utc
          else
            Time.now
          end
        stamp.strftime("%Y-%m-%d %H:%M")
      end

      # --- Scripts ---

      def build_scripts
        pipeline = AssetPipeline.new
        compiled = pipeline.compile_js(flavor_js: flavor_js_module)
        "<script>\n#{compiled}\n</script>"
      end

      def flavor_js_module
        nil
      end

      def flavor_css_module
        nil
      end

      def build_styles
        pipeline = AssetPipeline.new
        css = pipeline.compile_css(flavor_css: flavor_css_module,
                                   defaults: false)
        # The runtime bridge is a fallback layer: emitting it first lets the
        # theme's own :root and [data-theme] token blocks win the cascade.
        parts = [pipeline.compile_defaults_css, theme.to_css_root,
                 sourcecode_highlight_styles, css, theme.to_css_extras]
        custom_css_path = theme.theme_css_path
        parts << File.read(custom_css_path) if custom_css_path
        parts.join("\n")
      end

      def sourcecode_highlight_styles
        SourceHighlighter.css(scope: "figure.sourcecode pre")
      end

      # --- Dispatch ---

      def render(node, **)
        previous = @rendering_boilerplate
        @rendering_boilerplate = true if @document && node.equal?(safe_attr(@document, :boilerplate))
        return nil if skip_coverpage_node?(node)

        return escape_html(node) if node.is_a?(String)

        method = lookup_dispatch(node.class, :render_registry)
        return public_send(method, node, **) if method

        record_render_warning(
          "no renderer registered for #{node.class} — content skipped",
        )
        ""
      ensure
        @rendering_boilerplate = previous
      end

      # Emit a render warning once per distinct message. Warnings mark
      # content that was skipped or degraded rather than rendered.
      def record_render_warning(message)
        @render_warnings ||= {}
        return if @render_warnings.key?(message)

        @render_warnings[message] = true
        warn "metanorma-document: #{message}"
      end

      def render_inline_element(element, **)
        @inline_renderer.render_inline_element(element)
      end

      def is_title_element?(node, section)
        title = safe_attr(section, :title)
        return false unless title

        node.equal?(title)
      end

      # --- Type registrations ---

      register_render Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                      :render_paragraph
      register_render Metanorma::Document::Components::Tables::TableBlock,
                      :render_table
      register_render Metanorma::Document::Components::Lists::UnorderedList,
                      :render_unordered_list
      register_render Metanorma::Document::Components::Lists::OrderedList,
                      :render_ordered_list
      register_render Metanorma::Document::Components::Lists::DefinitionList,
                      :render_definition_list
      register_render Metanorma::Document::Components::Inline::FmtSourceElement,
                      :render_section_source
      register_render Metanorma::Document::Components::AncillaryBlocks::FigureBlock,
                      :render_figure
      register_render Metanorma::Document::Components::AncillaryBlocks::KeyElement,
                      :render_key
      register_render Metanorma::Document::Components::Blocks::NoteBlock,
                      :render_note
      register_render Metanorma::Document::Components::AncillaryBlocks::ExampleBlock,
                      :render_example
      register_render "Metanorma::Standoc::Document::Blocks::Form",
                      :render_form
      register_render "Metanorma::Standoc::Document::Elements::FormInput",
                      :render_input
      register_render Metanorma::Document::Components::AncillaryBlocks::LiteralBlock,
                      :render_literal_block
      register_render Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock,
                      :render_sourcecode
      register_render Metanorma::Document::Components::AncillaryBlocks::FormulaBlock,
                      :render_formula
      register_render Metanorma::Document::Components::MultiParagraph::QuoteBlock,
                      :render_quote
      register_render Metanorma::Document::Components::MultiParagraph::AdmonitionBlock,
                      :render_admonition
      register_render Metanorma::Document::Components::Sections::HierarchicalSection,
                      :render_hierarchical_section
      register_render Metanorma::Document::Components::Sections::BasicSection,
                      :render_basic_section
      register_render Metanorma::Document::Components::Sections::ContentSection,
                      :render_content_section
      register_render Metanorma::Document::Components::EmptyElements::PageBreakElement,
                      :render_noop
      register_render Metanorma::Document::Components::IdElements::Bookmark,
                      :render_bookmark
      register_render Metanorma::Document::Components::Inline::FmtFootnoteContainerElement,
                      :render_footnote_container
      register_render Metanorma::Document::Components::Inline::SemxElement,
                      :render_semx_content
      register_render Metanorma::Document::Components::Inline::ColumnbreakElement,
                      :render_columnbreak
      register_render Metanorma::Document::Components::AncillaryBlocks::SvgmapElement,
                      :render_svgmap
      register_render Metanorma::Document::Components::AncillaryBlocks::ImagemapElement,
                      :render_imagemap

      register_inline_render Metanorma::Document::Components::Inline::EmRawElement,
                             :render_em
      register_inline_render Metanorma::Document::Components::Inline::StrongRawElement,
                             :render_strong
      register_inline_render Metanorma::Document::Components::Inline::TtElement,
                             :render_tt
      register_inline_render Metanorma::Document::Components::Inline::SubElement,
                             :render_sub
      register_inline_render Metanorma::Document::Components::Inline::SupElement,
                             :render_sup
      register_inline_render Metanorma::Document::Components::Inline::SmallCapElement,
                             :render_small_caps
      register_inline_render Metanorma::Document::Components::TextElements::UnderlineElement,
                             :render_underline
      register_inline_render Metanorma::Document::Components::TextElements::StrikeElement,
                             :render_strike
      register_inline_render Metanorma::Document::Elements::Add, :render_add
      register_inline_render Metanorma::Document::Elements::Del, :render_del
      register_inline_render Metanorma::Document::Components::Inline::BrElement,
                             :render_br
      register_inline_render Metanorma::Document::Components::TextElements::RubyElement,
                             :render_ruby
      register_inline_render Metanorma::Document::Components::Inline::ColumnbreakElement,
                             :render_columnbreak
      register_inline_render Metanorma::Document::Components::Inline::TabElement,
                             :render_tab
      register_inline_render Metanorma::Document::Components::Inline::LinkElement,
                             :render_link
      register_inline_render Metanorma::Document::Components::Inline::XrefElement,
                             :render_xref
      register_inline_render Metanorma::Document::Components::Inline::ErefElement,
                             :render_eref
      register_inline_render Metanorma::Document::Components::Inline::SpanElement,
                             :render_span
      register_inline_render Metanorma::Document::Components::Inline::FnElement,
                             :render_fn_inline
      register_inline_render Metanorma::Document::Components::Inline::ConceptElement,
                             :render_concept
      register_inline_render Metanorma::Document::Components::Inline::StemInlineElement,
                             :render_stem_inline
      register_inline_render Metanorma::Document::Components::TextElements::StemElement,
                             :render_stem
      register_inline_render Metanorma::Document::Components::Inline::SemxElement,
                             :render_semx_inline
      register_inline_render Metanorma::Document::Components::Inline::FmtXrefElement,
                             :render_fmt_xref
      register_inline_render Metanorma::Document::Components::Inline::FmtErefElement,
                             :render_fmt_eref
      register_inline_render Metanorma::Document::Components::Inline::FmtOriginElement,
                             :render_fmt_eref
      register_inline_render Metanorma::Document::Components::Inline::FmtStemElement,
                             :render_fmt_stem
      register_inline_render Metanorma::Document::Components::Inline::CommaElement,
                             :render_comma
      register_inline_render Metanorma::Document::Components::Inline::ReftermElement,
                             :render_refterm
      register_inline_render Metanorma::Document::Components::Inline::FmtPreferredElement,
                             :render_fmt_preferred_inline
      register_inline_render "Metanorma::Document::Elements::Input", :render_input
      register_render "Metanorma::Document::Elements::Input", :render_input
      register_inline_render "Metanorma::Document::Elements::Select", :render_select
      register_inline_render "Metanorma::Standoc::Document::Elements::Select", :render_select
      register_render "Metanorma::Document::Elements::Select", :render_select
      register_render "Metanorma::Standoc::Document::Elements::Select", :render_select
      register_inline_render "Metanorma::Document::Elements::Label", :render_label
      register_inline_render "Metanorma::Standoc::Document::Elements::Label", :render_label
      register_render "Metanorma::Document::Elements::Label", :render_label
      register_render "Metanorma::Standoc::Document::Elements::Label", :render_label
      register_inline_render "Metanorma::Document::Elements::Textarea", :render_textarea
      register_inline_render "Metanorma::Standoc::Document::Elements::Textarea", :render_textarea
      register_render "Metanorma::Document::Elements::Textarea", :render_textarea
      register_render "Metanorma::Standoc::Document::Elements::Textarea", :render_textarea
      register_inline_render "Metanorma::Standoc::Document::Elements::Input",
                             :render_input
      register_inline_render Metanorma::Document::Components::Inline::EnumCommaElement,
                             :render_comma
      register_inline_render Metanorma::Document::Components::IdElements::Bookmark,
                             :render_bookmark
      register_inline_render Metanorma::Document::Components::IdElements::Image,
                             :render_image
      register_inline_render Metanorma::Document::Components::Inline::MathElement,
                             :render_math
      register_inline_render Metanorma::Document::Components::Inline::AsciimathElement,
                             :render_asciimath
      register_inline_render Metanorma::Document::Components::EmptyElements::IndexElement,
                             :render_index
      register_inline_render Metanorma::Document::Components::ReferenceElements::IndexXrefElement,
                             :render_index
      register_inline_render Metanorma::Document::Components::Blocks::NoteBlock,
                             :render_note_inline

      # Transparent inline wrappers: element classes whose render
      # semantics are "iterate mixed_content and render each child".
      # Grouped here so adding a new transparent wrapper is one entry,
      # not another register_inline_render line. Classes with a more
      # specific handler register themselves above.
      TRANSPARENT_INLINE_WRAPPERS = [
        Metanorma::Document::Components::Inline::FmtNameElement,
        Metanorma::Document::Components::Inline::FmtTitleElement,
        Metanorma::Document::Components::Inline::FmtXrefLabelElement,
        Metanorma::Document::Components::Inline::FmtFnLabelElement,
        Metanorma::Document::Components::Inline::FmtConceptElement,
        Metanorma::Document::Components::Inline::FmtAnnotationStartElement,
        Metanorma::Document::Components::Inline::FmtAnnotationEndElement,
        Metanorma::Document::Components::Inline::FmtAnnotationBodyElement,
        Metanorma::Document::Components::Inline::VariantTitleElement,
        Metanorma::Document::Components::Inline::LocalizedStringElement,
        Metanorma::Document::Components::Inline::TitleWithAnnotationElement,
        Metanorma::Document::Components::Inline::BiblioTagElement,
        Metanorma::Document::Components::Inline::NameWithIdElement,
        Metanorma::Document::Components::Inline::DisplayTextElement,
        Metanorma::Document::Components::Inline::FmtFootnoteContainerElement,
        Metanorma::Document::Components::Inline::FmtPreferredElement,
        Metanorma::Document::Components::Inline::FmtDefinitionElement,
        Metanorma::Document::Components::Inline::FmtTermsourceElement,
        Metanorma::Document::Components::Inline::FmtAdmittedElement,
        Metanorma::Document::Components::Inline::FmtIdentifierElement,
        Metanorma::Document::Components::Inline::FmtSourcecodeElement,
      ].freeze

      register_inline_render Metanorma::Document::Components::Inline::FmtFnBodyElement,
                             :render_fmt_fn_body

      TRANSPARENT_INLINE_WRAPPERS.each do |klass|
        register_inline_render klass, :render_mixed_inline
      end

      # Inline-ish classes that are also reached through the BLOCK
      # dispatch (as direct children of block containers, e.g. fmt-title
      # as a child of clause). fmt-title and variant-title duplicate the
      # semantic `title` attribute that sections render — skip them.
      register_render Metanorma::Document::Components::Inline::FmtTitleElement,
                      :render_noop
      register_render Metanorma::Document::Components::Inline::VariantTitleElement,
                      :render_noop
      # fmt-xref-label is link-target metadata, not body content;
      # printing it here duplicates the heading or caption label.
      register_render Metanorma::Document::Components::Inline::FmtXrefLabelElement,
                      :render_noop
      # fmt-name carries the block's label ("Recommendation 5", "Table
      # 1", "IMPORTANT"); render it through when it appears in block
      # context (requirement labels render it directly).
      register_render Metanorma::Document::Components::Inline::FmtNameElement,
                      :render_block_inline_content
      # Annotation boundary markers fence an annotated region; they carry
      # no renderable content of their own at block dispatch.
      register_render Metanorma::Document::Components::Inline::FmtAnnotationStartElement,
                      :render_noop
      register_render Metanorma::Document::Components::Inline::FmtAnnotationEndElement,
                      :render_noop

      def lookup_dispatch(type_class, registry_method)
        # Registry contents are fixed once renderer classes are loaded, so
        # the resolved method per (registry, node class) is memoized for
        # the lifetime of this renderer instance.
        cache = (@dispatch_cache ||= {})
        key = [registry_method, type_class]
        return cache[key] if cache.key?(key)

        cache[key] = resolve_dispatch(type_class, registry_method)
      end

      def resolve_dispatch(type_class, registry_method)
        type_class.ancestors.each do |node_type|
          self.class.ancestors.each do |ancestor|
            next unless ancestor.is_a?(Class) && (ancestor == BaseRenderer || ancestor < BaseRenderer)

            registry = ancestor.public_send(registry_method)
            method_name = registry[node_type]
            return method_name if method_name
          end
        end
        nil
      end

      def render_noop(*)
        ""
      end

      def render_columnbreak(*)
        render_liquid("_columnbreak.html.liquid", {})
      end

      # Block-dispatch entry point for inline content reached as a direct
      # child of a block container (render passes keyword args; the inline
      # pipeline does not accept them).
      def render_block_inline_content(el, **)
        render_mixed_inline(el)
      end

      def render_noop_inline(*)
        nil
      end

      # --- Delegation to sub-renderers ---

      # Inline rendering delegation
      def walk_ordered(node, allow_filter: nil, &)
        @inline_renderer.walk_ordered(node, allow_filter: allow_filter, &)
      end

      def footnote_label_text(fn) = @inline_renderer.footnote_label_text(fn)
      def fn_content_html(fn) = @inline_renderer.fn_content_html(fn)

      def render_mixed_inline(node)
        @inline_renderer.render_mixed_inline(node)
      end

      def render_cell_content(cell) = @inline_renderer.render_cell_content(cell)
      def render_em(el) = @inline_renderer.render_em(el)
      def render_strong(el) = @inline_renderer.render_strong(el)
      def render_tt(el) = @inline_renderer.render_tt(el)
      def render_sub(el) = @inline_renderer.render_sub(el)
      def render_sup(el) = @inline_renderer.render_sup(el)
      def render_small_caps(el) = @inline_renderer.render_small_caps(el)
      def render_underline(el) = @inline_renderer.render_underline(el)
      def render_strike(el) = @inline_renderer.render_strike(el)
      def render_add(el) = @inline_renderer.render_add(el)
      def render_del(el) = @inline_renderer.render_del(el)
      def render_br(*) = @inline_renderer.render_br
      def render_ruby(el) = @inline_renderer.render_ruby(el)
      def render_tab(*) = @inline_renderer.render_tab
      def render_span(el) = @inline_renderer.render_span(el)
      def render_fn_inline(el) = @inline_renderer.render_fn_inline(el)
      def render_fmt_fn_body(el) = @inline_renderer.render_fmt_fn_body(el)

      def with_key_footnotes(definitions)
        saved = key_footnotes
        self.key_footnotes = (saved || {}).merge(definitions)
        yield
      ensure
        self.key_footnotes = saved
      end

      # The figure key's definition of this footnote, if it has one.
      def key_footnote(fn)
        return unless key_footnotes

        key_footnotes[safe_attr(fn, :semx_id)] || key_footnotes[safe_attr(fn, :id)]
      end

      def render_stem(el) = @inline_renderer.render_stem(el)
      def render_stem_inline(el) = @inline_renderer.render_stem_inline(el)
      def render_semx_inline(el) = @inline_renderer.render_semx_inline(el)
      def render_refterm(el) = @inline_renderer.render_refterm(el)
      def render_fmt_preferred_inline(el) = @inline_renderer.render_fmt_preferred_inline(el)
      def render_fmt_xref(el) = @inline_renderer.render_fmt_xref(el)
      def render_fmt_eref(el) = @inline_renderer.render_fmt_eref(el)
      def render_comma(*) = @inline_renderer.render_comma
      def render_input(el, **) = @inline_renderer.render_input(el)
      def render_select(el, **) = @inline_renderer.render_select(el)
      def render_textarea(el, **) = @inline_renderer.render_textarea(el)
      def render_label(el, **) = @inline_renderer.render_label(el)

      def render_math(el) = @inline_renderer.render_math(el)
      def render_asciimath(el) = @inline_renderer.render_asciimath(el)
      def render_index(el) = @inline_renderer.render_index(el)
      def render_note_inline(el) = @inline_renderer.render_note_inline(el)

      def render_semx_content(el,
**)
        @inline_renderer.render_semx_content(el, **)
      end

      def render_stem_content(stem) = @inline_renderer.render_stem_content(stem)
      def render_link(link) = @inline_renderer.render_link(link)
      def render_xref(xref) = @inline_renderer.render_xref(xref)
      def render_eref(eref) = @inline_renderer.render_eref(eref)
      def render_fn(fn, **) = @inline_renderer.render_fn(fn, **)
      def render_concept(concept) = @inline_renderer.render_concept(concept)
      def render_fmt_stem(fmt_stem) = @inline_renderer.render_fmt_stem(fmt_stem)
      def render_mixed_content_in_order(node, **) = @inline_renderer.render_mixed_content_in_order(node, **)

      # Block rendering delegation
      def render_paragraph(p,
**)
        @block_renderer.render_paragraph(p, **)
      end

      def render_table(table,
**)
        @block_renderer.render_table(table, **)
      end

      def render_unordered_list(ul,
**)
        @block_renderer.render_unordered_list(ul, **)
      end

      def render_ordered_list(ol,
**)
        @block_renderer.render_ordered_list(ol, **)
      end

      # A <key> block (variable legend) outside a figure, e.g. in a table cell.
      def render_key(key, **) = @block_renderer.render_key(key)

      # collection-tolerant: dl attributes are declared collection:
      # true on the models (ExampleBlock, NoteBlock), so the parse
      # hands an Array through; lutaml-model 0.8.177 stopped hiding
      # that from callers
      def render_definition_list(dl,
**)
        lists = dl.is_a?(Array) ? dl : [dl]
        html = lists.compact.filter_map do |l|
          @block_renderer.render_definition_list(l, **)
        end.join
        html.empty? ? nil : html
      end

      def render_svgmap(svgmap,
                        **)
        @block_renderer.render_svgmap(svgmap, **)
      end

      def render_imagemap(imagemap,
                          **)
        @block_renderer.render_imagemap(imagemap, **)
      end

      def render_figure(figure,
**)
        @block_renderer.render_figure(figure, **)
      end

      def render_image(image) = @block_renderer.render_image(image)
      def render_figure_svg(svg_xml) = @block_renderer.render_figure_svg(svg_xml)
      def render_video(video) = @block_renderer.render_video(video)
      def render_audio(audio) = @block_renderer.render_audio(audio)
      def render_note(note, **) = @block_renderer.render_note(note, **)

      def render_example(example,
**)
        @block_renderer.render_example(example, **)
      end

      def render_form(form, **) = @block_renderer.render_form(form, **)

      def render_literal_block(pre, **) = @block_renderer.render_literal_block(pre)

      def render_sourcecode(sc,
**)
        @block_renderer.render_sourcecode(sc, **)
      end

      def render_code_body_html(body, lang: nil)
        @block_renderer.render_code_body_html(body, lang: lang)
      end

      def render_formula(formula,
**)
        @block_renderer.render_formula(formula, **)
      end

      def render_quote(quote,
**)
        @block_renderer.render_quote(quote, **)
      end

      def render_admonition(admonition,
**)
        @block_renderer.render_admonition(admonition, **)
      end

      def render_bookmark(bookmark,
**)
        @block_renderer.render_bookmark(bookmark, **)
      end

      def render_footnote_container(container,
**)
        @block_renderer.render_footnote_container(container, **)
      end

      def render_section_source(source,
**)
        @block_renderer.render_section_source(source, **)
      end

      def render_block_children(model,
children:, **)
        @block_renderer.render_block_children(model, children: children, **)
      end

      def render_note_children(model, **) = @block_renderer.render_note_children(model, **)
      def render_simple_children(model) = @block_renderer.render_simple_children(model)
      def render_admonition_children(model) = @block_renderer.render_admonition_children(model)

      def render_full_block_children(model, **)
        @block_renderer.render_full_block_children(model, **)
      end

      def render_label_paragraph(content_html, **)
        @block_renderer.render_label_paragraph(content_html, **)
      end

      # Section rendering delegation
      def render_basic_section(section,
**)
        @section_renderer.render_basic_section(section, **)
      end

      def render_hierarchical_section(section,
**)
        @section_renderer.render_hierarchical_section(section, **)
      end

      def render_content_section(section,
**)
        @section_renderer.render_content_section(section, **)
      end

      def render_ordered_content(section,
level = 1)
        @section_renderer.render_ordered_content(section, level)
      end

      def collect_ordered_children(section) = @section_renderer.collect_ordered_children(section)
      def sort_by_displayorder(children) = @section_renderer.sort_by_displayorder(children)

      def render_preface(preface,
**)
        @section_renderer.render_preface(preface, **)
      end

      # Pubid rendering delegation
      def parse_pubid(docidentifier_string) = @pubid_renderer.parse_pubid(docidentifier_string)
      def pubid_to_html(identifier) = @pubid_renderer.pubid_to_html(identifier)

      # --- Helper methods ---

      def element_attrs(**attrs)
        parts = []
        attrs.each do |k, v|
          next if v.nil? || v == false || (v.is_a?(String) && v.empty?)

          parts << %( #{k}="#{escape_html(v.to_s)}")
        end
        parts.join
      end

      BLOCK_TYPES = {
        Metanorma::Document::Components::Paragraphs::ParagraphBlock => true,
        Metanorma::Document::Components::Tables::TableBlock => true,
        Metanorma::Document::Components::Lists::UnorderedList => true,
        Metanorma::Document::Components::Lists::OrderedList => true,
        Metanorma::Document::Components::Lists::DefinitionList => true,
        Metanorma::Document::Components::AncillaryBlocks::FigureBlock => true,
        Metanorma::Document::Components::AncillaryBlocks::KeyElement => true,
        Metanorma::Document::Components::Blocks::NoteBlock => true,
        Metanorma::Document::Components::AncillaryBlocks::ExampleBlock => true,
        Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock => true,
        Metanorma::Document::Components::AncillaryBlocks::FormulaBlock => true,
        Metanorma::Document::Components::MultiParagraph::QuoteBlock => true,
        Metanorma::Document::Components::MultiParagraph::AdmonitionBlock => true,
        Metanorma::Document::Components::Sections::HierarchicalSection => true,
        Metanorma::Document::Components::Sections::BasicSection => true,
        Metanorma::Document::Components::Sections::ContentSection => true,
      }.freeze

      def html_class_for_span(xml_class)
        SPAN_ROLE_CLASSES[xml_class] || "span-#{xml_class}"
      end

      def block_element?(obj)
        BLOCK_TYPES[obj.class] || BLOCK_TYPES.any? { |type, _| obj.is_a?(type) }
      end

      def safe_attr(obj, method_name)
        if obj.is_a?(Lutaml::Model::Serializable) && !obj.class.attributes.key?(method_name)
          return nil
        end

        obj.public_send(method_name)
      rescue NoMethodError => e
        # Only swallow "method missing on this object" (duck-typing across
        # model classes). A NoMethodError raised *inside* the getter is a
        # real bug — let it surface.
        raise unless e.receiver.equal?(obj)

        nil
      end

      def collect_index_term(element)
        primary = safe_attr(element, :primary)
        return unless primary && !primary.to_s.strip.empty?

        @index_term_collector.add(
          primary: primary.to_s.strip,
          secondary: safe_attr(element, :secondary)&.to_s&.strip,
          tertiary: safe_attr(element, :tertiary)&.to_s&.strip,
          target_id: @current_section_id,
          target_text: @current_section_number,
        )
      rescue StandardError => e
        record_render_warning("index term dropped: #{e.class}: #{e.message}")
        nil
      end

      def extract_block_label(block, default)
        names = safe_attr(block, :name)
        if names && !names.empty?
          name = names.is_a?(Array) ? names.first : names
          text = extract_text_value(name)
          return text unless text.to_s.strip.empty?
        end

        autonum = safe_attr(block, :autonum)
        if autonum && !autonum.to_s.empty?
          number = element_autonum(block).to_s
          return "#{default} #{number}"
        end

        default
      end

      # What plain text cannot carry: math prints as its AsciiMath words
      # and a link loses its target.
      INLINE_ONLY_CONTENT = %i[
        stem fmt_stem stem_child math fmt_xref fmt_eref fmt_origin fmt_link
        link
      ].freeze
      private_constant :INLINE_ONLY_CONTENT

      # A block's label as HTML. A fmt-name holding math or a link renders
      # as inline markup; any other label is plain text, escaped here.
      def block_label_html(block, default)
        fmt_name = Array(safe_attr(block, :fmt_name)).first
        if fmt_name && inline_only_content?(fmt_name)
          return render_inline_element(fmt_name).to_s
        end

        escape_html(fmt_name_text(block) || extract_block_label(block, default))
      end

      # isodoc wraps a name's children in semx, possibly nested in spans,
      # so the whole model subtree is searched.
      def inline_only_content?(node)
        return false unless node.is_a?(Lutaml::Model::Serializable)

        node.class.attributes.each_key.any? do |name|
          values = Array(safe_attr(node, name))
          next false if values.empty?

          INLINE_ONLY_CONTENT.include?(name) ||
            values.any? { |value| inline_only_content?(value) }
        end
      end
      private :inline_only_content?

      def alignment_style(alignment)
        return nil if alignment.nil? || alignment.to_s.empty?

        "text-align: #{alignment}"
      end

      def extract_title_text(titles)
        return "" if titles.nil?
        return extract_text_value(titles).to_s unless titles.is_a?(Array)
        return "" if titles.empty?

        title = titles.first
        extract_text_value(title).to_s
      end

      def escape_html(text)
        Metanorma::Utils.escape_html(text)
      end

      def skip_coverpage_node?(node)
        @front_matter_routing && !@rendering_coverpage && safe_attr(node, :coverpage)
      end

      def activate_front_matter_routing
        @front_matter_routing = front_matter_enabled?
      end

      def front_matter_enabled?
        [theme.cover_template, theme.titlepage_template, theme.intro_template].any? { |path| path && !path.empty? }
      end

      def render_coverpage_note(node)
        previous = @rendering_coverpage
        @rendering_coverpage = true
        render(node) || ""
      ensure
        @rendering_coverpage = previous
      end

      # Every block of a footnote, in the order it was written, as the
      # inline popup shows it (OIML R 7's bibliography is a list inside
      # footnote 3; formulas keep their "where" sentences around them).
      def footnote_blocks_html(entry)
        entry.source_fn.blocks.map { |_name, block| render(block) || "" }.join
      end

      def render_footnotes_section
        return nil if @footnote_collector.empty?

        drops = @footnote_collector.to_a.map do |entry|
          content_html = footnote_blocks_html(entry)
          content_html << @inline_renderer.fn_source_parts(entry.source_fn).join
          Drops::FootnoteDrop.new(entry, content_html)
        end

        render_liquid("_footnotes.html.liquid",
                      { "footnotes" => drops })
      end
    end
  end
end
