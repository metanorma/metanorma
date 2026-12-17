require "spec_helper"

RSpec.describe "Metanorma::Collection::Renderer#indirect_ref_key" do # rubocop:disable RSpec/DescribeClass
  it "keeps an id that already carries its schema prefix" do
    expect(key("action_schema_act")).to eq "action_schema_act"
  end

  it "prefixes an id that has no schema prefix" do
    expect(key("act")).to eq "action_schema_act"
  end

  it "adds the document suffix when asked" do
    expect(key("act", add_suffix: true)).to eq "action_schema_act_doc1"
  end

  def key(id, add_suffix: false)
    memo = { indirect_keys: {}, prefixes: {}, doc_suffix: "doc1" }
    Metanorma::Collection::Renderer.allocate
      .send(:indirect_ref_key, memo, "action_schema", id, add_suffix)
  end
end
