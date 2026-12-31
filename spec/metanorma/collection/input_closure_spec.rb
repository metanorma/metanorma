# frozen_string_literal: true

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations

require "spec_helper"
require "fileutils"
require "tmpdir"

# The complete input closure of a document (metanorma#2140): sources,
# resolved include/embed/glob closure, update registers, referenced local
# assets, compile options and toolchain versions, as one content digest.
RSpec.describe Metanorma::Collection::InputClosure do
  let(:dir) { File.realpath(Dir.mktmpdir("input-closure")) }

  after { FileUtils.rm_rf(dir) }

  def put(name, text)
    path = File.join(dir, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
    path
  end

  # Explicit toolchain / disabled lockfile keep digest assertions independent
  # of the gems running the spec.
  def closure(source = "doc.adoc", **opts)
    options = { root: dir, lockfile: false, toolchain: {}, **opts }
    described_class.new(File.join(dir, source), **options)
  end

  it "follows literal includes transitively and digests their content" do
    put("doc.adoc", "= Doc\n\ninclude::parts/a.adoc[]\n")
    put("parts/a.adoc", "a\n\ninclude::b.adoc[]\n")
    b = put("parts/b.adoc", "b\n")
    subject = closure

    expect(subject.files).to include(
      File.join(dir, "doc.adoc"),
      File.join(dir, "parts/a.adoc"),
      File.join(dir, "parts/b.adoc"),
    )
    expect(subject).to be_complete
    before = subject.digest
    expect(before).to match(/\A[0-9a-f]{16}\z/)
    expect(closure.digest).to eq(before)
    File.write(b, "b changed\n")
    expect(closure.digest).not_to eq(before)
  end

  it "resolves include targets built from a document attribute" do
    put("doc.adoc",
        "= Doc\n:partsdir: parts\n\ninclude::{partsdir}/one.adoc[]\n")
    put("parts/one.adoc", "one\n")
    subject = closure

    expect(subject.files).to include(File.join(dir, "parts/one.adoc"))
    expect(subject).to be_complete
  end

  it "follows embed targets and their includes" do
    put("doc.adoc", "= Doc\n\nembed::embedded/part.adoc[]\n")
    put("embedded/part.adoc", "= Part\n\ninclude::nested.adoc[]\n")
    put("embedded/nested.adoc", "nested\n")
    subject = closure

    expect(subject.files).to include(
      File.join(dir, "embedded/part.adoc"),
      File.join(dir, "embedded/nested.adoc"),
    )
  end

  it "expands glob includes and detects new matches" do
    put("doc.adoc", "= Doc\n\ninclude::parts/*.adoc[]\n")
    put("parts/a.adoc", "a\n")
    put("parts/b.adoc", "b\n")
    subject = closure

    expect(subject.files).to include(
      File.join(dir, "parts/a.adoc"),
      File.join(dir, "parts/b.adoc"),
    )
    before = subject.digest
    put("parts/c.adoc", "c\n")
    expect(closure.digest).not_to eq(before)
  end

  it "follows update-records registers named by attribute and block" do
    put("doc.adoc", "= Doc\n:update-records: units/doc.yaml\n\n" \
                    "include::units/u1/en.adoc[]\n")
    put("units/u1/en.adoc", "[#U1,update-unit=U1," \
                            "update-records=\"units/u1/updates.yaml\"]\n")
    register = put("units/u1/updates.yaml", "U1: []\n")
    put("units/doc.yaml", "{}\n")
    subject = closure

    expect(subject.files).to include(
      File.join(dir, "units/doc.yaml"),
      File.join(dir, "units/u1/updates.yaml"),
    )
    before = subject.digest
    File.write(register, "U1: [{}]\n")
    expect(closure.digest).not_to eq(before)
  end

  it "reports unresolved attribute-built references" do
    other = put("doc.adoc", "= Doc\n:update-records: {regs}/x.yaml\n")
    subject = closure

    expect(subject).not_to be_complete
    expect(subject.unresolved).to eq([
      { directive: "update_records", target: "{regs}/x.yaml", source: other },
    ])
    expect(subject.digest).to match(/\A[0-9a-f]{16}\z/)
  end

  it "follows referenced local assets, honouring imagesdir" do
    put("doc.adoc", "= Doc\n:imagesdir: images\n\n" \
                    "image::fig.png[Figure]\n\n" \
                    "Inline image:icon.svg[Icon] and video::clip.mp4[Clip].\n")
    fig = put("images/fig.png", "png")
    put("images/icon.svg", "svg")
    put("images/clip.mp4", "mp4")
    subject = closure

    expect(subject.files).to include(
      fig,
      File.join(dir, "images/icon.svg"),
      File.join(dir, "images/clip.mp4"),
    )
    before = subject.digest
    File.write(fig, "png changed")
    expect(closure.digest).not_to eq(before)
  end

  it "records missing targets and notices them when they appear" do
    put("doc.adoc", "= Doc\n\ninclude::later.adoc[]\n")
    subject = closure

    expect(subject.files).to include(File.join(dir, "later.adoc"))
    before = subject.digest
    put("later.adoc", "later\n")
    expect(closure.digest).not_to eq(before)
  end

  it "includes the AsciiDoc sibling of an XML member" do
    put("doc.xml", "<doc/>")
    adoc = put("doc.adoc", "= Doc\n\nText.\n")
    subject = closure("doc.xml")

    expect(subject.files).to include(File.join(dir, "doc.xml"), adoc)
    before = subject.digest
    File.write(adoc, "= Doc\n\nChanged.\n")
    expect(closure("doc.xml").digest).not_to eq(before)
  end

  it "changes the digest with compile options and toolchain versions" do
    put("doc.adoc", "= Doc\n\nText.\n")
    plain = closure(compile_options: { novalid: false })
    novalid = closure(compile_options: { novalid: true })

    expect(plain.digest).not_to eq(novalid.digest)
    one = closure(toolchain: { "metanorma" => "1.0" })
    two = closure(toolchain: { "metanorma" => "2.0" })
    expect(one.digest).not_to eq(two.digest)
  end

  it "watches the Gemfile.lock it digests" do
    put("doc.adoc", "= Doc\n\nText.\n")
    lock = put("Gemfile.lock", "GEM\n")
    options = { root: dir, lockfile: lock, toolchain: nil }
    path = File.join(dir, "doc.adoc")
    subject = described_class.new(path, **options)

    expect(subject.watched_files).to include(lock)
    before = subject.digest
    File.write(lock, "GEM\n  specs:\n")
    expect(described_class.new(path, **options).digest).not_to eq(before)
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleExpectations
