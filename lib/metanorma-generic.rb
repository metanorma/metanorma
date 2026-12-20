require_relative "metanorma/generic"
require "asciidoctor"
require_relative "metanorma/generic/converter"
require_relative "metanorma/generic/validate"
require_relative "metanorma/generic/cleanup"
require_relative "isodoc/generic"
require_relative "metanorma-core"

if defined? Metanorma::Registry
  Metanorma::Registry.instance.register(Metanorma::Generic::Processor)
end
