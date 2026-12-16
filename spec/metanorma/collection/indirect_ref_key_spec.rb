require "spec_helper"

RSpec.describe Metanorma::Collection::Renderer do
  it "prefixes an id with its schema only when it has none" do
    expect(key("action_schema_act")).to eq "action_schema_act"
    expect(key("act")).to eq "action_schema_act"
    expect(key("act", add_suffix: true)).to eq "action_schema_act_doc1"
  end

  def key(id, add_suffix: false)
    memo = { indirect_keys: {}, prefixes: {}, doc_suffix: "doc1" }
    described_class.allocate
      .send(:indirect_ref_key, memo, "action_schema", id, add_suffix)
  end
end
