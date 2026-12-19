# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Renders a payload model to HTML with the metanorma-document HTML
      # engine and components. The renderer class is resolved through the
      # HTML engine's flavor registry; standalone section models fall back to
      # the harness renderer registered for their model class.
      class ContentRenderer
        def initialize(link_resolver: nil, renderer_class: nil, theme: nil,
                       citation_localities: nil)
          @link_resolver = link_resolver
          @renderer_class = renderer_class
          @theme = theme
          @citation_localities = citation_localities
        end

        def render(model, document: nil, source_ref: nil, level: 1)
          html = render_html(model, document, level)
          Content.new(
            media_type: "text/html",
            html: html,
            text: plain_text(model),
            source_ref: source_ref,
          )
        end

        private

        def render_html(model, document, level)
          renderer = build_renderer(model, document)
          if ModelWalker.root_model?(model)
            generate_root_body(renderer, model)
          else
            render_fragment(renderer, model, level)
          end
        end

        def build_renderer(model, document)
          klass = @renderer_class || renderer_class_for(document || model, model)
          renderer = klass.new
          renderer.document = document || model
          renderer.link_resolver = @link_resolver if @link_resolver
          if @theme
            renderer.theme = if @theme.is_a?(String)
                               Metanorma::Html::Theme.from_theme_dir(@theme)
                             else
                               @theme
                             end
          end
          if @citation_localities &&
              renderer.respond_to?(:citation_localities=)
            renderer.citation_localities = @citation_localities
          end
          renderer
        end

        def renderer_class_for(subject, model)
          Metanorma::Html.seed_flavors!
          klass = Metanorma::Html::Generator.renderer_for(subject)
          fallback_standard_renderer(klass, model) || klass
        end

        def fallback_standard_renderer(klass, model)
          return nil unless klass == Metanorma::Html::BaseRenderer
          return nil if ModelWalker.root_model?(model)

          standard = Metanorma::Html::StandardRenderer
          standard if standard.render_registry.key?(model.class)
        end

        def generate_root_body(renderer, model)
          if @theme
            renderer.generate_body(model, theme: @theme).to_s
          else
            renderer.generate_body(model).to_s
          end
        end

        def render_fragment(renderer, model, level)
          html = renderer.render(model, level: level) || ""
          footnotes = renderer.render_footnotes_section.to_s
          footnotes.empty? ? html : "#{html}\n#{footnotes}"
        end

        def plain_text(model)
          Metanorma::Document::PlainText.call(model)
        rescue StandardError
          nil
        end
      end
    end
  end
end
