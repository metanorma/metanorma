# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Content of one view entry, rendered by the metanorma-document HTML
      # engine from the entry's payload model. Stored on the view entry so
      # the static and SPA serializers emit exactly the same markup.
      class Heading < Lutaml::Model::Serializable
        attribute :id, :string
        attribute :text, :string
        attribute :level, :integer

        key_value do
          map "id", to: :id
          map "text", to: :text
          map "level", to: :level
        end
      end

      # Content of one view entry, rendered by the metanorma-document HTML
      # engine from the entry's payload model. Stored on the view entry so
      # the static and SPA serializers emit exactly the same markup.
      class Content < Lutaml::Model::Serializable
        attribute :media_type, :string, default: -> { "text/html" }
        attribute :html, :string
        attribute :text, :string
        attribute :source_ref, :string
        attribute :diagnostics, Collection::Diagnostic, collection: true,
                                                        default: -> {
                                                          []
                                                        }
        attribute :headings, Heading, collection: true, default: -> { [] }

        key_value do
          map "media_type", to: :media_type
          map "html", to: :html, render_nil: false
          map "text", to: :text, render_nil: false
          map "source_ref", to: :source_ref, render_nil: false
          map "diagnostics", to: :diagnostics, render_empty: true
          map "headings", to: :headings, render_empty: true
        end

        def empty?
          html.to_s.strip.empty?
        end
      end
    end
  end
end
