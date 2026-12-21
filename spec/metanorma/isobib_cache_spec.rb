require "spec_helper"
require "relaton/iso"
require "relaton/bib"
require "fileutils"
require "tmpdir"
require "relaton/ietf"

IETF_123_SHORT = <<~XML.freeze
  <bibitem type="standard" id="IETF123">
    <title language="en" script="Latn">Rubber latex -- Sampling</title>
    <docidentifier type="IETF">RFC 123</docidentifier>
    <contributor>    <role type="publisher"/>    <organization>      <name>International Organization for Standardization</name>      <abbreviation>ISO</abbreviation>      <uri>www.iso.org</uri>    </organization>  </contributor>
    <status><stage>Published</stage></status>
  </bibitem>
XML

ISO_123_SHORT = <<~XML.freeze
  <bibitem type="standard" id="ISO123">
    <title language="en" script="Latn">Rubber latex -- Sampling</title>
    <docidentifier type="ISO">ISO 123</docidentifier>
    <contributor>    <role type="publisher"/>    <organization>      <name>International Organization for Standardization</name>      <abbreviation>ISO</abbreviation>      <uri>www.iso.org</uri>    </organization>  </contributor>
    <status><stage>Published</stage></status>
  </bibitem>
XML

ISO_124_SHORT = <<~XML.freeze
  <bibitem type="standard" id="ISO124">
    <fetched>#{Date.today}</fetched>
    <title language="en" script="Latn">Latex, rubber -- Determination of total solids content</title>
    <docidentifier type="ISO">ISO 124</docidentifier>
    <contributor>    <role type="publisher"/>    <organization>      <name>International Organization for Standardization</name>      <abbreviation>ISO</abbreviation>      <uri>www.iso.org</uri>    </organization>  </contributor>
    <status><stage>Published</stage></status>
  </bibitem>
XML

ISO_124_SHORT_ALT = <<~XML.freeze
  <bibitem type="standard" id="ISO124">
    <fetched>#{Date.today}</fetched>
    <title language="en" script="Latn">Latex, rubber -- Replacement</title>
    <docidentifier type="ISO">ISO 124</docidentifier>
    <contributor>    <role type="publisher"/>    <organization>      <name>International Organization for Standardization</name>      <abbreviation>ISO</abbreviation>      <uri>www.iso.org</uri>    </organization>  </contributor>
    <status><stage>60</stage><substage>60</substage></status>
  </bibitem>
XML

ISO_124_DATED = <<~XML.freeze
  <bibdata type="standard">
         <fetched>#{Date.today}</fetched>
           <title language="en" script="Latn" type="title-intro">Latex, rubber</title>
           <title language="en" script="Latn" type="title-main">Determination of total solids content</title>
           <title language="en" script="Latn" type="main">Latex, rubber - Determination of total solids content</title>
           <title language="fr" script="Latn" type="title-intro">Latex de caoutchouc</title>
           <title language="fr" script="Latn" type="title-main">Détermination des matières solides totales</title>
           <title language="fr" script="Latn" type="main">Latex de caoutchouc - Détermination des matières solides totales</title>
           <uri type="src">https://www.iso.org/standard/61884.html</uri>
           <uri type="obp">https://www.iso.org/obp/ui/en/#!iso:std:61884:en</uri>
           <uri type="rss">https://www.iso.org/contents/data/standard/06/18/61884.detail.rss</uri>
           <docidentifier type="ISO" primary="true">ISO 124:2014</docidentifier>
           <docidentifier type="iso-undated">ISO 124</docidentifier>
           <docidentifier type="iso-reference">ISO 124:2014(E)</docidentifier>
           <docidentifier type="URN">urn:iso:std:iso:124:stage-90.93</docidentifier>
           <docnumber>124</docnumber>
           <date type="published">
              <on>2014-03-12</on>
           </date>
           <contributor>
              <role type="publisher"/>
              <organization>
                 <name>International Organization for Standardization</name>
                 <abbreviation>ISO</abbreviation>
                 <uri>www.iso.org</uri>
              </organization>
           </contributor>
           <contributor>
              <role type="author">
                 <description>committee</description>
              </role>
              <organization>
                 <name>International Organization for Standardization</name>
                 <subdivision type="technical-committee" subtype="TC">
                    <name>Raw materials (including latex) for use in the rubber industry</name>
                    <identifier>ISO/TC 45/SC 3</identifier>
                 </subdivision>
                 <abbreviation>ISO</abbreviation>
              </organization>
           </contributor>
           <edition>7</edition>
           <language>en</language>
           <language>fr</language>
           <script>Latn</script>
           <abstract language="en" script="Latn">ISO 124:2014 specifies methods for the determination of the total solids content of natural rubber field and concentrated latices and synthetic rubber latex. These methods are not necessarily suitable for latex from natural sources other than the Hevea brasiliensis, for vulcanized latex, for compounded latex, or for artificial dispersions of rubber.</abstract>
           <status>
              <stage>90</stage>
              <substage>93</substage>
           </status>
           <copyright>
              <from>2014</from>
              <owner>
                 <organization>
                    <name>ISO</name>
                 </organization>
              </owner>
           </copyright>
           <relation type="obsoletes">
              <bibitem>
                 <formattedref>ISO 124:2011</formattedref>
                 <docidentifier type="ISO" primary="true">ISO 124:2011</docidentifier>
                 <date type="published">
         <on>2011-11-10</on>
       </date>
              </bibitem>
           </relation>
           <place>
              <city>Geneva</city>
           </place>
           <ext>
              <doctype>international-standard</doctype>
              <flavor>iso</flavor>
              <ics>
                 <code>83.040.10</code>
                 <text>Latex and raw rubber</text>
              </ics>
              <structuredidentifier type="ISO">
                 <project-number>61884</project-number>
              </structuredidentifier>
           </ext>
        </bibdata>
XML

ISO_123_UNDATED = <<~XML.freeze
  <bibdata type="standard">
        <fetched>#{Date.today}</fetched>
        <title type="title-intro" language="en" script="Latn">Rubber latex</title>
        <title type="title-main" language="en" script="Latn">Sampling</title>
        <title type="main" language="en" script="Latn">Rubber latex – Sampling</title>
        <uri type="src">https://www.iso.org/standard/23281.html</uri>
        <uri type="obp">https://www.iso.org/obp/ui/#!iso:std:23281:en</uri>
        <uri type="rss">https://www.iso.org/contents/data/standard/02/32/23281.detail.rss</uri>
        <docidentifier type="ISO">ISO 123</docidentifier>
        <docnumber>123</docnumber>
        <contributor>
          <role type="publisher"/>
          <organization>
            <name>International Organization for Standardization</name>
            <abbreviation>ISO</abbreviation>
            <uri>www.iso.org</uri>
          </organization>
        </contributor>
        <edition>3</edition>
        <language>en</language>
        <script>Latn</script>
        <status>
          <stage>90</stage>
          <substage>93</substage>
        </status>
        <copyright>
          <from>2001</from>
          <owner>
            <organization>
              <name>ISO</name>
            </organization>
          </owner>
        </copyright>
        <relation type="obsoletes">
          <bibitem type="standard">
            <formattedref>ISO 123:1985</formattedref>
          </bibitem>
        </relation>
        <relation type="instance">
          <bibitem type="standard">
            <fetched>#{Date.today}</fetched>
            <title type="title-main" format="text/plain" language="en" script="Latn">Rubber latex – Sampling</title>
            <title type="main" format="text/plain" language="en" script="Latn">Rubber latex – Sampling</title>
            <uri type="src">https://www.iso.org/standard/23281.html</uri>
            <uri type="obp">https://www.iso.org/obp/ui/#!iso:std:23281:en</uri>
            <uri type="rss">https://www.iso.org/contents/data/standard/02/32/23281.detail.rss</uri>
            <docidentifier type="ISO">ISO 123:2001</docidentifier>
            <docnumber>123</docnumber>
            <date type="published">
              <on>2001</on>
            </date>
            <contributor>
              <role type="publisher"/>
              <organization>
                <name>International Organization for Standardization</name>
                <abbreviation>ISO</abbreviation>
                <uri>www.iso.org</uri>
              </organization>
            </contributor>
            <edition>3</edition>
            <language>en</language>
            <script>Latn</script>
            <status>
              <stage>90</stage>
              <substage>93</substage>
            </status>
            <copyright>
              <from>2001</from>
              <owner>
                <organization>
                  <name>ISO</name>
                </organization>
              </owner>
            </copyright>
            <relation type="obsoletes">
              <bibitem type="standard">
                <formattedref>ISO 123:1985</formattedref>
              </bibitem>
            </relation>
          </bibitem>
        </relation>
        <ext>
          <doctype>international-standard</doctype>
          <editorialgroup>
          <technical-committee number='45' type='TC' identifier='ISO/TC 45/SC 3'>Raw materials (including latex) for use in the rubber industry</technical-committee>
          </editorialgroup>
          <ics>
            <code>83.040.10</code>
            <text>Latex and raw rubber</text>
          </ics>
          <structuredidentifier type="ISO">
            <project-number part="">ISO 123</project-number>
          </structuredidentifier>
        </ext>
      </bibdata>
XML

ISO_123_DATED = <<~XML.freeze
    <bibdata type="standard">
           <fetched>#{Date.today}</fetched>
        <title language="en" script="Latn" type="title-intro">Rubber latex</title>
         <title language="en" script="Latn" type="title-main">Sampling</title>
         <title language="en" script="Latn" type="main">Rubber latex - Sampling</title>
         <title language="fr" script="Latn" type="title-intro">Latex de caoutchouc</title>
         <title language="fr" script="Latn" type="title-main">Échantillonnage</title>
         <title language="fr" script="Latn" type="main">Latex de caoutchouc - Échantillonnage</title>
         <uri type="src">https://www.iso.org/standard/23281.html</uri>
         <uri type="obp">https://www.iso.org/obp/ui/en/#!iso:std:23281:en</uri>
         <uri type="rss">https://www.iso.org/contents/data/standard/02/32/23281.detail.rss</uri>
         <docidentifier type="ISO" primary="true">ISO 123:2001</docidentifier>
         <docidentifier type="iso-undated">ISO 123</docidentifier>
         <docidentifier type="iso-reference">ISO 123:2001(E)</docidentifier>
         <docidentifier type="URN">urn:iso:std:iso:123:stage-90.93</docidentifier>
         <docnumber>123</docnumber>
         <date type="published">
           <on>2001-05-31</on>
         </date>
         <contributor>
           <role type="publisher"/>
           <organization>
             <name>International Organization for Standardization</name>
             <abbreviation>ISO</abbreviation>
             <uri>www.iso.org</uri>
           </organization>
         </contributor>
         <contributor>
           <role type="author">
             <description>committee</description>
           </role>
           <organization>
             <name>International Organization for Standardization</name>
             <subdivision type="technical-committee" subtype="TC">
               <name>Raw materials (including latex) for use in the rubber industry</name>
               <identifier>ISO/TC 45/SC 3</identifier>
             </subdivision>
             <abbreviation>ISO</abbreviation>
           </organization>
         </contributor>
         <edition>3</edition>
         <language>en</language>
         <language>fr</language>
         <script>Latn</script>
         <abstract language="en" script="Latn">This International Standard specifies procedures for sampling natural rubber latex concentrate and for sampling synthetic rubber latices and artificial latices. It is also suitable for sampling rubber latex contained in drums, tank cars or tanks. The procedures may also be used for sampling plastics dispersions.</abstract>
         <status>
           <stage>90</stage>
           <substage>93</substage>
         </status>
         <copyright>
           <from>2001</from>
           <owner>
             <organization>
               <name>ISO</name>
             </organization>
           </owner>
         </copyright>
         <relation type="obsoletes">
           <bibitem>
             <formattedref>ISO 123:1985</formattedref>
             <docidentifier type="ISO" primary="true">ISO 123:1985</docidentifier>
             <date type="published">
               <on>1985-08-01</on>
             </date>
           </bibitem>
         </relation>
         <place>
           <city>Geneva</city>
         </place>
         <ext>
           <doctype>international-standard</doctype>
           <flavor>iso</flavor>
           <ics>
             <code>83.040.10</code>
             <text>Latex and raw rubber</text>
           </ics>
           <structuredidentifier type="ISO">
             <project-number>23281</project-number>
           </structuredidentifier>
         </ext>
       </bibdata>
XML

RSpec.describe Metanorma::Standoc do
  # Every example reads and writes the global cache (~/.relaton/cache) and
  # the IEV cache (~/.iev*), both found through Dir.home. Run each example
  # with HOME set to a new empty directory so the result does not depend on
  # the developer's own cache, or on what an earlier example left behind,
  # and the real cache is never moved or deleted.
  around do |example|
    home = ENV.fetch("HOME", nil)
    index_dir = Relaton::Index.config.storage_dir
    Dir.mktmpdir("isobib-cache-home") do |tmp_home|
      FileUtils.mkdir_p(File.join(tmp_home, ".relaton"))
      ENV["HOME"] = tmp_home
      Relaton::Index.config.storage_dir = tmp_home
      example.run
    ensure
      ENV["HOME"] = home
      Relaton::Index.config.storage_dir = index_dir
    end
  end

  before do
    # Force to download Relaton index file
    allow_any_instance_of(Relaton::Index::Type).to receive(:actual?)
      .and_return(false)
    allow_any_instance_of(Relaton::Index::FileIO).to receive(:check_file)
      .and_return(nil)
  end

  it "does not activate biblio caches if isobib disabled" do
    FileUtils.rm_rf File.expand_path("~/.relaton-bib.pstore1")
    FileUtils.mv(File.expand_path("~/.relaton/cache"),
                 File.expand_path("~/.relaton-bib.pstore1"), force: true)
    FileUtils.rm_rf File.expand_path("~/.iev.pstore1")
    FileUtils.mv File.expand_path("~/.iev.pstore"),
                 File.expand_path("~/.iev.pstore1"), force: true
    FileUtils.rm_rf "relaton/cache"
    FileUtils.rm_rf "test.iev.pstore"
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{ASCIIDOC_BLANK_HDR}
      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:2001]]] _Standard_
    INPUT
    expect(File.exist?("#{Dir.home}/.relaton/cache")).to be false
    expect(File.exist?("#{Dir.home}/.iev.pstore")).to be false
    expect(File.exist?("relaton/cache")).to be false
    expect(File.exist?("test.iev.pstore")).to be false

    FileUtils.rm_rf File.expand_path("~/.relaton/cache")
    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
    FileUtils.rm_rf File.expand_path("~/.iev.pstore")
    FileUtils.mv File.expand_path("~/.iev.pstore1"),
                 File.expand_path("~/.iev.pstore"), force: true
  end

  it "does not activate biblio caches if isobib caching disabled" do
    FileUtils.rm_rf File.expand_path("~/.relaton-bib.pstore1")
    FileUtils.mv File.expand_path("~/.relaton/cache"),
                 File.expand_path("~/.relaton-bib.pstore1"), force: true
    FileUtils.rm_rf File.expand_path("~/.iev.pstore1")
    FileUtils.mv File.expand_path("~/.iev.pstore"),
                 File.expand_path("~/.iev.pstore1"), force: true
    FileUtils.rm_rf "relaton/cache"
    FileUtils.rm_rf "test.iev.pstore"
    mock_isobib_get_123
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{ISOBIB_BLANK_HDR}
      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:2001]]] _Standard_
    INPUT
    expect(File.exist?("#{Dir.home}/.relaton/cache")).to be false
    expect(File.exist?("#{Dir.home}/.iev.pstore")).to be false
    expect(File.exist?("relaton/cache")).to be false
    expect(File.exist?("test.iev.pstore")).to be false

    FileUtils.rm_rf File.expand_path("~/.relaton/cache")
    FileUtils.rm_rf File.expand_path("~/.iev.pstore")
    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
    FileUtils.mv File.expand_path("~/.iev.pstore1"),
                 File.expand_path("~/.iev.pstore"), force: true
  end

  it "flushes biblio caches" do
    relaton_bib_file  = File.expand_path("~/.relaton/cache")
    relaton_bib_file1 = File.expand_path("~/.relaton-bib.pstore1")
    iev_file          = File.expand_path("~/.iev/cache")
    iev_file1         = File.expand_path("~/.iev.pstore1")
    FileUtils.rm_rf relaton_bib_file1
    File.exist? relaton_bib_file and
      FileUtils.mv relaton_bib_file, relaton_bib_file1
    FileUtils.rm_rf iev_file1
    FileUtils.mv iev_file, iev_file1 if File.exist? iev_file

    File.write("#{Dir.home}/.relaton/cache", "XXX")
    FileUtils.rm_rf File.expand_path("#{Dir.home}/.iev/cache")

    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{FLUSH_CACHE_ISOBIB_BLANK_HDR}
      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:2001]]] _Standard_
    INPUT
    expect(File.exist?("#{Dir.home}/.relaton/cache")).to be true
    # We have disabled iev fetching, so will not test this
    # expect(File.exist?("#{Dir.home}/.iev/cache")).to be false

    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      [bibliography]
      == Normative References
      * [[[iev,IEV]]], _iev_

      == Terms and definitions
      === Automation

      [.source]
      <<iev,clause="103-01-02">>
    INPUT
    # expect(File.exist?("#{Dir.home}/.iev/cache")).to be true

    db = Relaton::Db.new "#{Dir.home}/.relaton/cache", nil
    entry = db.load_entry("ISO(ISO 123:2001)")
    expect(entry).to include("<fetched>#{Date.today}</fetched>")
    expect(strip_guid(entry))
      .to be_xml_equivalent_to(strip_guid(ISO_123_DATED))

    FileUtils.rm_rf File.expand_path("~/.relaton/cache")
    # FileUtils.rm_rf File.expand_path("~/.iev/cache")
    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
    # FileUtils.mv File.expand_path("~/.iev.pstore1"),
    # File.expand_path("~/.iev/cache"), force: true
  end

  it "flushes biblio caches even when :no-isobib-cache: is also set" do
    # https://github.com/relaton/relaton-iso/issues/181 — `:flush-caches:`
    # was a silent no-op when `:no-isobib-cache:` was also set, because
    # both global and local cache paths became nil and Relaton::Db's
    # flush_caches(nil, nil) did nothing. Stale cache state from prior
    # compiles persisted on disk regardless.
    relaton_bib_file  = File.expand_path("~/.relaton/cache")
    relaton_bib_file1 = File.expand_path("~/.relaton-bib.pstore1")
    FileUtils.rm_rf relaton_bib_file1
    File.exist?(relaton_bib_file) and
      FileUtils.mv relaton_bib_file, relaton_bib_file1

    # Plant stale content at the global cache location.
    FileUtils.mkdir_p File.dirname(relaton_bib_file)
    File.write(relaton_bib_file, "XXX")

    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :no-isobib-cache:
      :flush-caches:

      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:2001]]] _Standard_
    INPUT

    # The stale "XXX" must be gone. `:no-isobib-cache:` means no fresh
    # cache is written during the compile either, so the path should not
    # exist at all afterwards.
    expect(File.exist?(relaton_bib_file)).to be false

    FileUtils.rm_rf relaton_bib_file
    if File.exist?(relaton_bib_file1)
      FileUtils.mv relaton_bib_file1, relaton_bib_file, force: true
    end
  end

  it "does not fetch references for ISO references in preparation" do
    FileUtils.mv File.expand_path("~/.relaton/cache"),
                 File.expand_path("~/.relaton-bib.pstore1"), force: true
    FileUtils.rm_rf "relaton/cache"
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{CACHED_ISOBIB_BLANK_HDR}
      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:--]]] footnote:[The standard is in press] _Standard_
    INPUT
    expect(File.exist?("#{Dir.home}/.relaton/cache")).to be true
    db = Relaton::Db.new "#{Dir.home}/.relaton/cache", nil
    entry = db.load_entry("ISO(ISO 123:--)")
    expect(entry).to be nil

    FileUtils.rm_rf File.expand_path("~/.relaton/cache")
    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
  end

  it "inserts prefixes to fetched reference identifiers other than ISO IEC" do
    FileUtils.mv File.expand_path("~/.relaton/cache"),
                 File.expand_path("~/.relaton-bib.pstore1"), force: true
    FileUtils.rm_rf "relaton/cache"
    mock_isobib_get_123
    mock_ietfbib_get_123
    out = strip_guid(Asciidoctor.convert(<<~"INPUT", *OPTIONS))
      #{CACHED_ISOBIB_BLANK_HDR}

      <<iso123>>
      <<ietf123>>

      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:2001]]] _Standard_
      * [[[ietf123,RFC 123]]] _Standard_
    INPUT
    expect(out).to include('<eref type="inline" bibitemid="iso123" citeas="ISO\\u00a0123:2001"/>')
    expect(out).to include('<eref type="inline" bibitemid="ietf123" citeas="IETF\\u00a0RFC\\u00a0123"/>')
  end

  it "activates global cache" do
    FileUtils.mv File.expand_path("~/.relaton/cache"),
                 File.expand_path("~/.relaton-bib.pstore1"), force: true
    FileUtils.rm_rf "relaton/cache"
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{CACHED_ISOBIB_BLANK_HDR}
      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:2001]]] _Standard_
    INPUT

    # mock_isobib_get_123
    # Asciidoctor.convert(<<~"INPUT", *OPTIONS)
    # #{CACHED_ISOBIB_BLANK_HDR}
    # [bibliography]
    #== Normative References
    #
    # * [[[iso123,ISO 123:2001]]] _Standard_
    # INPUT
    expect(File.exist?("#{Dir.home}/.relaton/cache")).to be true
    expect(File.exist?("relaton/cache")).to be false

    db = Relaton::Db.new "#{Dir.home}/.relaton/cache", nil
    entry = db.load_entry("ISO(ISO 123:2001)")
    expect(entry).to_not be_nil

    FileUtils.rm_rf File.expand_path("~/.relaton/cache")
    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
  end

  it "activates local cache" do
    FileUtils.mv File.expand_path("~/.relaton/cache"),
                 File.expand_path("~/.relaton-bib.pstore1"), force: true
    FileUtils.rm_rf "relaton/cache"
    mock_isobib_get_123
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{LOCAL_CACHED_ISOBIB_BLANK_HDR.sub(':local-cache: spec/relatondb', ':local-cache:')}

      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:2001]]] _Standard_
    INPUT
    expect(File.exist?("#{Dir.home}/.relaton/cache")).to be true
    expect(File.exist?("relaton/cache")).to be true

    db = Relaton::Db.new "#{Dir.home}/.relaton/cache", nil
    entry = db.load_entry("ISO(ISO 123:2001)")
    expect(entry).to_not be nil

    db = Relaton::Db.new "relaton/cache", nil
    entry = db.load_entry("ISO(ISO 123:2001)")
    expect(entry).to_not be nil

    FileUtils.rm_rf File.expand_path("~/.relaton/cache")
    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
  end

  it "renames local cache" do
    FileUtils.mv File.expand_path("~/.relaton/cache"),
                 File.expand_path("~/.relaton-bib.pstore1"), force: true
    FileUtils.rm_rf "test/cache"
    mock_isobib_get_123
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :local-cache: test

      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:2001]]] _Standard_
    INPUT
    expect(File.exist?("test/cache")).to be true

    db = Relaton::Db.new "test/cache", nil
    entry = db.load_entry("ISO(ISO 123:2001)")
    expect(entry).to_not be nil

    FileUtils.rm_rf File.expand_path("~/.relaton/cache")
    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
  end

  it "activates only local cache" do
    relaton_bib_file  = File.expand_path("~/.relaton/cache")
    relaton_bib_file1 = File.expand_path("~/.relaton-bib.pstore1")
    FileUtils.rm_rf relaton_bib_file1 if File.exist? relaton_bib_file1
    File.exist? relaton_bib_file and
      FileUtils.mv(relaton_bib_file, relaton_bib_file1, force: true)
    FileUtils.rm_rf "relaton/cache"
    mock_isobib_get_123
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{LOCAL_ONLY_CACHED_ISOBIB_BLANK_HDR.sub(':local-cache-only: spec/relatondb', ':local-cache-only:')}

      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:2001]]] _Standard_
    INPUT
    expect(File.exist?("#{Dir.home}/.relaton/cache")).to be false
    expect(File.exist?("relaton/cache")).to be true

    db = Relaton::Db.new "relaton/cache", nil
    entry = db.load_entry("ISO(ISO 123:2001)")
    expect(entry).to_not be nil

    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
  end

  it "fetches uncached references" do
    FileUtils.mv File.expand_path("~/.relaton/cache"),
                 File.expand_path("~/.relaton-bib.pstore1"), force: true
    db = Relaton::Db.new "#{Dir.home}/.relaton/cache", nil
    bibitem = Relaton::Bib::Bibitem.from_xml ISO_123_DATED
    bibitem.instance_variable_set :@fetched, (Date.today - 2)

    db.save_entry("ISO(ISO 123:2001)", bibitem.to_xml)
    # {
    # "fetched" => (Date.today - 2).to_s,
    # "bib" => Relaton::Bib::Bibitem.from_xml(ISO_123_DATED)
    # }
    # )

    # mock_isobib_get_124
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{CACHED_ISOBIB_BLANK_HDR}
      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:2001]]] _Standard_
      * [[[iso124,ISO 124:2014]]] _Standard_
    INPUT

    entry = db.load_entry("ISO(ISO 123:2001)")
    # expect(db.fetched("ISO(ISO 123:2001)")).to eq(Date.today.to_s)
    expect(entry).to include("<fetched>#{Date.today - 2}</fetched>")
    # expect(entry).to be_xml_equivalent_to(ISO_123_DATED)
    entry = db.load_entry("ISO(ISO 124:2014)")
    # expect(db.fetched("ISO(ISO 124:2014)")).to eq(Date.today.to_s)
    expect(entry).to include("<fetched>#{Date.today}</fetched>")
    expect(strip_guid(entry))
      .to be_xml_equivalent_to(strip_guid(ISO_124_DATED))

    FileUtils.rm_rf File.expand_path("~/.relaton/cache")
    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
  end

  it "expires stale undated references" do
    FileUtils.rm_rf File.expand_path("~/.relaton-bib.pstore1")
    FileUtils.mv File.expand_path("~/.relaton/cache"),
                 File.expand_path("~/.relaton-bib.pstore1"), force: true

    db = Relaton::Db.new "#{Dir.home}/.relaton/cache", nil
    bibitem = Relaton::Bib::Bibitem.from_xml ISO_123_SHORT
    bibitem.instance_variable_set :@fetched, (Date.today - 90)
    db.save_entry("ISO 123", bibitem.to_xml)
    # {
    # "fetched" => (Date.today - 90),
    # "bib" => Relaton::Bib::Bibitem.from_xml(ISO_123_SHORT)
    # }
    # )

    # mock_isobib_get_123_undated
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{CACHED_ISOBIB_BLANK_HDR}
      [bibliography]
      == Normative References

      * [[[iso123,ISO 123]]] _Standard_
    INPUT

    entry = db.load_entry("ISO(ISO 123)")
    # expect(db.fetched("ISO(ISO 123)")).to eq(Date.today.to_s)
    expect(entry).to include("<fetched>#{Date.today}</fetched>")
    # expect(entry).to be_xml_equivalent_to(ISO_123_UNDATED)  # NN TEMP

    FileUtils.rm_rf File.expand_path("~/.relaton/cache")
    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
  end

  it "does not expire stale dated references" do
    FileUtils.rm_rf File.expand_path("~/.relaton-bib.pstore1")
    FileUtils.mv File.expand_path("~/.relaton/cache"),
                 File.expand_path("~/.relaton-bib.pstore1"), force: true

    bibitem = Relaton::Bib::Bibitem.from_xml ISO_123_DATED
    bibitem.instance_variable_set :@fetched, (Date.today - 90)

    db = Relaton::Db.new "#{Dir.home}/.relaton/cache", nil
    db.save_entry("ISO(ISO 123:2001)", bibitem.to_xml)
    #   {
    #     "fetched" => (Date.today - 90),
    #     "bib" => Relaton::Bib::Bibitem.from_xml(ISO_123_DATED)
    #   }
    # )

    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{CACHED_ISOBIB_BLANK_HDR}
      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:2001]]] _Standard_
    INPUT

    entry = db.load_entry("ISO(ISO 123:2001)")
    # expect(db.fetched("ISO(ISO 123:2001)")).to eq((Date.today - 90).to_s)
    expect(entry).to include("<fetched>#{Date.today - 90}</fetched>")
    # expect(entry).to be_xml_equivalent_to(ISO_123_DATED)
    # It can't be true since fetched date is changed

    FileUtils.rm_rf File.expand_path("~/.relaton/cache")
    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
  end

  it "prioritises local over global cache values" do
    FileUtils.rm_rf File.expand_path("~/.relaton-bib.pstore1")
    FileUtils.mv File.expand_path("~/.relaton/cache"),
                 File.expand_path("~/.relaton-bib.pstore1"), force: true
    FileUtils.rm_rf "relaton/cache"

    db = Relaton::Db.new "#{Dir.home}/.relaton/cache", nil
    db.save_entry("ISO(ISO 123:2001)",
                  Relaton::Bib::Bibitem.from_xml(ISO_123_DATED).to_xml)
    #   {
    #     "fetched" => Date.today,
    #     "bib" => Relaton::Bib::Bibitem.from_xml(ISO_123_DATED)
    #   }
    # )
    db.save_entry("ISO(ISO 124)",
                  Relaton::Bib::Bibitem.from_xml(ISO_124_SHORT).to_xml)
    #   {
    #     "fetched" => Date.today,
    #     "bib" => Relaton::Bib::Bibitem.from_xml(ISO_124_SHORT)
    #   }
    # )

    localdb = Relaton::Db.new "relaton/cache", nil
    localdb.save_entry("ISO(ISO 124)",
                       Relaton::Bib::Bibitem
      .from_xml(ISO_124_SHORT_ALT).to_xml)
    #   {
    #     "fetched" => Date.today,
    #     "bib" => Relaton::Bib::Bibitem.from_xml(ISO_124_SHORT_ALT)
    #   }
    # )

    input = <<~DOC
      #{LOCAL_CACHED_ISOBIB_BLANK_HDR.sub(':local-cache: spec/relatondb', ':local-cache:')}
      [bibliography]
      == Normative References

      * [[[ISO123-2001,ISO 123:2001]]] _Standard_
      * [[[ISO124,ISO 124]]] _Standard_
    DOC

    Asciidoctor.convert(input, *OPTIONS)
    expect(db.load_entry("ISO(ISO 123:2001)")).to include("Rubber latex")
    expect(db.load_entry("ISO(ISO 124)"))
      .to include("Latex, rubber -- Determination of total solids content")
    expect(localdb.load_entry("ISO(ISO 123:2001)"))
      .to include("Rubber latex")
    expect(localdb.load_entry("ISO(ISO 124)"))
      .to include("Latex, rubber -- Replacement")

    FileUtils.rm_rf File.expand_path("~/.relaton/cache")
    FileUtils.mv File.expand_path("~/.relaton-bib.pstore1"),
                 File.expand_path("~/.relaton/cache"), force: true
  end

  it "processes single relaton data source" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :no-isobib:
      :data-uri-image: false
      :relaton-data-source: spec/assets/manual.bib


      [bibliography]
      == Normative References

      * [[[A, local-file(ISOTC211)]]]
    INPUT
    output = <<~OUTPUT
      <bibliography>
         <references id="_" normative="true" obligation="informative">
            <title id="_">Normative references</title>
            <p id="_">The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
            <bibitem id="_" type="manual" anchor="A">
               <title type="main">Geographic information</title>
               <docidentifier primary="true">ISOTC211</docidentifier>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>A.</forename>
                        <surname>Bierman</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>Arnold</forename>
                        <surname>Bierman</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>Arnold</forename>
                        <forename>B</forename>
                        <surname>Bierman</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="publisher"/>
                  <organization>
                     <name>Institute of Electrical and Electronics Engineers</name>
                  </organization>
               </contributor>
               <contributor>
                  <role type="distributor">
                     <description>sponsor</description>
                  </role>
                  <organization>
                     <name>World Wide Web Consortium</name>
                  </organization>
               </contributor>
               <language>en</language>
               <script>Latn</script>
               <extent/>
            </bibitem>
         </references>
      </bibliography>
    OUTPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml = xml.at("//xmlns:bibliography")
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to output
  end

  it "processes multiple relaton data sources" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :no-isobib:
      :data-uri-image: false
      :relaton-data-source-bib1: spec/assets/manual.bib
      :relaton-data-source-bib2: file=spec/assets/techreport.bib

      [bibliography]
      == Normative References

      * [[[A, local-file(bib1, ISOTC211)]]]
      * [[[B, local-file(bib2, ISOTC211t)]]]
    INPUT
    output = <<~OUTPUT
      <bibliography>
         <references id="_" normative="true" obligation="informative">
            <title id="_">Normative references</title>
            <p id="_">The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
            <bibitem id="_" type="manual" anchor="A">
               <title type="main">Geographic information</title>
               <docidentifier primary="true">ISOTC211</docidentifier>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>A.</forename>
                        <surname>Bierman</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>Arnold</forename>
                        <surname>Bierman</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>Arnold</forename>
                        <forename>B</forename>
                        <surname>Bierman</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="publisher"/>
                  <organization>
                     <name>Institute of Electrical and Electronics Engineers</name>
                  </organization>
               </contributor>
               <contributor>
                  <role type="distributor">
                     <description>sponsor</description>
                  </role>
                  <organization>
                     <name>World Wide Web Consortium</name>
                  </organization>
               </contributor>
               <language>en</language>
               <script>Latn</script>
               <extent/>
            </bibitem>
            <bibitem id="_" type="techreport" anchor="B">
               <title type="main">Techreport Geographic information</title>
               <docidentifier primary="true">ISOTC211t</docidentifier>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>A.</forename>
                        <surname>Bierman</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>Arnold</forename>
                        <surname>Bierman</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="author"/>
                  <person>
                     <name>
                        <forename>Arnold</forename>
                        <forename>B</forename>
                        <surname>Bierman</surname>
                     </name>
                  </person>
               </contributor>
               <contributor>
                  <role type="publisher"/>
                  <organization>
                     <name>Institute of Electrical and Electronics Engineers</name>
                  </organization>
               </contributor>
               <edition>Edition 1</edition>
               <language>en</language>
               <script>Latn</script>
               <extent/>
            </bibitem>
         </references>
      </bibliography>
    OUTPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml = xml.at("//xmlns:bibliography")
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to output
  end

  private

  # relaton #205 part 2 dispatches the parsed pubid object to the
  # flavor's get; accept it and the legacy raw code string.
  def pubid_or_string(code)
    satisfy { |arg| arg.to_s == code }
  end

  def mock_isobib_get_123
    expect(Relaton::Iso::Bibliography).to receive(:get)
      .with(pubid_or_string("ISO 123"), "2001", anything)
      .and_return(Relaton::Bib::Bibitem.from_xml(ISO_123_DATED))
  end

  def mock_isobib_get_123_undated
    expect(Relaton::Iso::Bibliography).to receive(:get)
      .with(pubid_or_string("ISO 123"), nil, anything)
      .and_return(Relaton::Bib::Bibitem.from_xml(ISO_123_UNDATED))
  end

  def mock_isobib_get_124
    expect(Relaton::Iso::Bibliography).to receive(:get)
      .with(pubid_or_string("ISO 124"), "2014", anything)
      .and_return(Relaton::Bib::Bibitem.from_xml(ISO_124_DATED))
  end

  def mock_ietfbib_get_123
    expect(Relaton::Ietf::Bibliography).to receive(:get)
      .with(pubid_or_string("RFC 123"), nil, anything)
      .and_return(Relaton::Bib::Bibitem.from_xml(IETF_123_SHORT))
  end
end
