# frozen_string_literal: true

require_relative "../../spec_helper"
require "base64"
require "fileutils"
require "tmpdir"

RSpec.describe "Metanorma::Document::Builder inline images" do
  def build_source(source, filename)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(
      document, filename: filename,
    )
    Metanorma::Document::Builder.build(document, node: node)
  end

  it "resolves an inline image through imagesdir and inlines its data URI" do
    Dir.mktmpdir do |dir|
      images = File.join(dir, "images")
      FileUtils.mkdir_p(images)
      gif = "GIF89a"
      File.binwrite(File.join(images, "dot_file.gif"), gif)
      source = <<~ADOC
        = Example
        :data-uri-image:
        :imagesdir: #{images}

        == Clause

        [[target]]
        Target.

        See <<target,image:dot_file.gif[]>>.
      ADOC

      xml = build_source(source, File.join(dir, "document.adoc")).to_xml

      expect(xml).to include(
        'src="data:image/gif;base64,' \
        "#{Base64.strict_encode64(gif)}\"",
      )
      expect(xml).to include('mimetype="image/gif"')
      expect(xml).to include(%(filename="#{images}/dot_file.gif"))
    end
  end

  it "keeps a relative inline image path when data URI inlining is off" do
    Dir.mktmpdir do |dir|
      images = File.join(dir, "images")
      FileUtils.mkdir_p(images)
      File.binwrite(File.join(images, "dot_file.gif"), "GIF89a")
      source = <<~ADOC
        = Example
        :data-uri-image: false
        :imagesdir: #{images}

        == Clause

        [[target]]
        Target.

        See <<target,image:dot_file.gif[]>>.
      ADOC

      xml = build_source(source, File.join(dir, "document.adoc")).to_xml

      expect(xml).to include(%(src="#{images}/dot_file.gif"))
      expect(xml).not_to include("data:image/gif")
    end
  end
end
