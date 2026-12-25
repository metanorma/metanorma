# frozen_string_literal: true

class Array
  alias orig_filter filter
end

# The flavor gems still use Nokogiri without requiring it; core does not.
require "nokogiri"
require_relative "metanorma/version"
require_relative "metanorma/core"
require_relative "metanorma/util"
require_relative "metanorma/compile/compile"
require_relative "metanorma/collection/collection"
require_relative "metanorma/collection/manifest/manifest"
require_relative "metanorma/collection/renderer/renderer"
require_relative "metanorma/collection/document/document"
require "vectory"
# The collection renderer drives Relaton::Render directly, and isodoc's
# render wiring reaches the gem through sub-paths that do not define the
# Unrenderable marker its render_all rescue raises (the same break
# isodoc#882/#883 fixed on the isodoc side); load the full entry so the
# constant exists for every consumer of this library.
require "relaton/render"
