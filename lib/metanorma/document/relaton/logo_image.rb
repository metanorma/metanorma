# frozen_string_literal: true

require "relaton/bib"

module Metanorma
  module Document
    module Relaton
      # A Relaton image that also carries the raw inline SVG payload the
      # legacy image cleanup embeds under <logo><image>.
      class LogoImage < ::Relaton::Bib::Image
        attribute :inline_svg, :string

        xml do
          map_element "svg", to: :inline_svg, raw: :element
        end
      end
    end
  end
end
