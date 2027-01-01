# frozen_string_literal: true

require_relative "claricle_backend"

module Metanorma
  module Image
    # Image inspection and intrinsic dimensions: Claricle's inspection is
    # the primary source; raster formats Claricle does not handle (JPEG,
    # GIF, and the rest of the image_size family) fall back to image_size.
    module Inspection
      module_function

      # The Claricle inspection for +source+ (a Pathname, file path, base64
      # data URI or image bytes): format, width, height, dpi, parse status.
      def inspection(source, format: nil)
        ClaricleBackend.image(source, format: format).inspection
      end

      # Intrinsic dimensions as a Metanorma::Image::Size in pixels, or nil
      # when the image's size cannot be read.
      def dimensions(source)
        info = inspection(source)
        if info && info.parse_status == "ok" &&
            !info.width.nil? && !info.height.nil?
          return Size.new(info.width, info.height)
        end

        raster_dimensions(source)
      rescue ::Claricle::Error, SystemCallError
        raster_dimensions(source)
      end

      # Raster fallback for formats Claricle does not inspect.
      def raster_dimensions(source)
        require "image_size"
        info = raster_info(source)
        return nil unless info && info.format

        width = info.width
        height = info.height
        return nil if width.nil? && height.nil?

        Size.new(width, height)
      rescue StandardError
        nil
      end

      def raster_info(source)
        case source
        when Pathname
          ImageSize.path(source)
        when String
          if (decoded = Svg.decode_datauri(source))
            ImageSize.new(decoded.fetch(:bytes))
          elsif ClaricleBackend.file_path?(source)
            ImageSize.path(source)
          else
            ImageSize.new(source)
          end
        end
      end
    end
  end
end
