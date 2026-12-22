require "spec_helper"

# Xref asks its host (Xref#klass) for clause XPaths, connectives and the
# bibliography renderer. The host must not be the legacy Word (MHTML)
# converter, so that stack can be deleted once every flavor is on Uniword.
# spec/isodoc/ mirrors lib/isodoc/, not the IsoDoc -> iso_doc path the cop wants
RSpec.describe IsoDoc::Xref do # rubocop:disable RSpec/SpecFilePathFormat
  let(:input) do
    <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <preface><foreword id="fwd"><p>x</p></foreword></preface>
        <sections>
          <clause id="scope" type="scope"><title>Scope</title>
            <ol id="N"><li><p>A</p></li></ol>
          </clause>
          <clause id="widgets"><title>Widgets</title>
            <clause id="widgets1"><title>Sub</title>
              <figure id="F"><name>Fig</name></figure>
            </clause>
          </clause>
        </sections>
        <annex id="A1" obligation="normative"><title>Annex</title></annex>
      </iso-standard>
    INPUT
  end

  let(:expected_labels) do
    {
      "scope" => "<span class='fmt-element-name'>Clause</span> " \
                 "<semx element='autonum' source='scope'>1</semx>",
      "widgets1" => "<span class='fmt-element-name'>Clause</span> " \
                    "<semx element='autonum' source='widgets'>2</semx>" \
                    "<span class='fmt-autonum-delim'>.</span>" \
                    "<semx element='autonum' source='widgets1'>1</semx>",
      "N" => "<span class='fmt-element-name'>List</span>",
      "F" => "<span class='fmt-element-name'>Figure</span> " \
             "<semx element='autonum' source='F'>1</semx>",
      "A1" => "<span class='fmt-element-name'>Annex</span> " \
              "<semx element='autonum' source='A1'>A</semx>",
    }
  end

  def converter_xrefs(converter_class)
    conv = converter_class.new(language: "en", script: "Latn")
    conv.convert_init(input, "test", true)
    conv.instance_variable_get(:@xrefs)
  end

  def labels(xrefs)
    xrefs.parse(Nokogiri::XML(input))
    expected_labels.keys.to_h { |id| [id, xrefs.anchor(id, :xref, false)] }
  end

  [IsoDoc::PresentationXMLConvert,
   IsoDoc::Generic::PresentationXMLConvert].each do |converter_class|
    context "with #{converter_class}" do
      let(:host) { converter_xrefs(converter_class).klass }

      it "uses a plain Convert as the host" do
        expect(host).to be_a(IsoDoc::Convert)
      end

      it "does not use a WordConvert as the host" do
        expect(host).not_to be_a(IsoDoc::WordConvert)
      end

      it "keeps the xref labels" do
        expect(labels(converter_xrefs(converter_class)))
          .to eq(expected_labels)
      end
    end
  end
end
