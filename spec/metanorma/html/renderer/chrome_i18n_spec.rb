# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# Harness chrome (sidebar heading, figure/table toggles, cover bands,
# navigation aria labels, reading-time badge) resolves from the
# document's i18n table — the flavor's overlay decides the language —
# with the shared English string as fallback.
RSpec.describe "harness chrome i18n" do
  let(:xml) do
    File.read(File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                               __dir__))
  end
  let(:doc) { Metanorma::Iso::Document::Root.from_xml(xml) }
  let(:german_yaml) do
    File.expand_path("../../../fixtures/i18n/chrome-de.yaml", __dir__)
  end

  def render(**opts)
    Metanorma::Iso::Html::Renderer.new.generate_full_document(doc, **opts)
  end

  it "renders the shared English vocabulary without an i18n overlay" do
    html = render

    aggregate_failures do
      expect(html).to include(
        %(<h2 class="toc-heading">Table of contents</h2>),
      )
      expect(html).to include(%(class="skip-nav">Skip to content</a>))
      expect(html).to include(%(aria-label="Table of contents"))
      expect(html).to include(%(aria-label="Close menu"))
      expect(html).to include(%(aria-label="Back to top"))
      expect(html).to include(%(data-read-time-template="{{ minutes }} min read"))
    end
  end

  it "renders the flavor's i18n overlay strings" do
    html = render(i18nyaml: german_yaml)

    aggregate_failures do
      expect(html).to include(%(<h2 class="toc-heading">Inhaltsverzeichnis</h2>))
      expect(html).to include(%(class="skip-nav">Zum Inhalt springen</a>))
      expect(html).to include(%(aria-label="Inhaltsverzeichnis"))
      expect(html).to include(%(aria-label="Menü schließen"))
      expect(html).to include(%(aria-label="Nach oben"))
      expect(html).to include(
        %(data-read-time-template="{{ minutes }} Min. Lesezeit"),
      )
    end
  end

  it "localizes the figure and table list toggles" do
    html = render(i18nyaml: german_yaml)

    aggregate_failures do
      expect(html).to include(">Abbildungen <span")
      expect(html).to include(">Tabellen <span")
    end
  end
end
