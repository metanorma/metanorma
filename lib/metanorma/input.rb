require_relative "./input/base"
require_relative "./input/asciidoc"

module Metanorma
  autoload :Ceradoc, "metanorma/ceradoc"

  module Input
    autoload :Ceradoc, "metanorma/input/ceradoc"
  end
end
