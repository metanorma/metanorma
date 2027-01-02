# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"
require "fileutils"
require "tmpdir"

RSpec.describe "Metanorma::Document::Builder AsciiDoc source parity" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def first_clause(root)
    root.sections.clause.first
  end

  it "moves the where definition list into the formula key" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [stem]
      ++++
      x = 1
      ++++
      where

      w:: mass
    ADOC

    formula = first_clause(root).formulas.first
    expect(formula.key).not_to be_nil
    expect(formula.key.dl.dt.map(&:content)).to eq([["w"]])
    expect(formula.key.dl.dd.map { |dd| dd.p.map(&:text) })
      .to eq([[["mass"]]])
    expect(first_clause(root).paragraphs).to be_nil
  end

  it "restores source callouts as callout references and annotations" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[samplecode]]
      .Sample Code
      ====
      [source,ruby]
      ----
      puts 1 <1>
      ----
      <1> This is an annotation
      ====
    ADOC

    example = first_clause(root).examples.first
    code = example.sourcecode.first
    expect(code.lang).to eq("ruby")
    expect(code.body.callout.size).to eq(1)
    expect(code.callout_annotations.size).to eq(1)
    expect(code.callout_annotations.first.p.first.text)
      .to eq(["This is an annotation"])
  end

  it "builds quote attribution and citation source" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [quote, ISO, "ISO7301,clause 1"]
      ____
      Quoted text.
      ____
    ADOC

    quote = first_clause(root).quote_blocks.first
    expect(quote.author.text).to eq("ISO")
    expect(quote.source.bibitemid).to eq("ISO7301")
    expect(quote.source.type).to eq("inline")
    expect(quote.source.locality_stack.first.locality.first.type).to eq("clause")
    expect(quote.source.locality_stack.first.locality.first.reference_from)
      .to eq("1")
    expect(quote.to_xml).to include(%(<source type="inline" bibitemid="ISO7301">))
  end

  it "keeps explicit link text that differs from the target" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      See https://www.iso.org/members.html[www.iso.org/members.html].
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.to_xml).to include(
      ">www.iso.org/members.html</link>",
    )
  end

  it "omits the colgroup for widthless column specifications" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="<,^,^,^,^",headerrows=2]
      |===
      |A |B |C |D |E
      |1 |2 |3 |4 |5
      |===
    ADOC

    table = first_clause(root).tables.first
    expect(table.colgroup).to be_nil
    expect(table.to_xml).not_to include("<colgroup")
  end

  it "applies table header rows, footer rows and column alignments" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="<,^",headerrows=1,options="footer"]
      |===
      | Head A | Head B
      | Left | Center
      | Left 2 | Center 2
      | Foot A | Foot B
      |===
    ADOC

    table = first_clause(root).tables.first
    expect(table.thead.tr.size).to eq(1)
    expect(table.tbody.tr.size).to eq(2)
    expect(table.tfoot.tr.size).to eq(1)
    body_row = table.tbody.tr.first
    expect(body_row.td.map(&:align)).to eq(%w[left center])
  end

  def expect_multi_row_header_table(table)
    expect(table.thead.tr.size).to eq(2)
    first = table.thead.tr.first
    expect(first.th.map { |th| th.text.join }).to eq(
      ["CHAR", "NAME", "CHAR CODE (OCTAL)"],
    )
    expect(first.th[0].rowspan).to eq(2)
    expect(first.th[1].rowspan).to eq(2)
    expect(first.th[2].colspan).to eq(4)
    expect(table.thead.tr[1].th.map { |th| th.text.join })
      .to eq(%w(STD MAC WIN PDF))
  end

  def expect_no_empty_table_rows(table)
    rows = Array(table.thead&.tr) + Array(table.tbody&.tr) +
      Array(table.tfoot&.tr)
    expect(rows).not_to be_empty
    rows.each do |row|
      cells = Array(row.th) + Array(row.td)
      expect(cells).not_to be_empty
      expect(cells).to all(satisfy { |cell| !cell.to_xml.to_s.empty? })
    end
  end

  # The row layout the structured-text preprocessors emit: the template's
  # cell lines keep their line breaks, so each cell is a line of its own
  # separated from the next row by blank lines (not the compact one-line
  # row form in the source template).
  def latin_table_expansion
    <<~ADOC
      // Origin: ISO 32000-2:2020 Table D.2 - Latin character set and encodings
      [[tbl_Latin_Character_Set_And_Encodings]]
      .Latin character set and encodings
      [cols=6,options=header,headerrows=2]
      |===
      .2+h| CHAR .2+h| NAME 4+h| CHAR CODE (OCTAL)
      h| STD h| MAC h| WIN h| PDF



      | A
      | **A**
      | 101
      | 101
      | 101
      | 101



      | AE
      | **&#x00c6;**
      | 341
      | 256
      | 306
      | 306



      |===
    ADOC
  end

  def latin_yaml2text_block
    <<~ADOC
      [yaml2text,yaml/table_d2.yaml,table]
      ----
      // Origin: ISO 32000-2:2020 Table D.2 - Latin character set and encodings
      [[tbl_Latin_Character_Set_And_Encodings]]
      .{{ table.title }}
      [cols=6,options=header,headerrows=2]
      |===
      .2+h| CHAR .2+h| NAME 4+h| CHAR CODE (OCTAL)
      h| STD h| MAC h| WIN h| PDF

      {% for row in table.rows %}

      | {{ row.name }}
      | {% if row.entity %}**{{ row.entity }}**{% endif %}
      | {{ row.code_std }}
      | {{ row.code_mac }}
      | {{ row.code_win }}
      | {{ row.code_pdf }}

      {% endfor %}

      |===
      ----
    ADOC
  end

  def with_latin_yaml2text_hook
    expansion = latin_table_expansion
    hook_id = Ceradoc::Hooks.register(
      :before_parse, priority: 0,
      name: "spec-latin-yaml2text-table",
    ) do |text, format:, **|
      next text unless format.to_s == "asciidoc"
      next text unless text.include?("[yaml2text,yaml/table_d2.yaml,table]")

      text.sub(/^\[yaml2text,[^\n]*\n----\n.*?\n----[ \t]*\n/m, expansion)
    end
    yield
  ensure
    Ceradoc::Hooks.remove(:before_parse, hook_id) if hook_id
  end

  it "keeps a multi-row header with spanned cells in thead" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols=6,options=header,headerrows=2]
      |===
      .2+h| CHAR .2+h| NAME 4+h| CHAR CODE (OCTAL)
      h| STD h| MAC h| WIN h| PDF

      | A | **A** | 101 | 101 | 101 | 101
      |===
    ADOC

    table = first_clause(root).tables.first
    expect_multi_row_header_table(table)
    expect(table.tbody.tr.size).to eq(1)
    expect(table.tbody.tr.first.td.size).to eq(6)
  end

  it "keeps a multi-row header of a preprocessor-expanded included table" do
    expansion = <<~ADOC
      [[tbl_Latin_Character_Set_And_Encodings]]
      .Latin character set and encodings
      [cols=6,options=header,headerrows=2]
      |===
      .2+h| CHAR .2+h| NAME 4+h| CHAR CODE (OCTAL)
      h| STD h| MAC h| WIN h| PDF

      | A | **A** | 101 | 101 | 101 | 101
      | AE | **AE** | 341 | 256 | 306 | 306
      |===
    ADOC
    hook_id = Ceradoc::Hooks.register(
      :before_parse, priority: 0, name: "spec-included-structured-table",
    ) do |text, format:, **|
      next text unless format.to_s == "asciidoc"
      next text unless text.include?("[yaml2text,yaml/table_d2.yaml,table]")

      text.sub(/^\[yaml2text,[^\n]*\n----\n.*?\n----[ \t]*\n/m, expansion)
    end
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "chars.adoc"), <<~ADOC)
        == Character sets and encodings

        [cols="1,1",options=header]
        |===
        | Name | Description
        | a | b
        |===

        [yaml2text,yaml/table_d2.yaml,table]
        ----
        [cols=6,options=header,headerrows=2]
        |===
        .2+h| CHAR .2+h| NAME 4+h| CHAR CODE (OCTAL)
        h| STD h| MAC h| WIN h| PDF

        {% for row in table.rows %}
        | {{ row.name }} | {{ row.entity }} | {{ row.code_std }} | {{ row.code_mac }} | {{ row.code_win }} | {{ row.code_pdf }}
        {% endfor %}
        |===
        ----
      ADOC
      main = File.join(dir, "main.adoc")
      File.write(main, "= Example\n\ninclude::chars.adoc[]\n")
      document = Metanorma::Document::Builder::Source.parse(
        File.read(main), format: :asciidoc, base_dir: dir,
        resolve_includes: true, docfile: main,
      )
      node = Metanorma::Document::Builder::Attributes.from_document(document)
      root = Metanorma::Document::Builder.build(document, node: node)
      tables = root.sections.clause.flat_map { |c| Array(c.tables) }
      expect(tables.size).to eq(2)
      expect(tables.first.thead.tr.first.th.map { |th| th.text.join })
        .to eq(%w(Name Description))
      table = tables.last
      expect_multi_row_header_table(table)
      expect(table.tbody.tr.size).to eq(2)
      expect(table.tbody.tr.map { |tr| tr.td.size }).to eq([6, 6])
    end
  ensure
    Ceradoc::Hooks.remove(:before_parse, hook_id) if hook_id
  end

  it "keeps the multi-row header of yaml2text tables directly and in includes" do
    with_latin_yaml2text_hook do
      section = <<~ADOC
        == Character sets and encodings

        [cols="1,1",options=header]
        |===
        | Name | Description
        | a | b
        |===

        #{latin_yaml2text_block}
      ADOC
      direct = build_source("= Example\n\n#{section}")

      Dir.mktmpdir do |dir|
        sections = File.join(dir, "sections")
        FileUtils.mkdir_p(sections)
        File.write(File.join(sections, "Chars.adoc"), section)
        main = File.join(dir, "main.adoc")
        File.write(main, "= Example\n\ninclude::sections/Chars.adoc[]\n")
        document = Metanorma::Document::Builder::Source.parse(
          File.read(main), format: :asciidoc, base_dir: dir,
          resolve_includes: true, docfile: main,
        )
        node = Metanorma::Document::Builder::Attributes.from_document(
          document,
        )
        included = Metanorma::Document::Builder.build(document, node: node)

        [direct, included].each do |root|
          tables = root.sections.clause.flat_map { |c| Array(c.tables) }
          expect(tables.size).to eq(2)
          expect(tables.first.thead.tr.first.th.map { |th| th.text.join })
            .to eq(%w(Name Description))
          table = tables.last
          expect_multi_row_header_table(table)
          expect_no_empty_table_rows(table)
          expect(table.tbody.tr.size).to eq(2)
          expect(table.tbody.tr.map { |tr| tr.td.size }).to eq([6, 6])
        end
      end
    end
  end

  it "keeps the PDF Reference Latin character set header shape" do
    source_path = ENV["METANORMA_PDFA_REFERENCE_ADOC"].to_s
    if source_path.empty?
      source_path = File.expand_path(
        "~/src/pdf-association/spec-pdf-core/sources/pdf-reference/" \
        "pdf-reference.adoc",
      )
    end
    skip "PDF Reference source not available: #{source_path}" unless
      File.file?(source_path)

    with_latin_yaml2text_hook do
      document = Metanorma::Document::Builder::Source.parse(
        File.read(source_path), format: :asciidoc,
        base_dir: File.dirname(source_path),
        resolve_includes: true, docfile: source_path,
      )
      tables = []
      collect = lambda do |node, seen|
        return if node.nil? || seen[node]

        seen[node] = true
        if node.is_a?(Array)
          node.each { |child| collect.call(child, seen) }
        elsif node.is_a?(Lutaml::Model::Serializable)
          tables << node if node.is_a?(::Ceradoc::CoreModel::Table)
          node.class.attributes.each_key do |name|
            value = node.public_send(name)
            collect.call(value, seen) if value.is_a?(Array) ||
              value.is_a?(Lutaml::Model::Serializable)
          end
        end
      end
      collect.call(document, {}.compare_by_identity)
      table = tables.find do |candidate|
        candidate.id.to_s == "tbl_Latin_Character_Set_And_Encodings"
      end
      expect(table).not_to be_nil
      rows = Array(table.rows)
      expect(rows.size).to be > 2
      expect(rows.first(2).map { |row| row.header == true })
        .to eq([true, true])
      expect(rows.drop(2).map { |row| row.header == true }).to all(eq(false))
      head = rows.first(2).flat_map { |row| Array(row.cells) }
      expect(head.map { |cell| cell.content.to_s }).to eq(
        ["CHAR", "NAME", "CHAR CODE (OCTAL)",
         "STD", "MAC", "WIN", "PDF"],
      )
      expect(head[0].rowspan).to eq(2)
      expect(head[1].rowspan).to eq(2)
      expect(head[2].colspan).to eq(4)
      expect(rows).to all(satisfy { |row| !Array(row.cells).empty? })
    end
  end

  it "preserves whitespace at the edges of mtext as non-breaking spaces" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Equation stem:[ii(S) = k " ln " ii Omega].
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.to_xml).to include("<mtext>\u00a0ln\u00a0</mtext>")
  end

  it "gives columns the AsciiDoc percentages, alignment and cell style" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="3a,22a"]
      |===
      | Name | Definition
      |===
    ADOC

    table = first_clause(root).tables.first
    expect(table.colgroup.col.map(&:width)).to eq(%w[12% 88%])
    cell = table.tbody.tr.first.td.first
    expect(cell.align).to eq("left")
    expect(cell.p).not_to be_empty
  end

  it "does not treat a multi-line first row as an implicit header row" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="1a,1a,2a"]
      |===
      h| Name 2+| First line +
      second line

      * one
      * two
      h| Row 2+| Value
      |===
    ADOC

    table = first_clause(root).tables.first
    expect(table.thead).to be_nil
    expect(table.tbody.tr.size).to eq(2)
    expect(table.tbody.tr.first.th.first.text).to eq(["Name"])
    expect(table.tbody.tr.first.td.first.p.first.br.size).to eq(1)
  end

  it "keeps an implicit header row when another included file shares its line" do
    Dir.mktmpdir do |dir|
      main = File.join(dir, "main.adoc")
      File.write(main, "= Example\n\ninclude::a.adoc[]\n\ninclude::b.adoc[]\n")
      File.write(File.join(dir, "a.adoc"), [
        "== Earlier", "", "", "",
        "==== Symboles des grandeurs et unités", "", "Texte.",
      ].join("\n"))
      File.write(File.join(dir, "b.adoc"), [
        "== Section", "",
        '[cols="1,<,1,<",options="unnumbered"]',
        "|===",
        "| Unités | Symboles | Unités | Symboles",
        "",
        "| a | b | c | d",
        "|===",
      ].join("\n"))
      document = Metanorma::Document::Builder::Source.parse(
        File.read(main), format: :asciidoc, base_dir: dir,
        resolve_includes: true, docfile: main
      )
      node = Metanorma::Document::Builder::Attributes.from_document(document)
      root = Metanorma::Document::Builder.build(document, node: node)
      table = root.sections.clause.flat_map { |c| Array(c.tables) }.first
      expect(table.thead.tr.size).to eq(1)
      expect(table.thead.tr.first.th.size).to eq(4)
      expect(table.tbody.tr.size).to eq(1)
    end
  end

  it "collapses a hard line break before CJK without a space" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Paragraph +
      基準地域メッシュ
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.text).to eq(["Paragraph", "基準地域メッシュ"])
    expect(paragraph.br.size).to eq(1)
  end

  it "keeps the line indentation after a hard line break" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Paragraph +
        indented line
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.text).to eq(["Paragraph", "   indented line"])
    expect(paragraph.br.size).to eq(1)
  end

  it "trims the display text of a cross reference" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      See <<target,  spaced display >>.

      [[target]]
      === Target
    ADOC

    xref = first_clause(root).paragraphs.first.xref.first
    expect(xref.display_text.text.join).to eq("spaced display")
  end

  it "renders a bare e-mail address as an empty mailto link" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      E-mail: copyright@pdfa.org
    ADOC

    paragraph = first_clause(root).paragraphs.first
    link = paragraph.link.first
    expect(link.target).to eq("mailto:copyright@pdfa.org")
    expect(Array(link.content)).to be_empty
    expect(paragraph.text).to eq(["E-mail: "])
  end

  it "renders inline markup in a table name" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      .Explicit *Metadata* usage
      |===
      |A |B
      |===
    ADOC

    name = first_clause(root).tables.first.name
    expect(name.to_xml).to include("<strong>Metadata</strong>")
  end

  it "keeps a differently-marked nested list nested" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      * Metadata for associated files should be located in the
      specification dictionary or - for embedded file streams
      - in the respective embedded file stream dictionary.
    ADOC

    list = first_clause(root).unordered_lists.first
    expect(list.listitem.size).to eq(1)
    expect(list.listitem.first.unordered_lists).not_to be_empty
  end

  it "keeps explicit numbered list items as siblings" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      1.  One
      2.  Two
      3.  Three
    ADOC

    list = first_clause(root).ordered_lists.first
    expect(list.listitem.size).to eq(3)
  end

  it "nests a lettered list under the preceding item with the alphabet type" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      * Item:
      a.  One
      b.  Two
      * Next
    ADOC

    list = first_clause(root).unordered_lists.first
    expect(list.listitem.size).to eq(2)
    nested = list.listitem.first.ordered_lists.first
    expect(nested.type).to eq("alphabet")
    expect(nested.listitem.size).to eq(2)
  end

  it "moves a list item paragraph anchor onto the item" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      . [[tc-hand-vote]] Hand vote
      . No objection
    ADOC

    list = first_clause(root).ordered_lists.first
    expect(list.listitem.first.anchor).to eq("tc-hand-vote")
    expect(list.listitem.first.paragraphs.first.anchor).to be_nil
  end

  it "applies block options from the attribute line before an image" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      .Figure title
      [figure%unnumbered]
      image::figure.png[]
    ADOC

    figure = first_clause(root).figures.first
    expect(figure.unnumbered).to eq(true)
  end

  it "normalizes a relative image target against imagesdir" do
    root = build_source(<<~ADOC)
      = Example
      :imagesdir: images

      == Clause

      image::../_plantuml_images/a.svg[]
    ADOC

    figure = first_clause(root).figures.first
    expect(figure.image.source).to eq("_plantuml_images/a.svg")
  end

  it "recovers an image whose alt text carries escaped brackets" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      image::images/symbol.png[\\[green\\] or \\[magenta\\] N22]
    ADOC

    figure = first_clause(root).figures.first
    expect(figure.image.source).to eq("images/symbol.png")
    expect(figure.image.alt).to eq("[green] or [magenta] N22")
    expect(first_clause(root).paragraphs).to be_nil
  end

  it "keeps a curly apostrophe in a block caption" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      .Exemples d’unités
      |===
      | a
      |===
    ADOC

    expect(root.to_xml).to include("Exemples d’unités")
  end

  it "anchors a single-line note on the note element" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Text.

      [[note4]]
      NOTE: Anchored note.
    ADOC

    xml = root.to_xml
    expect(xml).to match(/<note[^>]*anchor="note4"/)
    expect(xml).not_to match(/<p[^>]*anchor="note4"/)
  end

  it "restores example and note paragraph styles in nested containers" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      --
      [example]
      Open block example.

      * item
      +
      [example]
      List example.

      [cols="1"]
      |===
      a|
      [NOTE]
      Table note.
      |===
      --
    ADOC

    xml = root.to_xml
    expect(xml.scan("<example").size).to eq(2)
    expect(xml.scan("<note").size).to eq(1)
    expect(xml).to include("Open block example.")
    expect(xml).to include("List example.")
    expect(xml).to include("Table note.")
  end

  it "renders smart-quoted backticks as curly quotes without monospace" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      The word "`shall`" and "`Technical Specification`" are terms.
    ADOC

    xml = root.to_xml
    expect(xml).to include("“shall”")
    expect(xml).to include("“Technical Specification”")
    expect(xml).not_to include("<tt>")
  end

  it "renders smart-quoted backticks as curly quotes after punctuation and in tables" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      A note ("`Note # to entry`") follows.

      |===
      | *Reynolds number* | "`Reynolds`" is a proper noun.
      |===
    ADOC

    xml = root.to_xml
    expect(xml).to include("(“Note # to entry”)")
    expect(xml).to include("“Reynolds” is a proper noun.")
    expect(xml).not_to include("<tt>")
  end

  it "renders smart-quoted backticks around inline markup without monospace" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Write "`from stem:[63 %] to stem:[67 %]`" to express a range.
    ADOC

    xml = root.to_xml
    expect(xml).to include("Write “from ")
    expect(xml).to include("” to express a range.")
    expect(xml).not_to include("<tt>")
  end

  it "keeps a standalone bracketed ellipsis as a paragraph" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      ====
      […]
      ====
    ADOC

    expect(root.to_xml).to include("[…]")
  end

  it "applies typographic replacements inside smart-quoted backticks" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      "`the methods provide further information on...`".
    ADOC

    expect(root.to_xml).to include("on…\u200b")
  end

  it "splits an aligned paragraph from a preceding nbsp paragraph" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      ====
      &nbsp;
      [align=center]
      *Annex A* +
      (informative)
      ====
    ADOC

    xml = root.to_xml
    expect(xml).not_to include("[align=center]")
    expect(xml).to include('align="center"')
  end

  it "slugifies the unresolved term identifier in the concept error" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      term:[International Standards,International Standard].
    ADOC

    xml = root.to_xml
    expect(xml).to include(
      "not resolved via ID <tt>International-Standards</tt>",
    )
  end

  it "keeps an example style when inline markup differs from the source" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [example]
      Write "`from stem:[63 %] to stem:[67 %]`" to express a range.
    ADOC

    clause = first_clause(root)
    expect(clause.examples.size).to eq(1)
    expect(clause.examples.first.paragraphs.first.to_xml).to include("from")
  end

  it "keeps an example style when stem markup differs from the source" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      * Item.
      +
      [example]
      stem:[23456] &nbsp; &nbsp; stem:[2345] but the year 2011
    ADOC

    xml = root.to_xml
    expect(xml.scan("<example").size).to eq(1)
    expect(xml).to include("year 2011")
  end

  it "leaves a bare cross reference without display text" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      See <<target>>.

      [[target]]
      === Target
    ADOC

    xref = first_clause(root).paragraphs.first.xref.first
    expect(xref.display_text).to be_nil
  end

  it "keeps the authored display text of a namespaced internal reference" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      See <<express:action_schema.action_directive,action_directive>>.
    ADOC

    eref = first_clause(root).paragraphs.first.eref.first
    expect(eref.bibitemid).to eq("express_action_schema.action_directive")
    expect(eref.display_text.text.join).to eq("action_directive")
  end

  it "joins CJK source lines without inserting a space" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      最初の行。
      次の行。
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.text.join).to eq("最初の行。次の行。")
  end

  it "recovers header attributes declared before a comment line" do
    document = Metanorma::Document::Builder::Source.parse(<<~ADOC,
      = Example
      :title-main-en: Example title
      // parked note
      :language: en

      == Clause

      Text.
    ADOC
      format: :asciidoc, resolve_includes: false,
    )
    attributes = Metanorma::Document::Builder::Attributes.from_document(document)
    expect(attributes.attr("title-main-en")).to eq("Example title")
    expect(attributes.attr("language")).to eq("en")
  end

  it "reads a source language from a stacked unnumbered attribute list" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [%unnumbered]
      [source,java]
      ----
      int x = 1;
      ----
    ADOC

    code = first_clause(root).sourcecode_blocks.first
    expect(code.lang).to eq("java")
    expect(code.unnumbered).to eq(true)
  end

  it "reads a table attribute list with a trailing style option" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="2",options="header",%unnumbered]
      |===
      |A |B

      |1 |2
      |===
    ADOC

    table = first_clause(root).tables.first
    expect(table).not_to be_nil
    expect(table.unnumbered).to be_falsey
    expect(table.thead.tr.length).to eq(1)
  end

  it "keeps inline markup and hard line breaks in a pseudocode block" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [pseudocode]
      [%unnumbered]
      ====
      _name ::= value_ =~def~ _other_ +
      _next_
      ====
    ADOC

    figure = first_clause(root).figures.first
    xml = figure.to_xml
    expect(xml).to include("<em>name ::= value</em>")
    expect(xml).to include("<sub>def</sub>")
    expect(xml).to include("<br/>")
  end

  it "wraps two backtick spans that contain bare links in tt" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      All references to media type `application/gml+xml; profile=http://example.org/a` are replaced by `application/gml+xml; profile=http://example.org/b`.
    ADOC

    paragraph = first_clause(root).paragraphs.first
    xml = paragraph.to_xml
    expect(xml).to include(
      "<tt>application/gml+xml; profile=http://example.org/a</tt>",
    )
    expect(xml).to include(
      "<tt>application/gml+xml; profile=http://example.org/b</tt>",
    )
    expect(xml).not_to include("<link ")
  end

  it "renders a listing-styled literal block as sourcecode" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [%unnumbered]
      [listing]
      ....
      url: https://example.org/a
      ....
    ADOC

    code = first_clause(root).sourcecode_blocks.first
    expect(code).not_to be_nil
    expect(code.unnumbered).to be true
    expect(code.body.decoded_content).to include(
      "link:++https://example.org/a++[]",
    )
  end

  it "restores an exclamation mark the parser cut from a bare URL" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      See https://example.org/#!thematic] for more.
    ADOC

    paragraph = first_clause(root).paragraphs.first
    link = paragraph.link.first
    expect(link.target).to eq("https://example.org/#!thematic")
    expect(paragraph.text.join).to eq("See ] for more.")
  end

  it "leaves a bare URL with a placeholder port as plain text" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      See http://hostname:port/path?service=WPS&request=GetCapabilities now.
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.to_xml).not_to include("<link ")
    expect(paragraph.text.join).to include(
      "http://hostname:port/path?service=WPS&request=GetCapabilities",
    )
  end

  it "wraps a bare link between emphasis delimiters in strong" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Refer to *https://example.org/spec*
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.to_xml).to include(
      "<strong><link target=\"https://example.org/spec\"/></strong>",
    )
  end

  it "keeps displaystyle on the math element without an mstyle wrapper" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [stem]
      ++++
      mu: X -> Y
      ++++
    ADOC

    formula = first_clause(root).formulas.first
    expect(formula.to_xml).to include(%(displaystyle="true"))
    expect(formula.to_xml).not_to include("<mstyle")
  end

  it "reads positional image width and height and keeps the block title" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[fig1]]
      .Diagram
      image::diagram.png["",743,419]
    ADOC

    figure = first_clause(root).figures.first
    expect(figure.width).to eq("743")
    expect(figure.height).to eq("419")
    expect(Array(figure.name).first.text.join).to eq("Diagram")
    expect(figure.image.alt).to eq("")
    expect(figure.image.width).to eq("743")
    expect(figure.image.height).to eq("419")
  end

  it "wraps a smart-quoted span between italic delimiters in em" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      _The identifier is "`process`"._
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.to_xml).to include(
      "<em>The identifier is “process”.</em>",
    )
  end

  it "nests a list in the preceding definition and continues the list" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      *I.GEN*::: Display resolution.

      * PC/TV: screen.
      * Mobile: screen.

      *I.11*::: Audio coding.
    ADOC

    xml = first_clause(root).to_xml
    expect(xml).to match(
      %r{<dd[^>]*>.*<ul[^>]*>.*PC/TV: screen\..*</ul>.*</dd>.*I\.11}m,
    )
  end

  it "keeps brackets inside an inline footnote with an escaped bracket" do
    root = build_source(<<~'ADOC')
      = Example

      == Clause

      Text footnote:[See [ISO 1\]. Next.] after.
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.to_xml).to include("See [ISO 1]. Next.")
    expect(paragraph.text.join).to eq("Text after.")
  end

  it "substitutes footnote macros in a listing with macros subs" do
    root = build_source(<<~'ADOC')
      = Example

      == Clause

      [%unnumbered]
      [subs="macros"]
      ----
      schema footnote:[See [ISO 1\]. Next.]:
      value = 1
      ----
    ADOC

    code = first_clause(root).sourcecode_blocks.first
    xml = code.to_xml
    expect(xml).to include("<fn ")
    expect(xml).to include("See [ISO 1]. Next.")
    expect(code.body.decoded_content).to include("value = 1")
  end

  it "applies the document xrefstyle to cross references" do
    root = build_source(<<~ADOC)
      = Example
      :xrefstyle: short

      == Clause

      See <<target>>.

      [[target]]
      == Target
    ADOC

    xref = first_clause(root).paragraphs.first.xref.first
    expect(xref.style).to eq("short")
  end

  it "restores escaped brackets in an inline stem" do
    root = build_source(<<~'ADOC')
      = Example

      == Clause

      The set stem:[< f,[a\],b >] is finite.
    ADOC

    xml = first_clause(root).paragraphs.first.to_xml
    expect(xml).to include("[a],b")
    expect(xml).to include("is finite.")
  end

  it "keeps spaced underscores literal and parses emphasis inside a role span" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [%unnumbered]
      |===
      | _ = _   prec(4) | Boolean values
      | *static domain* [smallcap]#_Boolean_# | Boolean
      |===
    ADOC

    xml = first_clause(root).tables.first.to_xml
    expect(xml).to include("_ = _")
    expect(xml).to match(
      %r{<smallcap>\s*<em>Boolean</em>\s*</smallcap>},
    )
  end

  it "flattens a single subfigure keeping both captions" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[figure_8]]
      .Example of a graphical symbol
      ====
      [[figure_8a]]
      .IEC 60417-5012
      image::fig8.jpg[]
      ====
    ADOC

    figure = first_clause(root).figures.first
    names = ["Example of a graphical symbol", "IEC 60417-5012"]
    expect(figure.anchor).to eq("figure_8")
    expect(Array(figure.name).map { |name| name.text.join }).to eq(names)
    expect(Array(figure.figure)).to be_empty
    expect(figure.image).not_to be_nil

    reparsed = Metanorma::Document::Components::AncillaryBlocks::FigureBlock
      .from_xml(figure.to_xml)
    expect(Array(reparsed.name).map { |name| name.text.join }).to eq(names)
  end

  it "attaches a source citation to the preceding paragraph" do
    builder_class = Class.new(Metanorma::Document::Builder) do
      def source_host(previous)
        return previous if previous.is_a?(
          Metanorma::Document::Components::Tables::TableBlock,
        ) || previous.is_a?(
          Metanorma::Document::Components::Paragraphs::ParagraphBlock,
        )

        nil
      end
    end
    document = Metanorma::Document::Builder::Source.parse(<<~ADOC, format: :asciidoc, resolve_includes: false)
      = Example

      == Clause

      Some text.

      [.source]
      <<ISO19107>>
    ADOC

    root = builder_class.new(Metanorma::Standoc::Document::Root)
      .build(document)
    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.sources.length).to eq(1)
    expect(paragraph.to_xml).to match(%r{<p[^>]*>.*<source[^>]*>.*ISO19107}m)
  end
end
