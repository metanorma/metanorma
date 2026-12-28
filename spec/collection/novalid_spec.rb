# frozen_string_literal: true

require_relative "../spec_helper"
require "fileutils"
require "tmpdir"

# `Collection.parse(..., novalid: true)` carries the no-validation request
# into the manifest's AsciiDoc-to-XML precompile, the stage that runs the
# flavour validator before any render options exist.
RSpec.describe "collection novalid option" do
  MEMBER_ADOC = <<~ADOC
    = Generic document
    :docnumber: 99001
    :edition: 1
    :revdate: 2024-01-01
    :copyright-year: 2024
    :language: en
    :doctype: standard
    :mn-document-class: generic
    :mn-output-extensions: xml

    == Clause 1

    See <<NOPE>>.
  ADOC

  COLLECTION_YML = <<~YAML
    directives:
      - documents-inline
    bibdata:
      title:
        type: title-main
        language: en
        content: Novalid collection
      type: collection
      docid:
        type: iso
        id: ISO 99001 (all parts)
      copyright:
        owner:
          name: Toy Standards Organization
          abbreviation: TSO
        from: "2024"
    manifest:
      level: collection
      title: Novalid collection
      manifest:
        - level: subcollection
          title: Members
          docref:
            - fileref: member/doc.adoc
              identifier: ISO 99001-1:2024
  YAML

  def write_collection(dir)
    coll = File.join(dir, "collection")
    FileUtils.mkdir_p(File.join(coll, "member"))
    File.write(File.join(coll, "member", "doc.adoc"), MEMBER_ADOC)
    File.write(File.join(coll, "collection.yml"), COLLECTION_YML)
    File.join(coll, "collection.yml")
  end

  it "skips member validation when novalid is passed to parse" do
    Dir.mktmpdir do |tmp|
      manifest = write_collection(tmp)
      expect { Metanorma::Collection.parse(manifest, novalid: true) }
        .not_to raise_error
    end
  end

  it "runs member validation by default" do
    Dir.mktmpdir do |tmp|
      manifest = write_collection(tmp)
      expect { Metanorma::Collection.parse(manifest) }
        .to raise_error(SystemExit)
    end
  end
end
