require "spec_helper"

def relaton_log_messages(lines)
  c = Metanorma::Standoc::Converter.new(nil, *OPTIONS)
  c.init(Metanorma::Standoc::EmptyAttr.new)
  c.relaton_log.write(lines)
  Metanorma::Standoc::Cleanup.new(c)
    .relaton_log_cleanup(MoxmlTrees.parse_tree("<metanorma/>"))
  c.log.messages
end

RSpec.describe "relaton log cleanup" do
  let(:good) do
    { prog: "relaton-db", severity: "WARN", key: "iso1234",
      message: "`4` does not have a recognised prefix" }.to_json + "\n"
  end

  it "carries a well-formed line into the document log" do
    messages = relaton_log_messages(good)
    expect(messages.map { |m| m[:error_id] }).to eq(["RELATON_3"])
    expect(messages.first[:error])
      .to include("does not have a recognised prefix")
  end

  it "reports a line JSON cannot read back instead of ending the compile" do
    bad = %({"prog":"relaton-db","message":"tabulation follows: ) +
           "\x0B" +
           %(","severity":"WARN","key":"iso1234"}) + "\n"
    messages = relaton_log_messages(good + bad)
    expect(messages.map { |m| m[:error_id] }).to eq(%w(RELATON_3 RELATON_4))
    expect(messages.last[:error]).to include('"prog":"relaton-db"')
  end
end
