# frozen_string_literal: true

require_relative "core/version"
require "asciidoctor"
# The flavor gems still use Nokogiri without requiring it; core does not.
require "nokogiri"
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
require_relative "core/html_site_chrome"
require_relative "core/isodoc"
require_relative "core/boilerplate"

module Metanorma
end
