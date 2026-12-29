# frozen_string_literal: true

module Metanorma
  module Log
    # Per-channel-pattern override inside a {ConfigurationBuilder}: the
    # minimum emitted level and optional sinks for matching channels.
    # Patterns are channel names or globs ("relaton.*").
    class ChannelSetting
      attr_reader :pattern

      def initialize(pattern, levels:, sinks:)
        @pattern = pattern
        @levels = levels
        @sinks = sinks
      end

      def level
        @levels[@pattern]
      end

      def level=(value)
        @levels[@pattern] = Log.normalize_level(value)
      end

      def sinks
        @sinks[@pattern] ||= []
      end

      def sink=(handler)
        @sinks[@pattern] = [handler]
      end
      alias handler= sink=

      def sinks=(handlers)
        @sinks[@pattern] = Array(handlers)
      end
      alias handlers= sinks=

      def add_sink(handler)
        (@sinks[@pattern] ||= []) << handler
        self
      end
      alias add_handler add_sink
    end
  end
end
