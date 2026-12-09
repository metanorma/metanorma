# frozen_string_literal: true

require "spec_helper"
require "metanorma/document/site/model_tree"

RSpec.describe Metanorma::Document::Site::ModelTree do
  let(:model_class) { Metanorma::Standoc::Document::Sections::ClauseSection }

  it "walks interleaved model children in element_order" do
    model = model_class.from_xml("<clause><p>One</p><note><p>Aside</p></note><p>Two</p></clause>")
    expect(described_class.children(model).map(&:first)).to eq(%i[p note p])
  end

  it "hashes order as well as typed content" do
    first = model_class.from_xml("<clause><p>One</p><note><p>Aside</p></note><p>Two</p></clause>")
    second = model_class.from_xml("<clause><note><p>Aside</p></note><p>One</p><p>Two</p></clause>")
    expect(described_class.content_hash(first)).not_to eq(described_class.content_hash(second))
  end

  it "distinguishes the position of inline markup in otherwise identical text" do
    first = model_class.from_xml("<clause><p>Before<em>middle</em>After</p></clause>")
    second = model_class.from_xml("<clause><p><em>middle</em>BeforeAfter</p></clause>")
    expect(described_class.content_hash(first)).not_to eq(described_class.content_hash(second))
  end

  it "retains typed children when element_order is absent" do
    model = model_class.new(clause: [model_class.new(id: "child")])
    expect(described_class.children(model)).to eq([[:clause, model.clause.first]])
  end
end
