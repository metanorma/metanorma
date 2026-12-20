# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Shared safety checks for site/theme profile values that are emitted
      # into CSS or resolved as file references.
      module ProfileValueCheck
        CSS_UNSAFE = /[;{}<>\r\n]|url\s*\(|expression\s*\(|@import/i
        TOKEN = /\A[a-z0-9][a-z0-9_-]*\z/
        FONT_URL = %r{\Ahttps?://\S+\z}

        module_function

        def diagnostic(code, message, subject, details = {},
                       severity: "error")
          Diagnostic.new(
            code: code,
            severity: severity,
            message: message,
            subject: subject.to_s,
            details: details,
          )
        end

        def css_value?(value)
          text = value.to_s
          return false if text.strip.empty?

          !text.match?(CSS_UNSAFE)
        end

        def token?(value)
          value.to_s.match?(TOKEN)
        end

        def font_url?(value)
          value.to_s.match?(FONT_URL)
        end

        def check_css_attributes(component, names, diagnostics, prefix: nil)
          return if component.nil?

          names.each do |name|
            value = component.public_send(name)
            next if value.to_s.strip.empty?
            next if css_value?(value)

            diagnostics << diagnostic(
              "invalid_profile_value",
              "Profile value at '#{prefix}.#{name}' is not a safe CSS " \
              "value",
              "#{prefix}.#{name}",
              { "field" => "#{prefix}.#{name}", "value" => value.to_s },
            )
          end
        end
      end
    end
  end
end
