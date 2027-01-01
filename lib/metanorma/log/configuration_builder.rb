# frozen_string_literal: true

require_relative "channel_setting"
require_relative "configuration"

module Metanorma
  module Log
    # Mutable builder yielded by {Log.configure}. A frozen {Configuration}
    # snapshot is built from it when the block returns.
    class ConfigurationBuilder
      attr_reader :channels

      def initialize(configuration)
        @channels = configuration.channels
        @channel_levels = configuration.channel_levels.dup
        @channel_sinks = configuration.channel_sinks.transform_values(&:dup)
        @sinks = configuration.sinks.dup
      end

      # The setting for a channel name or glob pattern, e.g.
      # "relaton.*".
      def channel(pattern)
        pattern = pattern.to_s
        @settings ||= {}
        @settings[pattern] ||=
          ChannelSetting.new(pattern, levels: @channel_levels, sinks: @channel_sinks)
      end

      def sink=(handler)
        @sinks = [handler]
      end
      alias handler= sink=

      def sinks
        @sinks
      end
      alias handlers sinks

      def sinks=(handlers)
        @sinks = Array(handlers)
      end
      alias handlers= sinks=

      def level=(value)
        channel("*").level = value
      end

      def add_sink(handler)
        @sinks << handler
        self
      end
      alias add_handler add_sink

      def reset!
        @channel_levels.clear
        @channel_sinks.clear
        @sinks = []
        self
      end

      def build
        Configuration.new(channels: @channels,
                          channel_levels: @channel_levels,
                          channel_sinks: @channel_sinks,
                          sinks: @sinks)
      end
    end
  end
end
