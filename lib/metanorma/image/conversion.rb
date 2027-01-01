# frozen_string_literal: true

require "tmpdir"
require_relative "claricle_backend"

module Metanorma
  module Image
    # Image conversions through Claricle, plus the node-to-bytes source
    # extraction the presentation pass needs (inline SVG, inline EPS,
    # EMF data URIs).
    module Conversion
      module_function

      # Converts +source+ (a Pathname, file path, base64 data URI or image
      # bytes) to +to+ and returns the Claricle::Models::Conversion
      # (its #content is the converted bytes). +format+ pins the source
      # format when the source is bytes whose format cannot be detected.
      def convert(source, to:, format: nil)
        ClaricleBackend.image(source, format: format).convert(to: to.to_sym)
      end

      # Data URI of an EMF file, as the presentation pass embeds it:
      # data:image/emf;base64,...
      def emf_datauri(path)
        Svg.datauri_from_bytes(File.binread(path), mime: "image/emf")
      end

      # Converts an EMF data URI (image/emf or application/x-msmetafile)
      # to SVG bytes.
      def emf_to_svg(datauri)
        bytes, = decode_datauri!(datauri)
        ClaricleBackend.image(bytes, format: :emf).convert(to: :svg).content
      end

      # Converts an EPS image node (inline EPS text, an EPS data URI or a
      # file path) to SVG bytes.
      def eps_node_to_svg(node)
        bytes, format = node_source(node, :eps)
        ClaricleBackend.image(bytes, format: format).convert(to: :svg).content
      end

      # Converts an SVG image node (inline <svg> child, an SVG data URI or
      # a file path) to EMF bytes.
      def svg_node_to_emf(node)
        bytes, format = node_source(node, :svg)
        ClaricleBackend.image(bytes, format: format).convert(to: :emf).content
      end

      # Writes +bytes+ to a fresh temporary file and returns its path. The
      # directory is not removed: the path is handed to the renderer, as
      # the legacy vector writer's temp path was.
      def write_temp(bytes, extension)
        dir = Dir.mktmpdir
        path = File.join(dir, "image.#{extension}")
        File.binwrite(path, bytes)
        path
      end

      # Extracts the source bytes for an image node, in the forms the
      # legacy node readers accepted:
      #   :eps - inline text when the node has text, else data URI or file
      #   :svg - an inline <svg> child, else data URI or file
      def node_source(node, format)
        if format == :eps
          text = node.text.to_s
          return [node.children.to_xml, :eps] unless text.strip.empty?

          uri = node["src"].to_s
          return [decode_datauri!(uri).first, :eps] if Svg.datauri?(uri)

          [File.binread(uri), :eps]
        else
          first = node.elements&.first
          if first && first.name.to_s == "svg"
            return [node.children.to_xml, :svg]
          end

          uri = node["src"].to_s
          return [decode_datauri!(uri).first, :svg] if Svg.datauri?(uri)

          [File.binread(uri), :svg]
        end
      end

      def decode_datauri!(uri)
        decoded = Svg.decode_datauri(uri)
        raise ArgumentError, "not a base64 data URI: #{uri.to_s[0, 40]}" unless decoded

        [decoded.fetch(:bytes), decoded.fetch(:mime)]
      end
    end
  end
end
