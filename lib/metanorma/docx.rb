# frozen_string_literal: true

require "uniword"
require "metanorma/document"
require_relative "standoc/document"

module Metanorma
  # Basic presentation XML to DOCX converter, shared by every flavor
  # without a DOCX layout of its own (metanorma/metanorma#1930).
  #
  #   presentation XML -> <Flavor>::Document::Root -> Adapter
  #     -> Uniword builders -> .docx package
  #
  # Built from the generic part of metanorma-iso's DOCX adapter
  # (lib/isodoc/iso/docx): the renderers, the inline renderer, the
  # walker and registry. The ISO cover, boilerplate page layout,
  # header/footer and template styling stay in metanorma-iso; the
  # boilerplate statements render here as plain text after the title
  # (BoilerplateRenderer). The styles here are defined
  # at conversion time from style_mapping.yml (StyleSheet).
  module Docx
    autoload :Adapter, "metanorma/docx/adapter"
    autoload :BoilerplateRenderer, "metanorma/docx/boilerplate_renderer"
    autoload :BoxWrapper, "metanorma/docx/box_wrapper"
    autoload :ColophonRenderer, "metanorma/docx/colophon_renderer"
    autoload :CommentRenderer, "metanorma/docx/comment_renderer"
    autoload :Context, "metanorma/docx/context"
    autoload :Counter, "metanorma/docx/context"
    autoload :CoreProperties, "metanorma/docx/core_properties"
    autoload :FormulaRenderer, "metanorma/docx/formula_renderer"
    autoload :IndexsectRenderer, "metanorma/docx/indexsect_renderer"
    autoload :InlineRenderer, "metanorma/docx/inline"
    autoload :InlineRenderers, "metanorma/docx/inline_renderers"
    autoload :MathConversion, "metanorma/docx/math_conversion"
    autoload :ModelUtils, "metanorma/docx/model_utils"
    autoload :PreParsePruner, "metanorma/docx/pre_parse_pruner"
    autoload :PrefaceRenderer, "metanorma/docx/preface_renderer"
    autoload :Renderers, "metanorma/docx/renderers"
    autoload :SourcecodeRenderer, "metanorma/docx/sourcecode_renderer"
    autoload :StyleMapping, "metanorma/docx/style_mapping"
    autoload :StyleResolver, "metanorma/docx/style_resolver"
    autoload :StyleSheet, "metanorma/docx/style_sheet"
    autoload :TocBuilder, "metanorma/docx/toc_builder"
    autoload :UnknownStyleError, "metanorma/docx/errors"
    autoload :XmlPreparer, "metanorma/docx/xml_preparer"

    # Convert presentation XML (a string or a file path) to a DOCX
    # package at +output_path+. +root_class+ is the flavor's document
    # root model; the standoc root covers every standoc-based flavor.
    def self.convert(xml_input, output_path,
                     root_class: Metanorma::Standoc::Document::Root, **)
      Adapter.new(root_class: root_class, **)
        .convert(xml_input, output_path)
    end

    # The Word output converter of standoc, generic and every flavor
    # without a DOCX adapter of its own, for both the +doc+ and the +docx+
    # format. +doc+ is another name for +docx+: the file written is always
    # a DOCX package with a .docx name. DOCX content is never written to a
    # .doc file; a .doc target is renamed to .docx.
    #
    # It answers the +convert+ call the processors and the Asciidoctor
    # +outputs+ step make on their output converters.
    class Converter
      # Output file name for +path+: a .doc name becomes .docx.
      def self.docx_path(path)
        path.sub(/\.doc\z/i, ".docx")
      end

      attr_reader :options

      def initialize(options = {})
        @options = options
      end

      # @param input_filename [String] presentation XML file path
      # @param file [String, #to_s, nil] presentation XML; read from
      #   +input_filename+ when nil
      # @param _debug [Boolean] unused; kept for the converter signature
      # @param output_filename [String, nil] destination; defaults to
      #   +input_filename+ with a .docx extension. A .doc name is written
      #   as .docx.
      # @return [String] the path written
      # rubocop:disable Style/OptionalBooleanParameter -- positional, the
      # IsoDoc::Convert#convert signature callers already use
      def convert(input_filename, file = nil, _debug = false,
                  output_filename = nil)
        output_filename = self.class.docx_path(
          output_filename ||
            "#{input_filename.sub(/(\.presentation)?\.xml\z/, '')}.docx",
        )
        Docx.convert(file || input_filename, output_filename)
        output_filename
      end
      # rubocop:enable Style/OptionalBooleanParameter
    end
  end
end
