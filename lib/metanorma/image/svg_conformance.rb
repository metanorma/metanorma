# frozen_string_literal: true

require "pathname"
require "rexml/document"
require "eikogram/svg/conform"
require_relative "claricle_backend"

module Metanorma
  module Image
    # The SVG conformance and repair boundary: Claricle's well-formedness
    # gate and deterministic repair (XML 1.0 illegal characters, missing
    # root namespace, misplaced declaration, safe profile remediations)
    # and Eikogram::Svg::Conform's profile validation and remediation.
    module SvgConformance
      # XML 1.0 Char excludes C0 controls other than tab/LF/CR and the two
      # noncharacters below (the same set Claricle's repair pre-pass strips).
      ILLEGAL_XML_CHARACTERS =
        /[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]/u
      private_constant :ILLEGAL_XML_CHARACTERS

      module_function

      # Claricle conformance report for +source+ (a path, data URI or image
      # bytes). Without +profile+ Claricle's base profile runs the REXML
      # well-formedness gate plus the namespace and viewBox checks.
      def report(source, profile: nil)
        image = svg_image(source)
        if profile
          image.conformance_report(profile: profile)
        else
          image.conformance_report
        end
      end

      # Claricle deterministic repair for +source+; returns a
      # Claricle::Models::RepairResult whose #output holds the repaired
      # bytes and whose #fixes lists the applied fixes.
      def repair(source, profile: nil)
        image = svg_image(source)
        profile ? image.repair(profile: profile) : image.repair
      end

      # Loads a profile shipped by eikogram-svg by +name+.
      def profile(name)
        Eikogram::Svg::Conform::Profiles.get(name.to_sym)
      end

      # Loads a profile YAML file (the owned Metanorma profile or a flavor
      # profile) as an Eikogram conform profile.
      def profile_file(path)
        Eikogram::Svg::Conform::Profile.load_from_file(path)
      end

      # A conform validator in the requested mode.
      def validator(mode: :sax)
        Eikogram::Svg::Conform::Validator.new(mode: mode)
      end

      # Validates +svg+ (SVG markup, a path, or a Moxml/Leptris node)
      # against +profile+ (a profile object or a shipped profile name).
      # Returns an Eikogram::Svg::Conform::ValidationResult.
      def validate(svg, profile:)
        profile = self.profile(profile) unless profile.is_a?(Eikogram::Svg::Conform::Profile)
        validator.validate(svg, profile: profile)
      end

      def remediation_engine(profile)
        Eikogram::Svg::Conform::RemediationEngine.new(profile)
      end

      def document(content)
        Eikogram::Svg::Conform::Document.from_content(content)
      end

      # The 1-based [line, column] of the first XML 1.0 illegal character
      # in +content+, or nil.
      def illegal_character_position(content)
        text = content.to_s.dup.force_encoding(Encoding::UTF_8)
        return nil unless text.valid_encoding?

        match = ILLEGAL_XML_CHARACTERS.match(text)
        return nil unless match

        index = match.begin(0)
        line = text[0...index].count("\n") + 1
        last_newline = index.positive? ? text.rindex("\n", index - 1) : nil
        [line, index - (last_newline || -1)]
      end

      # The REXML parse position for malformed content as [line, column];
      # REXML's column is unreliable, so only the line is reported.
      def parse_position(path)
        ::REXML::Document.new(::File.read(path))
        nil
      rescue ::REXML::ParseException => e
        e.line ? [e.line, nil] : nil
      rescue ::EncodingError, ::ArgumentError
        nil
      end

      # A Claricle::Image for an SVG source. A path the detector does not
      # recognise (e.g. a root element missing the SVG namespace, or
      # unquoted attributes) is still an SVG source for Metanorma: pin the
      # format so the well-formedness/repair path reports on it instead of
      # raising UnknownFormat.
      def svg_image(source)
        ClaricleBackend.image(source, format: :svg)
      rescue ::Claricle::UnknownFormat
        bytes = source_bytes(source)
        raise unless bytes

        ClaricleBackend.image(bytes, format: :svg)
      end

      def source_bytes(source)
        case source
        when Pathname then ::File.binread(source)
        when String
          ::File.binread(source) if ClaricleBackend.file_path?(source)
        end
      end
    end
  end
end
