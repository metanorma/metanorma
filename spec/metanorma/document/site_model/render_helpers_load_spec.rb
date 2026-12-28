# frozen_string_literal: true

require "spec_helper"
require "open3"

# metanorma/metanorma#2062: a process that loads metanorma/document only
# (the metanorma-document CLI entry path) must still have Metanorma::Utils
# when the site render helpers escape HTML through it. The document
# sub-tree must bring Utils in itself instead of relying on the full
# metanorma entry having been loaded.
RSpec.describe "Metanorma::Document standalone load" do
  def document_only(program)
    lib = File.expand_path("../../../../lib", __dir__)
    script = <<~RUBY
      require "metanorma/document"
      #{program}
    RUBY
    Open3.capture3({ "RUBYOPT" => nil }, Gem.ruby, "-rbundler/setup",
                   "-I", lib, "-e", script)
  end

  def run_document_only(program)
    stdout, stderr, status = document_only(program)
    expect(status).to be_success, "#{stdout}\n#{stderr}"
    stdout
  end

  let(:fallback_program) do
    <<~'RUBY'
      collection = Metanorma::Document::Collection
      site_model = Metanorma::Document::SiteModel
      node = collection::InformationNode.new(
        id: "doc-1",
        kind: "document",
        title: "A & B <c>",
        identity: collection::Identity.new(
          canonical: "urn:demo:doc-1",
          content_hash: "sha256:doc-1",
        ),
        payload: collection::PayloadReference.new(
          family: "metanorma-document", ref: "doc-1.adoc",
        ),
      )
      graph = collection::Graph.new(nodes: [node])
      view = collection::View.new(
        name: "documents",
        query: collection::NodeQuery.new(kind: "document"),
      )
      layout = collection::OutputLayout.new(
        name: "pages", strategy: "one-entry-per-file",
        path_template: "{slug}.html",
      )
      model = site_model.build(
        graph: graph, view: view, layout: layout, content_fallback: true,
      )
      entry = model.view_entries.find { |candidate| candidate.id == "doc-1" }
      print entry.content.html
    RUBY
  end

  it "defines Metanorma::Utils from the document load path" do
    expect(run_document_only("print defined?(Metanorma::Utils)"))
      .to eq("constant")
  end

  it "escapes a payload fallback when no payload is supplied" do
    output = run_document_only(fallback_program)
    expect(output).to include('data-entry-kind="document"')
    expect(output).to include("<h1>A &amp; B &lt;c&gt;</h1>")
  end

  it "decodes entity-escaped headings through the render helpers" do
    output = run_document_only(<<~'RUBY')
      headings = Metanorma::Document::SiteModel::RenderHelpers
        .headings_from_html('<h2 id="scope">A &amp; B</h2>')
      print headings.map(&:text).join("|")
    RUBY
    expect(output).to eq("A & B")
  end
end
