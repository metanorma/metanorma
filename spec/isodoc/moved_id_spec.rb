# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Presentation::XMLConvert do
  it "keeps ids unique when a code listing holds a footnote" do
    doc = Moxml.parse(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <sections><clause id="a" displayorder="1"><title>A</title>
          <sourcecode id="s"><body>x = 1<fn reference="1"><p>Note</p></fn></body></sourcecode>
        </clause></sections>
      </metanorma>
    XML
    fn = doc.at("//xmlns:fn")
    fn["id"] = Metanorma::Utils.contenthash(fn)
    conv = described_class.new({})
    repeated = nil
    allow(conv).to receive(:repeat_id_validate).and_wrap_original do |m, d|
      ids = d.xpath("//*[@id]").map { |x| x["id"] }
      repeated = ids.select { |id| ids.count(id) > 1 }.uniq
      m.call(d)
    end
    conv.convert("test", doc.to_xml, true)
    expect(repeated).to eq []
  end
end
