# frozen_string_literal: true

require_relative "metanorma/core/version"
require "asciidoctor"
require_relative "metanorma/config/config"
require_relative "metanorma/util/util"
require_relative "metanorma/core/null_syntax_highlighter_factory"
require_relative "metanorma/core/gem_dirs"
require_relative "metanorma/input"
require_relative "metanorma/processor/processor"
require_relative "metanorma/registry/registry"
require_relative "metanorma/asciidoctor_extensions"
require_relative "metanorma/core/flavor"
require_relative "metanorma/core/flavor_registry"
require_relative "metanorma/core/flavors"
require_relative "metanorma/core/flavor_loader"
require_relative "metanorma/core/isodoc"
require_relative "metanorma/core/boilerplate"

module Metanorma
end
