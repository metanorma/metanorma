# frozen_string_literal: true

module Metanorma
  module Html
    # Publisher site chrome for standalone document HTML: the top bar (brand
    # and navigation links), the document breadcrumb and the sibling-edition
    # switcher. Data only: a publisher configures the top bar in theme.yaml
    # (`site_chrome:`), and the per-document inputs are Generator options
    # (`breadcrumb:`, `alternates:`; `site_chrome:` overrides the theme).
    #
    #   site_chrome:
    #     brand:
    #       name: SinoCrypt
    #       href: https://www.sinocrypt.org/
    #     nav:
    #       - label: Standards
    #         href: https://www.sinocrypt.org/standards/
    #
    #   Generator.generate(doc,
    #     breadcrumb: [{ label: "Standards", href: "/standards/" },
    #                  { label: "GM/T 0009-2012" }],
    #     alternates: [{ lang: "zh", href: "gmt-0009-2012-zh.html",
    #                    label: "中文", current: true },
    #                  { lang: "en", href: "gmt-0009-2012-en.html",
    #                    label: "EN" }])
    class SiteChrome < Lutaml::Model::Serializable
      class Brand < Lutaml::Model::Serializable
        attribute :name, :string
        attribute :href, :string
        attribute :logo, :string
      end

      class NavLink < Lutaml::Model::Serializable
        attribute :label, :string
        attribute :href, :string
      end

      # One step of a document's breadcrumb trail; an entry without href is
      # the current page and renders as text with aria-current="page".
      class Crumb < Lutaml::Model::Serializable
        attribute :label, :string
        attribute :href, :string
      end

      # A sibling edition of the document: another language edition or the
      # bilingual view. `current` marks the edition being rendered; it is
      # emitted in the switcher as aria-current="page".
      class Alternate < Lutaml::Model::Serializable
        attribute :lang, :string
        attribute :href, :string
        attribute :label, :string
        attribute :current, :boolean, default: -> { false }
      end

      attribute :brand, Brand
      attribute :nav, NavLink, collection: true, default: -> { [] }
    end
  end
end
