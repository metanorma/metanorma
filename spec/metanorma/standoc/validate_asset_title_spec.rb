# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Standoc::Validate do
  let(:converter) { Metanorma::Standoc::Converter.new(:standoc, {}) }
  let(:validator) { described_class.new(converter) }
  let(:table) { '<table id="zz"><tbody><tr><td>a</td></tr></tbody></table>' }
  let(:figure) { '<figure id="zz"><image src="a"/></figure>' }

  def validate_assets(body)
    doc = Moxml.new.parse("<metanorma>#{body}</metanorma>")
    validator.asset_title_style(doc.root)
    converter.log.diagnostics
  end

  def clause(content)
    <<~XML
      <sections><clause id="p1"><title>C</title>
        #{content}
      </clause></sections>
    XML
  end

  def title_warning(kind, id = "zz")
    have_attributes(rule_id: "standoc.style.#{kind.downcase}-title",
                    node_id: id, policy: "warning",
                    message: a_string_including("#{kind} should have title"))
  end

  def term(content)
    <<~XML
      <sections><terms id="ts"><title>T</title>
        <term id="tm">#{content}</term>
      </terms></sections>
    XML
  end

  def verbalization(content)
    term(<<~XML)
      <preferred><expression><name>x</name></expression></preferred>
      <definition><verbalization>#{content}</verbalization></definition>
    XML
  end

  def expect_no_serialization(xml)
    root = Moxml.new.parse(xml).root
    allow(root).to receive(:to_xml).and_call_original
    validator.asset_title_style(root)
    expect(root).not_to have_received(:to_xml)
  end

  it "checks titles without serializing the whole semantic document" do
    expect_no_serialization("<metanorma>#{clause(table)}</metanorma>")
    expect(converter.log.diagnostics).to contain_exactly(title_warning("Table"))
  end

  it "does not serialize embedded image data to check a figure fragment" do
    uri = "data:image/png;base64,#{'A' * 400_000}"
    xml = %(<figure><name>Title</name><image src="#{uri}"/></figure>)
    expect_no_serialization(xml)
    expect(converter.log.diagnostics).to be_empty
  end

  it "checks tables inside admonitions" do
    body = clause(%(<admonition id="p2">#{table}</admonition>))
    expect(validate_assets(body)).to contain_exactly(title_warning("Table"))
  end

  context "with embedded XML vocabularies" do
    let(:svg) do
      <<~XML
        <svg xmlns="http://www.w3.org/2000/svg">
          <foreignObject>
            <table xmlns="http://www.w3.org/1999/xhtml" id="html">
              <tbody><tr><td>Label</td></tr></tbody>
            </table>
          </foreignObject>
        </svg>
      XML
    end

    def namespaced_document
      uri = converter.xml_namespace
      <<~XML
        <metanorma xmlns="#{uri}" xmlns:mn="#{uri}"
                   xmlns:h="http://www.w3.org/1999/xhtml">
          #{clause('<h:table id="html"/><mn:table id="zz"/>')}
        </metanorma>
      XML
    end

    def escalate_title_warnings
      config = described_class::Suppression::Config
      converter.log.suppression = config.from_yaml_string(<<~YAML)
        rules:
          STANDOC_48:
            severity: escalate
      YAML
    end

    it "escalates only the document table, ignoring XHTML inside SVG" do
      escalate_title_warnings
      validate_assets(clause("<image>#{svg}</image>#{table}"))
      expect(converter.log.gate_failures.map(&:node_id)).to eq(["zz"])
    end

    it "ignores a standalone XHTML table fragment" do
      xml = '<table xmlns="http://www.w3.org/1999/xhtml" id="html"/>'
      validator.asset_title_style(Moxml.new.parse(xml).root)
      expect(converter.log.diagnostics).to be_empty
    end

    it "distinguishes document tables by namespace URI across prefixes" do
      validator.asset_title_style(Moxml.new.parse(namespaced_document).root)
      expect(converter.log.diagnostics)
        .to contain_exactly(title_warning("Table"))
    end

    it "does not count a foreign name as a document title" do
      body = clause('<table id="zz"><name xmlns="urn:other"/></table>')
      expect(validate_assets(body)).to contain_exactly(title_warning("Table"))
    end

    it "does not count an SVG image as a document image" do
      image = '<image xmlns="http://www.w3.org/2000/svg"/>'
      expect(validate_assets(clause("<figure>#{image}</figure>"))).to be_empty
    end
  end

  %w[sections colophon].each do |container|
    it "checks a standalone #{container} fragment" do
      xml = %(<#{container}><clause id="c">#{table}</clause></#{container}>)
      validator.asset_title_style(Moxml.new.parse(xml).root)
      expect(converter.log.diagnostics)
        .to contain_exactly(title_warning("Table"))
    end
  end

  it "checks image figures inside quotes" do
    body = clause(%(<quote id="p2">#{figure}</quote>))
    expect(validate_assets(body)).to contain_exactly(title_warning("Figure"))
  end

  it "locates an id-less image figure at the enclosing quote" do
    body = clause('<quote id="p2"><figure><image src="a"/></figure></quote>')
    expect(validate_assets(body))
      .to contain_exactly(title_warning("Figure", "p2"))
  end

  it "checks image subfigures inside quotes" do
    body = clause("<quote><figure>#{figure}</figure></quote>")
    expect(validate_assets(body)).to contain_exactly(title_warning("Figure"))
  end

  it "checks a table inside a figure" do
    expect(validate_assets(clause("<figure>#{table}</figure>")))
      .to contain_exactly(title_warning("Table"))
  end

  it "checks an image figure inside a table" do
    expect(validate_assets(clause("<table><name>T</name>#{figure}</table>")))
      .to contain_exactly(title_warning("Figure"))
  end

  term_children = %w[preferred definition]
  %w[table figure].each do |asset|
    it "checks a #{asset} inside a term definition's verbalization" do
      body = verbalization(public_send(asset))
      expect(validate_assets(body))
        .to contain_exactly(title_warning(asset.capitalize))
    end

    it "checks a #{asset} inside a formula" do
      body = clause(<<~XML)
        <formula id="n"><stem type="MathML"/>#{public_send(asset)}</formula>
      XML
      expect(validate_assets(body))
        .to contain_exactly(title_warning(asset.capitalize))
    end

    it "checks a #{asset} inside a term note" do
      body = term(%(<termnote id="tn">#{public_send(asset)}</termnote>))
      expect(validate_assets(body))
        .to contain_exactly(title_warning(asset.capitalize))
    end

    it "checks a #{asset} inside a review" do
      body = clause(%(<review id="p2">#{public_send(asset)}</review>))
      expect(validate_assets(body))
        .to contain_exactly(title_warning(asset.capitalize))
    end

    it "checks a #{asset} directly inside a colophon" do
      body = "<colophon>#{public_send(asset)}</colophon>"
      expect(validate_assets(body))
        .to contain_exactly(title_warning(asset.capitalize))
    end

    term_children.each do |child|
      it "checks a #{asset} directly after #{child} in a term" do
        body = term("<#{child}>x</#{child}>#{public_send(asset)}")
        expect(validate_assets(body))
          .to contain_exactly(title_warning(asset.capitalize))
      end
    end
  end

  it "checks figures but excludes tables inside sourcecode" do
    body = clause(<<~XML)
      <sourcecode id="s"><name>x</name>#{figure}<table/></sourcecode>
    XML
    expect(validate_assets(body)).to contain_exactly(title_warning("Figure"))
  end

  it "checks assets below unmapped flavor elements exactly once" do
    nested = "<flavor-block><nested>#{figure}</nested></flavor-block>"
    body = clause(%(#{nested}<figure id="outer"><image src="b"/></figure>))
    expect(validate_assets(body))
      .to contain_exactly(title_warning("Figure"),
                          title_warning("Figure", "outer"))
  end

  def repeated_ids_across_mapping_gap
    other = '<figure id="zz"><image src="b"/></figure>'
    clause("<wrapper>#{figure}</wrapper>#{other}")
  end

  it "keeps distinct source contexts for repeated IDs across a mapping gap" do
    validate_assets(repeated_ids_across_mapping_gap)
    expect(converter.log.messages.map { |e| e[:context] })
      .to match([include('src="a"'), include('src="b"')])
  end

  # Namespaced diagnostics aggregate per rule and anchor (#2079).
  it "reports repeated IDs across a mapping gap as one diagnostic" do
    expect(validate_assets(repeated_ids_across_mapping_gap))
      .to contain_exactly(title_warning("Figure"))
  end

  it "reads MathML in stem through its own model register" do
    mathml = "http://www.w3.org/1998/Math/MathML"
    root = "<msqrt><mn>2</mn></msqrt>"
    math = %(<stem type="MathML"><math xmlns="#{mathml}">#{root}</math></stem>)
    body = clause(%(<p id="p">#{math}</p>#{table}))
    expect(validate_assets(body)).to contain_exactly(title_warning("Table"))
  end

  it "preserves exclusions through nested unmapped wrappers" do
    code = "<sourcecode><body>#{table}</body></sourcecode>"
    body = clause("<wrapper>#{code}</wrapper>")
    wrapped = "<wrapper>#{figure}</wrapper>"
    body += "<metanorma-extension>#{wrapped}</metanorma-extension>"
    expect(validate_assets(body)).to be_empty
  end

  it "excludes sourcecode tables and extension assets" do
    body = clause("<sourcecode>#{table}</sourcecode>")
    body += "<metanorma-extension>#{figure}<table/></metanorma-extension>"
    expect(validate_assets(body)).to be_empty
  end
end
