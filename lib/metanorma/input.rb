require_relative "./input/base"
require_relative "./input/header"
require_relative "./input/asciidoc"

module Metanorma
  module Input
    autoload :Document, "metanorma/input/document"

    class << self
      # Publish this namespace's own constants as shareable data for
      # worker Ractors; called from the main Ractor's seal step.
      def publish_ractor_state!
        Metanorma::Core::RactorPublication.publish_constants!(self,
                                                               tolerant: true)
      end
    end
  end
end
