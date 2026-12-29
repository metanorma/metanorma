# frozen_string_literal: true

require_relative "../log"

module Metanorma
  class Compile
    class PhaseTimer
      MODES = %i[off stages profile].freeze
      OFF_VALUES = ["0", "false", "no", "off"].freeze

      def self.mode(options = {})
        options[:profile].nil? or return options[:profile] ? :profile : :off
        value = ENV["METANORMA_PROFILE"].to_s.strip.downcase
        return :stages if value.empty?

        OFF_VALUES.include?(value) ? :off : :profile
      end

      def initialize(mode, source = nil)
        MODES.include?(mode) or
          raise ArgumentError, "unknown PhaseTimer mode: #{mode.inspect}"
        @mode = mode
        @source = source
        @source_suffix = source ? " (#{source})" : ""
        @start = now
        @lock = Mutex.new
      end

      def enabled?
        @mode != :off
      end

      # Run the block, logging its duration as phase +name+. Safe to call
      # from WorkersPool threads. Reports stage boundaries to the
      # Context's stage_reporter when one is bound (progress monitors).
      # Timings are emitted on the metanorma.compile Precono channel.
      def time(name)
        reporter = Metanorma::Context.current.stage_reporter
        reporter&.call(name, :start)
        t0 = now
        completed = false
        begin
          result = yield
          completed = true
          result
        ensure
          secs = now - t0
          reporter&.call(name, :done, secs, completed)
          log_phase(name, secs, completed) if enabled?
        end
      end

      # Log the time elapsed since the timer was created
      def report
        enabled? or return
        log_total(now - @start)
      end

      private

      def log_phase(name, secs, completed)
        attributes = phase_attributes(name, secs)
        attributes["metanorma.completed"] = completed
        if @mode == :profile
          log("[metanorma] Timing: #{name}: #{format_precise_seconds(secs)}",
              :info, attributes)
        else
          outcome = completed ? "" : "failed after "
          log("[metanorma] Info: Stage #{name}#{@source_suffix}: " \
              "#{outcome}#{format_rounded_seconds(secs)}", :warn, attributes)
        end
      end

      def log_total(secs)
        attributes = phase_attributes("total", secs)
        if @mode == :profile
          log("[metanorma] Timing: total: #{format_precise_seconds(secs)}",
              :info, attributes)
        else
          log("[metanorma] Info: Compile total#{@source_suffix}: " \
              "#{format_rounded_seconds(secs)}", :warn, attributes)
        end
      end

      def phase_attributes(name, secs)
        attributes = {
          "metanorma.phase" => name,
          "metanorma.duration_ms" => (secs * 1000).round(3),
        }
        @source and attributes["metanorma.source"] = @source
        attributes
      end

      def log(msg, level, attributes = {})
        @lock.synchronize do
          Metanorma::Log.logger(Metanorma::Log::COMPILE_CHANNEL)
            .add(level, msg, attributes: attributes)
        end
      end

      def now
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end

      def format_precise_seconds(secs)
        format("%.3fs", secs)
      end

      def format_rounded_seconds(secs)
        format("%.1fs", secs)
      end
    end
  end
end
