# frozen_string_literal: true

# Load the Relaton bibliographic models before any plugin pulls in a gem
# that changes Lutaml's process-global default register (Uniword pins it to
# :uniword on require): Relaton's Contributor imports its person and
# organization choice attributes at class-definition time using the
# default register, so loading it after that switch silently drops them.
require "relaton/bib"

class Array
  alias orig_filter filter
end

require_relative "metanorma/version"
require_relative "metanorma/core"
require_relative "metanorma/util"
require_relative "metanorma/compile/compile"
require_relative "metanorma/collection/collection"
require_relative "metanorma/collection/manifest/manifest"
require_relative "metanorma/collection/renderer/renderer"
require_relative "metanorma/collection/document/document"
require_relative "metanorma/image"
# The collection renderer drives Relaton::Render directly, and isodoc's
# render wiring reaches the gem through sub-paths that do not define the
# Unrenderable marker its render_all rescue raises (the same break
# isodoc#882/#883 fixed on the isodoc side); load the full entry so the
# constant exists for every consumer of this library.
require "relaton/render"
