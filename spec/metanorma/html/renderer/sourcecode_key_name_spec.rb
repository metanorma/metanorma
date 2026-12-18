# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# The callout-annotation list under a listing is headed with the localised
# name the presentation XML gives it in <fmt-sourcecode><dl><name>.
RSpec.describe "HTML renderer sourcecode key name" do
  def html(fmt_sourcecode)
    Metanorma::Html::StandardRenderer.new.render(
      Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock
        .from_xml(
          "<sourcecode id='s1'><body>puts 1</body>" \
          "<callout-annotation id='a1'><p>Une note</p></callout-annotation>" \
          "#{fmt_sourcecode}</sourcecode>",
        ),
    )
  end

  it "uses the localised name" do
    out = html("<fmt-sourcecode>puts 1<dl><name>Légende</name></dl>" \
               "</fmt-sourcecode>")

    expect(out).to include(%(<p class="ListTitle">Légende</p>))
    expect(out).not_to include(">Key<")
  end

  it "falls back to Key when the presentation XML gives no name" do
    expect(html("")).to include(%(<p class="ListTitle">Key</p>))
  end
end
