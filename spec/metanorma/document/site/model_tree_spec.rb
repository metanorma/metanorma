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

  it "yields an element once when two attributes mirror the same element name" do
    leaf = Class.new(Lutaml::Model::Serializable) do
      attribute :id, :string
      xml do
        element "clause"
        map_attribute "id", to: :id
      end
    end
    mirror = Class.new(Lutaml::Model::Serializable) do
      attribute :clause, leaf, collection: true
      attribute :content, leaf, collection: true
      xml do
        element "preface"
        ordered
        map_element "clause", to: :clause
        map_element "clause", to: :content
      end
    end
    model = mirror.from_xml('<preface><clause id="a"/><clause id="b"/></preface>')
    expect(described_class.children(model).map { |_, child| child.id }).to eq(%w[a b])
  end
end
