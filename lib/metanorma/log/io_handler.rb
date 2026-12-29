# frozen_string_literal: true

module Metanorma
  module Log
    # Text sink: writes each event's formatted message to an IO. With no
    # IO given it resolves the current $stdout on every call, so a host
    # that redirects $stdout (a CLI presenter, a spec) sees the output.
    class IOHandler
      def initialize(io = nil, formatter: nil, &block)
        @io = io
        @formatter = formatter || block
      end

      def call(event)
        io = @io || $stdout
        io.write(format_event(event))
        io.flush if io.respond_to?(:flush)
        nil
      end

      private

      def format_event(event)
        return @formatter.call(event) if @formatter

        "#{event.message}\n"
      end
    end
  end
end
