# frozen_string_literal: true

require "pathname"
require_relative "svg"

module Metanorma
  module Image
    # The one place the Claricle gem is loaded and called. Everything the
    # core and flavors ask of detection, inspection or conversion enters
    # through here.
    module ClaricleBackend
      module_function

      def claricle
        require "claricle"
        ::Claricle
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
