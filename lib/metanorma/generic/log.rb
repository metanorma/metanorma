module Metanorma
  module Generic
    class Converter
      GENERIC_LOG_MESSAGES = {
        # rubocop:disable Naming/VariableNumber
        GENERIC_1: { rule_id: "generic.doctype", channel: "generic",
                     slots: { doctype: String, fallback: String },
                     category: "Document Attributes",
                     error: "{doctype} is not a legal document type: " \
                            "reverting to '{fallback}'",
                     severity: 2 },
        GENERIC_2: { rule_id: "generic.status", channel: "generic",
                     slots: { stage: String },
                     category: "Document Attributes",
                     error: "{stage} is not a recognised status",
                     severity: 2 },
        GENERIC_3: { rule_id: "generic.committee", channel: "generic",
                     slots: { committee: String },
                     category: "Document Attributes",
                     error: "{committee} is not a recognised committee",
                     severity: 2 },
      }.freeze
      Ractor.make_shareable(GENERIC_LOG_MESSAGES)
      # rubocop:enable Naming/VariableNumber

      def log_messages
        super.merge(GENERIC_LOG_MESSAGES)
      end
    end
  end
end
