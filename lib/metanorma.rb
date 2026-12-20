# frozen_string_literal: true

class Array
  alias orig_filter filter
end

require_relative "metanorma/version"
require_relative "metanorma-core"
# metanorma-core ships a file at the same path, so a load-path require of
# metanorma/util loads only whichever gem comes first on $LOAD_PATH. Loading
# this file by relative path registers this gem's own Util members
# (FontistHelper, FontWeights) whatever the order.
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
