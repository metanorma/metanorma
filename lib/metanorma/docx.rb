# frozen_string_literal: true

require_relative "activation"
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
  # walker and registry. The ISO cover, boilerplate page layout and
  # template styling stay in metanorma-iso; here the bibdata renders as
  # plain cover lines after the title (CoverRenderer), the boilerplate
  # statements as plain text after them (BoilerplateRenderer), and the
  # header, footer, page numbers and logo as the caller words them
  # (PageFurniture). The styles here are defined
  # at conversion time from style_mapping.yml (StyleSheet).
  module Docx
    autoload :Adapter, "metanorma/docx/adapter"
    autoload :Bibdata, "metanorma/docx/bibdata"
    autoload :BoilerplateRenderer, "metanorma/docx/boilerplate_renderer"
    autoload :BoxWrapper, "metanorma/docx/box_wrapper"
    autoload :ColophonRenderer, "metanorma/docx/colophon_renderer"
    autoload :CommentRenderer, "metanorma/docx/comment_renderer"
    autoload :Context, "metanorma/docx/context"
    autoload :Converter, "metanorma/docx/converter"
    autoload :Counter, "metanorma/docx/context"
    autoload :CoreProperties, "metanorma/docx/core_properties"
    autoload :CoverRenderer, "metanorma/docx/cover_renderer"
    autoload :FormulaRenderer, "metanorma/docx/formula_renderer"
    autoload :IndexsectRenderer, "metanorma/docx/indexsect_renderer"
    autoload :InlineRenderer, "metanorma/docx/inline"
    autoload :InlineRenderers, "metanorma/docx/inline_renderers"
    autoload :MathConversion, "metanorma/docx/math_conversion"
    autoload :ModelUtils, "metanorma/docx/model_utils"
    autoload :PageFields, "metanorma/docx/page_fields"
    autoload :PageFurniture, "metanorma/docx/page_furniture"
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
    # +model_cache+ is the presentation model cache of the enclosing
    # compile (default: the cache bound to the current thread).
    def self.convert(xml_input, output_path,
                     root_class: Metanorma::Standoc::Document::Root,
                     model_cache: nil, **)
      Adapter.new(root_class: root_class, model_cache: model_cache, **)
        .convert(xml_input, output_path)
    end
  end
end
