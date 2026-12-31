# frozen_string_literal: true

require_relative "header"

module Metanorma
  module Input
    # Asciidoc input processor configuration: the document-header attribute
    # reader. Input conversion itself is the model front end
    # ({Metanorma::Input::Document}); header parsing is the pure {Header}
    # module, included here for callers that read it through this class.
    class Asciidoc < Base
      include Header
    end
  end
end
