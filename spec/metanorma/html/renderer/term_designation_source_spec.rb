# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# ITU puts a term's source citation inside <fmt-preferred>, beside the
# designation, not beside the definition. It must print exactly once.
RSpec.describe "HTML renderer term source inside fmt-preferred" do
  let(:citation) do
    "<fmt-termsource status='identical'><semx element='source' source='s1'>" \
      "<origin bibitemid='g1022' type='inline' citeas='ITU-T G.1022' " \
      "id='o1'/><semx element='origin' source='o1'>" \
      "<fmt-xref type='inline' target='g1022'>[ITU-T G.1022]</fmt-xref>" \
      "</semx></semx></fmt-termsource>"
  end

  def html(body)
    Metanorma::Html::StandardRenderer.new.render_term(
      Metanorma::Standoc::Document::Terms::Term.from_xml(
        "<term id='t1'><preferred><expression><name>rebuffering</name>" \
        "</expression></preferred>#{body}</term>",
      ),
    )
  end

  def preferred(extra = "")
    "<fmt-preferred><semx element='preferred' source='p1'>" \
      "<strong>rebuffering</strong>:</semx>#{extra}</fmt-preferred>"
  end

  it "prints the source on the designation line, once" do
    out = html(preferred(citation))

    expect(out.scan("[ITU-T G.1022]").size).to eq(1)
    expect(out).to match(%r{rebuffering</strong>:.*?\[ITU-T G\.1022\].*?</p>}m)
  end

  it "prints a source held beside the definition once" do
    out = html(preferred + citation)

    expect(out.scan("[ITU-T G.1022]").size).to eq(1)
  end
end
