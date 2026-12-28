require "spec_helper"

module Metanorma
  module Standoc
    # A flavour whose validator overrides #validate without the Standoc
    # base (as ISO and GB do), so nothing in the validation path declares
    # the document namespace.
    module DocumentNamespaceSpec
      VERSION = "0.0.0".freeze
      BACKEND = "docnsprobe".freeze

      class Converter < Metanorma::Standoc::Converter
        register_for BACKEND

        def version
          VERSION
        end

        def processor
          Metanorma::Standoc::Processor
        end
      end

      class Cleanup < Metanorma::Standoc::Cleanup
      end

      class Validate < Metanorma::Standoc::Validate
        def validate(doc)
          @log.add_error_ranges(doc)
          content_validate(doc)
        end
      end
    end
  end
end

RSpec.describe Metanorma::Standoc::Converter do
  let(:input) do
    <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :no-isobib:

      == Clause

      Content.
    INPUT
  end

  it "declares the document namespace when the flavour validator skips it" do
    backend = Metanorma::Standoc::DocumentNamespaceSpec::BACKEND
    xml = Asciidoctor.convert(input, OPTIONS[0].merge(backend: backend))
    expect(xml).to include('xmlns="https://www.metanorma.org/ns/standoc"')
  end
end
