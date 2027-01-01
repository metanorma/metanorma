# frozen_string_literal: true

require "base64"
require "eikogram/svg"
require "marcel"
require "stringio"

module Metanorma
  module Image
    # The one place Eikogram's SVG model is reached: data URI path
    # resolution and encoding, svgmap processing, id disambiguation and
    # SvgDocument suffixing all go through here.
    module Svg
      DATA_URI = /\Adata:(?<mime>[^;,]+)(?<params>[^,]*),(?<data>.*)\z/m
      private_constant :DATA_URI

      module_function

      def datauri(uri, local_dir = ".")
        Eikogram::Svg::Utils.datauri(uri, local_dir)
      end

      def datauri?(uri)
        Eikogram::Svg::Utils.datauri?(uri)
      end

      def url?(url)
        Eikogram::Svg::Utils.url?(url)
      end

      def absolute_path?(uri)
        Eikogram::Svg::Utils.absolute_path?(uri)
      end

      def svgmap_rewrite_path(src, local_dir)
        Eikogram::Svg::Utils.svgmap_rewrite0_path(src, local_dir)
      end

      def datauri2mime(uri)
        Eikogram::Svg::Utils.datauri2mime(uri)
      end

      # The media type of a data URI (detected from its bytes), or of a
      # path (from its extension) or bytes.
      def mime_type(source)
        source = source.to_s
        if datauri?(source)
          decoded = decode_datauri(source)
          if decoded
            Marcel::MimeType.for(StringIO.new(decoded.fetch(:bytes)),
                                  declared_type: decoded.fetch(:mime))
          else
            datauri2mime(source)&.first
          end
        elsif !source.include?("\0") && File.file?(source)
          Marcel::MimeType.for(name: source)
        else
          Marcel::MimeType.for(StringIO.new(source))
        end
      end

      # Decodes a base64 data URI into its declared media type and bytes,
      # or nil when the URI is not a base64 data URI. Accepts the
      # `;charset=...` parameter that SVG data URIs carry.
      def decode_datauri(uri)
        match = DATA_URI.match(uri.to_s)
        return nil unless match

        return nil unless match[:params].split(";").include?("base64")

        { mime: match[:mime], bytes: Base64.decode64(match[:data]) }
      end

      def datauri_from_bytes(bytes, mime:)
        "data:#{mime};base64,#{Base64.strict_encode64(bytes)}"
      end

      # The data URI of an image element that carries inline SVG (or an
      # SVG data URI or path) — the Svg.from_node contract.
      def datauri_from_svg_node(node)
        vector = Eikogram::Svg::Svg.from_node(node)
        Eikogram::Svg::Datauri.from_vector(vector).content
      end

      def datauri_from_svg_content(content)
        vector = Eikogram::Svg::Svg.from_content(content)
        Eikogram::Svg::Datauri.from_vector(vector).content
      end

      # Processes //svgmap elements in place on +docxml+ (and returns the
      # processed document).
      def svgmap(docxml, local_dir = "", id_suffix: nil)
        Eikogram::Svg::SvgMapping.new(docxml, local_dir,
                                      id_suffix: id_suffix).call
      end

      # Suffixes every id present in +duplicate_ids+ with +suffix+ and
      # rewrites every reference form to match; returns the rewritten XML.
      def disambiguate_ids(content, suffix, duplicate_ids)
        Eikogram::Svg::SvgIdDisambiguator.rewrite(content, suffix,
                                                  duplicate_ids)
      end

      # Suffixes every id in an SVG document (and its CSS references)
      # with +suffix+; returns the rewritten SVG content.
      def suffix_ids(content, suffix)
        doc = Eikogram::Svg::SvgDocument.new(content)
        doc.suffix_ids(suffix)
        doc.content
      end

      # Resolves the Eikogram::Svg classes this adapter calls, so the seal
      # step loads them in the main Ractor before worker Ractors start.
      # Marcel's lookup tables are plain mutable hashes/arrays at load;
      # freezing them shareable lets a worker Ractor resolve media types.
      def prepare_ractor_state!
        %i[ROOT_XML TYPE_EXTS TYPE_PARENTS EXTENSIONS TYPE_ALIASES MAGIC]
          .each do |name|
            next unless ::Marcel.const_defined?(name, false)

            table = ::Marcel.const_get(name, false)
            Ractor.make_shareable(table) unless Ractor.shareable?(table)
          end
        [Eikogram::Svg::Utils, Eikogram::Svg::Datauri, Eikogram::Svg::Svg,
         Eikogram::Svg::SvgMapping, Eikogram::Svg::SvgIdDisambiguator,
         Eikogram::Svg::SvgDocument]
        nil
      end
    end
  end
end
