require "spec_helper"

RSpec.describe Metanorma::Collection::Util do
  it "suffixes only the ids a style names" do
    ids = %w[a ab unused]
    style = "fill:url(#ab); #a {x:1} [id = 'a'] #abc"

    expect(described_class.update_ids_css_string(style, ids, "s"))
      .to eq("fill:url(#ab_s); #a_s {x:1} [id='a_s'] #abc")
    expect(described_class.update_ids_css_string("text-align:left", ids, "s"))
      .to eq("text-align:left")
  end
end
