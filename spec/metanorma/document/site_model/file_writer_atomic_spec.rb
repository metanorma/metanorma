# frozen_string_literal: true

require_relative "../../../spec_helper"
require "tmpdir"

RSpec.describe "Metanorma::Document::SiteModel::FileWriter atomic writes" do
  let(:dir) { Dir.mktmpdir("file-writer") }

  after { FileUtils.remove_entry(dir) }

  def emitted(path, content)
    Metanorma::Document::SiteModel::EmittedFile.new(
      path: path, content: content, media_type: "text/plain",
    )
  end

  it "writes through a temporary file in the target directory and leaves no temp file" do
    writer = Metanorma::Document::SiteModel::FileWriter
    target = File.join(dir, "assets", "site.css")
    writer.write_file(emitted("assets/site.css", "body {}"), dir)
    writer.write_file(emitted("assets/site.css", "body { color: red; }"), dir)

    expect(File.binread(target)).to eq("body { color: red; }")
    expect(Dir.children(File.dirname(target))).to eq(["site.css"])
  end

  it "keeps the path safety checks" do
    writer = Metanorma::Document::SiteModel::FileWriter

    expect do
      writer.write_file(emitted("../escape.txt", "x"), dir)
    end.to raise_error(ArgumentError, /unsafe emitted path/)
    expect { writer.write_file(emitted("/abs.txt", "x"), dir) }
      .to raise_error(ArgumentError, /unsafe emitted path/)
    expect(Dir.children(dir)).to be_empty
  end

  it "does not tear a file under concurrent writers" do
    writer = Metanorma::Document::SiteModel::FileWriter
    path = "shared/global.json"
    target = File.join(dir, path)
    payloads = 4.times.map do |index|
      ("#{index}:" * 32_768).b
    end
    writer.write_file(emitted(path, payloads.first), dir)
    threads = payloads.map do |payload|
      Thread.new do
        4.times { writer.write_file(emitted(path, payload), dir) }
      end
    end
    threads.each(&:join)

    expect(payloads).to include(File.binread(target))
    expect(Dir.children(File.dirname(target))).to eq(["global.json"])
  end
end
