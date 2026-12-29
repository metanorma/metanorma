# frozen_string_literal: true

require "precono"
require_relative "context"
require_relative "log/null_handler"
require_relative "log/io_handler"
require_relative "log/configuration"
require_relative "log/configuration_builder"
require_relative "log/channel_logger"

module Metanorma
  # Host-side logging configuration over Precono channels
  # (metanorma/metanorma#2078, #2087).
  #
  # The library declares its channels (see {PROFILE} and
  # {Metanorma.precono_profile}) and emits through per-Ractor channel
  # loggers ({.logger}). Every channel defaults to a NullHandler, so the
  # library prints nothing unless the host configures a sink:
  #
  #   Metanorma::Log.configure do |c|
  #     c.channel("metanorma.compile").level = :info
  #     c.sink = Metanorma::Log::IOHandler.new($stdout)
  #   end
  #
  # Channels declared by other providers (relaton, when it exposes its
  # Precono profile) are aggregated so one configuration surface covers
  # the whole channel tree:
  #
  #   Metanorma::Log.configure { |c| c.channel("relaton.*").level = :warn }
  module Log
    SOURCE = "metanorma"
    COMPILE_CHANNEL = "metanorma.compile"
    VALIDATE_CHANNEL = "metanorma.validate"
    CHANNELS = [COMPILE_CHANNEL, VALIDATE_CHANNEL].freeze

    # Existing validation-code namespaces (STANDOC_*, ISO_*, GB_*, ...)
    # plus the metanorma fallback for codes that match none of them.
    CODE_PREFIXES = %w[
      METANORMA_ STANDOC_ ISODOC_ ISO_ GB_ IEC_ IEEE_ JIS_ BSI_ ITU_ UN_
      OIML_ NIST_ RIBOSE_ GENERIC_ MODSPEC_ RELATON_ RNG_ MKO_ JSON_
    ].freeze

    # The metanorma profile fragment: its source, diagnostic-code
    # namespaces, extension declarations, JSON-LD context and declared
    # channels. Frozen and Ractor-shareable; exposed through
    # {Metanorma.precono_profile}.
    PROFILE = Precono::DeepFreeze.call(
      {
        "profile" => SOURCE,
        "profile_version" => "0.2.0",
        "schema_version" => Precono::SCHEMA_VERSION,
        "source" => SOURCE,
        "description" =>
          "Metanorma document compilation and validation.",
        "code_prefixes" => CODE_PREFIXES,
        "extensions" => {
          "metanorma.stage" => {
            "type" => "string",
            "description" => "Processing stage the diagnostic belongs to.",
            "applies_to" => ["Diagnostic"],
          },
          "metanorma.rule_id" => {
            "type" => "string",
            "description" => "Original Metanorma diagnostic rule id.",
            "applies_to" => ["Diagnostic"],
          },
          "metanorma.policy" => {
            "type" => "string",
            "description" => "Resolved diagnostic policy.",
            "applies_to" => ["Diagnostic"],
          },
          "metanorma.message_ref" => {
            "type" => "string",
            "description" => "Legacy message-table reference of the rule.",
            "applies_to" => ["Diagnostic"],
          },
          "metanorma.channel" => {
            "type" => "string",
            "description" => "Rule channel the diagnostic belongs to.",
            "applies_to" => ["Diagnostic"],
          },
          "metanorma.phase" => {
            "type" => "string",
            "description" => "Compile phase name.",
            "applies_to" => ["LogEvent"],
          },
          "metanorma.duration_ms" => {
            "type" => "number",
            "description" => "Phase duration in milliseconds.",
            "applies_to" => ["LogEvent"],
          },
          "metanorma.completed" => {
            "type" => "boolean",
            "description" => "Whether the phase completed without raising.",
            "applies_to" => ["LogEvent"],
          },
          "metanorma.source" => {
            "type" => "string",
            "description" => "Source document name.",
            "applies_to" => ["LogEvent"],
          },
        },
        # The JSON-LD context fragment for the metanorma.* extension terms
        # (Precono schema 0.2 profile context).
        "context" => {
          "metanorma.stage" => "https://www.metanorma.org/ns/precono#stage",
          "metanorma.rule_id" => "https://www.metanorma.org/ns/precono#rule_id",
          "metanorma.policy" => "https://www.metanorma.org/ns/precono#policy",
          "metanorma.message_ref" =>
            "https://www.metanorma.org/ns/precono#message_ref",
          "metanorma.channel" => "https://www.metanorma.org/ns/precono#channel",
          "metanorma.phase" => "https://www.metanorma.org/ns/precono#phase",
          "metanorma.duration_ms" =>
            "https://www.metanorma.org/ns/precono#duration_ms",
          "metanorma.completed" =>
            "https://www.metanorma.org/ns/precono#completed",
          "metanorma.source" => "https://www.metanorma.org/ns/precono#source",
        },
        "channels" => [
          {
            "name" => COMPILE_CHANNEL,
            "level" => "info",
            "source" => SOURCE,
            "description" =>
              "Document compile pipeline progress and phase timings.",
          },
          {
            "name" => VALIDATE_CHANNEL,
            "level" => "info",
            "source" => SOURCE,
            "description" => "Document validation progress and reporting.",
          },
        ],
      }
    )

    class << self
      # Configure the Precono channels of this Ractor. Yields a mutable
      # {ConfigurationBuilder}; the frozen {Configuration} it builds
      # becomes the current configuration.
      def configure
        builder = ConfigurationBuilder.new(configuration)
        yield builder if block_given?
        config = builder.build
        context = Metanorma::Context.current
        context.log_configuration = config
        context.reset!(:metanorma_log_loggers)
        config
      end

      # The current {Configuration} of this Ractor.
      def configuration
        Metanorma::Context.current.log_configuration || Configuration.default
      end

      # Restore the default configuration (NullHandler, declared levels)
      # and drop the cached per-Ractor loggers.
      def reset!
        context = Metanorma::Context.current
        context.log_configuration = nil
        context.reset!(:metanorma_log_loggers)
        nil
      end

      # The per-Ractor logger for the declared channel +name+.
      def logger(name)
        name = name.to_s
        channel = self.channel(name) or
          raise ArgumentError, "unknown Precono channel: #{name}"
        context = Metanorma::Context.current
        context.synchronize(:metanorma_log_loggers) do
          loggers = context.fetch(:metanorma_log_loggers) { {} }
          loggers[name] ||= ChannelLogger.new(channel, configuration)
        end
      end

      # The metanorma profile fragment (provider API).
      def precono_profile
        PROFILE
      end

      def precono_channels
        PROFILE["channels"]
      end

      # The profile fragments of every provider the host can see: the
      # metanorma profile, plus relaton's when it exposes one. A library
      # never depends on another library's profile; the host aggregates.
      def providers
        [Metanorma.precono_profile, relaton_profile].compact
      end
      alias provider_profiles providers

      # The aggregated Precono registry of the providers.
      def registry
        Precono::Registry.new(providers)
      end

      # Every declared channel across providers, as Precono::Channel
      # value objects.
      def channels
        registry.channels.map do |channel|
          channel.is_a?(Precono::Channel) ? channel : Precono::Channel.from_hash(channel)
        end
      end

      def channel(name)
        channels.find { |channel| channel.name == name.to_s }
      end

      # Normalise a level name to a Precono level ("warn", not
      # "warning").
      def normalize_level(level)
        value = level.to_s.downcase
        value = "warn" if value == "warning"
        Precono::LEVELS.include?(value) or
          raise ArgumentError, "unknown Precono log level: #{level.inspect}"
        value
      end

      def pattern_match?(pattern, name)
        pattern = pattern.to_s
        pattern == name.to_s || File.fnmatch?(pattern, name.to_s)
      end

      private

      # relaton's profile, when the loaded relaton gem exposes one
      # (metanorma/metanorma#2078 P2). Older relaton has no provider API:
      # the query is guarded and answers nil.
      def relaton_profile
        return nil unless defined?(::Relaton)

        profile = relaton_declared_profile
        return string_keys(profile) if profile

        channels = relaton_declared_channels
        return nil if channels.nil? || channels.empty?

        {
          "profile" => "relaton",
          "profile_version" => "0.1.0",
          "schema_version" => Precono::SCHEMA_VERSION,
          "source" => "relaton",
          "channels" => string_keys(channels),
        }
      end

      def relaton_declared_profile
        return ::Relaton.precono_profile if ::Relaton.respond_to?(:precono_profile)
        if ::Relaton.const_defined?(:PRECONO_PROFILE, false)
          return ::Relaton.const_get(:PRECONO_PROFILE)
        end

        nil
      end

      def relaton_declared_channels
        return nil unless ::Relaton.respond_to?(:precono_channels)

        ::Relaton.precono_channels
      end

      def string_keys(value)
        case value
        when Hash
          value.each_with_object({}) do |(key, item), out|
            out[key.to_s] = string_keys(item)
          end
        when Array then value.map { |item| string_keys(item) }
        when Precono::Channel then string_keys(value.to_h)
        else value
        end
      end
    end
  end

  # Provider API: the metanorma profile fragment and its declared
  # channels, as exposed by every library's Precono provider.
  def self.precono_profile
    Log::PROFILE
  end

  def self.precono_channels
    Metanorma.precono_profile["channels"]
  end
end
