# frozen_string_literal: true

require "logger"

module Metanorma
  # Per-Ractor context for the metanorma stack.
  #
  # A Ractor that compiles a document creates its own Context and binds it
  # before doing any work:
  #
  #   Metanorma::Context.current = Metanorma::Context.new(
  #     configuration: configuration, # handed over from the main Ractor
  #     logger: Metanorma::Context::PortLogger.new(log_port))
  #
  # Everything mutable and per-Ractor lives here: the {Configuration}
  # (logs allowlist), the per-document logger, the {Generic} flavor
  # configuration, and a per-Context memo for derived caches (XPath
  # namespace cache, pubid parse memo, ...). Global read-only data stays
  # in shared constants.
  class Context
    CONTEXT_KEY = :__metanorma_context__

    # Logger for this Ractor's work. A ::Logger-shaped object; see
    # {PortLogger} for a per-document sink shared across workers.
    attr_accessor :logger

    # The Metanorma::Generic::Configuration for this Ractor.
    attr_accessor :generic_configuration

    # The Relaton::Logger::Configuration for this Ractor.
    attr_accessor :relaton_logger_configuration

    # The frozen Metanorma::Log::Configuration for this Ractor's Precono
    # channels (see Metanorma::Log.configure); nil means the default
    # configuration (NullHandler).
    attr_accessor :log_configuration

    # Optional callable observing compile stage boundaries:
    #   reporter.call(stage_name, :start)
    #   reporter.call(stage_name, :done, seconds, completed?)
    # Used by CLI progress monitors; nil when nobody listens.
    attr_accessor :stage_reporter

    # Optional shareable Ractor::Port of the serialized PDF service:
    # when bound, PDF rendering is delegated to that service instead of
    # spawning a JVM inside this Ractor (see Output::XslfoPdf#convert).
    attr_accessor :pdf_service

    attr_writer :configuration

    def initialize(configuration: nil, generic_configuration: nil,
                   relaton_logger_configuration: nil, logger: nil,
                   stage_reporter: nil, pdf_service: nil,
                   log_configuration: nil)
      @configuration = configuration
      @generic_configuration = generic_configuration
      @relaton_logger_configuration = relaton_logger_configuration
      @logger = logger
      @stage_reporter = stage_reporter
      @pdf_service = pdf_service
      @log_configuration = log_configuration
      @memo = {}
      @mutexes = {}
      @counters = {}
    end

    def configuration
      @configuration ||= Configuration.new
    end

    # The value stored for +key+ in this Context, built by the block on
    # first use.
    def fetch(key)
      return @memo[key] if @memo.key?(key)

      @memo[key] = yield
    end

    def reset!(key)
      @memo.delete(key)
      nil
    end

    # Next value of the named counter: 0 the first time it is asked for,
    # then 1, 2, ... Threads of the same Ractor share the Context, so the
    # increment runs under the counter's mutex.
    #
    # A library that keeps a counter in a class or module ivar cannot
    # increment it in a worker Ractor (only the main Ractor may write one);
    # its RactorSeal override keeps the counter here instead — see
    # Metanorma::Compile::RactorSeal::ExtensionsSeal#next_auto_id.
    def next_counter(key)
      synchronize(key) { @counters[key] = (@counters[key] || -1) + 1 }
    end

    # Run the block holding the Context's mutex for +key+. Threads of the
    # same Ractor share the Context, so this makes concurrent first-use
    # construction safe.
    def synchronize(key, &)
      (@mutexes[key] ||= Mutex.new).synchronize(&)
    end

    class << self
      def current
        Ractor.current[CONTEXT_KEY] ||= new
      end

      def current=(context)
        Ractor.current[CONTEXT_KEY] = context
      end
    end

    # A ::Logger that sends every record through a side-channel port
    # (Fractor::Port / Ractor::Port) instead of writing to an IO. The port
    # is shareable, so one port created per document can receive the logs
    # of every worker compiling it; records arrive as
    # <tt>[:log, severity, message]</tt>:
    #
    #   port = Fractor::Port.new
    #   logger = PortLogger.new(port)
    #   # in a worker:
    #   logger.warn("...")   # sends [:log, "WARN", "..."] to the port
    class PortLogger < ::Logger
      def initialize(port, level: ::Logger::INFO)
        super(nil)
        @port = port
        self.level = level
      end

      def add(severity, message = nil, progname = nil)
        severity ||= ::Logger::UNKNOWN
        return self if severity < level

        message = block_given? ? yield : progname if message.nil?
        @port.send([:log, ::Logger::SEV_LABEL[severity], message.to_s])
        self
      end
    end
  end
end
