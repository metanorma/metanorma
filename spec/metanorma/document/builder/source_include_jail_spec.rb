# frozen_string_literal: true

require_relative "../../../spec_helper"
require "fileutils"
require "tmpdir"

# base_dir is the include jail root; the document's own directory anchors
# its relative include targets (the legacy compile prefixing rule). A
# wider jail root must not re-root the document's includes. When base_dir
# sits inside a project checkout, that project root is the trust root, so
# includes above the document directory but inside the checkout resolve;
# targets outside the trust root stay unresolved.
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

  # The document directory is the compile's base_dir; includes it reaches
  # from its project's shared templates (../../templates/...) lie inside
  # the project root (the checkout root holding .git), which is the
  # include trust root. Targets outside the project root stay unresolved.
  it "trusts the project root for includes above the document directory" do
    Dir.mktmpdir("project-root") do |project|
      FileUtils.mkdir_p(File.join(project, ".git"))
      doc_dir = File.join(project, "documents", "iso-10303-43")
      template_dir = File.join(project, "templates", "resources")
      FileUtils.mkdir_p([doc_dir, template_dir])
      File.write(File.join(template_dir, "annex.adoc"), "Template content.\n")
      docfile = File.join(doc_dir, "document.adoc")
      source = "= Example\n\n== Scope\n\n" \
               "include::../../templates/resources/annex.adoc[]\n"

      out = process(source, docfile, doc_dir)

      expect(out).to include("Template content.")
      expect(out).not_to include("Unresolved directive")
    end
  end

  it "leaves an include escaping the project root unresolved" do
    Dir.mktmpdir("project-root") do |parent|
      project = File.join(parent, "project")
      FileUtils.mkdir_p(File.join(project, ".git"))
      doc_dir = File.join(project, "documents", "iso-10303-43")
      FileUtils.mkdir_p(doc_dir)
      File.write(File.join(parent, "outside.adoc"), "Outside content.\n")
      docfile = File.join(doc_dir, "document.adoc")
      source = "= Example\n\n== Scope\n\ninclude::../../../outside.adoc[]\n"

      out = process(source, docfile, doc_dir)

      expect(out).to include("Unresolved directive")
      expect(out).not_to include("Outside content.")
    end
  end

  it "leaves a nested include escaping the project root unresolved" do
    Dir.mktmpdir("project-root") do |parent|
      project = File.join(parent, "project")
      FileUtils.mkdir_p(File.join(project, ".git"))
      doc_dir = File.join(project, "documents", "iso-10303-43")
      template_dir = File.join(project, "templates", "resources")
      FileUtils.mkdir_p([doc_dir, template_dir])
      File.write(File.join(parent, "outside.adoc"), "Outside content.\n")
      File.write(File.join(template_dir, "annex.adoc"),
                 "include::../../../outside.adoc[]\n")
      docfile = File.join(doc_dir, "document.adoc")
      source = "= Example\n\n== Scope\n\n" \
               "include::../../templates/resources/annex.adoc[]\n"

      out = process(source, docfile, doc_dir)

      expect(out).to include("Unresolved directive")
      expect(out).not_to include("Outside content.")
    end
  end

  it "keeps an explicit base_dir wider than the project root as the trust root" do
    Dir.mktmpdir("collection") do |collection|
      project = File.join(collection, "member", "project")
      FileUtils.mkdir_p(File.join(project, ".git"))
      doc_dir = File.join(project, "docs")
      FileUtils.mkdir_p(doc_dir)
      File.write(File.join(collection, "shared.adoc"), "Shared content.\n")
      docfile = File.join(doc_dir, "main.adoc")
      source = "= Example\n\n== Scope\n\ninclude::../../../shared.adoc[]\n"

      out = process(source, docfile, collection)

      expect(out).to include("Shared content.")
      expect(out).not_to include("Unresolved directive")
    end
  end
end
