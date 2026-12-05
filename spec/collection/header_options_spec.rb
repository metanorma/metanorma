# frozen_string_literal: true

require_relative "../spec_helper"
require "fileutils"
require "tmpdir"

# A collection member is compiled from its XML, which carries no AsciiDoc
# header. The document attributes that configure its output travel with the
# member, as they do in a standalone compile (metanorma#803).
RSpec.describe "collection member header options" do
  let(:override_css) do
    ".Note, .note, .example { background-color: transparent; }"
  end

  # Writes the member (document.adoc and the stylesheet its header names)
  # into docs_dir and the collection manifest into collection_dir, renders
  # the collection from a directory that holds neither, and returns the
  # member's HTML.
  def member_html(docs_dir, collection_dir)
    FileUtils.mkdir_p([docs_dir, collection_dir])
    File.write(File.join(docs_dir, "blank.css"), "#{override_css}\n")
    File.write(File.join(docs_dir, "document.adoc"), <<~ADOC)
      = Probe document
      :docnumber: 99999
      :doctype: international-standard
      :docstage: 50
      :language: en
      :mn-document-class: iso
      :mn-output-extensions: xml,html
      :htmlstylesheet-override: blank.css
      :novalid:

      == Scope

      Text.
    ADOC
    File.write(File.join(collection_dir, "collection.yml"), <<~YAML)
      directives:
        - documents-inline
      bibdata:
        title:
          - language: en
            content: Probe
        type: collection
        docid:
          type: iso
          id: 99999
      manifest:
        level: collection
        title: ISO Collection
        docref:
          - level: document
            title: Document
            docref:
              - fileref: #{File.join(docs_dir, 'document.adoc')}
            identifier: probe
    YAML
    out = File.join(collection_dir, "site")
    elsewhere = File.join(collection_dir, "elsewhere")
    FileUtils.mkdir_p(elsewhere)
    Dir.chdir(elsewhere) do
      Metanorma::Collection.parse(File.join(collection_dir, "collection.yml"))
        .render(format: %i[xml html], output_folder: out,
               compile: { install_fonts: false })
    end
    Dir[File.join(out, "**", "document.html")].first
      .then { |html| File.read(html, encoding: "utf-8") }
  end

  it "applies the member's htmlstylesheet-override to its HTML" do
    Dir.mktmpdir do |tmp|
      expect(member_html(tmp, tmp)).to include(override_css)
    end
  end

  it "resolves the member's file options against the member's directory" do
    Dir.mktmpdir do |tmp|
      expect(member_html(File.join(tmp, "docs"), tmp)).to include(override_css)
    end
  end

  describe ".header_options" do
    def header_options_of(header)
      Dir.mktmpdir do |tmp|
        adoc = File.join(tmp, "document.adoc")
        File.write(adoc, "= Probe document\n#{header}")
        Metanorma::Collection::FileLookup.header_options(adoc)
      end
    end

    it "anchors the header's file options at the document's directory" do
      options = header_options_of(<<~HEADER)
        :htmlstylesheet-override: blank.css
        :i18nyaml: i18n.yaml
        :scripts-override: scripts/index.html
        :toclevels: 3
      HEADER
      dir = File.dirname(options[:i18nyaml])
      expect(options).to include(htmlstylesheet_override: "#{dir}/blank.css",
                                 scripts_override: "scripts/index.html",
                                 toclevels: "3")
    end

    it "leaves section splitting and asset location to the collection" do
      options = header_options_of(":sectionsplit: true\n:base-asset-path: assets\n")
      expect(options.keys).not_to include(:sectionsplit, :baseassetpath)
    end

    it "has none for a file that is no adoc" do
      options = Metanorma::Collection::FileLookup
        .header_options("/none/document.xml")
      expect(options).to be_nil
    end
  end
end
