# frozen_string_literal: true

require "claricle"
require "pathname"
require_relative "svg"

module Metanorma
  module Image
    # The one place the Claricle gem is loaded and called. Everything the
    # core and flavors ask of detection, inspection or conversion enters
    # through here.
    #
    # Ractor contract: Claricle is required here, in the main Ractor, when
    # the image adapter loads (so `require "metanorma"` seeds Claricle's
    # global read-only tables before worker Ractors exist). Claricle keeps
    # all per-run state in Claricle::Context, which is per Ractor.
    module ClaricleBackend
      module_function

      def claricle
        ::Claricle
      end

      # Delegate gems Claricle loads lazily on first inspection or
      # conversion; the main Ractor loads them at seal time so a worker
      # Ractor on Ruby 3.3 never has to require them.
      DELEGATE_REQUIRES = %w[
        eikogram-ps eikogram-pdf eikogram/cgm eikogram/svg/conform
        eikopixel-png fontisan stringio
      ].freeze
      private_constant :DELEGATE_REQUIRES

      # Loads the conversion stack and lazy inspection delegates in the
      # calling Ractor. The seal step calls this from the main Ractor so a
      # worker Ractor's first inspection or conversion finds them already
      # loaded.
      def prepare_ractor_state!
        claricle
        DELEGATE_REQUIRES.each { |feature| require feature }
        # ConversionEngine is a private constant of the Claricle gem;
        # const_get is the only way to reach its preload hook.
        if claricle.const_defined?(:ConversionEngine, false)
          claricle.const_get(:ConversionEngine).load!
        end
        nil
      end

      # A Claricle::Image for +source+, which may be a Pathname, a file
      # path, a base64 data URI or image bytes.
      def image(source, format: nil)
        case source
        when Pathname
          claricle::Image.from_path(source)
        when String
          if (decoded = Svg.decode_datauri(source))
            claricle::Image.from_content(decoded.fetch(:bytes), format: format)
          elsif file_path?(source)
            claricle::Image.from_path(source)
          else
            claricle::Image.from_content(source, format: format)
          end
        else
          raise ArgumentError,
                "unsupported image source: #{source.class}"
        end
      end

      # True when +source+ names a readable file. Bytes carrying a NUL
      # cannot be a path on POSIX, so they never reach File.file?.
      def file_path?(source)
        return false if source.nil? || source.include?("\0")

        File.file?(source)
      rescue ArgumentError
        false
      end
    end
  end
end
