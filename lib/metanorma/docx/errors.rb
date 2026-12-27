# frozen_string_literal: true

module Metanorma
  module Docx
    # Raised when StyleResolver cannot find a style for a given key.
    # Strict mode: StyleResolver raises this rather than returning nil,
    # so that missing mappings surface during development rather than
    # silently producing wrong DOCX output.
    class UnknownStyleError < StandardError
      attr_reader :key, :context, :role

      def initialize(key, role:, context: nil)
        @key     = key
        @role    = role
        @context = context
        super(message)
      end

      def message
        ctx_str = context ? " (#{context_describe})" : ""
        "Unknown style key #{key.inspect} for #{role}#{ctx_str}. " \
          "Add a mapping in lib/metanorma/docx/style_mapping.yml."
      end

      private

      def context_describe
        return "zone=#{context.zone}" if context.is_a?(Metanorma::Docx::Context)

        context.to_s
      end
    end
  end
end
