# frozen_string_literal: true

require_relative "../../../spec_helper"
require "fileutils"
require "tmpdir"

# base_dir is the include jail root; the document's own directory anchors
# its relative include targets (the legacy compile prefixing rule). A
# wider jail root must not re-root the document's includes.
RSpec.describe "Metanorma::Input::Document include jail" do
  def process(source, docfile, base_dir)
    Metanorma::Input::Document.new.process(
      source, docfile, :standoc,
      base_dir: base_dir, novalid: true,
    )
  end

  it "resolves document-relative includes inside a wider base_dir jail" do
    Dir.mktmpdir("include-jail") do |root|
      doc_dir = File.join(root, "docs")
      FileUtils.mkdir_p(doc_dir)
      File.write(File.join(doc_dir, "part.adoc"), "Included paragraph.\n")
      docfile = File.join(doc_dir, "main.adoc")
      source = "= Example\n\n== Scope\n\ninclude::part.adoc[]\n"

      out = process(source, docfile, root)

      expect(out).to include("Included paragraph.")
      expect(out).not_to include("Unresolved directive")
    end
  end

  it "keeps the base_dir jail: an include escaping it is left unresolved" do
    Dir.mktmpdir("include-jail") do |root|
      jail = File.join(root, "jail")
      doc_dir = File.join(jail, "docs")
      FileUtils.mkdir_p(doc_dir)
      File.write(File.join(root, "outside.adoc"), "Outside content.\n")
      docfile = File.join(doc_dir, "main.adoc")
      source = "= Example\n\n== Scope\n\ninclude::../../outside.adoc[]\n"

      out = process(source, docfile, jail)

      expect(out).to include("Unresolved directive")
      expect(out).not_to include("Outside content.")
    end
  end
end
