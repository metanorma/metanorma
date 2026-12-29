# frozen_string_literal: true

require "precono"
require_relative "null_handler"

module Metanorma
  module Log
    # Immutable host configuration for the Precono channels: the declared
    # channels aggregated from the providers, channel level/sink overrides
    # and the global sinks. Built by {ConfigurationBuilder} or {.default}.
    # A per-Ractor logger materialises from a snapshot of it.
    class Configuration
      attr_reader :channels, :channel_levels, :channel_sinks, :sinks
      alias handlers sinks

      def self.default
        new(channels: Log.channels)
      end

      def initialize(channels: [], channel_levels: {}, channel_sinks: {},
                     sinks: [])
        @channels = normalize_channels(channels)
        @channel_levels = Precono::DeepFreeze.call(channel_levels || {})
        @channel_sinks = normalize_channel_sinks(channel_sinks)
        @sinks = Array(sinks).dup.freeze
        freeze
      end

      def channel(name)
        @channels.find { |channel| channel.name == name.to_s }
      end

      # The minimum level configured for +name+, or nil when the channel
      # keeps its declared level.
      def level_for(name)
        name = name.to_s
        return @channel_levels[name] if @channel_levels.key?(name)

        pattern = matching_pattern(@channel_levels.keys, name)
        pattern && @channel_levels[pattern]
      end

      # The sinks a channel's events go to: the channel-specific sinks
      # when configured, else the global sinks, else NullHandler.
      def sinks_for(name)
        name = name.to_s
        specific = @channel_sinks.filter_map do |pattern, handlers|
          Array(handlers) if Log.pattern_match?(pattern, name)
        end.flatten
        return specific unless specific.empty?
        return @sinks unless @sinks.empty?

        [NullHandler.instance]
      end

      private

      def normalize_channels(channels)
        Array(channels).map do |channel|
          channel.is_a?(Precono::Channel) ? channel : Precono::Channel.from_hash(channel)
        end.freeze
      end

      def normalize_channel_sinks(sinks)
        (sinks || {}).each_with_object({}) do |(pattern, handlers), out|
          out[pattern.to_s] = Array(handlers).dup.freeze
        end.freeze
      end

      def matching_pattern(patterns, name)
        patterns.select { |pattern| Log.pattern_match?(pattern, name) }.last
      end
    end
  end
end
