# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A list with display="table" renders as its fmt-ol/fmt-ul table
# instead of its semantic list items; the table copy carries the
# anchors of the list content.
RSpec.describe "HTML renderer list tables" do
  let(:fixture) do
    File.expand_path("../../../fixtures/html/list_to_table.presentation.xml",
                     __dir__)
  end
  let(:page) do
    document = Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class("standoc").from_xml(File.read(fixture))
    Nokogiri::HTML(Metanorma::Html::Generator.generate(document))
  end

  it "renders an ordered display=table list as the fmt-ol table" do
    wrapper = page.at_css("#T1")
    expect(wrapper).not_to be_nil
    expect(wrapper["class"]).to include("ol_wrap")
    table = wrapper.at_css("table")
    expect(table).not_to be_nil
    expect(wrapper.at_css(".table-caption").text.strip)
      .to eq("Ordered table list")
    expect(page.css("#T1 > li")).to be_empty
    expect(table.text).to include("A1", "B1", "B2", "A2", "B4", "C1")
    %w[UL1 LI3 LI4 OL3 P4].each do |id|
      expect(table.at_css("##{id}")).not_to be_nil, id
    end
  end

  it "renders an unordered display=table list as the fmt-ul table" do
    wrapper = page.at_css("#U1")
    expect(wrapper).not_to be_nil
    expect(wrapper["class"]).to include("ul_wrap")
    table = wrapper.at_css("table")
    expect(table).not_to be_nil
    expect(wrapper.at_css(".table-caption").text.strip)
      .to eq("Unordered table list")
    expect(page.css("#U1 > li")).to be_empty
    expect(table.text).to include("First", "Inner", "Second")
    %w[UP1 UP2 UP3 UL1SUB UL1S1].each do |id|
      expect(table.at_css("##{id}")).not_to be_nil, id
    end
  end

  it "renders the column headers of a list table" do
    wrapper = page.at_css("#C1")
    expect(wrapper).not_to be_nil
    expect(wrapper["class"]).to include("ol_wrap")
    table = wrapper.at_css("table")
    expect(table).not_to be_nil
    headers = table.css("thead th").map { |th| th.text.strip }
    expect(headers).to eq(["Outer group", "Inner group"])
    expect(table.text).to include("outer", "cell one", "cell two")
    expect(table.at_css("#CU1")).not_to be_nil
  end
end
