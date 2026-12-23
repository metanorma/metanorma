# frozen_string_literal: true

require_relative "../spec_helper"
require "tmpdir"

# The collection takes docid prefixes and document info from its metadata
# converter, not from the legacy IsoDoc::HtmlConvert. The expected values
# below are what the legacy converter (html_engine: :isodoc) produced for
# the same input before the switch.
RSpec.describe "Metanorma::Collection docid prefix and document info" do # rubocop:disable RSpec/DescribeClass
  let(:fixtures) { File.expand_path("../fixtures/collection", __dir__) }
  let(:collection_conv) do
    xml = Nokogiri::XML(File.read(File.join(fixtures, "collection1.xml")))
    Metanorma::Collection::Util.isodoc_create(:standoc, "en", "Latn", xml)
  end

  def member_xml(type, ident)
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" flavor="standoc">
        <bibdata type="standard">
          <title language="en">Member</title>
          <docidentifier type="#{type}" primary="true">#{ident}</docidentifier>
        </bibdata>
        <sections/>
      </metanorma>
    XML
  end

  def manifest_in(dir)
    compile = instance_double(Metanorma::Compile, load_flavor: nil)
    collection = instance_double(Metanorma::Collection, compile: compile,
                                                        flavor: :standoc)
    manifest = Metanorma::Collection::Manifest.allocate
    { collection: collection, dir: dir, lang: "en",
      script: "Latn" }.each do |name, value|
      manifest.instance_variable_set(:"@#{name}", value)
    end
    manifest
  end

  def member_keys(members)
    Dir.mktmpdir do |dir|
      members.each do |file, (type, ident)|
        File.write(File.join(dir, file), member_xml(type, ident))
      end
      manifest = manifest_in(dir)
      members.keys.map { |f| manifest.send(:retrieve_id_from_doc, f) }
    end
  end

  it "keys a two-document collection's members by the same docids" do
    keys = member_keys("a.xml" => ["IETF", "RFC 8341"],
                       "b.xml" => ["ISO", "ISO&#xa0;17301-1:2016"])
    expect(keys).to eq(["IETF RFC 8341", "ISO 17301-1:2016"])
  end

  it "reads the same document info from the collection manifest" do
    expect(collection_conv.meta.get
      .slice(:doctitle, :docnumber, :edition, :issueddate))
      .to eq(doctitle: "ISO Collection 1", docnumber: "ISO 12345",
             edition: "1", issueddate: "2020")
  end

  it "fills the collection cover template from that info" do
    expect(collection_conv
      .populate_template("{{ doctitle }}|{{ docnumber }}"))
      .to eq("ISO Collection 1|ISO 12345")
  end

  # Renderer#isodoc_builder renders prefatory-content and final-content
  # through the converter's #parse. The expected markup is what the legacy
  # converter produced for the same nodes.
  describe "prefatory and final content" do
    def build(content)
      renderer = Metanorma::Collection::Renderer.allocate
      renderer.instance_variable_set(:@isodoc, collection_conv)
      node = Nokogiri::XML(<<~XML).root
        <prefatory-content xmlns="https://www.metanorma.org/ns/standoc">#{content}</prefatory-content>
      XML
      renderer.send(:isodoc_builder, node)
    end

    let(:sourcecode) do
      <<~XML
        <sourcecode id="s1"><fmt-sourcecode>puts 1
        puts 2</fmt-sourcecode></sourcecode>
      XML
    end
    let(:figure) do
      <<~XML
        <figure id="f1"><image src="spec/assets/rice_image1.png"
          mimetype="image/png" height="auto" width="auto"/></figure>
      XML
    end

    it "keeps a sourcecode block's whitespace in a <pre>" do
      expect(build(sourcecode)).to include(
        '<figure id="s1" class="sourcecode" spellcheck="false" ' \
        'translation="no"><pre>puts 1<br>puts 2</pre></figure>',
      )
    end

    it "wraps a figure's image in a <picture>" do
      expect(build(figure)).to include(
        '<figure id="f1" class="figure"><picture>' \
        '<img src="spec/assets/rice_image1.png" height="auto" ' \
        'width="auto"></picture></figure>',
      )
    end
  end
end
