# frozen_string_literal: true

module Metanorma
  module Document
    module Relaton
      # The bibliographic abstract content preserves the legacy document
      # markup that Relaton's block allowlist omits: the display text of a
      # bibliographic cross-reference and the page break of an abstract.
      class Abstract < ::Relaton::Bib::Abstract
        EXTRA_ALLOWED = %w[display-text pagebreak].freeze

        def sanitizer_allowed
          super + EXTRA_ALLOWED
        end
      end
    end
  end
end
