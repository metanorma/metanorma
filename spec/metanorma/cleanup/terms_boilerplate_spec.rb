# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

# The path mirrors lib/metanorma/cleanup/terms_boilerplate.rb, which defines
# part of Metanorma::Standoc::Boilerplate.
RSpec.describe Metanorma::Standoc::Boilerplate do # rubocop:disable RSpec/SpecFilePathFormat
  let(:dir) { Dir.mktmpdir }
  let(:boilerplate) { "Term definition boilerplate." }
  let(:intro) { "" }

  after { FileUtils.rm_rf(dir) }

  def i18n_yaml(numbered)
    path = File.join(dir, "i18n.yaml")
    yaml = { "term_def_boilerplate" => boilerplate }
    yaml["term_def_boilerplate_numbered"] = true if numbered
    File.write(path, yaml.to_yaml)
    path
  end

  def semantic(numbered)
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :no-isobib:
      :i18nyaml: #{i18n_yaml(numbered)}

      == Scope

      == Terms and definitions

      #{intro}

      === Term1

      Definition 1.

      === Term2

      Definition 2.
    INPUT
  end

  def parse(xml)
    moxml_tree(xml).remove_namespaces!
  end

  def presentation(xml)
    parse(Metanorma::Presentation::XMLConvert.new({ semanticxmlinsert: "false" })
      .convert("test", xml, true))
  end

  def label(node)
    node.at("./fmt-xref-label")&.text&.strip
  end

  def term_labels(pres)
    pres.xpath("//sections/terms/term").map { |t| label(t) }
  end

  def loose_paras(terms)
    terms.xpath("./p").map { |p| p.text.strip }
  end

  context "when the taste asks for a numbered term_def_boilerplate" do
    let(:terms) { parse(semantic(true)).at("//sections/terms") }
    let(:sub) { terms.at("./terms") }

    it "wraps the boilerplate in an untitled terms subclause",
       :aggregate_failures do
      expect(sub["id"]).to match(/^_/)
      expect(sub.at("./title")).to be_nil
      expect(sub.text.strip).to eq boilerplate
      expect(loose_paras(terms)).not_to include(boilerplate)
    end

    it "puts the subclause before the terms" do
      expect(terms.xpath("./terms | ./term").map(&:name))
        .to eq %w(terms term term)
    end

    it "numbers the boilerplate and shifts the terms by one",
       :aggregate_failures do
      pres = presentation(semantic(true))
      expect(label(pres.at("//sections/terms/terms"))).to eq "Clause 2.1"
      expect(term_labels(pres)).to eq ["Clause 2.2", "Clause 2.3"]
    end
  end

  context "when the taste asks for it and the terms clause has an intro" do
    let(:intro) { "User preface paragraph." }
    let(:terms) { parse(semantic(true)).at("//sections/terms") }

    # standoc.rng: <terms> allows title?, BasicBlock*, then term/terms only
    it "puts no loose block after the subclause" do
      expect(terms.xpath("./terms[1]/following-sibling::*[not(self::term)]"))
        .to be_empty
    end

    it "keeps the author's intro before the subclause" do
      expect(terms.xpath("./terms/preceding-sibling::p").map(&:text))
        .to include(intro)
    end
  end

  context "when the taste asks for it but the boilerplate is empty" do
    let(:boilerplate) { "" }

    it "inserts no subclause" do
      expect(parse(semantic(true)).at("//sections/terms/terms")).to be_nil
    end

    it "numbers the terms from one" do
      expect(term_labels(presentation(semantic(true))))
        .to eq ["Clause 2.1", "Clause 2.2"]
    end
  end

  context "when the taste does not ask for it" do
    let(:terms) { parse(semantic(false)).at("//sections/terms") }

    it "keeps the boilerplate as loose content", :aggregate_failures do
      expect(terms.at("./terms")).to be_nil
      expect(loose_paras(terms)).to include(boilerplate)
    end

    it "numbers the terms from one" do
      expect(term_labels(presentation(semantic(false))))
        .to eq ["Clause 2.1", "Clause 2.2"]
    end
  end
end
