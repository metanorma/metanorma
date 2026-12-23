require_relative "isodoc/version"

require "nokogiri"
require "uuidtools"
require "base64"
require "image_size"
require "html2doc"
require "liquid"
require "htmlentities"
require "relaton/render"

require_relative "isodoc/source_highlighter"
require_relative "isodoc/common"
require_relative "isodoc/asset_store"
require_relative "isodoc/convert"
require_relative "isodoc/metadata"
# The HTML block overrides, kept for the collection's MetadataConverter.
require_relative "isodoc/html_function/html"
require_relative "isodoc/html_function/postprocess"
require_relative "isodoc/word_convert"
require_relative "isodoc/xslfo_convert"
require_relative "isodoc/presentation_xml_convert"
require_relative "isodoc/xref"
require_relative "isodoc/i18n"
require_relative "isodoc/css_border_parser"
require_relative "metanorma/output"
require_relative "relaton/render-isodoc/general"

module IsoDoc
end
