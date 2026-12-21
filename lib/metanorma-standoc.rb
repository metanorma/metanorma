require "asciidoctor" unless defined? Asciidoctor::Converter
require_relative "isodoc/standoc/presentation_xml_convert"
require_relative "isodoc/standoc/pdf_convert"
require_relative "metanorma/converter/converter"
require_relative "metanorma/standoc/version"
require "asciidoctor/extensions"
require_relative "metanorma-core"
require "vectory"

if defined? Metanorma::Registry
  require_relative "metanorma/standoc"
  Metanorma::Registry.instance.register(Metanorma::Standoc::Processor)
end
