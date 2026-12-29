# frozen_string_literal: true

require "logger"
require "time"
require "precono"

module Metanorma
  module Log
    # A Logger-compatible emitter for one Precono channel. Instances are
    # per-Ractor: they hold a frozen {Configuration} snapshot and dispatch
    # frozen {Precono::LogEvent} values to the configured sinks (a
    # per-Ractor logger object is never shared or moved between Ractors).
    class ChannelLogger
      LEVELS = Precono::LEVELS
      LOGGER_SEVERITIES = {
        "trace" => ::Logger::DEBUG, "debug" => ::Logger::DEBUG,
        "info" => ::Logger::INFO, "warn" => ::Logger::WARN,
        "error" => ::Logger::ERROR, "fatal" => ::Logger::FATAL
      }.freeze

      attr_reader :channel, :configuration

      def initialize(channel, configuration)
        @channel = channel
        @configuration = configuration
      end

      def name
        @channel.name
      end

      # The configured minimum level, or the channel's declared level.
      def level
        @configuration.level_for(name) || @channel.level
      end

      def trace(message = nil, attributes: nil, **extra, &block)
        add("trace", message, attributes: attributes, **extra, &block)
      end

      def debug(message = nil, attributes: nil, **extra, &block)
        add("debug", message, attributes: attributes, **extra, &block)
      end

      def info(message = nil, attributes: nil, **extra, &block)
        add("info", message, attributes: attributes, **extra, &block)
      end

      def warn(message = nil, attributes: nil, **extra, &block)
        add("warn", message, attributes: attributes, **extra, &block)
      end

      def error(message = nil, attributes: nil, **extra, &block)
        add("error", message, attributes: attributes, **extra, &block)
      end

      def fatal(message = nil, attributes: nil, **extra, &block)
        add("fatal", message, attributes: attributes, **extra, &block)
      end

      def trace?
        enabled?("trace")
      end

      def debug?
        enabled?("debug")
      end

      def info?
        enabled?("info")
      end

      def warn?
        enabled?("warn")
      end

      def error?
        enabled?("error")
      end

      def fatal?
        enabled?("fatal")
      end

      # Emit one event at +level+. Accepts a message, an attributes hash
      # and/or extra keyword attributes. Returns false when the event is
      # below the channel's level.
      def add(level, message = nil, attributes: nil, **extra)
        severity = Log.normalize_level(level)
        message = yield if message.nil? && block_given?
        return false unless enabled?(severity)

        event = build_event(severity, message,
                            merge_attributes(attributes, extra))
        dispatch(event)
        true
      end
      alias log add

      # Whether an event at +level+ would be emitted for this channel.
      def enabled?(level)
        rank(level) >= rank(self.level)
      end

      private

      def rank(level)
        LEVELS.index(Log.normalize_level(level)) || 0
      end

      def build_event(level, message, attributes)
        Precono::LogEvent.new(
          timestamp: Time.now.utc.iso8601(3),
          channel: name,
          level: level,
          message: message.nil? ? nil : message.to_s,
          attributes: attributes.empty? ? nil : attributes,
        )
      end

      def merge_attributes(attributes, extra)
        merged = {}
        attributes.is_a?(Hash) and
          attributes.each { |key, value| merged[key.to_s] = value }
        extra.each { |key, value| merged[key.to_s] = value }
        merged
      end

      def dispatch(event)
        @configuration.sinks_for(name).each { |sink| deliver(sink, event) }
        event
      end

      def deliver(sink, event)
        if sink.respond_to?(:call)
          sink.call(event)
        elsif sink.respond_to?(:handle)
          sink.handle(event)
        elsif defined?(::Ractor::Port) && sink.is_a?(::Ractor::Port)
          sink.send(event)
        elsif sink.respond_to?(:add)
          sink.add(LOGGER_SEVERITIES.fetch(event.level), event.message)
        elsif sink.respond_to?(:write)
          sink.write("#{event.to_json}\n")
        else
          raise ArgumentError, "unsupported Precono log sink: #{sink.inspect}"
        end
      end
    end
  end
end
