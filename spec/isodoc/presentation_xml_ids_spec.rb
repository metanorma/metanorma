require "spec_helper"

RSpec.describe IsoDoc do
  it "manipulates identifier attributes in Presentation XML" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections>
          <clause id="A"/>
          <clause id="B" anchor="C"/>
          <clause id="D" anchor="Löwe">
            <xref target="Löwe"/>
          </clause>
        </sections>
      </iso-standard>
    INPUT
    output = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">Table of contents</fmt-title>
             </clause>
          </preface>
          <sections>
             <clause id="A" semx-id="A" displayorder="2">
                <fmt-title id="_" depth="1">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="A">1</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                </fmt-title>
                <fmt-xref-label>
                   <span class="fmt-element-name">Clause</span>
                   <semx element="autonum" source="A">1</semx>
                </fmt-xref-label>
             </clause>
             <clause id="C" anchor="C" semx-id="B" displayorder="3">
                <fmt-title id="_" depth="1">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="C">2</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                </fmt-title>
                <fmt-xref-label>
                   <span class="fmt-element-name">Clause</span>
                   <semx element="autonum" source="C">2</semx>
                </fmt-xref-label>
             </clause>
             <clause id="Löwe" anchor="Löwe" semx-id="D" displayorder="4">
                <fmt-title id="_" depth="1">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="Löwe">3</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                </fmt-title>
                <fmt-xref-label>
                   <span class="fmt-element-name">Clause</span>
                   <semx element="autonum" source="Löwe">3</semx>
                </fmt-xref-label>
                <xref target="Löwe" id="_"/>
                <semx element="xref" source="_">
                   <fmt-xref target="Löwe">
                      <span class="fmt-element-name">Clause</span>
                      <semx element="autonum" source="Löwe">3</semx>
                   </fmt-xref>
                </semx>
             </clause>
          </sections>
       </iso-standard>
    OUTPUT
    expect(IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)
      .sub(%r{<localized-strings>.*</localized-strings>}m, "")
      .gsub(%r("_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"), '"_"'))
      .to be_xml_equivalent_to output
  end

  it "uses content GUIDs in Presentation XML" do
    input = <<~INPUT
      <standard-document xmlns="https://www.metanorma.org/ns/standoc" type="semantic">
            <bibdata/>
      <preface>
      <floating-title>FL 7</p>
      <executivesummary/>
      <floating-title>FL 0</p>
      <acknowledgements/>
      <floating-title>FL 1</p>
      <floating-title>FL 2</p>
      <introduction/>
      <floating-title>FL 3</p>
      <floating-title>FL 4</p>
      <foreword><title>Foreword 1</title></foreword>
      <floating-title>FL 5</p>
      <foreword><title>Foreword 2</title></foreword>
      <floating-title>FL 6</p>
      <abstract/>
      </preface>
      </standard-document>
    INPUT
    presxml = <<~OUTPUT
      <standard-document xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
         <bibdata/>
         <preface>
            <clause type="toc" id="_2c4560a5-14dd-43c0-2c11-0cefef1da23d" displayorder="1">
               <fmt-title depth="1" id="_223979b5-06e9-1702-a413-eb4c104f0500">Table of contents</fmt-title>
            </clause>
            <floating-title original-id="_8b87c7e8-d8a3-112a-745f-ba75f1c9162f">FL 6</floating-title>
            <p id="_5b5447e6-f8e8-3804-f14b-b5bd7be17220" type="floating-title" displayorder="2">
               <semx element="floating-title" source="_5b5447e6-f8e8-3804-f14b-b5bd7be17220">FL 6</semx>
            </p>
            <abstract id="_c2fe3905-d5fb-9143-9ee6-88771957017c" displayorder="3"/>
            <floating-title original-id="_4e712ec2-0693-81b3-220f-740987e618ed">FL 3</floating-title>
            <p id="_93ba11e9-c175-5279-e7de-d10adc1191ea" type="floating-title" displayorder="4">
               <semx element="floating-title" source="_93ba11e9-c175-5279-e7de-d10adc1191ea">FL 3</semx>
            </p>
            <floating-title original-id="_8afe8529-440c-efd3-f641-70a0e6c39a03">FL 4</floating-title>
            <p id="_af442974-931c-95a8-3e6c-9603af61e655" type="floating-title" displayorder="5">
               <semx element="floating-title" source="_af442974-931c-95a8-3e6c-9603af61e655">FL 4</semx>
            </p>
            <foreword id="_214d5310-0ef7-6966-f2e3-b63aac674cf9" displayorder="6">
               <title id="_ea6a8020-055f-d7c4-e238-42d2d4835e1b">Foreword 1</title>
               <fmt-title depth="1" id="_8db37291-d3be-9ad7-377a-c6614d445ee8">
                  <semx element="title" source="_ea6a8020-055f-d7c4-e238-42d2d4835e1b">Foreword 1</semx>
               </fmt-title>
            </foreword>
            <floating-title original-id="_76d14e51-4bc8-ed93-c234-343260f12a14">FL 5</floating-title>
            <p id="_bcfcc77b-a31f-a714-2b16-6cff89ac6fa5" type="floating-title" displayorder="7">
               <semx element="floating-title" source="_bcfcc77b-a31f-a714-2b16-6cff89ac6fa5">FL 5</semx>
            </p>
            <foreword id="_607f8d9e-af8b-1505-768e-bdf93e1817b2" displayorder="8">
               <title id="_dd5de381-3518-14bb-fdb0-0d41ded9936b">Foreword 2</title>
               <fmt-title depth="1" id="_250bae1d-e418-6bde-e5da-1e77a32ea5a6">
                  <semx element="title" source="_dd5de381-3518-14bb-fdb0-0d41ded9936b">Foreword 2</semx>
               </fmt-title>
            </foreword>
            <floating-title original-id="_3322298f-9844-1a47-6cf2-db9d25b575f4">FL 1</floating-title>
            <p id="_9922837a-c9ce-3047-55e0-5a34ef83ef7c" type="floating-title" displayorder="9">
               <semx element="floating-title" source="_9922837a-c9ce-3047-55e0-5a34ef83ef7c">FL 1</semx>
            </p>
            <floating-title original-id="_8ed657d3-1253-c59c-cfba-194b22902a86">FL 2</floating-title>
            <p id="_dfcfb931-f6fa-bca3-4695-2259b9392ec9" type="floating-title" displayorder="10">
               <semx element="floating-title" source="_dfcfb931-f6fa-bca3-4695-2259b9392ec9">FL 2</semx>
            </p>
            <introduction id="_67e5ecb1-a92a-0dfe-76e0-a4240b0c3009" displayorder="11"/>
            <floating-title original-id="_8d4171e6-f4cd-073e-c38a-199d67a0e75c">FL 0</floating-title>
            <p id="_e027fc02-4cce-6c42-7d34-37ff8581aaf6" type="floating-title" displayorder="12">
               <semx element="floating-title" source="_e027fc02-4cce-6c42-7d34-37ff8581aaf6">FL 0</semx>
            </p>
            <acknowledgements id="_fc075cc9-a253-a3d8-c0e6-cd0e5e473b83" displayorder="13"/>
            <floating-title original-id="_abc76a59-c091-25d9-7ed5-f02ec1dcadba">FL 7</floating-title>
            <p id="_5a1b1e81-ec83-2061-5774-d87335c53fd7" type="floating-title" displayorder="14">
               <semx element="floating-title" source="_5a1b1e81-ec83-2061-5774-d87335c53fd7">FL 7</semx>
            </p>
            <executivesummary id="_cd1b0165-0e10-cffb-8e28-6e7f3e49d3ee" displayorder="15"/>
         </preface>
      </standard-document>
    OUTPUT
    expect(IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
    presxml = <<~OUTPUT
      <standard-document xmlns="https://www.metanorma.org/ns/standoc" document_suffix="doc001" type="presentation">
         <bibdata/>
         <preface>
            <clause type="toc" id="_2c4560a5-14dd-43c0-2c11-0cefef1da23d_doc001" displayorder="1">
               <fmt-title depth="1" id="_223979b5-06e9-1702-a413-eb4c104f0500_doc001">Table of contents</fmt-title>
            </clause>
            <floating-title original-id="_8b87c7e8-d8a3-112a-745f-ba75f1c9162f_doc001">FL 6</floating-title>
            <p id="_5b5447e6-f8e8-3804-f14b-b5bd7be17220_doc001" type="floating-title" displayorder="2">
               <semx element="floating-title" source="_5b5447e6-f8e8-3804-f14b-b5bd7be17220_doc001">FL 6</semx>
            </p>
            <abstract id="_c2fe3905-d5fb-9143-9ee6-88771957017c_doc001" displayorder="3"/>
            <floating-title original-id="_4e712ec2-0693-81b3-220f-740987e618ed_doc001">FL 3</floating-title>
            <p id="_93ba11e9-c175-5279-e7de-d10adc1191ea_doc001" type="floating-title" displayorder="4">
               <semx element="floating-title" source="_93ba11e9-c175-5279-e7de-d10adc1191ea_doc001">FL 3</semx>
            </p>
            <floating-title original-id="_8afe8529-440c-efd3-f641-70a0e6c39a03_doc001">FL 4</floating-title>
            <p id="_af442974-931c-95a8-3e6c-9603af61e655_doc001" type="floating-title" displayorder="5">
               <semx element="floating-title" source="_af442974-931c-95a8-3e6c-9603af61e655_doc001">FL 4</semx>
            </p>
            <foreword id="_214d5310-0ef7-6966-f2e3-b63aac674cf9_doc001" displayorder="6">
               <title id="_ea6a8020-055f-d7c4-e238-42d2d4835e1b_doc001">Foreword 1</title>
               <fmt-title depth="1" id="_8db37291-d3be-9ad7-377a-c6614d445ee8_doc001">
                  <semx element="title" source="_ea6a8020-055f-d7c4-e238-42d2d4835e1b_doc001">Foreword 1</semx>
               </fmt-title>
            </foreword>
            <floating-title original-id="_76d14e51-4bc8-ed93-c234-343260f12a14_doc001">FL 5</floating-title>
            <p id="_bcfcc77b-a31f-a714-2b16-6cff89ac6fa5_doc001" type="floating-title" displayorder="7">
               <semx element="floating-title" source="_bcfcc77b-a31f-a714-2b16-6cff89ac6fa5_doc001">FL 5</semx>
            </p>
            <foreword id="_607f8d9e-af8b-1505-768e-bdf93e1817b2_doc001" displayorder="8">
               <title id="_dd5de381-3518-14bb-fdb0-0d41ded9936b_doc001">Foreword 2</title>
               <fmt-title depth="1" id="_250bae1d-e418-6bde-e5da-1e77a32ea5a6_doc001">
                  <semx element="title" source="_dd5de381-3518-14bb-fdb0-0d41ded9936b_doc001">Foreword 2</semx>
               </fmt-title>
            </foreword>
            <floating-title original-id="_3322298f-9844-1a47-6cf2-db9d25b575f4_doc001">FL 1</floating-title>
            <p id="_9922837a-c9ce-3047-55e0-5a34ef83ef7c_doc001" type="floating-title" displayorder="9">
               <semx element="floating-title" source="_9922837a-c9ce-3047-55e0-5a34ef83ef7c_doc001">FL 1</semx>
            </p>
            <floating-title original-id="_8ed657d3-1253-c59c-cfba-194b22902a86_doc001">FL 2</floating-title>
            <p id="_dfcfb931-f6fa-bca3-4695-2259b9392ec9_doc001" type="floating-title" displayorder="10">
               <semx element="floating-title" source="_dfcfb931-f6fa-bca3-4695-2259b9392ec9_doc001">FL 2</semx>
            </p>
            <introduction id="_67e5ecb1-a92a-0dfe-76e0-a4240b0c3009_doc001" displayorder="11"/>
            <floating-title original-id="_8d4171e6-f4cd-073e-c38a-199d67a0e75c_doc001">FL 0</floating-title>
            <p id="_e027fc02-4cce-6c42-7d34-37ff8581aaf6_doc001" type="floating-title" displayorder="12">
               <semx element="floating-title" source="_e027fc02-4cce-6c42-7d34-37ff8581aaf6_doc001">FL 0</semx>
            </p>
            <acknowledgements id="_fc075cc9-a253-a3d8-c0e6-cd0e5e473b83_doc001" displayorder="13"/>
            <floating-title original-id="_abc76a59-c091-25d9-7ed5-f02ec1dcadba_doc001">FL 7</floating-title>
            <p id="_5a1b1e81-ec83-2061-5774-d87335c53fd7_doc001" type="floating-title" displayorder="14">
               <semx element="floating-title" source="_5a1b1e81-ec83-2061-5774-d87335c53fd7_doc001">FL 7</semx>
            </p>
            <executivesummary id="_cd1b0165-0e10-cffb-8e28-6e7f3e49d3ee_doc001" displayorder="15"/>
         </preface>
      </standard-document>
    OUTPUT
    expect(IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input.sub("<standard-document ",
                                 "<standard-document document_suffix='doc001' "), true)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
  end

  it "validates on duplicate identifiers" do
    FileUtils.rm_f "test.presentation.xml"
    log = Metanorma::Utils::Log.new
    IsoDoc::PresentationXMLConvert.new({ filename: "test", log: log }
      .merge(presxml_options))
      .convert("test", <<~INPUT, false)
                <iso-standard xmlns="http://riboseinc.com/isoxml">
                <bibdata>
                <title language="en">test</title>
                </bibdata>
            <preface><foreword>
            <note>
          <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83e">These results are based on a study carried out on three different types of kernel.</p>
          <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83f">These results are based on a study carried out on three different types of kernel.</p>
        </note>
            </foreword></preface>
            </iso-standard>
    INPUT
    expect(File.exist?("test.presentation.xml")).to be true
    expect(log.abort_messages).to be_empty
    log = Metanorma::Utils::Log.new
    IsoDoc::PresentationXMLConvert.new({ filename: "test", log: log }
      .merge(presxml_options))
      .convert("test", <<~INPUT, false)
                <iso-standard xmlns="http://riboseinc.com/isoxml">
                <bibdata>
                <title language="en">test</title>
                </bibdata>
            <preface><foreword>
            <note>
          <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83e">These results are based on a study carried out on three different types of kernel.</p>
          <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83e">These results are based on a study carried out on three different types of kernel.</p>
        </note>
            </foreword></preface>
            </iso-standard>
    INPUT
    expect(File.exist?("test.presentation.xml")).to be true
    expect(log.abort_messages).not_to be_empty
    expect(log.abort_messages.first).to eq "ID _f06fd0d1-a203-4f3d-a515-0bdba0f8d83e has already been used at line 7"
  end

  it "validates on undefined IDREF" do
    FileUtils.rm_f "test.presentation.xml"
    FileUtils.rm_f "test.html.err"
    log = Metanorma::Utils::Log.new
    IsoDoc::PresentationXMLConvert.new({ filename: "test", log: log }
      .merge(presxml_options))
      .convert("test", <<~INPUT, false)
                <iso-standard xmlns="http://riboseinc.com/isoxml">
                <bibdata>
                <title language="en">test</title>
                </bibdata>
            <preface><foreword>
            <note>
            <title id="A">Hello</title>
            <fmt-title source="A">Hello</fmt-title>
          <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83e">These results are based on a study carried out on three different types of kernel.</p>
        </note>
            </foreword></preface>
            </iso-standard>
    INPUT
    expect(File.exist?("test.presentation.xml")).to be true
    expect(log.abort_messages).to be_empty
    log.write_diagnostics("test")
    html = diagnostics_text
    expect(html).not_to include "is not defined in the document"

    log = Metanorma::Utils::Log.new
    FileUtils.rm_f "test.presentation.xml"
    FileUtils.rm_f "test.html.err"
    IsoDoc::PresentationXMLConvert.new({ filename: "test", log: log }
      .merge(presxml_options))
      .convert("test", <<~INPUT, false)
                    <iso-standard xmlns="http://riboseinc.com/isoxml">
                <bibdata>
                <title language="en">test</title>
                </bibdata>
            <preface><foreword>
            <note>
            <title id="A">Hello</title>
            <fmt-title source="B">Hello</fmt-title>
          <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83e">These results are based on a study carried out on three different types of kernel.</p>
        </note>
            </foreword></preface>
            </iso-standard>
    INPUT
    expect(File.exist?("test.presentation.xml")).to be true
    expect(log.abort_messages).to be_empty
    log.write_diagnostics("test")
    html = diagnostics_text
    expect(html).to include "Anchor B pointed to by fmt-title is not defined in the document"
  end

  it "processes duplicate ids between Semantic and Presentation XML titles" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
           <sections>
           <clause id="A1">
           <title>Title <bookmark id="A2"/> <index><primary>title</primary></index></title>
           </clause>
           </sections>
      </iso-standard>
    INPUT
    output = <<~OUTPUT
         <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
             <preface>
                <clause type="toc" id="_" displayorder="1">
                   <fmt-title id="_" depth="1">Table of contents</fmt-title>
                </clause>
             </preface>
             <sections>
                <clause id="A1" displayorder="2">
                   <title id="_">
                      Title
                      <bookmark original-id="A2"/>
                   </title>
                   <fmt-title id="_" depth="1">
                      <span class="fmt-caption-label">
                         <semx element="autonum" source="A1">1</semx>
                         <span class="fmt-clause-delim">.</span>
                      </span>
                      <span class="fmt-caption-delim">
                         <tab/>
                      </span>
                      <semx element="title" source="_">
                         Title
                         <bookmark id="A2"/>
                         <bookmark id="_"/>
                      </semx>
                   </fmt-title>
                   <fmt-xref-label>
                      <span class="fmt-element-name">Clause</span>
                      <semx element="autonum" source="A1">1</semx>
                   </fmt-xref-label>
                </clause>
             </sections>
                   <indexsect id="_" displayorder="3">
         <fmt-title id="_">Index</fmt-title>
         <ul>
            <li id="_">
               <fmt-name id="_">
                  <semx element="autonum" source="_">—</semx>
               </fmt-name>
               title,
               <xref target="_" pagenumber="true" id="_"/>
               <semx element="xref" source="_">
                  <fmt-xref target="_" pagenumber="true">
                     <span class="fmt-element-name">Clause</span>
                     <semx element="autonum" source="A1">1</semx>
                  </fmt-xref>
               </semx>
            </li>
         </ul>
      </indexsect>
          </iso-standard>
    OUTPUT
    expect(strip_guid(IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)))
      .to be_xml_equivalent_to output
  end

  it "sanitises every indexed anchor attribute and leaves foreign namespaces alone" do
    pairs = Metanorma::Utils.anchor_attributes
    by_name = pairs.group_by(&:first)
    body = by_name.map do |name, ps|
      attrs = ps.map { |_elem, attr| %(#{attr}="a b") }.join(" ")
      "<#{name} #{attrs}/>"
    end.join
    doc = Moxml.parse(<<~XML)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections>#{body}
          <xref xmlns="urn:foreign" to="a b"/>
          <f:xref xmlns:f="urn:prefixed" to="a b"/>
        </sections>
      </iso-standard>
    XML
    IsoDoc::PresentationXMLConvert.new(presxml_options).anchor_sanitise(doc)
    doc.xpath("//xmlns:*").each do |node|
      by_name[node.name]&.each do |_elem, attr|
        expect(node[attr]).to eq "a_b"
      end
    end
    foreign = doc.root.each_node.select do |node|
      node.is_a?(Moxml::Element) && node["to"] == "a b"
    end
    expect(foreign.size).to eq 2
  end

  it "validates every indexed anchor attribute in pair order" do
    doc = Moxml.parse(<<~XML)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections>
          <annotation from="ann-from" to="ann-to"/>
          <xref to="xref-to" target="xref-target"/>
          <eref bibitemid="eref-bib"/>
          <fmt-title source="fmt-title-src"/>
          <fmt-annotation-end start="ann-end-start" target="ann-end-target"/>
          <xref to=""/>
          <xref xmlns="urn:foreign" to="foreign-to"/>
          <f:xref xmlns:f="urn:prefixed" to="prefixed-to"/>
        </sections>
      </iso-standard>
    XML
    log = Metanorma::Utils::Log.new
    conv = IsoDoc::PresentationXMLConvert
      .new({ filename: "test", log: log }.merge(presxml_options))
    conv.repeat_id_validate(doc)
    conv.orig_id_cleanup(doc)
    conv.idref_validate(doc)
    errors = log.messages.select { |m| m[:error_id] == "ISODOC_1" }
      .map { |m| m[:error] }
    expect(errors).to eq [
      "Anchor ann-from pointed to by annotation is not defined in the document",
      "Anchor ann-to pointed to by annotation is not defined in the document",
      "Anchor xref-to pointed to by xref is not defined in the document",
      "Anchor eref-bib pointed to by eref is not defined in the document",
      "Anchor xref-target pointed to by xref is not defined in the document",
      "Anchor fmt-title-src pointed to by fmt-title is not defined in the document",
      "Anchor ann-end-start pointed to by fmt-annotation-end is not defined in the document",
      "Anchor ann-end-target pointed to by fmt-annotation-end is not defined in the document",
    ]
  end

  it "rewrites every indexed anchor attribute to its contenthash id" do
    pairs = Metanorma::Utils.anchor_attributes(presxml: true)
    body = pairs.group_by(&:first).map do |name, ps|
      attrs = ps.map { |_elem, attr| %(#{attr}="old") }.join(" ")
      "<#{name} #{attrs}/>"
    end.join
    doc = Moxml.parse(<<~XML)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections>#{body}</sections>
      </iso-standard>
    XML
    IsoDoc::PresentationXMLConvert.new(presxml_options)
      .xref_new_contenthash_id(doc, { "old" => "new" })
    pairs.each do |elem, attr|
      doc.xpath("//xmlns:#{elem}").each do |node|
        expect(node[attr]).to eq "new"
      end
    end
  end

  it "leaves foreign anchor attributes and unknown values alone" do
    doc = Moxml.parse(<<~XML)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections>
          <xref to="keep"/>
          <xref xmlns="urn:foreign" to="old"/>
          <f:xref xmlns:f="urn:prefixed" to="old"/>
        </sections>
      </iso-standard>
    XML
    IsoDoc::PresentationXMLConvert.new(presxml_options)
      .xref_new_contenthash_id(doc, { "old" => "new" })
    expect(doc.at("//xmlns:xref")["to"]).to eq "keep"
    untouched = doc.root.each_node.select do |node|
      node.is_a?(Moxml::Element) && node["to"] == "old"
    end
    expect(untouched.size).to eq 2
  end
end
