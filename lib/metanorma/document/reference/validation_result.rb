# frozen_string_literal: true

require "lutaml/model"
require_relative "../../diagnostic"

module Metanorma
  module Document
    module Reference
      # The outcome one validator reports for one reference: whether the
      # referenced file is valid, the typed diagnostics that explain why
      # not (or what was repaired), and optionally the effective content
      # the caller should embed (repaired/remediated bytes). Content is
      # never cached or serialized: validation without content is metadata
      # only, so assets are not forced into memory.
      class ValidationResult < Lutaml::Model::Serializable
        attribute :valid, :boolean, default: false
        attribute :diagnostics, Metanorma::Diagnostic, collection: true
        attribute :content, :string

        def valid?
          valid == true
        end

        def error?
          !valid?
        end

        # The same result without the in-memory content payload.
        def without_content
          self.class.new(valid: valid, diagnostics: diagnostics, content: nil)
        end
      end
    end
  end
end
