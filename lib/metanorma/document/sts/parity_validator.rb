# frozen_string_literal: true

require "moxml"

module Metanorma
  module Document
    module Sts
      # Validates that the STS-rendered HTML contains 100% of the
      # semantic content present in the Metanorma HTML output.
      module ParityValidator
        autoload :Report, "metanorma/document/sts/parity_validator/report"
        autoload :Normaliser, "metanorma/document/sts/parity_validator/normaliser"

        module_function

        def validate(mn_html:, sts_html:)
          Report.new(mn_html: mn_html, sts_html: sts_html)
        end
      end
    end
  end
end
