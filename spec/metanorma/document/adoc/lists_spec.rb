# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Adoc, "lists" do
  it "renders an unordered list" do
    ul = <<~XML
      <ul id="_ul1">
        <li><p>First item</p></li>
        <li><p>Second item</p></li>
      </ul>
    XML
    adoc = adoc_for(clause_body(ul))
    expect(adoc).to include("* First item")
    expect(adoc).to include("* Second item")
  end

  it "renders an ordered list" do
    ol = <<~XML
      <ol id="_ol1">
        <li><p>First step</p></li>
        <li><p>Second step</p></li>
      </ol>
    XML
    adoc = adoc_for(clause_body(ol))
    expect(adoc).to include(". First step")
    expect(adoc).to include(". Second step")
  end

  it "renders a nested list one marker deeper" do
    nested = <<~XML
      <ul id="_outer">
        <li><p>Parent</p>
          <ul><li><p>Child</p></li></ul>
        </li>
      </ul>
    XML
    adoc = adoc_for(clause_body(nested))
    expect(adoc).to include("* Parent")
    expect(adoc).to include("** Child")
  end

  it "renders a definition list" do
    dl = <<~XML
      <dl id="_dl1">
        <dt>Term</dt>
        <dd><p>The definition.</p></dd>
      </dl>
    XML
    adoc = adoc_for(clause_body(dl))
    expect(adoc).to include("Term:: The definition.")
  end
end
