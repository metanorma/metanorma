# frozen_string_literal: true

module Metanorma
  module Html
    # Intrinsic pixel dimensions of a raster image file, read from its
    # header without decoding the pixels (PNG, GIF, JPEG, WebP). Used to
    # emit width/height attributes so the browser reserves the aspect
    # ratio before the image loads.
    module ImageDimensions
      PNG_SIGNATURE = "\x89PNG\r\n\x1A\n".b.freeze
      SOF_MARKERS = ((0xC0..0xCF).to_a - [0xC4, 0xC8, 0xCC]).freeze

      module_function

      def read(path)
        data = File.binread(path)
        width, height =
          if data.start_with?(PNG_SIGNATURE) then png(data)
          elsif data.start_with?("GIF87a", "GIF89a") then gif(data)
          elsif data.byteslice(0, 2) == "\xFF\xD8".b then jpeg(data)
          elsif data.byteslice(0, 4) == "RIFF" && data.byteslice(8, 4) == "WEBP"
            webp(data)
          end
        return nil unless width.is_a?(Integer) && height.is_a?(Integer)
        return nil if width <= 0 || height <= 0

        [width, height]
      rescue SystemCallError, IOError
        nil
      end

      # IHDR: signature(8) length(4) type(4) width(4) height(4)
      def png(data)
        return nil unless data.byteslice(12, 4) == "IHDR"

        data.byteslice(16, 8).unpack("NN")
      end

      def gif(data)
        data.byteslice(6, 4).unpack("vv")
      end

      def jpeg(data)
        i = 2
        n = data.bytesize
        while i + 3 < n
          break unless data.getbyte(i) == 0xFF

          marker = data.getbyte(i + 1)
          i += 2
          while marker == 0xFF
            marker = data.getbyte(i)
            i += 1
          end
          next if marker == 0x01 || (0xD0..0xD8).cover?(marker)
          break if marker == 0xD9 || marker == 0xDA

          length = data.byteslice(i, 2)&.unpack1("n")
          break if length.nil? || length < 2

          if SOF_MARKERS.include?(marker)
            height, width = data.byteslice(i + 3, 4).unpack("nn")
            return [width, height]
          end
          i += length
        end
        nil
      end

      def webp(data)
        offset = 12
        while offset + 8 <= data.bytesize
          fourcc = data.byteslice(offset, 4)
          size = data.byteslice(offset + 4, 4).unpack1("V")
          body = offset + 8
          case fourcc
          when "VP8X"
            return webp_extended(data, body)
          when "VP8 "
            return webp_lossy(data, body)
          when "VP8L"
            return webp_lossless(data, body)
          end
          offset = body + size + (size.odd? ? 1 : 0)
        end
        nil
      end

      def webp_extended(data, body)
        width = le24(data, body + 4) + 1
        height = le24(data, body + 7) + 1
        [width, height]
      end

      def le24(data, offset)
        data.getbyte(offset) | (data.getbyte(offset + 1) << 8) |
          (data.getbyte(offset + 2) << 16)
      end

      def webp_lossy(data, body)
        return nil unless data.byteslice(body + 3, 3) == "\x9D\x01\x2A".b

        width = data.byteslice(body + 6, 2).unpack1("v") & 0x3FFF
        height = data.byteslice(body + 8, 2).unpack1("v") & 0x3FFF
        [width, height]
      end

      def webp_lossless(data, body)
        bits = data.byteslice(body + 1, 4).unpack1("V")
        return nil unless bits

        [(bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1]
      end
    end
  end
end
