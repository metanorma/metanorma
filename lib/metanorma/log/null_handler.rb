# frozen_string_literal: true

require "precono"

module Metanorma
  module Log
    # Default channel sink: drops every event. A library emits into its
    # declared channels and stays silent unless the host configures a
    # sink (metanorma/metanorma#2078).
    class NullHandler
      def self.instance
        INSTANCE
      end

      def call(_event)
        nil
      end

      INSTANCE = new.freeze
    end
  end
end
