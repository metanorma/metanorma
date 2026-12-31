# frozen_string_literal: true

require_relative "core/version"
require "asciidoctor"
# The Asciidoctor table-parser fix applies only where Asciidoctor is
# loaded: the legacy input path. The model front end never loads it.
require_relative "../utils/asciidoctor_table_buffer"
require_relative "config/config"
require_relative "context"
require_relative "util/util"
require_relative "core/null_syntax_highlighter_factory"
require_relative "core/gem_dirs"
require_relative "input"
require_relative "processor/processor"
require_relative "registry/registry"
require_relative "asciidoctor_extensions"
require_relative "core/flavor"
require_relative "core/flavor_registry"
require_relative "core/flavors"
require_relative "core/flavor_loader"
require_relative "core/ractor_publication"
require_relative "core/isodoc"
require_relative "core/boilerplate"

module Metanorma
end
