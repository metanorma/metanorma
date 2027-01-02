# frozen_string_literal: true

require "tmpdir"
require_relative "../../../spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe Metanorma::Document::Builder::Source do
  let(:core) { Ceradoc::CoreModel }

  def nodes_of(document, klass)
    nodes = []
    walk = lambda do |node|
      case node
      when Array then node.each { |child| walk.call(child) }
      when klass then nodes << node
      else
        if node.is_a?(Lutaml::Model::Serializable)
          node.class.attributes.each_key do |name|
            value = node.public_send(name)
            walk.call(value) if value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
          end
        end
      end
    end
    walk.call(Array(document.children))
    nodes
  end

  def stem_blocks(document)
    nodes_of(document, core::StemBlock)
  end

  describe "format adapters" do
    it "serves each Ceradoc format through the adapter that declared it" do
      expect(described_class.adapter_for(:asciidoc)).to eq(described_class::AsciiDoc)
      expect(described_class.adapter_for(:adoc)).to eq(described_class::AsciiDoc)
      expect(described_class.adapter_for("markdown")).to eq(described_class::Markdown)
    end

    it "parses any other Ceradoc format through the generic adapter" do
      expect(described_class.adapter_for(:latex)).to eq(described_class::Format)
      expect(described_class.adapter_for(:html)).to eq(described_class::Format)
    end
  end

  describe "AsciiDoc" do
    it "names the notation of each stem block from its style" do
      source = <<~'ADOC'
        = Example

        [stem]
        ++++
        x^2
        ++++

        [latexmath]
        ++++
        \frac{1}{2}
        ++++
      ADOC
      blocks = stem_blocks(described_class.parse(source, format: :asciidoc))

      expect(blocks.map(&:language)).to eq(%w[asciimath latex])
    end

    it "follows the document's stem attribute for the unqualified stem" do
      source = "= Example\n:stem: latexmath\n\n[stem]\n++++\n\\sqrt{2}\n++++\n"
      blocks = stem_blocks(described_class.parse(source, format: :asciidoc))

      expect(blocks.map(&:language)).to eq(["latex"])
    end

    it "restores a stem pass block's notation and unnumbered option" do
      source = "= Example\n\n== Clause\n\n[stem%unnumbered]\n++++\nx^2\n++++\n"
      document = described_class.parse(source, format: :asciidoc)
      block = nodes_of(document, core::PassBlock).first ||
        nodes_of(document, core::StemBlock).first

      expect(block).not_to be_nil
      if block.is_a?(core::StemBlock)
        expect(block.language).to eq("asciimath")
      else
        expect(block.attr("stem")).to eq("asciimath")
      end
      expect(block.attr("unnumbered")).to eq("true")
    end

    it "restores a pass block's format attribute" do
      source = "= Example\n\n[format=\"rfc,html\"]\n++++\n<b>x</b>\n++++\n"
      document = described_class.parse(source, format: :asciidoc)
      block = nodes_of(document, core::PassBlock).first

      expect(block.attr("format")).to eq("rfc,html")
    end

    it "expands span:role[text] macros into spans carrying the role class" do
      source = <<~ADOC
        = Example

        A span:requirement[shall] B span:note.display[note with https://example.org/ link] C.
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      spans = nodes_of(document, core::SpanElement)

      expect(spans.map { |span| span.attr("class") })
        .to eq(%w[requirement note.display])
      first_span_text = spans.first.children.map(&:text)
      if first_span_text.empty?
        first_span_text = [spans.first.content.to_s]
      end
      expect(first_span_text).to eq(["shall"])
      expect(spans.last.children[1]).to be_a(core::LinkElement)
    end

    it "restores a block role on an example block" do
      source = "= Example\n\n[.svgmap]\n====\nimage::x.svg[]\n====\n"
      document = described_class.parse(source, format: :asciidoc)
      block = nodes_of(document, core::ExampleBlock).first

      expect(block.attr("role")).to eq("svgmap")
    end

    it "restores the example style on a paragraph carrying a term macro" do
      source = <<~ADOC
        = Example

        == Terms and definitions

        === Document type

        ==== document

        ISO or IEC standardization draft or publication

        [example]
        term:[International Standards,International Standard].
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      example = nodes_of(document, core::ParagraphBlock).find do |paragraph|
        Array(paragraph.children).any? do |child|
          child.is_a?(core::TermElement)
        end
      end

      expect(example.attr("style")).to eq("example")
    end

    it "rebuilds a bibliography section's entries from its paragraph text" do
      source = <<~ADOC
        = Example

        == Clause

        Text.

        [bibliography,heading=Normative references]
        == Normative references

        * [[[ISO_1,ISO 1]]]
        span:note.display[A note.]

        * [[[ISO_2,ISO 2]]], Title of two
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      bibliography = nodes_of(document, core::Bibliography).first

      expect(bibliography.title).to eq("Normative references")
      entries = bibliography.entries
      expect(entries.map(&:anchor_name)).to eq(%w[ISO_1 ISO_2])
      expect(entries.map(&:document_id)).to eq(["ISO 1", "ISO 2"])
      expect(entries.map(&:ref_text)).to eq([nil, "Title of two"])
      expect(entries.first.attr("annotations"))
        .to eq("span:note.display[A note.]")
    end

    it "splits adjacent entry lines from an included file into entries" do
      Dir.mktmpdir do |dir|
        File.write(File.join(dir, "xrefs.adoc"), <<~ADOC)
          * [[[representation_schema.exp,repo:(current-metanorma-collection/representation_schema.exp)]]]
          * [[[representation_schema.html,repo:(current-metanorma-collection/representation_schema.html)]]]
        ADOC
        source = <<~ADOC
          = Example

          [bibliography]
          == Bibliography

          * [[[ISO_1,ISO 1]]]

          include::xrefs.adoc[]
        ADOC
        document = described_class.parse(
          source, format: :asciidoc, base_dir: dir,
                  resolve_includes: true, docfile: File.join(dir, "main.adoc")
        )
        bibliography = nodes_of(document, core::Bibliography).first
        entries = bibliography.entries

        expect(entries.map(&:anchor_name))
          .to eq(%w[ISO_1 representation_schema.exp representation_schema.html])
        expect(entries.map { |entry| entry.ref_text.to_s })
          .to eq(["", "", ""])
      end
    end

    it "hoists a bibliography nested in a section to the document body" do
      source = <<~ADOC
        = Example

        == Clause

        === Subsection

        [bibliography]
        == Bibliography

        * [[[ref1,ISO 1234]]]
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      clause = Array(document.children).grep(core::SectionElement).first
      bibliography = Array(document.children).grep(core::Bibliography).first

      expect(bibliography.entries.map(&:anchor_name)).to eq(["ref1"])
      expect(nodes_of(clause, core::Bibliography)).to be_empty
    end

    it "restores a list item anchor and repeats a named footnote" do
      source = <<~ADOC
        = Example

        1. [[scls-1-1g]]coordination of the work
        2. second

        A footnote:f1[first note] B footnote:f1[] C
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      item = nodes_of(document, core::ListItem).first
      footnotes = nodes_of(document, core::FootnoteElement)

      expect(item.id).to eq("scls-1-1g")
      expect(item.children.map(&:text)).to eq(["coordination of the work"])
      expect(footnotes.map(&:content)).to eq(["first note", "first note"])
    end

    it "leaves an autolink's trailing sentence punctuation as text" do
      source = "= Example\n\nSee https://example.org/doc.\n"
      document = described_class.parse(source, format: :asciidoc)
      link = nodes_of(document, core::LinkElement).first

      expect(link.target).to eq("https://example.org/doc")
      expect(link.content).to eq("https://example.org/doc")
    end

    it "keeps a bracketless link macro target as literal text" do
      source = "= Example\n\nSee the Euler equation " \
               "link:6_schema.xml#eqnGM1 reduces here.\n"
      document = described_class.parse(source, format: :asciidoc)
      text = nodes_of(document, core::TextContent).map(&:text).join

      expect(nodes_of(document, core::LinkElement)).to be_empty
      expect(text).to include("link:6_schema.xml#eqnGM1 reduces here.")
    end

    it "keeps an empty-display link macro as a link" do
      source = "= Example\n\nSee link:6_schema.xml#eqnGM1[] here.\n"
      document = described_class.parse(source, format: :asciidoc)
      link = nodes_of(document, core::LinkElement).first

      expect(link.target).to eq("6_schema.xml#eqnGM1")
    end

    it "keeps a URL character the parser split from the autolink target" do
      source = "= Example\n\nSee https://hydrology-tep.eo.esa.int/#!thematic] " \
               "for more.\n"
      document = described_class.parse(source, format: :asciidoc)
      link = nodes_of(document, core::LinkElement).first

      expect(link.target).to eq("https://hydrology-tep.eo.esa.int/#!thematic")
      expect(link.content).to eq("https://hydrology-tep.eo.esa.int/#!thematic")
    end

    it "reads table header cells and header rows from the source" do
      source = <<~ADOC
        = Example

        [cols="3*"]
        |===
        h| A | B | C
        h| D | E | F
        |===
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      rows = nodes_of(document, core::Table).first.rows

      expect(rows.map(&:header)).to eq([false, false])
      expect(rows.map { |row| row.cells.map(&:style) })
        .to eq([["h", nil, nil], ["h", nil, nil]])
    end

    it "marks the implicit header row (first row followed by a blank line)" do
      source = <<~ADOC
        = Example

        |===
        h| A h| B

        h| row | val
        |===
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      rows = nodes_of(document, core::Table).first.rows

      expect(rows.map(&:header)).to eq([true, false])
    end

    it "keeps h| cells in the body when no blank line follows the first row" do
      source = <<~ADOC
        = Example

        |===
        h| A h| B
        h| row | val
        |===
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      rows = nodes_of(document, core::Table).first.rows

      expect(rows.map(&:header)).to eq([false, false])
    end

    it "drops a trailing table row shorter than the table width" do
      source = <<~ADOC
        = Example

        |===
        | a | b | c
        | d | e
        |===
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      table = nodes_of(document, core::Table).first

      expect(table.rows.size).to eq(1)
      expect(table.rows.first.cells.size).to eq(3)
    end

    it "keeps a bibliography entry's hard line break and links the URL after it" do
      source = <<~ADOC
        = Example

        [bibliography]
        == References

        * [[[a,1]]], Available at: https://first.example/x.html +
        https://second.example/y.html
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      entry = nodes_of(document, core::BibliographyEntry).first
      children = Array(entry.children)

      expect(children.any? { |c| c.is_a?(core::HardLineBreakElement) })
        .to be(true)
      links = children.filter_map do |c|
        c.target if c.is_a?(core::LinkElement)
      end
      expect(links).to include("https://second.example/y.html")
    end

    it "attaches a standalone anchor across blank lines to the next block" do
      source = <<~ADOC
        = Example

        == First

        Text.

        [[cdm]]

        == Next

        Body.
      ADOC
      document = described_class.parse(source, format: :asciidoc)

      expect(nodes_of(document, core::TextContent).map(&:text).join)
        .not_to include("[cdm]]")
      next_section = Array(document.children).grep(core::SectionElement)
        .find { |section| section.title.to_s == "Next" }
      expect(next_section.id).to eq("cdm")
    end

    it "keeps numbered items of one ordered list as siblings" do
      source = <<~ADOC
        = Example

        == Clause

        1. First item,

        2. Second item
        +
        --
        Attached block.
        --
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      lists = nodes_of(document, core::ListBlock)

      expect(lists.size).to eq(1)
      expect(lists.first.items.size).to eq(2)
    end

    it "wraps a multi-line emphasis that spans sibling inline runs" do
      source = <<~ADOC
        = Example

        == Clause

        *The second, symbol stem:["unitsml(s)"], is the unit
        of time.*
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      paragraph = nodes_of(document, core::ParagraphBlock).last
      bold = Array(paragraph.children)
        .find { |child| child.is_a?(core::BoldElement) }

      expect(bold).not_to be_nil
      expect(Array(bold.children).map { |c| c.class.name.split("::").last })
        .to include("StemElement")
      text = Array(bold.children).filter_map do |child|
        child.is_a?(core::TextContent) ? child.text : nil
      end.join
      expect(text).to include("The second, symbol")
      expect(text).to include("of time.")
    end

    it "parses emphasis inside an explicit link label" do
      source = <<~ADOC
        = Example

        == Clause

        https://example.org/paper[_Metrologia_ *44* 294–302]
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      link = nodes_of(document, core::LinkElement).first
      classes = Array(link.children).map { |c| c.class.name.split("::").last }

      expect(link.target).to eq("https://example.org/paper")
      expect(classes).to include("ItalicElement", "BoldElement")
      expect(link.content.to_s).not_to include("_Metrologia_")
      expect(link.content.to_s).to include("294–302")
    end

    it "applies column alignment by cell position after a colspan" do
      source = <<~ADOC
        = Example

        == Clause

        [cols="<,<,^,^,^"]
        |===
        2+| Wide | 10 | 30 | 50
        |===
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      table = nodes_of(document, core::Table).first
      cells = Array(table.rows.first.cells)

      expect(cells[0].colspan).to eq(2)
      expect(cells[1].alignment).to eq("left")
      expect(cells[2].alignment).to eq("center")
      expect(cells[3].alignment).to eq("center")
    end

    it "keeps the last column specifier of a stacked table header" do
      source = <<~ADOC
        = Example

        == Clause

        [[table1]]
        [cols=">,^,^"]
        .Table title
        [cols="<,<,<"]
        |===
        | A | B | C
        |===
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      table = nodes_of(document, core::Table).first

      expect(table.id).to eq("table1")
      expect(table.title.to_s).to include("Table title")
      expect(Array(table.cols)).to eq(%w[< < <])
      text = nodes_of(document, core::TextContent).map(&:text).join
      expect(text).not_to include("[table1]]")
    end

    it "keeps the table after recovering a malformed table attribute paragraph" do
      source = <<~ADOC
        = Example

        == Clause

        [cols="a,a,a,a",options="header",A facility has controlled and limited areas,summary="Table showing the combinations."]
        |===
        | A | B | C | D

        | 1 | 2 | 3 | 4
        |===
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      tables = nodes_of(document, core::Table)

      expect(tables.length).to eq(1)
      table = tables.first
      expect(Array(table.cols)).to eq(%w[a a a a])
      expect(table.attr("summary")).to eq("Table showing the combinations.")
      expect(Array(table.rows).length).to eq(2)
    end

    it "keeps an escaped closing bracket inside an inline stem" do
      source = <<~ADOC
        = Example

        == Clause

        stem:[ii(bb Z) = [ii(bb B)^TT, ii(bb N)^TT, ii(bb R)^TT\\]^TT] gives estimates.

        == Next

        Next body.
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      stem = nodes_of(document, core::StemElement).first
      expect(stem&.content.to_s).to eq(
        "ii(bb Z) = [ii(bb B)^TT, ii(bb N)^TT, ii(bb R)^TT]^TT",
      )
      text = nodes_of(document, core::TextContent).map(&:text).join
      expect(text).to include("gives estimates.")
      expect(text).not_to include("\\]")
      next_section = nodes_of(document, core::SectionElement)
        .find { |section| section.title.to_s == "Next" }
      expect(next_section).not_to be_nil
    end

    it "keeps trailing punctuation in the text after a link target" do
      source = <<~ADOC
        = Example

        == Clause

        License (http://example.org/4.0/:[]), which permits use.
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      link = nodes_of(document, core::LinkElement).first
      text = nodes_of(document, core::TextContent).map(&:text).join

      expect(link.target).to eq("http://example.org/4.0/:")
      expect(text).to include("), which permits use.")
    end

    it "splits a bracketed link label from a URL carrying parentheses" do
      source = <<~ADOC
        = Example

        == Clause

        See https://example.org/cc/CCRI(I)/03-40.pdf[CCRI(I)/03–40].
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      link = nodes_of(document, core::LinkElement).first

      expect(link.target).to eq("https://example.org/cc/CCRI(I)/03-40.pdf")
      expect(link.content).to eq("CCRI(I)/03–40")
    end

    it "keeps a combined span token on its own cell among rowspans" do
      source = <<~ADOC
        = Example

        == Clause

        [cols="<,<,^,^,^,^"]
        |===
        .2+| Symbol .2+| Parameter 2.2+| Value 2+| Relative
        ^| s | ^| u
        | one | two | three | four | five | six
        |===
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      cells = nodes_of(document, core::TableCell)
      symbol = cells.find { |cell| cell.content.to_s.include?("Symbol") }
      value = cells.find { |cell| cell.content.to_s.include?("Value") }

      expect(symbol.rowspan).to eq(2)
      expect(symbol.colspan.to_i).to be <= 1
      expect(value.rowspan).to eq(2)
      expect(value.colspan).to eq(2)
    end

    it "carries a trailing anchor of an included file to the next include" do
      Dir.mktmpdir("anchor-include") do |dir|
        File.write(File.join(dir, "a.adoc"),
                   "== First\n\nFirst text.\n\n[[cdm]]\n")
        File.write(File.join(dir, "b.adoc"), "== Next\n\nBody.\n")
        root = File.join(dir, "document.adoc")
        File.write(root, "= Example\n\ninclude::a.adoc[]\n\ninclude::b.adoc[]\n")
        document = described_class.parse(
          File.read(root), format: :asciidoc, base_dir: dir,
          resolve_includes: true, docfile: root,
        )

        text = nodes_of(document, core::TextContent).map(&:text).join
        expect(text).not_to include("[cdm]]")
        section = nodes_of(document, core::SectionElement)
          .find { |s| s.title.to_s == "Next" }
        expect(section&.id).to eq("cdm")
      end
    end

    it "drops a standalone anchor line at the end of the file" do
      source = <<~ADOC
        = Example

        == Scope

        Text.

        [[orphan]]
      ADOC
      document = described_class.parse(source, format: :asciidoc)

      expect(nodes_of(document, core::TextContent).map(&:text).join)
        .not_to include("orphan")
    end

    it "links a mailto link macro kept as literal text in a definition item" do
      source = <<~ADOC
        = Example

        == Scope

        Secretariat:: Email address: mailto:jctlm@bipm.org[]
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      item = nodes_of(document, core::DefinitionItem).first
      children = Array(item.definition_children)
      links = children.select { |c| c.is_a?(core::LinkElement) }
      text = children.select { |c| c.is_a?(core::TextContent) }
        .map(&:text).join

      expect(links.map(&:target)).to eq(["mailto:jctlm@bipm.org"])
      expect(text).to eq("Email address: ")
    end

    it "joins a footnote wrapping a bullet list into one inline run" do
      source = <<~ADOC
        = Example

        == Scope

        Text footnote:[The criteria:
        * First criterion,
        * Second criterion.]. After text.
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      footnotes = nodes_of(document, core::FootnoteElement)

      expect(footnotes.size).to eq(1)
      expect(nodes_of(document, core::ListBlock)).to be_empty
      expect(footnotes.first.content.to_s).to include("First criterion,")
      expect(footnotes.first.content.to_s).to include("Second criterion.")
    end

    it "keeps spaced asterisks in a footnote as literal text" do
      source = <<~ADOC
        = Example

        == Scope

        Text footnote:[Criteria:
        * First criterion,
        * Second criterion.].
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      footnote = nodes_of(document, core::FootnoteElement).first
      text = Array(footnote.children).filter_map do |child|
        child.is_a?(core::TextContent) ? child.text : nil
      end.join

      expect(nodes_of(document, core::BoldElement)).to be_empty
      expect(text).to include("Criteria: * First criterion, * Second criterion.")
    end

    it "restores index terms inside a definition item's definition" do
      source = <<~ADOC
        = Example

        *_Unit of force_*.:: The unit ((kilogram)) and (((metre (stem:["unitsml(m)"])))) is *bold*.
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      item = nodes_of(document, core::DefinitionItem).first
      visible = item.definition_children.grep(core::InlineElement)
        .select { |node| node.format_type == "index-visible" }
      concealed = item.definition_children.grep(core::InlineElement)
        .select { |node| node.format_type == "index-concealed" }

      expect(visible.map(&:content)).to eq(["kilogram"])
      expect(concealed.map(&:content)).to eq(['metre (stem:["unitsml(m)"])'])
      expect(concealed.first.children.grep(core::StemElement).map(&:content))
        .to eq(['"unitsml(m)"'])
      expect(item.definition_children.grep(core::BoldElement).map(&:content))
        .to eq(["bold"])
    end

    it "installs the inline macro serializer without shared class state" do
      definition_lists =
        Metanorma::Document::Builder::Source::AsciiDoc::DefinitionLists
      registry = Ceradoc::AsciiDoc::Serializer::ElementRegistry
      model = Ceradoc::AsciiDoc::Model::Inline::Macro
      source = <<~ADOC
        = Example

        Term:: The unit ((kilogram)) is defined.
      ADOC
      described_class.parse(source, format: :asciidoc)

      expect(registry.registered?(model)).to be(true)
      expect(definition_lists.instance_variable_defined?(
        :@macro_serializer_registered,
      )).to be(false)
    end

    it "restores a hard line break inside a definition item" do
      source = <<~ADOC
        = Example

        The values:: stem:[a = 1] +
        stem:[b = 2]
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      item = nodes_of(document, core::DefinitionItem).first
      children = item.definition_children

      expect(children.map(&:class)).to eq([
        core::StemElement, core::HardLineBreakElement, core::StemElement,
      ])
    end

    it "does not duplicate the hard line break marker of a definition item's line" do
      source = <<~ADOC
        = Example

        Summary:: Summary of Workshop +
        *Co-Chairs: Olivier Rabin*
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      item = nodes_of(document, core::DefinitionItem).first
      children = item.definition_children

      expect(children.count { |c| c.is_a?(core::HardLineBreakElement) }).to eq(1)
      text = children.grep(core::TextContent).map(&:text).join
      expect(text).to include("Summary of Workshop")
      expect(text).not_to include("+")
    end

    it "drops the escape backslash of a superscript in a definition item" do
      source = <<~ADOC
        = Example

        *Day 1*:: *Wednesday 28^th^ September*
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      item = nodes_of(document, core::DefinitionItem).first
      sups = []
      queue = Array(item.definition_children).dup
      until queue.empty?
        node = queue.shift
        if node.is_a?(core::InlineElement) &&
            node.resolve_format_type == "superscript"
          sups << node.content.to_s
        end
        queue.concat(Array(node.children)) if node.respond_to?(:children)
      end

      expect(sups.uniq).to eq(["th"])
    end

    it "applies the AsciiDoc replacements to a definition item's text" do
      source = <<~ADOC
        = Example

        *Discussion*:: *Discussion 1* - (C) RM priorities
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      item = nodes_of(document, core::DefinitionItem).first
      text = item.definition_children.map do |child|
        child.is_a?(core::TextContent) ? child.text : ""
      end.join

      expect(text).to include("© RM priorities")
    end

    it "keeps a lone + definition as text and starts the next definition item" do
      source = <<~ADOC
        = Example

        == Properties

        Name:: Maleic Acid
        Structure:: +
        [%unnumbered]
        image::img02.png[]
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      list = nodes_of(document, core::DefinitionList).first

      expect(list.items.map(&:term)).to eq(["Name", "Structure"])
      definitions = list.items.last.definition_children.map do |child|
        child.is_a?(core::TextContent) ? child.text : ""
      end
      expect(definitions).to include("+")
      expect(nodes_of(document, core::Image).map(&:src))
        .to include("img02.png")
    end

    it "keeps the space between a wrapped definition item's lines" do
      source = <<~ADOC
        = Example

        CCM:: Comité consultatif pour la masse et les grandeurs apparentées/
        Consultative Committee for Mass and Related Quantities (((mass)))
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      item = nodes_of(document, core::DefinitionItem).first
      text = item.definition_children.grep(core::TextContent).map(&:text).join

      expect(text).to include("apparentées/ Consultative Committee")
    end

    it "closes a block delimiter at end of file without a trailing newline" do
      source = "= Example\n\n____\n\nQuoted text.\n____"
      document = described_class.parse(source, format: :asciidoc)
      quote = nodes_of(document, core::QuoteBlock).first

      expect(quote.children.first.content).to eq("Quoted text.")
    end

    it "restores every anchor on a multi-anchor source line" do
      source = "= Example\n\nPara.\n[[a]] [[b]]\nMore.\n"
      document = described_class.parse(source, format: :asciidoc)
      anchors = nodes_of(document, core::InlineElement)
        .select { |node| node.resolve_format_type == "anchor" }

      expect(anchors.map(&:target)).to eq(%w[a b])
    end

    it "moves a quote before a concealed index term, but not before a stem term" do
      source = <<~ADOC
        = Example

        Concealed A: "foo(((bar)))" baz. Concealed B: "foo(((bar)))", qux. Stem: "foo(((bar (stem:["unitsml(A)"]))))" qux.
      ADOC
      document = described_class.parse(source, format: :asciidoc)
      paragraph = nodes_of(document, core::ParagraphBlock).first
      texts = paragraph.children.grep(core::TextContent).map(&:text)

      expect(texts[0]).to eq('Concealed A: "foo"')
      expect(texts[1]).to eq(' baz. Concealed B: "foo",')
      expect(texts[2]).to eq(' qux. Stem: "foo')
      expect(texts[3]).to eq('" qux.')
      stem_index = paragraph.children.reverse.find do |child|
        child.is_a?(core::InlineElement) &&
          child.resolve_format_type == "index-concealed"
      end
      expect(stem_index.children.grep(core::StemElement).size).to eq(1)
    end

    it "keeps a template heading line in a six-dash listing block at column zero" do
      Dir.mktmpdir do |dir|
        File.write(File.join(dir, "part.adoc"), <<~ADOC)
          [data2text,data=yaml]
          ------
          {% if true %}
          === Changes made in edition 2
          {% endif %}
          ------
        ADOC
        source = "= Example\n\ninclude::part.adoc[]\n"
        document = described_class.parse(
          source, format: :asciidoc, base_dir: dir,
                  resolve_includes: true, docfile: File.join(dir, "main.adoc")
        )
        blocks = nodes_of(document, core::ListingBlock) +
          nodes_of(document, core::SourceBlock)
        text = blocks.map { |block| block.content.to_s }.join("\n")

        expect(text).to include("=== Changes made in edition 2")
        expect(text).not_to include(" === Changes made in edition 2")
      end
    end

    it "keeps a dash-only separator line inside a listing block as content" do
      document = described_class.parse(<<~ADOC, format: :asciidoc)
        = Example

        == Schema

        [source%unnumbered,subs="+macros"]
        ------------
        SCHEMA geometric_model_schema;
        ----------
        END_SCHEMA;
        ------------
      ADOC
      blocks = nodes_of(document, core::SourceBlock)

      expect(blocks.size).to eq(1)
      expect(blocks.first.content).to include("----------")
      expect(blocks.first.content).to include("END_SCHEMA;")
      expect(nodes_of(document, core::ParagraphBlock)).to be_empty
    end

    it "keeps a shorter dot-only line inside a literal block as content" do
      document = described_class.parse(<<~ADOC, format: :asciidoc)
        = Example

        == Literal

        ......
        first line
        ....
        END_LITERAL
        ......
      ADOC
      blocks = nodes_of(document, core::LiteralBlock)

      expect(blocks.size).to eq(1)
      expect(blocks.first.content).to include("first line")
      expect(blocks.first.content).to include("END_LITERAL")
    end
  end

  it "keeps a wrapped paragraph line starting with a dash in the paragraph" do
    document = described_class.parse(<<~ADOC, format: :asciidoc)
      = Example

      == Clause

      The guard verifies the card (to match the face in spite of changes
      - beard, mustache, hair coloring) - counterfeit IDs can pass.
    ADOC
    paragraph = nodes_of(document, core::ParagraphBlock).last
    expect(paragraph.content).to include("- beard")
    expect(nodes_of(document, core::ListBlock)).to be_empty
  end

  it "starts a new outer list item after a wrapped nested list item" do
    document = described_class.parse(<<~ADOC, format: :asciidoc)
      = Example

      == Clause

      * Supply method:
      ** For digital repromat, see A-502.
      ** For analogue repromat: shipping method and packaging (to prevent damage in
      transit). See also A-503.
      * Acknowledgement of receipt.
      * Financial arrangements if required, see A-600.
    ADOC
    lists = nodes_of(document, core::ListBlock)
    expect(lists.size).to eq(1)
    expect(lists.first.items.size).to eq(3)
    expect(lists.first.items.map(&:content)).to include("Acknowledgement of receipt.")
    expect(lists.first.items.map(&:content).join(" ")).not_to include("* Acknowledgement")
    expect(lists.first.items.first.nested_list.items.size).to eq(2)
  end

  it "keeps a continuation image block before the next list item" do
    document = described_class.parse(<<~ADOC, format: :asciidoc)
      = Example

      == Clause

      * First item:
      +
      image::images/one.png[One]
      * Second item:
      +
      image::images/two.png[Two]
    ADOC
    lists = nodes_of(document, core::ListBlock)
    expect(lists.size).to eq(1)
    expect(lists.first.items.size).to eq(2)
    paragraphs = nodes_of(document, core::ParagraphBlock).map(&:content)
    expect(paragraphs.join(" ")).not_to include("image::")
  end

  it "keeps a wrapped list item's next sibling as a list item" do
    document = described_class.parse(<<~ADOC, format: :asciidoc)
      = Example

      == Clause

      * First item
      * Second item spans
      two lines
      * Third item
    ADOC
    lists = nodes_of(document, core::ListBlock)

    expect(lists.size).to eq(1)
    expect(lists.first.items.map(&:content))
      .to eq(["First item", "Second item spans two lines", "Third item"])
  end

  it "keeps a block macro line from absorbing the next list item" do
    document = described_class.parse(<<~ADOC, format: :asciidoc)
      = Example

      == Clause

      The text wraps before a block macro
      image::img01.png[One]
      * Next item
    ADOC
    lists = nodes_of(document, core::ListBlock)

    expect(lists.size).to eq(1)
    expect(lists.first.items.map(&:content)).to eq(["Next item"])
    texts = nodes_of(document, core::TextContent).map { |node| node.text.to_s }
    expect(texts.join).not_to include("* Next item")
  end

  it "restores a leading inline anchor at the start of its paragraph" do
    document = described_class.parse(
      "= Example\n\n== Clause\n\n[[REQ_r1]]The text. [[REQ_r2]]More text.\n",
      format: :asciidoc,
    )
    paragraph = nodes_of(document, core::ParagraphBlock).last
    anchors = Array(paragraph.children).select do |child|
      child.is_a?(core::InlineElement) &&
        child.resolve_format_type == "anchor"
    end.map(&:target)
    expect(anchors).to eq(["REQ_r1", "REQ_r2"])
    expect(paragraph.children.first.target).to eq("REQ_r1")
  end

  describe "Markdown" do
    it "parses to the CoreModel with the title as the document title" do
      document = described_class.parse("# Example\n\nText.\n", format: :markdown)

      expect(document).to be_a(core::DocumentElement)
      expect(document.title).to eq("Example")
      expect(Array(document.children).grep(core::SectionElement)).to be_empty
    end
  end
end
