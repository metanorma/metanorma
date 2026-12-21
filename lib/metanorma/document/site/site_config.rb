# frozen_string_literal: true

module Metanorma
  module Document
    module Site
      # The site-level configuration for `to-site`: branding, navigation, the
      # front page hero and its sponsors, and the HTML theme the pages use.
      # It is data only — no code — so a publication chain (theme, chrome and
      # front page) is expressed by a YAML file beside the collection build:
      #
      #   title: PDF Association Documents
      #   theme: pdfa
      #   brand:
      #     name: PDF Association
      #     logo: assets/pdfa-logo.svg
      #     href: index.html
      #   nav:
      #     - label: Home
      #       href: index.html
      #   hero:
      #     title: PDF Association publications
      #     subtitle: ...
      #   sponsors:
      #     - name: Adobe
      #       url: https://www.adobe.com
      #
      # Every nested record lives here as a typed lutaml-model class so the
      # layout templates read named fields, never a free-form hash.
      class SiteConfig < Lutaml::Model::Serializable
        class Brand < Lutaml::Model::Serializable
          attribute :name, :string
          attribute :tagline, :string
          attribute :href, :string, default: -> { "index.html" }
          attribute :logo, :string
        end

        class NavLink < Lutaml::Model::Serializable
          attribute :label, :string
          attribute :href, :string
        end

        class Hero < Lutaml::Model::Serializable
          attribute :eyebrow, :string
          attribute :title, :string
          attribute :subtitle, :string
        end

        class Sponsor < Lutaml::Model::Serializable
          attribute :name, :string
          attribute :url, :string
          attribute :logo, :string
        end

        attribute :title, :string
        attribute :description, :string
        attribute :theme, :string
        attribute :brand, Brand
        attribute :nav, NavLink, collection: true, default: -> { [] }
        attribute :hero, Hero
        attribute :sponsors, Sponsor, collection: true, default: -> { [] }
        attribute :documents_heading, :string
        attribute :footer_text, :string

        # Reads a site configuration file. The YAML keys are the attribute
        # names (title, brand, nav, hero, sponsors, ...), so the model's
        # default mapping needs no key renaming.
        def self.from_file(path)
          from_yaml(File.read(path))
        end
      end
    end
  end
end
