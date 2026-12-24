require "spec_helper"
require "relaton/iec"
require "fileutils"

RSpec.describe Metanorma::Standoc do
  it "integrates Asciidoc processing with Cleanup processing" do
    FileUtils.rm_f "test.docx"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :novalid:
      :no-pdf:
      :htmltoclevels: 4

      Text
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR_NO_METANORMA_EXT.sub(' xmlns="https://www.metanorma.org/ns/standoc"', '')}
        <sections>
        <p id='_'>Text</p>
        </sections>
      </metanorma>
    OUTPUT
    cleanup = <<~OUTPUT
      #{BLANK_HDR.sub('<html-toc-heading-levels>2', '<html-toc-heading-levels>4')}
        <sections>
        <p id='_'>Text</p>
        </sections>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to cleanup

    input1 = input.sub(":novalid:", ":novalid:\n:nocleanup:")
    expect(strip_guid(Asciidoctor.convert(input1, *OPTIONS)))
      .to be_xml_equivalent_to output
    # output from Converter has no namespace, no metanorma extensions

    conv = Metanorma::Standoc::Converter.new(:standoc, *OPTIONS)
    conv.init(Asciidoctor.load(input, *OPTIONS))
    cl = Metanorma::Standoc::Cleanup.new(conv)
    # output from Cleanup, when inheriting state from Converter,
    # has metanorma extensions with document attribute values from Converter,
    # but still no namespace
    expect(strip_guid(conv.to_xml(cl.cleanup(Nokogiri::XML(output)))))
      .to be_xml_equivalent_to cleanup
      .sub(' xmlns="https://www.metanorma.org/ns/standoc"', "")

    conv = Metanorma::Standoc::Converter.new(:standoc, *OPTIONS)
    conv.init(Asciidoctor::Document.new(input, *OPTIONS))
    cl = Metanorma::Standoc::Cleanup.new(conv)
    # output from Cleanup, when not inheriting state from current doc
    # in Converter, has metanorma extensions
    # but with no document attribute values from Converter
    expect(strip_guid(conv.to_xml(cl.cleanup(Nokogiri::XML(output)))))
      .to be_xml_equivalent_to cleanup
      .sub(' xmlns="https://www.metanorma.org/ns/standoc"', "")
      .sub("<html-toc-heading-levels>4", "<html-toc-heading-levels>2")
  end

  it "removes empty text elements" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      == {blank}
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR}
             <sections>
        <clause id="_" inline-header="false" obligation="normative">

      </clause>
      </sections>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "counts footnotes with link-only content as separate footnotes" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      footnote:[http://www.example.com]

      footnote:[http://www.example.com]

      footnote:[http://www.example1.com]
    INPUT
    output = <<~OUTPUT
             #{BLANK_HDR}
             <sections><p id="_"><fn id="_" reference="1">
        <p id="_">
          <link target="http://www.example.com"/>
        </p>
      </fn>
      </p>
      <p id="_"><fn id="_" reference="1">
        <p id="_">
          <link target="http://www.example.com"/>
        </p>
      </fn>
      </p>
      <p id="_"><fn id="_" reference="2">
        <p id="_">
          <link target="http://www.example1.com"/>
        </p>
      </fn>
      </p></sections>
             </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "sorts symbols lists #1" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      [[L]]
      == Symbols and abbreviated terms

      α:: Definition 1
      Xa:: Definition 2
      x_1_:: Definition 3
      x_m_:: Definition 4
      x:: Definition 5
      stem:[n]:: Definition 6
      m:: Definition 7
      2d:: Definition 8
    INPUT
    output = <<~OUTPUT
        #{BLANK_HDR}
        <sections>
          <definitions id="_" anchor="L" obligation="normative">
            <title id="_">Symbols and abbreviated terms</title>
            <dl id='_'>
            <dt id="_" anchor="symbol-m">m</dt>
      <dd id="_">
        <p id='_'>Definition 7</p>
      </dd>
      <dt id="_" anchor="symbol-n">
        <stem type='MathML' block="false">
          <math xmlns='http://www.w3.org/1998/Math/MathML' displaystyle="false">
            <mi>n</mi>
          </math>
           <asciimath>n</asciimath>
        </stem>
      </dt>
      <dd id="_">
        <p id='_'>Definition 6</p>
      </dd>
                   <dt id="_" anchor="symbol-Xa">Xa</dt>
              <dd id="_">
                <p id='_'>Definition 2</p>
              </dd>
              <dt id="_" anchor="symbol-x">x</dt>
              <dd id="_">
                <p id='_'>Definition 5</p>
              </dd>
              <dt  id="_" anchor="symbol-x_m_">x_m_</dt>
              <dd id="_">
                <p id='_'>Definition 4</p>
              </dd>
              <dt id="_" anchor="symbol-x_1_">x_1_</dt>
              <dd id="_">
                <p id='_'>Definition 3</p>
              </dd>
              <dt id="_" anchor="symbol-_d">2d</dt>
            <dd id="_">
              <p id="_">Definition 8</p>
            </dd>
              <dt  id="_" anchor="symbol-α">α</dt>
              <dd id="_">
                <p id='_'>Definition 1</p>
              </dd>
            </dl>
          </definitions>
        </sections>
      </metanorma>
    OUTPUT
    doc = Asciidoctor.convert(input, *OPTIONS)
    expect(strip_guid(doc))
      .to be_xml_equivalent_to output
  end

  it "sorts symbols lists #2" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      [[L]]
      == Symbols and abbreviated terms

      stem:[alpha]:: Definition 1
      xa:: Definition 2
      stem:[x_1]:: Definition 3
      stem:[x_m]:: Definition 4
      x:: Definition 5
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR}
                <sections>
            <definitions id="_" anchor="L" obligation="normative">
              <title id="_">Symbols and abbreviated terms</title>
              <dl id="_">
                <dt id="_" anchor="symbol-x">x</dt>
                <dd id="_">
                  <p id="_">Definition 5</p>
                </dd>
                <dt id="_" anchor="symbol-x_m">
                  <stem type="MathML" block="false">
                    <math xmlns="http://www.w3.org/1998/Math/MathML" displaystyle="false">
                      <msub>
                        <mi>x</mi>
                        <mi>m</mi>
                      </msub>
                    </math>
                    <asciimath>x_m</asciimath>
                  </stem>
                </dt>
                <dd id="_">
                  <p id="_">Definition 4</p>
                </dd>
                <dt id="_" anchor="symbol-x_1">
                  <stem type="MathML" block="false">
                    <math xmlns="http://www.w3.org/1998/Math/MathML" displaystyle="false">
                      <msub>
                        <mi>x</mi>
                        <mn>1</mn>
                      </msub>
                    </math>
                    <asciimath>x_1</asciimath>
                  </stem>
                </dt>
                <dd id="_">
                  <p id="_">Definition 3</p>
                </dd>
                <dt id="_" anchor="symbol-xa">xa</dt>
                <dd id="_">
                  <p id="_">Definition 2</p>
                </dd>
                <dt id="_" anchor="symbol-α">
                  <stem type="MathML" block="false">
                    <math xmlns="http://www.w3.org/1998/Math/MathML" displaystyle="false">
                      <mi>α</mi>
                    </math>
                    <asciimath>alpha</asciimath>
                  </stem>
                </dt>
                <dd id="_">
                  <p id="_">Definition 1</p>
                </dd>
              </dl>
            </definitions>
          </sections>
        </metanorma>
    OUTPUT
    doc = Asciidoctor.convert(input, *OPTIONS)
    expect(strip_guid(doc))
      .to be_xml_equivalent_to output
    sym = Nokogiri::XML(doc).xpath("//xmlns:dt").to_xml
    expect(strip_guid(sym)).to be_xml_equivalent_to <<~OUTPUT
          <dt id="_" anchor="symbol-x">x</dt><dt id="_" anchor="symbol-x_m">
        <stem type="MathML" block="false">
          <math xmlns="http://www.w3.org/1998/Math/MathML" displaystyle="false">
        <msub>
          <mi>x</mi>
          <mi>m</mi>
        </msub>
      </math>
          <asciimath>x_m</asciimath>
        </stem>
      </dt><dt id="_" anchor="symbol-x_1">
        <stem type="MathML" block="false">
          <math xmlns="http://www.w3.org/1998/Math/MathML" displaystyle="false">
        <msub>
          <mi>x</mi>
          <mn>1</mn>
        </msub>
      </math>
          <asciimath>x_1</asciimath>
        </stem>
      </dt><dt id="_" anchor="symbol-xa">xa</dt><dt id="_" anchor="symbol-α">
        <stem type="MathML" block="false">
          <math xmlns="http://www.w3.org/1998/Math/MathML" displaystyle="false">
        <mi>α</mi>
      </math>
          <asciimath>alpha</asciimath>
        </stem>
      </dt>
    OUTPUT
  end

  it "moves title footnotes to bibdata" do
    input = <<~INPUT
      = Document title footnote:[ABC] footnote:[DEF]
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :no-isobib:

    INPUT
    output = <<~OUTPUT
         <bibdata type='standard'>
           <title language='en' type='main'>Document title</title>
           <note type='title-footnote'>
             <p>ABC</p>
           </note>
           <note type='title-footnote'>
             <p>DEF</p>
           </note>
           <language>en</language>
           <script>Latn</script>
           <status>
             <stage>published</stage>
           </status>
           <copyright>
             <from>#{Time.now.year}</from>
           </copyright>
           <ext>
             <doctype>standard</doctype>
      <flavor>standoc</flavor>
           </ext>
         </bibdata>
    OUTPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml = xml.at("//xmlns:bibdata")
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to output

    input = <<~INPUT
      = XXXX
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :no-isobib:
      :title-en: Document title footnote:[ABC] footnote:[DEF]

    INPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml = xml.at("//xmlns:bibdata")
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to output
  end

  it "cleans up links" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      == Clause

      http://user:pass@www.example.com/a%20<a>%3cb%3e[x]
      mailto:copyright@iso.org[x]

    INPUT
    output = <<~OUTPUT
      <clause id="_" inline-header="false" obligation="normative">
        <title id="_">Clause</title>
        <p id="_">
        <link target="http://user:pass@www.example.com/a%20&lt;a&gt;%3cb%3e">x</link>
        <link target="mailto:copyright@iso.org">x</link>
        </p>
      </clause>
    OUTPUT
    ret = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    expect(strip_guid(ret.at("//xmlns:clause").to_xml))
      .to be_xml_equivalent_to(output)
  end

  it "do not apply substitutions to links" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      == Clause

      \\http://www.example.com/...abc

      http://www.example.com/...abc

      <http://www.example.com/...abc>

      a http://www.example.com/...abc

      http://www.example.com/...abc[]

      http://www.example.com/...abc[x]

      http://www.example.com/...abc[http://www.example.com/...abc]

      http://www.example.com/...abc[http://www.example.com/abc]

      http://www.example.com/...abc[http://www.example.com/...abc]

      http://www.example.com/...abc[\\http://www.example.com/...abc]

      http://www.example.com/...abc[link:http://www.example.com/...abc[\\]]

      http://www.example.com/...abc[\\link:http://www.example.com/...abc[\\]]

      ++http://www.example.com++

      "http://www.example.com/...abc"

      _http://www.example.com/...abc_

      "_http://www.example.com/...abc_"

      https://isotc.iso.org/livelink/livelink/fetch/-15620806/15620808/15623592/15768654/TMB_resolutions_-_2012_%28Resolution_1-148%29.pdf?nodeid=15768229&vernum=-2

      https://isotc.iso.org/livelink/livelink/fetch/-15620806/15620808/15623592/15768654/TMB_resolutions_-_2012_%28Resolution_1-148%29.pdf?nodeid=15768229&vernum=-2[TMB Resolution 8/2012]

      link:http://www...com[]

      <link:http://www...com[]>

      a link:http://www...com[]

      link:++http://www...com++[]

      ++++
      <a xmlns="http://www.example.com"/>
      ++++

      pass:q[http://www.example.com]
      And pass:[http://www.example.com] and pass:a,q[http://www.example.com]

      [sourcecode,filename="http://www.example.com"]
      ----
      A
      http://www.example.com/...abc2[]
      ----

      ----
      http://www.example.com/...def[]
      ----

      --
      http://www.example.com/...ghi[]
      --

      [example]
      ----
      http://www.example.com/...jkl[]
      ----

      ====
      http://www.example.com/...mno[]
      ====

      [example]
      ====
      http://www.example.com/...prq[]
      ====

    INPUT
    output = <<~OUTPUT
      <clause id="_" inline-header="false" obligation="normative">
         <title id="_">Clause</title>
         <p id="_">http://www.example.com/…​abc</p>
         <p id="_">
           <link target="http://www.example.com/...abc"/>
         </p>
         <p id="_">&lt;<link target="http://www.example.com/...abc"/>&gt;</p>
         <p id="_">a <link target="http://www.example.com/...abc"/></p>
         <p id="_">
           <link target="http://www.example.com/...abc"/>
         </p>
         <p id="_">
           <link target="http://www.example.com/...abc">x</link>
         </p>
         <p id="_">
             <link target="http://www.example.com/...abc">http://www.example.com/…​abc</link>
          </p>
          <p id="_">
             <link target="http://www.example.com/...abc">http://www.example.com/abc</link>
          </p>
          <p id="_">
             <link target="http://www.example.com/...abc">http://www.example.com/…​abc</link>
          </p>
          <p id="_">
             <link target="http://www.example.com/...abc">http://www.example.com/…​abc</link>
          </p>
          <p id="_">
             <link target="http://www.example.com/...abc">link:http://www.example.com/…abc[]</link>
          </p>
          <p id="_">
             <link target="http://www.example.com/...abc">\\link:http://www.example.com/…abc[]</link>
          </p>
         <p id="_">http://www.example.com</p>
         <p id="_">“<link target="http://www.example.com/...abc"/>”</p>
          <p id="_"><em><link target="http://www.example.com/…​abc"/></em></p>
          <p id="_">“<em><link target="http://www.example.com/…​abc"/></em>”
          </p>
         <p id="_">
           <link target="https://isotc.iso.org/livelink/livelink/fetch/-15620806/15620808/15623592/15768654/TMB_resolutions_-_2012_%28Resolution_1-148%29.pdf?nodeid=15768229&amp;vernum=-2"/>
         </p>
         <p id="_">
           <link target="https://isotc.iso.org/livelink/livelink/fetch/-15620806/15620808/15623592/15768654/TMB_resolutions_-_2012_%28Resolution_1-148%29.pdf?nodeid=15768229&amp;vernum=-2">TMB Resolution 8/2012</link>
         </p>
         <p id="_">
           <link target="http://www...com"/>
         </p>
         <p id="_">&lt;<link target="http://www...com"/>&gt;</p>
         <p id="_">a <link target="http://www...com"/></p>
         <p id="_">
           <link target="http://www...com"/>
         </p>
         <a xmlns="http://www.example.com"/>
         <p id="_">http://www.example.com
         And http://www.example.com and http://www.example.com</p>
         <sourcecode id="_" filename="http://www.example.com"><body>A
      http://www.example.com/...abc2[]</body></sourcecode>
         <sourcecode id="_"><body>http://www.example.com/...def[]</body></sourcecode>
         <p id="_">
           <link target="http://www.example.com/...ghi"/>
         </p>
         <sourcecode id="_"><body>http://www.example.com/...jkl[]</body></sourcecode>
         <example id="_">
           <p id="_">
             <link target="http://www.example.com/...mno"/>
           </p>
         </example>
         <example id="_">
           <p id="_">
             <link target="http://www.example.com/...prq"/>
           </p>
         </example>
       </clause>
    OUTPUT
    ret = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    expect(strip_guid(ret.at("//xmlns:clause").to_xml))
      .to be_xml_equivalent_to(output)
  end

  it "do not apply substitutions to links in included docs" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      == Clause

      include::spec/fixtures/included-link.adoc[]

    INPUT
    output = <<~OUTPUT
      <clause id="_" inline-header="false" obligation="normative">
         <title id="_">Clause</title>
         <p id="_">
           <link target="http://www.example.com/...abc"/>
         </p>
       </clause>
    OUTPUT
    a = [OPTIONS[0].merge(safe: :unsafe)]
    ret = Nokogiri::XML(Asciidoctor.convert(input, *a))
    expect(strip_guid(ret.at("//xmlns:clause").to_xml))
      .to be_xml_equivalent_to(output)
  end

  it "remove empty contributors" do
    input = <<~INPUT
      = X
      A
      :fullname:#{' '}
      :fullname_2: Fred
      :publisher:
      :publisher_2: Jack
      :novalid:

    INPUT
    output = <<~OUTPUT
      <bibdata type="standard">
         <title language="en" type="main">X</title>
         <contributor>
            <role type="author"/>
            <organization>
               <name>Jack</name>
            </organization>
         </contributor>
         <contributor>
            <role type="author"/>
            <person>
               <name>
                  <completename>Fred</completename>
               </name>
            </person>
         </contributor>
         <contributor>
            <role type="publisher"/>
            <organization>
               <name>Jack</name>
            </organization>
         </contributor>
         <language>en</language>
         <script>Latn</script>
         <status>
            <stage>published</stage>
         </status>
         <copyright>
            <from>#{Date.today.year}</from>
         </copyright>
         <copyright>
            <from>#{Date.today.year}</from>
            <owner>
               <organization>
                  <name>Jack</name>
               </organization>
            </owner>
         </copyright>
         <ext>
            <doctype>standard</doctype>
            <flavor>standoc</flavor>
         </ext>
      </bibdata>
    OUTPUT
    a = [OPTIONS[0].merge(safe: :unsafe)]
    ret = Nokogiri::XML(Asciidoctor.convert(input, *a))
    expect(strip_guid(ret.at("//xmlns:bibdata").to_xml))
      .to be_xml_equivalent_to(output)
  end

  it "reads contributors from YAML, simple" do
    input = <<~INPUT
      = X
      A
      :corrected-date: 2022-10
      :no-pdf:
      :fullname: Author One
      :affiliation: Computer Security Division, Information Technology Laboratory
      :role: author
      :fullname_2: Sponsor Person One
      :affiliation_2: Department of Homeland Security
      :affiliation_role_2: Secretary
      :role_2: enabler
      :novalid:
      :stem:

      [.preface]
      == misc-container

      === contributor metadata

      [source,yaml]
      ----
      person:
        name:
          completename: Fred Flintstone
      ----
    INPUT
    output = <<~OUTPUT
      <bibdata type="standard">
         <title language="en" type="main">X</title>
         <date type="corrected">
           <on>2022-10</on>
         </date>
         <contributor>
           <role type="author"/>
           <person>
             <name>
               <completename>Author One</completename>
             </name>
             <affiliation>
               <organization>
                 <name>Computer Security Division, Information Technology Laboratory</name>
               </organization>
             </affiliation>
           </person>
         </contributor>
         <contributor>
           <role type="enabler"/>
           <person>
             <name>
               <completename>Sponsor Person One</completename>
             </name>
             <affiliation>
               <organization>
                 <name>Department of Homeland Security</name>
               </organization>
             </affiliation>
           </person>
         </contributor>
         <contributor>
           <role type="author"/>
           <person>
           <name>
             <completename>Fred Flintstone</completename>
           </name>
           </person>
         </contributor>
         <language>en</language>
         <script>Latn</script>
         <status>
           <stage>published</stage>
         </status>
         <copyright>
           <from>#{Date.today.year}</from>
         </copyright>
         <ext>
           <doctype>standard</doctype>
            <flavor>standoc</flavor>
         </ext>
       </bibdata>
    OUTPUT
    ret = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    expect(strip_guid(ret.at("//xmlns:bibdata").to_xml))
      .to be_xml_equivalent_to(output)
  end

  it "reads contributors from YAML, complex" do
    input = <<~INPUT
      = X
      A
      :corrected-date: 2022-10
      :no-pdf:
      :fullname: Author One
      :affiliation: Computer Security Division, Information Technology Laboratory
      :role: author
      :fullname_2: Sponsor Person One
      :affiliation_2: Department of Homeland Security
      :affiliation_role_2: Secretary
      :role_2: enabler
      :novalid:
      :stem:

      [.preface]
      == misc-container

      === contributor metadata

      [source,yaml]
      ----
      - role: author
        person:
          name:
            completename: Fred Flintstone
          credential:
          - PhD, F.R.Pharm.S.
          affiliation:
          - name:
              content: Vice President, Medical Devices Quality & Compliance -- Strategic programmes
            organization:
              name: Slate Rock and Gravel Company
              abbreviation: SRG
              subdivision: Hermeneutics Unit; Exegetical Subunit
              contact:
                - address:
                    street: 6 Rubble Way
                    city: Bedrock
                    country: U.S.A
                - uri: http://slate.example.com
                - phone: 123
                - phone: fax456
                  type: fax
      - role:
          type: editor
          description: consulting editor
        person:
          name:
            surname: Rubble
            given:
              forename: Barney
              formatted_initials: B. X.
          credential:
          - PhD, F.R.Pharm.S.
          affiliation:
          - name:
              content: Former Chair ISO TC 210
            organization:
              name: Rockhead and Quarry Cave Construction Company
              abbreviation: RQCCC
              subdivision: Hermeneutics Unit; Exegetical Subunit
              contact:
                - address:
                    street: 6A Rubble Way
                    city: Bedrock
                    country: U.S.A
                - email: barney@rockhead.example.com
                - phone: 789
                - phone: "012"
                  type: fax
      -  person:
           name:
             completename: Barry Fussell
           affiliation:
             - organization:
                 name: Cisco Systems, Inc.
           contact:
             - address:
                  street: 170 West Tasman Drive
                  city: San Jose
                  region: California
                  country: U.S.A
      -  person:
           name:
             completename: Apostol Vassilev
           affiliation:
             - organization:
                 name: Information Technology Laboratory
                 subdivision: Computer Security Division
      -  person:
          name:
            completename: Ronny Jopp
          affiliation:
          -  organization:
               subdivision: Biochemical Science Division
               name: National Institute of Standards and Technology
               contact:
                 - address:
                    city:  Gaithersburg
                    region: MD
                    country: U.S.A.
          -  organization:
               subdivision: Computer Science Department
               name: University of Applied Sciences
               contact:
                 - address:
                     city: Wiesbaden
                     country: Germany
      ----
    INPUT
    output = <<~OUTPUT
      <bibdata type="standard">
          <title language="en" type="main">X</title>
          <date type="corrected">
             <on>2022-10</on>
          </date>
          <contributor>
             <role type="author"/>
             <person>
                <name>
                   <completename>Author One</completename>
                </name>
                <affiliation>
                   <organization>
                      <name>Computer Security Division, Information Technology Laboratory</name>
                   </organization>
                </affiliation>
             </person>
          </contributor>
          <contributor>
             <role type="enabler"/>
             <person>
                <name>
                   <completename>Sponsor Person One</completename>
                </name>
                <affiliation>
                   <organization>
                      <name>Department of Homeland Security</name>
                   </organization>
                </affiliation>
             </person>
          </contributor>
          <contributor>
             <role type="author"/>
             <person>
                <name>
                   <completename>Fred Flintstone</completename>
                </name>
                <credential>PhD, F.R.Pharm.S.</credential>
                <affiliation>
                   <name>Vice President, Medical Devices Quality &amp; Compliance -- Strategic programmes</name>
                   <organization>
                      <name>Slate Rock and Gravel Company</name>
                      <subdivision>
                         <name>Hermeneutics Unit; Exegetical Subunit</name>
                      </subdivision>
                      <abbreviation>SRG</abbreviation>
                      <address>
                         <street>6 Rubble Way</street>
                         <city>Bedrock</city>
                         <country>U.S.A</country>
                      </address>
                      <phone type="work">123</phone>
                      <phone type="fax">fax456</phone>
                      <uri>http://slate.example.com</uri>
                   </organization>
                </affiliation>
             </person>
          </contributor>
          <contributor>
             <role type="editor">
                <description>consulting editor</description>
             </role>
             <person>
                <name>
                   <forename>Barney</forename>
                   <formatted-initials>B. X.</formatted-initials>
                   <surname>Rubble</surname>
                </name>
                <credential>PhD, F.R.Pharm.S.</credential>
                <affiliation>
                   <name>Former Chair ISO TC 210</name>
                   <organization>
                      <name>Rockhead and Quarry Cave Construction Company</name>
                      <subdivision>
                         <name>Hermeneutics Unit; Exegetical Subunit</name>
                      </subdivision>
                      <abbreviation>RQCCC</abbreviation>
                      <address>
                         <street>6A Rubble Way</street>
                         <city>Bedrock</city>
                         <country>U.S.A</country>
                      </address>
                      <phone type="work">789</phone>
                      <phone type="fax">012</phone>
                      <email>barney@rockhead.example.com</email>
                   </organization>
                </affiliation>
             </person>
          </contributor>
          <contributor>
             <role type="author"/>
             <person>
                <name>
                   <completename>Barry Fussell</completename>
                </name>
                <affiliation>
                   <organization>
                      <name>Cisco Systems, Inc.</name>
                   </organization>
                </affiliation>
                <address>
                   <street>170 West Tasman Drive</street>
                   <city>San Jose</city>
                   <country>U.S.A</country>
                </address>
             </person>
          </contributor>
          <contributor>
             <role type="author"/>
             <person>
                <name>
                   <completename>Apostol Vassilev</completename>
                </name>
                <affiliation>
                   <organization>
                      <name>Information Technology Laboratory</name>
                      <subdivision>
                         <name>Computer Security Division</name>
                      </subdivision>
                   </organization>
                </affiliation>
             </person>
          </contributor>
          <contributor>
             <role type="author"/>
             <person>
                <name>
                   <completename>Ronny Jopp</completename>
                </name>
                <affiliation>
                   <organization>
                      <name>National Institute of Standards and Technology</name>
                      <subdivision>
                         <name>Biochemical Science Division</name>
                      </subdivision>
                      <address>
                         <city>Gaithersburg</city>
                         <country>U.S.A.</country>
                      </address>
                   </organization>
                </affiliation>
                <affiliation>
                   <organization>
                      <name>University of Applied Sciences</name>
                      <subdivision>
                         <name>Computer Science Department</name>
                      </subdivision>
                      <address>
                         <city>Wiesbaden</city>
                         <country>Germany</country>
                      </address>
                   </organization>
                </affiliation>
             </person>
          </contributor>
          <language>en</language>
          <script>Latn</script>
          <status>
             <stage>published</stage>
          </status>
          <copyright>
             <from>#{Date.today.year}</from>
          </copyright>
          <ext>
             <doctype>standard</doctype>
             <flavor>standoc</flavor>
          </ext>
       </bibdata>
    OUTPUT
    ret = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    expect(strip_guid(ret.at("//xmlns:bibdata").to_xml))
      .to be_xml_equivalent_to(output)
  end

  it "reads document history from YAML" do
    input = <<~INPUT
      = X
      A
      :corrected-date: 2022-10
      :no-pdf:
      :fullname: Author One
      :novalid:
      :stem:
      :docidentifier: BSI C1 {{ docnumeric }}
      :docnumber: 300

      [.preface]
      == misc-container

      === document history

      [source,yaml]
      ----
      - date:
          - type: published
            value: 2016-05
        docid:
            type: BSI
            id: A1
        amend:
           description: see Foreword
      - date:
          - type: published
            value: 2016-08
        amend:
           description: see Foreword
      - date:
          - type: published
            value: 2019-01
        docid:
            type: BSI
            id: A2
        amend:
           description: see Foreword
           classification: editorial
      - date:
          - type: published
            value: 2020-06
        docid:
            type: BSI
            id: C2
        amend:
           location: table=A.4;table=A.5
           classification:
             tag: type
             value: editorial
      - date:
          - type: published
            value: 2016-03-31
        amend:
           description: "Implementation of CEN/CENELEC correction notice March 2016: Annexes ZA, ZB and ZC updated"
           classification:
             - tag: type
               value: editorial
             - tag: impact
               value: major
           change: replace
           location:
             - annex=ZA
             - annex=ZB
             - annex=ZC
      - date:
          - type: published
            value: 2017-01-31
        amend:
           description: "Implementation of CEN/CENELEC corrigendum December 2016: European foreword and Annexes ZA, ZB and ZC corrected"
      - date:
          - type: published
            value: 2021-09-30
        relation.type: merges
        amend:
           description: |
             The following:

             * Implementation of CEN/CENELEC amendment A11:2021: European foreword and Annexes ZA and ZB revised, and Annex ZC removed.#{' '}
             * National Annex NZ added, and Amendments/corrigenda issued since publication table corrected
      - date:
        - type: published
          value: 1976-03
        docid:
          - type: BSI
            id: BS 5500
        edition: 1
      - date:
        - type: published
          value: 1982-01
        docid:
          - type: BSI
            id: BS 5500
        edition: 2
      - date:
        - type: published
          value: 1985-01
        docid:
          - type: BSI
            id: BS 5500
        edition: 3
      - date:
        - type: published
          value: 1988-01
        docid:
          - type: BSI
            id: BS 5500
        edition: 4
      - date:
        - type: published
          value: 1991-01
        docid:
          - type: BSI
            id: BS 5500
        edition: 5
      - date:
        - type: published
          value: 1994-01
        docid:
          - type: BSI
            id: BS 5500
        edition: 6
      - date:
        - type: published
          value: 1997-01
        docid:
          - type: BSI
            id: BS 5500
        edition: 7
      - date:
        - type: published
          value: 2000-01
        docid:
          - type: BSI
            id: PD 5500
        edition: 1
      - date:
        - type: published
          value: 2003-01
        docid:
          - type: BSI
            id: PD 5500
        edition: 2
      - date:
        - type: published
          value: 2006-01
        docid:
          - type: BSI
            id: PD 5500
        edition: 3
      - date:
        - type: published
          value: 2009-01
        docid:
          - type: BSI
            id: PD 5500
        edition: 4
      - date:
        - type: published
          value: 2012-01
        docid:
          - type: BSI
            id: PD 5500
        edition: 5
      - date:
        - type: published
          value: 2015-01
        docid:
          - type: BSI
            id: PD 5500
        edition: 6
      - date:
        - type: published
          value: 2018-01
        docid:
          - type: BSI
            id: PD 5500
        edition: 7
      - date:
        - type: published
          value: 2021-01
        docid:
          - type: BSI
            id: PD 5500
        edition: 8
      - date:
        - type: updated
          value: 2021-09
        - type: implemented
          value: 2022-01
        docid:
          - type: BSI
            id: Amendment 1, tagged
        amend:
          description: SEE FOREWORD
      - date:
        - type: updated
          value: 2022-09
        - type: implemented
          value: 2023-01
        docid:
          - type: BSI
            id: Amendment 2, tagged
        amend:
          description: SEE FOREWORD
      ----
    INPUT
    output = <<~OUTPUT
      <bibdata type="standard">
         <title language="en" type="main">X</title>
         <docidentifier primary="true">BSI C1 300</docidentifier>
         <docnumber>300</docnumber>
         <date type="corrected">
            <on>2022-10</on>
         </date>
         <contributor>
            <role type="author"/>
            <person>
               <name>
                  <completename>Author One</completename>
               </name>
            </person>
         </contributor>
         <language>en</language>
         <script>Latn</script>
         <status>
            <stage>published</stage>
         </status>
         <copyright>
            <from>#{Date.today.year}</from>
         </copyright>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">A1</docidentifier>
               <date type="published">
                  <on>2016-05</on>
               </date>
               <amend change="modify">
                  <description>
                     <p id="_">see Foreword</p>
                  </description>
               </amend>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="">BSI C1 300</docidentifier>
               <date type="published">
                  <on>2016-08</on>
               </date>
               <amend change="modify">
                  <description>
                     <p id="_">see Foreword</p>
                  </description>
               </amend>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">A2</docidentifier>
               <date type="published">
                  <on>2019-01</on>
               </date>
               <amend change="modify">
                  <description>
                     <p id="_">see Foreword</p>
                  </description>
                  <classification>
                     <tag>default</tag>
                     <value>editorial</value>
                  </classification>
               </amend>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">C2</docidentifier>
               <date type="published">
                  <on>2020-06</on>
               </date>
               <amend change="modify">
                  <location>
                     <localityStack connective="and">
                        <locality type="table">
                           <referenceFrom>A.4</referenceFrom>
                        </locality>
                     </localityStack>
                     <localityStack connective="and">
                        <locality type="table">
                           <referenceFrom>A.5</referenceFrom>
                        </locality>
                     </localityStack>
                  </location>
                  <classification>
                     <tag>type</tag>
                     <value>editorial</value>
                  </classification>
               </amend>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="">BSI C1 300</docidentifier>
               <date type="published">
                  <on>2016-03-31</on>
               </date>
               <amend change="replace">
                  <description>
                     <p id="_">Implementation of CEN/CENELEC correction notice March 2016: Annexes ZA, ZB and ZC updated</p>
                  </description>
                  <location>
                     <localityStack>
                        <locality type="annex">
                           <referenceFrom>ZA</referenceFrom>
                        </locality>
                     </localityStack>
                     <localityStack>
                        <locality type="annex">
                           <referenceFrom>ZB</referenceFrom>
                        </locality>
                     </localityStack>
                     <localityStack>
                        <locality type="annex">
                           <referenceFrom>ZC</referenceFrom>
                        </locality>
                     </localityStack>
                  </location>
                  <classification>
                     <tag>type</tag>
                     <value>editorial</value>
                  </classification>
                  <classification>
                     <tag>impact</tag>
                     <value>major</value>
                  </classification>
               </amend>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="">BSI C1 300</docidentifier>
               <date type="published">
                  <on>2017-01-31</on>
               </date>
               <amend change="modify">
                  <description>
                     <p id="_">Implementation of CEN/CENELEC corrigendum December 2016: European foreword and Annexes ZA, ZB and ZC corrected</p>
                  </description>
               </amend>
            </bibitem>
         </relation>
         <relation type="merges">
            <bibitem>
               <docidentifier type="">BSI C1 300</docidentifier>
               <date type="published">
                  <on>2021-09-30</on>
               </date>
               <amend change="modify">
                  <description>
                     <p id="_">The following:</p>
                     <ul id="_">
                        <li>
                           <p id="_">Implementation of CEN/CENELEC amendment A11:2021: European foreword and Annexes ZA and ZB revised, and Annex ZC removed.</p>
                        </li>
                        <li>
                           <p id="_">National Annex NZ added, and Amendments/corrigenda issued since publication table corrected</p>
                        </li>
                     </ul>
                  </description>
               </amend>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">BS 5500</docidentifier>
               <date type="published">
                  <on>1976-03</on>
               </date>
               <edition>1</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">BS 5500</docidentifier>
               <date type="published">
                  <on>1982-01</on>
               </date>
               <edition>2</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">BS 5500</docidentifier>
               <date type="published">
                  <on>1985-01</on>
               </date>
               <edition>3</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">BS 5500</docidentifier>
               <date type="published">
                  <on>1988-01</on>
               </date>
               <edition>4</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">BS 5500</docidentifier>
               <date type="published">
                  <on>1991-01</on>
               </date>
               <edition>5</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">BS 5500</docidentifier>
               <date type="published">
                  <on>1994-01</on>
               </date>
               <edition>6</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">BS 5500</docidentifier>
               <date type="published">
                  <on>1997-01</on>
               </date>
               <edition>7</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">PD 5500</docidentifier>
               <date type="published">
                  <on>2000-01</on>
               </date>
               <edition>1</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">PD 5500</docidentifier>
               <date type="published">
                  <on>2003-01</on>
               </date>
               <edition>2</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">PD 5500</docidentifier>
               <date type="published">
                  <on>2006-01</on>
               </date>
               <edition>3</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">PD 5500</docidentifier>
               <date type="published">
                  <on>2009-01</on>
               </date>
               <edition>4</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">PD 5500</docidentifier>
               <date type="published">
                  <on>2012-01</on>
               </date>
               <edition>5</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">PD 5500</docidentifier>
               <date type="published">
                  <on>2015-01</on>
               </date>
               <edition>6</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">PD 5500</docidentifier>
               <date type="published">
                  <on>2018-01</on>
               </date>
               <edition>7</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">PD 5500</docidentifier>
               <date type="published">
                  <on>2021-01</on>
               </date>
               <edition>8</edition>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">Amendment 1, tagged</docidentifier>
               <date type="updated">
                  <on>2021-09</on>
               </date>
               <date type="implemented">
                  <on>2022-01</on>
               </date>
               <amend change="modify">
                  <description>
                     <p id="_">SEE FOREWORD</p>
                  </description>
               </amend>
            </bibitem>
         </relation>
         <relation type="updatedBy">
            <bibitem>
               <docidentifier type="BSI">Amendment 2, tagged</docidentifier>
               <date type="updated">
                  <on>2022-09</on>
               </date>
               <date type="implemented">
                  <on>2023-01</on>
               </date>
               <amend change="modify">
                  <description>
                     <p id="_">SEE FOREWORD</p>
                  </description>
               </amend>
            </bibitem>
         </relation>
         <ext>
            <doctype>standard</doctype>
            <flavor>standoc</flavor>
         </ext>
      </bibdata>
    OUTPUT
    ret = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    expect(strip_guid(ret.at("//xmlns:bibdata").to_xml))
      .to be_xml_equivalent_to(output)
  end
end
