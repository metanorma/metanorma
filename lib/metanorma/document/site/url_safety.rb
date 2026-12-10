# frozen_string_literal: true

require "cgi"

module Metanorma
  module Document
    module Site
      # The one rule for "what does a browser make of this URL?". A value is
      # read the way a browser reads it before it looks at the scheme:
      # character references decoded (for text taken from markup), leading and
      # trailing control characters and spaces dropped, and tabs and line
      # breaks removed wherever they are. Only http, https and mailto links, and
      # relative ones, are allowed through.
      module UrlSafety
        SAFE_SCHEMES = %w[http https mailto].freeze
        NAMED = { "&Tab;" => "\t", "&NewLine;" => "\n", "&colon;" => ":",
                  "&sol;" => "/", "&num;" => "#" }.freeze

        module_function

        # Text of an attribute as written in markup, as its value.
        def decode(raw)
          CGI.unescapeHTML(raw.to_s.gsub(/&(?:Tab|NewLine|colon|sol|num);/, NAMED))
        end

        def normalize(value)
          value.to_s.gsub(/[\t\n\r]/, "").sub(/\A[\u0000- ]+/, "").sub(/[\u0000- ]+\z/, "")
        end

        # Lowercase scheme as a browser sees it, or nil for a relative URL.
        def scheme(value)
          normalize(value)[/\A([a-z][a-z0-9+.-]*):/i, 1]&.downcase
        end

        def relative?(value)
          scheme(value).nil?
        end

        def safe?(value)
          (found = scheme(value)).nil? || SAFE_SCHEMES.include?(found)
        end

        def external?(value)
          SAFE_SCHEMES.include?(scheme(value))
        end
      end
    end
  end
end
