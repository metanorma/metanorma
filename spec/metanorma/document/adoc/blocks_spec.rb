# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Adoc, "blocks" do
  it "renders a single-paragraph note as a NOTE admonition" do
    adoc = adoc_for(clause_body('<note id="_n1"><p>A note.</p></note>'))
    expect(adoc).to include("NOTE: A note.")
  end

  it "renders a multi-paragraph note as a delimited admonition block" do
    adoc = adoc_for(clause_body(
                      '<note id="_n2"><p>First.</p><p>Second.</p></note>',
                    ))
    expect(adoc).to include("[NOTE]")
    expect(adoc).to include("First.")
    expect(adoc).to include("Second.")
  end

  it "renders an admonition with its type" do
    admonition = <<~XML
      <admonition type="warning"><p>Be careful.</p></admonition>
    XML
    adoc = adoc_for(clause_body(admonition))
    expect(adoc).to include("WARNING: Be careful.")
  end

  it "renders an example block with its caption" do
    example = <<~XML
      <example id="_ex1">
        <name>Example 1</name>
        <p>An example.</p>
      </example>
    XML
    adoc = adoc_for(clause_body(example))
    expect(adoc).to include(".Example 1")
    expect(adoc).to include("An example.")
    expect(adoc).to include("====")
  end

  it "renders a quote block" do
    adoc = adoc_for(clause_body('<quote id="_q1"><p>Quoted text.</p></quote>'))
    expect(adoc).to include("____")
    expect(adoc).to include("Quoted text.")
  end

  it "renders a formula block as a stem pass block" do
    formula = <<~XML
      <formula id="_f1"><stem type="MathML">
        <asciimath>x^2</asciimath></stem></formula>
    XML
    adoc = adoc_for(clause_body(formula))
    expect(adoc).to include("[asciimath]")
    expect(adoc).to include("x^2")
    expect(adoc).to include("++++")
  end

  it "renders a sourcecode block with its language" do
    sourcecode = <<~XML
      <sourcecode id="_sc1" lang="ruby">puts "hi"</sourcecode>
    XML
    adoc = adoc_for(clause_body(sourcecode))
    expect(adoc).to include("[source,ruby]")
    expect(adoc).to include('puts "hi"')
    expect(adoc).to include("----")
  end

  it "renders a figure with caption and image" do
    figure = <<~XML
      <figure id="_fig1">
        <name>Figure 1</name>
        <image src="diagram.png" alt="A diagram"/>
      </figure>
    XML
    adoc = adoc_for(clause_body(figure))
    expect(adoc).to include(".Figure 1")
    expect(adoc).to include("image::diagram.png[A diagram]")
  end

  it "renders a literal block" do
    literal = <<~XML
      <pre id="_pre1">+---+
      | x |
      +---+</pre>
    XML
    adoc = adoc_for(clause_body(literal))
    expect(adoc).to include("....")
    expect(adoc).to include("| x |")
  end
end
