# frozen_string_literal: true

require "logger"
require_relative "../../utils"

module Metanorma
  class Compile
    class Contract < ::Lutaml::Model::Serializable
      # Diagnostics log for a contract compile: records every entry with
      # the same behavior as Metanorma::Utils::Log, but never prints it to
      # stderr; the Result carries the typed diagnostics.
      class CaptureLog < Metanorma::Utils::Log
        def display_entry(_category, _loc, _msg, _display)
          nil
        end
      end

      # ::Logger sink for Metanorma::Util.log during a contract compile.
      # Lines are collected on the Context instead of written to stdout.
      class CaptureLogger < ::Logger
        attr_reader :lines

        def initialize
          super(nil)
          @lines = []
        end

        def add(severity, message = nil, progname = nil)
          severity ||= ::Logger::UNKNOWN
          message = block_given? ? yield : progname if message.nil?
          @lines << [::Logger::SEV_LABEL[severity] || severity.to_s,
                     message.to_s]
          true
        end
      end
    end
  end
end
