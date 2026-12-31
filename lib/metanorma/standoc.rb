require_relative "activation"
require "asciidoctor" unless defined?(Asciidoctor::Converter)
require "asciidoctor/extensions"
require "vectory"
require_relative "../isodoc/standoc/presentation_xml_convert"
require_relative "../isodoc/standoc/pdf_convert"
require_relative "converter/converter"
require_relative "standoc/version"
require_relative "core"
require_relative "document"

module Metanorma
  module Standoc
    autoload :MirrorSeed, "metanorma/standoc/mirror_seed"
    autoload :DocumentStyle, "metanorma/standoc/document_style"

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

require_relative "standoc/document"
require_relative "./converter/processor"

# Backwards-compat alias so external consumers that reference
# Metanorma::StandardDocument keep resolving during the transition.
# Silently replaces any prior Metanorma::StandardDocument constant
# (e.g. an older metanorma-document release shipping its own copy) to
# avoid Ruby's "already initialized constant" warning.
# Scheduled for removal once downstream flavor gems (ietf, jis, oiml,
# itu, ieee, bsi, csa, iec) update their internal references.
module Metanorma
  if defined?(Metanorma::StandardDocument)
    Metanorma.send(:remove_const, :StandardDocument)
  end
  StandardDocument = Metanorma::Standoc::Document
  deprecate_constant :StandardDocument
end

require_relative "mirror"
Metanorma::Standoc::MirrorSeed.register

if defined?(Metanorma::Registry)
  Metanorma::Registry.instance.register(Metanorma::Standoc::Processor)
end
