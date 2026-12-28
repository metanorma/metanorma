# frozen_string_literal: true

# Builds Standoc semantic-XML documents for the Metanorma::Document::Adoc
# specs: a minimal <metanorma> wrapper around one body snippet.
module AdocDocumentHelper
  DEFAULT_BIBDATA = <<~XML
    <bibdata type="standard">
      <title language="en" type="main">Document title</title>
    </bibdata>
  XML

  def adoc_root(body_xml, bibdata: nil)
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc"
                 type="semantic" flavor="standoc">
      #{bibdata || DEFAULT_BIBDATA}
      #{body_xml}
      </metanorma>
    XML
    Metanorma::Standoc::Document::Root.from_xml(xml)
  end

  def adoc_for(body_xml, bibdata: nil, **)
    Metanorma::Document::Adoc.to_adoc(adoc_root(body_xml, bibdata: bibdata),
                                      **)
  end

  def clause_body(content_xml, id: "_clause", title: "Clause")
    <<~XML
      <sections>
        <clause id="#{id}">
          <title>#{title}</title>
          #{content_xml}
        </clause>
      </sections>
    XML
  end
end

RSpec.configure { |config| config.include AdocDocumentHelper }
