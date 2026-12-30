# frozen_string_literal: true

require_relative "../../spec_helper"

RSpec.describe Metanorma::Document::ClauseTypes do
  subject(:types) { described_class.new }

  it "classifies the English terms titles across every variant spelling" do
    [
      "Terms and definitions",
      "Terms, definitions and abbreviated terms",
      "Terms, definitions and symbols",
      "Terms, definitions, symbols and abbreviated terms",
    ].each do |title|
      entry = types.type_for(title)
      expect(entry.type).to eq("terms")
      expect(entry.element).to eq("terms")
    end
  end

  it "classifies localized titles from every shipped label pack" do
    {
      "fr" => "Termes et définitions",
      "de" => "Begriffe und Definitionen",
      "es" => "Términos y definiciones",
      "ru" => "Термины и определения",
      "ja" => "用語及び定義",
      "zh-Hans" => "术语和定义",
    }.each do |language, title|
      expect(types.type_for(title, language: language).type).to eq("terms")
    end
  end

  it "classifies definitions variants with their section type" do
    expect(types.type_for("Symbols")).to have_attributes(
      type: "definitions", variant: "symbols"
    )
    expect(types.type_for("Abbreviated terms")).to have_attributes(
      type: "definitions", variant: "abbreviated_terms"
    )
    expect(types.type_for("Symbols and abbreviated terms").variant).to be_nil
    expect(types.type_for("Abbreviations").type).to eq("definitions")
  end

  it "classifies references sections with their normative attribute" do
    expect(types.type_for("Normative references")).to have_attributes(
      type: "normative-references",
      attributes: { "normative" => true }
    )
    expect(types.type_for("Références normatives").type)
      .to eq("normative-references")
    expect(types.type_for("Bibliography")).to have_attributes(
      type: "bibliography",
      attributes: { "normative" => false }
    )
    expect(types.type_for("Bibliographie").type).to eq("bibliography")
  end

  it "classifies preface and scope sections in any language" do
    expect(types.type_for("Scope").type).to eq("scope")
    expect(types.type_for("Domaine d’application").type).to eq("scope")
    expect(types.type_for("Foreword").type).to eq("foreword")
    expect(types.type_for("Introduction").type).to eq("introduction")
    expect(types.type_for("Executive summary").type).to eq("executive-summary")
  end

  it "normalises markup, case, whitespace and a trailing period" do
    expect(types.type_for("<em>Terms and definitions</em>.").type).to eq("terms")
    expect(types.type_for("  TERMS   AND DEFINITIONS ").type).to eq("terms")
    expect(types.type_for("Normative references.")
      .type).to eq("normative-references")
  end

  it "returns nil for a title no declared type recognises" do
    expect(types.type_for("Main content")).to be_nil
    expect(types.type_for("")).to be_nil
    expect(types.type_for(nil)).to be_nil
  end

  it "resolves an authored type declaration before the title" do
    expect(types.entry_for_type("terms")).to have_attributes(
      type: "terms", element: "terms", variant: nil
    )
    expect(types.entry_for_type("definitions")).to have_attributes(
      type: "definitions", element: "definitions", variant: nil
    )
    expect(types.entry_for_type("symbols")).to have_attributes(
      type: "definitions", variant: "symbols"
    )
    expect(types.entry_for_type("not-a-type")).to be_nil
    expect(types.entry_for_type("")).to be_nil
  end
end
