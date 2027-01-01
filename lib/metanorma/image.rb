# frozen_string_literal: true

require_relative "image/size"
require_relative "image/svg"
require_relative "image/claricle_backend"
require_relative "image/conversion"
require_relative "image/inspection"
require_relative "image/svg_conformance"

module Metanorma
  # The single image-processing service between Metanorma and the image
  # libraries: Claricle (detection, inspection, conversion), Eikogram::Svg
  # (SVG documents, svgmap, id disambiguation, data URIs) and image_size
  # (the raster fallback for formats Claricle does not inspect). Flavors
  # call this module for image work and never require those gems directly.
  #
  # Ractor contract: Claricle and Eikogram::Svg are loaded in the main
  # Ractor when this file loads, and both keep their mutable state per
  # Ractor (Claricle::Context, Eikogram::Svg.context). The adapter's own
  # constants are frozen/shareable; {publish_ractor_state!} runs from
  # Metanorma::Compile::RactorSeal.seal! to load the conversion stack,
  # lazy inspection delegates and Eikogram classes in the main Ractor and
  # seal this namespace, so worker Ractors may call inspection/dimensions
  # (Claricle inspection and the image_size raster fallback), data-URI and
  # SVG operations after seal!. EMF parse/serialize remains a main-Ractor
  # operation on eikogram-emf 0.2.x platform gems (its Fiddle lane refuses
  # a worker Ractor and the magnus lane is absent there); the delegates
  # raise Eikogram::Emf::MainRactorRequiredError in a worker, surfaced as
  # Claricle::ConversionError.
  module Image
    module_function

    # Publish this namespace's own constants as shareable data for worker
    # Ractors; called from the main Ractor's seal step.
    def publish_ractor_state!
      unless defined?(Metanorma::Core::RactorPublication)
        require_relative "core/ractor_publication"
      end
      Svg.prepare_ractor_state!
      ClaricleBackend.prepare_ractor_state!
      Metanorma::Core::RactorPublication.publish_constants!(self,
                                                           tolerant: true)
    end

    # --- Data URI and path utilities ---

    # Data URI for +uri+ (already a data URI or URL -> unchanged), resolved
    # against +local_dir+ then the working directory.
    def datauri(uri, local_dir = ".")
      Svg.datauri(uri, local_dir)
    end

    def datauri?(uri)
      Svg.datauri?(uri)
    end

    def url?(url)
      Svg.url?(url)
    end

    def absolute_path?(uri)
      Svg.absolute_path?(uri)
    end

    # Resolves an img src (a data URI is materialised to a temp file) for
    # a file read; the Eikogram svgmap_rewrite0_path contract.
    def svgmap_rewrite_path(src, local_dir)
      Svg.svgmap_rewrite_path(src, local_dir)
    end

    # MIME types for a data URI, detected from its bytes.
    def datauri2mime(uri)
      Svg.datauri2mime(uri)
    end

    # Media type of a data URI (detected), a path (by extension) or bytes.
    def mime_type(source)
      Svg.mime_type(source)
    end

    def decode_datauri(uri)
      Svg.decode_datauri(uri)
    end

    def datauri_from_bytes(bytes, mime:)
      Svg.datauri_from_bytes(bytes, mime: mime)
    end

    # --- SVG document operations ---

    # Processes //svgmap elements in +docxml+ (in place) and returns the
    # processed document.
    def svgmap(docxml, local_dir = "", id_suffix: nil)
      Svg.svgmap(docxml, local_dir, id_suffix: id_suffix)
    end

    # Rewrites the ids in +duplicate_ids+ with +suffix+ and every reference
    # to them; returns the rewritten XML.
    def disambiguate_ids(content, suffix, duplicate_ids)
      Svg.disambiguate_ids(content, suffix, duplicate_ids)
    end

    # Suffixes every id in an SVG document with +suffix+; returns the
    # rewritten SVG.
    def suffix_ids(content, suffix)
      Svg.suffix_ids(content, suffix)
    end

    # Data URI of an image element carrying inline SVG, an SVG data URI or
    # a file path.
    def svg_datauri(node)
      Svg.datauri_from_svg_node(node)
    end

    def datauri_from_svg_content(content)
      Svg.datauri_from_svg_content(content)
    end

    # --- SVG conformance and repair ---

    # Claricle's SVG conformance report for +source+ (path, data URI or
    # bytes). The default profile runs the REXML well-formedness gate
    # (illegal XML 1.0 characters included) plus namespace/viewBox checks.
    def svg_conformance_report(source, profile: nil)
      SvgConformance.report(source, profile: profile)
    end

    # Claricle's deterministic repair for +source+: a
    # Claricle::Models::RepairResult with the repaired bytes in #output
    # and the applied fixes in #fixes.
    def svg_repair(source, profile: nil)
      SvgConformance.repair(source, profile: profile)
    end

    # A profile shipped by eikogram-svg by name, or loaded from a profile
    # YAML file (the owned Metanorma profile / flavor profile).
    def svg_conform_profile(name)
      SvgConformance.profile(name)
    end

    def svg_conform_profile_file(path)
      SvgConformance.profile_file(path)
    end

    # An Eikogram::Svg::Conform validator (SAX by default, as inline SVG
    # validation uses).
    def svg_conform_validator(mode: :sax)
      SvgConformance.validator(mode: mode)
    end

    # Validates +svg+ (markup, path or Moxml/Leptris node) against
    # +profile+; returns an Eikogram::Svg::Conform::ValidationResult.
    def svg_conform_validate(svg, profile:)
      SvgConformance.validate(svg, profile: profile)
    end

    def svg_conform_remediation_engine(profile)
      SvgConformance.remediation_engine(profile)
    end

    def svg_conform_document(content)
      SvgConformance.document(content)
    end

    # The 1-based [line, column] of the first XML 1.0 illegal character
    # in +content+, or nil; and the REXML parse position [line, column]
    # for malformed content at +path+.
    def svg_illegal_character_position(content)
      SvgConformance.illegal_character_position(content)
    end

    def svg_parse_position(path)
      SvgConformance.parse_position(path)
    end

    # --- Inspection and dimensions ---

    def inspection(source, format: nil)
      Inspection.inspection(source, format: format)
    end

    # Intrinsic dimensions of a path or bytes as a Metanorma::Image::Size
    # in pixels, or nil when unreadable.
    def dimensions(source)
      Inspection.dimensions(source)
    end

    # --- Conversions ---

    # Converts a path, data URI or bytes to +to+, returning the
    # Claricle::Models::Conversion (its #content holds the bytes).
    def convert(source, to:, format: nil)
      Conversion.convert(source, to: to, format: format)
    end

    def emf_datauri(path)
      Conversion.emf_datauri(path)
    end

    def emf_to_svg(datauri)
      Conversion.emf_to_svg(datauri)
    end

    def eps_node_to_svg(node)
      Conversion.eps_node_to_svg(node)
    end

    def svg_node_to_emf(node)
      Conversion.svg_node_to_emf(node)
    end

    def write_temp(bytes, extension)
      Conversion.write_temp(bytes, extension)
    end
  end
end
