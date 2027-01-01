# frozen_string_literal: true

module Metanorma
  module Utils
    # The legacy 2.0.18 Log surface: no stem for diagnostics, no stage
    # keyword, and #diagnostics does not exist.
    class Log
      def initialize(messages = {})
        @log = {}
        @msg = messages
        @suppress_log = { severity: 4, category: [], error_ids: [],
                          error_regexes: [], locations: [] }
      end

      def add(id, loc, display: true, params: [])
        @log[:legacy] ||= []
        @log[:legacy] << { error_id: id, location: loc, display: display,
                           params: params }
      end

      def diagnostics
        []
      end
    end
  end
end
