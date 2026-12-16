# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

RSpec.describe Metanorma::Document::Site::StreamBuilder do
  let(:directory) { File.expand_path("../../../fixtures/site", __dir__) }
  let(:input) { File.join(directory, "collection.xml") }
  let(:loader) { Metanorma::Document::Site::CollectionLoader }
  let(:out) { Dir.mktmpdir("site") }

  around do |example|
    epoch = ENV.fetch("SOURCE_DATE_EPOCH", nil)
    ENV["SOURCE_DATE_EPOCH"] = "0"
    example.run
  ensure
    ENV["SOURCE_DATE_EPOCH"] = epoch
  end

  after { FileUtils.remove_entry(out) }

  def options(folder, jobs: 1)
    Metanorma::Document::CLI::ToSiteOptions.new(input: input, output: folder,
                                                jobs: jobs)
  end

  def files(folder)
    Dir.glob("**/*", base: folder).select { |f| File.file?(File.join(folder, f)) }
      .sort.to_h { |f| [f, File.binread(File.join(folder, f))] }
  end

  it "writes the pages and report the all-in-memory builder writes" do
    whole = File.join(out, "whole")
    source = loader.load(options(whole))
    Metanorma::Document::Site::Builder
      .new(source.collection, documents: source.documents,
                              directories: source.directories,
                              files: source.files, title: source.title,
                              root: source.root)
      .build(whole)
    loader.build(options(File.join(out, "streamed"), jobs: 2))

    expect(files(File.join(out, "streamed"))).to eq(files(whole))
  end

  it "parses each member once" do
    seen = File.join(out, "seen")
    allow(loader).to receive(:parse).and_wrap_original do |parse, *args|
      File.write(seen, "#{args.first}\n", mode: "a")
      parse.call(*args)
    end
    loader.build(options(File.join(out, "site")))

    expect(File.readlines(seen).size).to eq(2)
  end

  it "still builds when a parsed model cannot be saved for lack of disk" do
    loader.build(options(File.join(out, "normal")))
    allow(File).to receive(:binwrite).and_wrap_original do |write, path, *rest|
      next write.call(path, *rest) unless path.include?("to-site-models")

      write.call(path, "half a model")
      raise Errno::ENOSPC
    end
    loader.build(options(File.join(out, "full")))

    expect(files(File.join(out, "full"))).to eq(files(File.join(out, "normal")))
  end

  it "parses no member in the process that holds the index" do
    skip "needs fork" unless described_class.fork?
    allow(loader).to receive(:parse).and_call_original

    expect(loader.build(options(out)).pages).to eq(19)
    expect(loader).not_to have_received(:parse)
  end

  it "raises what reading a member raised, leaving no output folder" do
    allow(loader).to receive(:parse).and_raise(ArgumentError, "bad member")
    folder = File.join(out, "site")

    expect { loader.build(options(folder)) }
      .to raise_error(ArgumentError, "bad member")
    expect(File.exist?(folder)).to be(false)
  end

  it "stops at the first member that fails" do
    seen = File.join(out, "seen")
    allow(loader).to receive(:parse) do |file, _flavor|
      File.write(seen, "#{file}\n", mode: "a")
      raise ArgumentError, "bad member"
    end

    expect { loader.build(options(File.join(out, "site"))) }
      .to raise_error(ArgumentError)
    expect(File.readlines(seen).size).to eq(1)
  end

  it "names the member whose process was lost" do
    skip "needs fork" unless described_class.fork?
    allow(loader).to receive(:parse) { exit!(1) }

    expect { loader.build(options(File.join(out, "site"))) }
      .to raise_error(/process reading lantern-\w+ ended without a result/)
  end

  it "leaves the caller's other child processes to the caller" do
    skip "needs fork" unless described_class.fork?
    other = spawn("exit 3")
    loader.build(options(out, jobs: 2))

    expect(Process.wait2(other).last.exitstatus).to eq(3)
  end
end
