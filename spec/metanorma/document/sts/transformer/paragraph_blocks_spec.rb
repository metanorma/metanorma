# frozen_string_literal: true

require "spec_helper"

# Presentation XML nests a trailing note or example inside its <p>. STS
# carries it as a block of its own, so its text must be written once.
RSpec.describe Metanorma::Document::Sts::Transformer::ParagraphTransformer do
  let(:profile) do
    Metanorma::Document::Sts::Profile.new(
      name: :paragraph_blocks_spec,
      reader_class: Metanorma::StandardDocument::Root,
    )
  end
  let(:note) do
    "<note id=\"n1\"><fmt-name><span>NOTE</span></fmt-name>" \
      "<p id=\"p2\">For example, a plot.</p></note>"
  end
  let(:paragraph) { "<p id=\"p1\">Time shall be recorded.#{note}</p>" }
  let(:body) { paragraph }
  let(:input_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <sections><clause id="c"><title>Scope</title>#{body}</clause></sections>
      </metanorma>
    XML
  end
  let(:sts) do
    Metanorma::Document::Sts.convert(input_xml, profile: profile)[%r{<body.*</body>}m]
  end

  before { Metanorma::Document::Sts::Profiles.register(profile) }
  after { Metanorma::Document::Sts::Profiles.delete(profile.name) }

  shared_examples "a note written once, after its paragraph" do
    it "keeps the note out of the paragraph text" do
      expect(sts.scan("For example").size).to eq(1)
      expect(sts).to match(
        %r{Time shall be recorded\.</p>\s*<non-normative-note>.*?For example}m,
      )
    end
  end

  it_behaves_like "a note written once, after its paragraph"

  context "with two notes of the same words" do
    let(:paragraph) do
      same = "<note><p>For example, a plot.</p></note>"
      "<p id=\"p1\">Time shall be recorded.#{same}#{same}</p>"
    end

    it "writes each of them once" do
      expect(sts.scan("For example").size).to eq(2)
      expect(sts.scan("<non-normative-note").size).to eq(2)
    end
  end

  context "with the paragraph in a table cell" do
    let(:body) do
      "<table id=\"t\"><tbody><tr><td>#{paragraph}</td></tr></tbody></table>"
    end

    it_behaves_like "a note written once, after its paragraph"
  end

  context "with the note beside the paragraph in a table cell" do
    let(:body) do
      "<table id=\"t\"><tbody><tr><td><p id=\"p1\">Time shall be recorded.</p>" \
        "#{note}</td></tr></tbody></table>"
    end

    it_behaves_like "a note written once, after its paragraph"
  end

  context "with the paragraph in a list item" do
    let(:body) { "<ul id=\"u\"><li>#{paragraph}</li></ul>" }

    it_behaves_like "a note written once, after its paragraph"

    context "with an example" do
      let(:note) { "<example id=\"e1\"><p id=\"p2\">For example, a plot.</p></example>" }

      it "writes it as the item's example" do
        expect(sts.scan("For example").size).to eq(1)
        expect(sts).to match(
          %r{recorded\.</p>\s*<non-normative-example\b.*?For example.*?</list-item>}m,
        )
      end
    end
  end

  context "with the paragraph in a definition" do
    let(:body) { "<dl id=\"d\"><dt>t</dt><dd>#{paragraph}</dd></dl>" }

    it "keeps the note out of the definition text" do
      expect(sts.scan("For example").size).to eq(1)
      expect(sts).to match(%r{recorded\.\s*<non-normative-note>.*?For example}m)
    end
  end

  context "with the paragraph inside a note" do
    let(:body) do
      "<note id=\"outer\"><p id=\"p0\">Outer.</p>" \
        "<p id=\"p1\">Time shall be recorded.#{note}</p></note>"
    end

    it "keeps the inner note's text, which has no other place" do
      expect(sts.scan("For example").size).to eq(1)
    end
  end
end
