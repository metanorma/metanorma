# frozen_string_literal: true

require_relative "../../../spec_helper"

require "metanorma"

RSpec.describe "Metanorma::Collection::Util::MetadataConverter" do
  let(:conv) do
    Metanorma::Collection::Util.isodoc_create(:standoc, "en", "Latn", nil)
  end
  # The doubled space (rendered as a space and a no-break space) and the
  # line break survive inside the <pre>.
  let(:sourcecode_html) do
    %r{<figure\ id="A"\ class="sourcecode"[^>]*>
      <pre>puts[  ]{2}"x"<br>puts\ "y"</pre></figure>}x
  end

  def render_snippet(conv, xml)
    node = moxml_tree(<<~XML).root
      <prefatory-content xmlns="https://www.metanorma.org/ns/standoc">#{xml}</prefatory-content>
    XML
    # IsoDoc's parse helpers write through a builder-shaped +out+; the
    # Moxml builder builds into a scratch document the same way.
    html = Moxml.new(:leptris).create_document
    Moxml::Builder.with(html) do |b|
      b.div do |div|
        node.children.each { |n| conv.parse(n, div) }
      end
    end
    html.to_html
  end

  it "takes the snippet HTML overrides from the collection" do
    expect(conv.class.ancestors)
      .to include(Metanorma::Collection::Util::SnippetHtml)
  end

  it "no longer loads the deleted legacy HTML mixin" do
    conv
    expect(defined?(IsoDoc::HtmlFunction)).to be_nil
  end

  it "renders a sourcecode snippet as a figure wrapping a pre" do
    out = render_snippet(conv, %(<sourcecode id="A"><fmt-sourcecode>) +
      %(puts  "x"\nputs "y"</fmt-sourcecode></sourcecode>))
    expect(out).to match(sourcecode_html)
  end

  it "renders underline as a styled span" do
    out = render_snippet(conv, "<p><underline>u</underline></p>")
    expect(out).to include('<span style="text-decoration: underline">u</span>')
  end

  it "renders an image inside a picture element" do
    out = render_snippet(conv,
                         '<p><image src="a.png" mimetype="image/png"/></p>')
    expect(out).to match(%r{<picture><img src="a.png"})
  end
end
