require "spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe IsoDoc do
  it "processes IsoXML footnotes" do
    mock_uuid_increment
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata>
      <title><fn reference="43"><p>C</p></fn></title>
      </bibdata>
      <boilerplate>
      <copyright-statement>
      <clause><title><fn reference="44"><p>D</p></fn><</title>
      </clause>
      </copyright-statement>
      </boilerplate>
          <preface>
          <foreword id="F"><title>Foreword</title>
          <p>A.<fn reference="2">
        <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Formerly denoted as 15 % (m/m).</p>
      </fn></p>
          <p>B.<fn reference="2">
        <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Formerly denoted as 15 % (m/m).</p>
      </fn></p>
          <p>C.<fn reference="1">
        <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Hello! denoted as 15 % (m/m).</p>
      </fn></p>
          </foreword>
          </preface>
          <sections>
          <clause id="A">
          A.<fn reference="42">
          <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Third footnote.</p>
      </fn></p>
          <p>B.<fn reference="2">
        <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Formerly denoted as 15 % (m/m).</p>
      </fn><fn reference="1">
        <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Hello! denoted as 15 % (m/m).</p>
      </fn></p>
          </clause>
          <bibliography><references id="_normative_references" obligation="informative" normative="true"><title>Normative References</title>
          <p>The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
      <bibitem id="ISO712" type="standard">
        <title format="text/plain">Cereals or cereal products</title>
        <title type="main" format="text/plain">Cereals and cereal products<fn reference="7">
        <p id="_1e228e29-baef-4f38-b048-b05a051747e4">ISO is a standards organisation.</p>
      </fn></title>
        <docidentifier type="ISO">ISO 712</docidentifier>
        <contributor>
          <role type="publisher"/>
          <organization>
            <name>International Organization for Standardization</name>
          </organization>
        </contributor>
      </bibitem>
      </references>
      </bibliography>
          </iso-standard>
    INPUT
    presxml = <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <bibdata>
            <title>
              <fn id="_1" original-reference="43">
                <p>C</p>
              </fn>
            </title>
          </bibdata>
          <boilerplate>
            <copyright-statement>
              <clause id="_2">
                <title id="_12">
                  <fn original-id="_3" original-reference="44">
                    <p>D</p>
                  </fn>
                </title>
                <fmt-title depth="1" id="_22">
                  <semx element="title" source="_12">
                    <fn reference="1" id="_3" original-reference="44" target="_17">
                      <p>D</p>
                      <fmt-fn-label>
                        <span class="fmt-caption-label">
                          <sup>
                            <semx element="autonum" source="_3">1</semx>
                          </sup>
                        </span>
                      </fmt-fn-label>
                    </fn>
                  </semx>
                </fmt-title>
              </clause>
            </copyright-statement>
          </boilerplate>
          <preface>
            <clause type="toc" id="_11" displayorder="1">
              <fmt-title depth="1" id="_23">Table of contents</fmt-title>
            </clause>
            <foreword id="F" displayorder="2">
              <title id="_14">Foreword</title>
              <fmt-title depth="1" id="_24">
                <semx element="title" source="_14">Foreword</semx>
              </fmt-title>
              <p>A.<fn reference="2" id="_4" original-reference="2" target="_18"><p original-id="_">Formerly denoted as 15 % (m/m).</p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_4">2</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      </p>
              <p>B.<fn reference="2" id="_5" original-reference="2" target="_18"><p id="_">Formerly denoted as 15 % (m/m).</p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_5">2</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      </p>
              <p>C.<fn reference="3" id="_6" original-reference="1" target="_19"><p original-id="_">Hello! denoted as 15 % (m/m).</p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_6">3</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      </p>
            </foreword>
          </preface>
          <sections>
            <clause id="A" displayorder="5"><fmt-title depth="1" id="_25"><span class="fmt-caption-label"><semx element="autonum" source="A">2</semx><span class="fmt-clause-delim">.</span></span>
      </fmt-title>
      <fmt-xref-label><span class="fmt-element-name">Clause</span><semx element="autonum" source="A">2</semx></fmt-xref-label>
          A.<fn reference="5" id="_7" original-reference="42" target="_21"><p original-id="_">Third footnote.</p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_7">5</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      </clause>
            <p displayorder="3">B.<fn reference="2" id="_8" original-reference="2" target="_18"><p id="_">Formerly denoted as 15 % (m/m).</p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_8">2</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      <fn reference="3" id="_9" original-reference="1" target="_19"><p id="_">Hello! denoted as 15 % (m/m).</p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_9">3</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      </p>
            <references id="_normative_references" obligation="informative" normative="true" displayorder="4">
              <title id="_16">Normative References</title>
              <fmt-title depth="1" id="_26">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="_normative_references">1</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_16">Normative References</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">Clause</span>
                <semx element="autonum" source="_normative_references">1</semx>
              </fmt-xref-label>
              <p>The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
              <bibitem id="ISO712" type="standard">
                <biblio-tag>ISO 712, </biblio-tag>
                <formattedref><em>Cereals and cereal products<fn reference="4" id="_10" original-reference="7" target="_20"><p original-id="_">ISO is a standards organisation.</p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_10">4</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      </em>. International Organization for Standardization.</formattedref>
                <title format="text/plain">Cereals or cereal products</title>
                <title type="main" format="text/plain">Cereals and cereal products<fn id="_10" original-reference="7"><p id="_">ISO is a standards organisation.</p></fn>
      </title>
                <docidentifier type="ISO">ISO 712</docidentifier>
                <docidentifier scope="biblio-tag">ISO 712</docidentifier>
                <contributor>
                  <role type="publisher"/>
                  <organization>
                    <name>International Organization for Standardization</name>
                  </organization>
                </contributor>
              </bibitem>
            </references>
          </sections>
          <bibliography/>
          <fmt-footnote-container>
            <fmt-fn-body id="_17" target="_3" reference="1">
              <semx element="fn" source="_3">
                <p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_3">1</semx></sup>
      </span>
      <span class="fmt-caption-delim"><tab/></span>
      </fmt-fn-label>D</p>
              </semx>
            </fmt-fn-body>
            <fmt-fn-body id="_18" target="_4" reference="2">
              <semx element="fn" source="_4">
                <p id="_"><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_4">2</semx></sup>
      </span>
      <span class="fmt-caption-delim"><tab/></span>
      </fmt-fn-label>Formerly denoted as 15 % (m/m).</p>
              </semx>
            </fmt-fn-body>
            <fmt-fn-body id="_19" target="_6" reference="3">
              <semx element="fn" source="_6">
                <p id="_"><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_6">3</semx></sup>
      </span>
      <span class="fmt-caption-delim"><tab/></span>
      </fmt-fn-label>Hello! denoted as 15 % (m/m).</p>
              </semx>
            </fmt-fn-body>
            <fmt-fn-body id="_20" target="_10" reference="4">
              <semx element="fn" source="_10">
                <p id="_"><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_10">4</semx></sup>
      </span>
      <span class="fmt-caption-delim"><tab/></span>
      </fmt-fn-label>ISO is a standards organisation.</p>
              </semx>
            </fmt-fn-body>
            <fmt-fn-body id="_21" target="_7" reference="5">
              <semx element="fn" source="_7">
                <p id="_"><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_7">5</semx></sup>
      </span>
      <span class="fmt-caption-delim"><tab/></span>
      </fmt-fn-label>Third footnote.</p>
              </semx>
            </fmt-fn-body>
          </fmt-footnote-container>
        </iso-standard>
    INPUT
    doc = <<~OUTPUT
       <body lang="EN-US" link="blue" vlink="#954F72" xml:lang="EN-US">
         <div class="WordSection1">
           <p> </p>
         </div>
         <p class="section-break">
           <br clear="all" class="section"/>
         </p>
         <div class="WordSection2">
           <div class="authority">
             <div class="boilerplate-copyright">
               <div id="_2">
                 <h1>
                   <span style="mso-bookmark:_Ref" class="MsoFootnoteReference">
                     <a class="FootnoteRef" epub:type="footnote" href="#ftn_17">1</a>
                   </span>
                 </h1>
               </div>
             </div>
           </div>
           <p class="page-break">
             <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
           </p>
           <div id="_11" class="TOC">
             <p class="zzContents">Table of contents</p>
           </div>
           <p class="page-break">
             <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
           </p>
           <div id="F">
             <h1 class="ForewordTitle">Foreword</h1>
             <p>A.<span style="mso-bookmark:_Ref" class="MsoFootnoteReference"><a class="FootnoteRef" epub:type="footnote" href="#ftn_18">2</a></span></p>
             <p>B.<span class="MsoFootnoteReference"><span style="mso-element:field-begin"></span> NOTEREF _Ref \\f \\h<span style="mso-element:field-separator"></span>2<span style="mso-element:field-end"></span></span></p>
             <p>C.<span style="mso-bookmark:_Ref" class="MsoFootnoteReference"><a class="FootnoteRef" epub:type="footnote" href="#ftn_19">3</a></span></p>
           </div>
           <p> </p>
         </div>
         <p class="section-break">
           <br clear="all" class="section"/>
         </p>
         <div class="WordSection3">
           <p>B.<span class="MsoFootnoteReference"><span style="mso-element:field-begin"></span> NOTEREF _Ref \\f \\h<span style="mso-element:field-separator"></span>2<span style="mso-element:field-end"></span></span><span class="MsoFootnoteReference"><span style="mso-element:field-begin"></span> NOTEREF _Ref \\f \\h<span style="mso-element:field-separator"></span>3<span style="mso-element:field-end"></span></span></p>
           <div>
             <h1>1<span class="fmt-clause-delim">.</span><span style="mso-tab-count:1">  </span>Normative References</h1>
             <p>The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
             <p id="ISO712" class="NormRef">ISO 712, <i>Cereals and cereal products<span style="mso-bookmark:_Ref" class="MsoFootnoteReference"><a class="FootnoteRef" epub:type="footnote" href="#ftn_20">4</a></span></i>. International Organization for Standardization.</p>
           </div>
           <div id="A">
             <h1>2<span class="fmt-clause-delim">.</span></h1>
             <span style="mso-bookmark:_Ref" class="MsoFootnoteReference">
               <a class="FootnoteRef" epub:type="footnote" href="#ftn_21">5</a>
             </span>
           </div>
           <aside id="ftn_17">
             <p>D</p>
           </aside>
           <aside id="ftn_18">
             <p id="_">Formerly denoted as 15 % (m/m).</p>
           </aside>
           <aside id="ftn_19">
             <p id="_">Hello! denoted as 15 % (m/m).</p>
           </aside>
           <aside id="ftn_20">
             <p id="_">ISO is a standards organisation.</p>
           </aside>
           <aside id="ftn_21">
             <p id="_">Third footnote.</p>
           </aside>
         </div>
       </body>
    OUTPUT
    pres_output = IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
    expect(strip_guid(Nokogiri::HTML5(IsoDoc::WordConvert.new({})
      .convert("test", pres_output, true))
      .at("//body").to_xhtml))
      .to be_html4_equivalent_to strip_guid(doc)
    FileUtils.rm_f("test.doc")
    IsoDoc::WordConvert.new({}).convert("test", pres_output, false)
    expect(File.exist?("test.doc")).to be true
  end

  it "processes IsoXML annotations" do
    mock_uuid_increment
    FileUtils.rm_f "test.html"
    input = <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <metanorma-extension><presentation-metadata><render-document-annotations>true</render-document-annotations></presentation-metadata></metanorma-extension>
        <preface>
        <foreword displayorder="1"><title>Foreword</title>
        <p id="A"><em><strong>A.</strong></em> <bookmark id="A1"/> B <em><strong>C.</strong></em></p>
        <p id="B"><em><strong>A.</strong></em> B <em><strong>C.</strong></em></p>
        </foreword>
        <introduction displayorder="2"><title>Introduction</title>
          <p id="C">C.</p>
       </introduction>
        </preface>
        <annotation-container>
        <annotation reviewer="ISO" date="20170101T0000" from="A" to="B"><p id="_c54b9549-369f-4f85-b5b2-9db3fd3d4c07">A Foreword shall appear in each document. The generic text is shown here. It does not contain requirements, recommendations or permissions.</p>
          <p id="_f1a8b9da-ca75-458b-96fa-d4af7328975e">For further information on the Foreword, see <strong>ISO/IEC Directives, Part 2, 2016, Clause 12.</strong></p></annotation>
        <annotation reviewer="ISO" date="20170108T0000" from="C" to="C"><p id="_c54b9549-369f-4f85-b5b2-9db3fd3d4c08">Second note.</p></annotation>
        <annotation reviewer="ISO" date="20170108T0000" from="A" to="C"><p id="_c54b9549-369f-4f85-b5b2-9db3fd3d4c09">Third note.</p></annotation>
        <annotation reviewer="ISO" date="20170108T0000" from="A1" to="C"><p id="_c54b9549-369f-4f85-b5b2-9db3fd3d4c0a">Fourth note.</p></annotation>
         <annotation reviewer="ISO" date="20170108T0000" from="A1" to="A1" id="B1"><p id="_c54b9549-369f-4f85-b5b2-9db3fd3d4c0b">Fifth note.</p></annotation>
          <annotation reviewer="ISO" date="20170108T0000" from="B1" to="B1" id="B2"><p id="_c54b9549-369f-4f85-b5b2-9db3fd3d4c0c">Sixth note.</p></annotation>
        <annotation reviewer="ISO" date="20170108T0000" from="C"><p id="_c54b9549-369f-4f85-b5b2-9db3fd3d4c08">Seventh note.</p></annotation>
      </annotation-container>
        </iso-standard>
    INPUT
    presxml = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <metanorma-extension>
              <presentation-metadata>
                <render-document-annotations>true</render-document-annotations>
              </presentation-metadata>
          </metanorma-extension>
         <preface>
            <clause type="toc" id="_8" displayorder="1">
               <fmt-title depth="1" id="_33">Table of contents</fmt-title>
            </clause>
            <foreword displayorder="2" id="_1">
               <title id="_10">Foreword</title>
               <fmt-title depth="1" id="_34">
                  <semx element="title" source="_10">Foreword</semx>
               </fmt-title>
               <p id="A">
                  <em>
                     <strong>
                        <fmt-annotation-start id="_13" source="A" target="_12" end="B" author="" date="20170101T0000"/>
                        <fmt-annotation-start id="_19" source="A" target="_18" end="C" author="" date="20170108T0000"/>
                        A.
                     </strong>
                  </em>
                  <fmt-annotation-start id="_22" source="A1" target="_21" end="C" author="" date="20170108T0000"/>
                  <fmt-annotation-start id="_25" source="A1" target="_24" end="A1" author="" date="20170108T0000"/>
                  <bookmark id="A1"/>
                  <fmt-annotation-end id="_26" source="A1" target="_24" start="A1" author="" date="20170108T0000"/>
                  B
                  <em>
                     <strong>C.</strong>
                  </em>
               </p>
               <p id="B">
                  <em>
                     <strong>
                        A.
                        <fmt-annotation-end id="_14" source="B" target="_12" start="A" author="" date="20170101T0000"/>
                     </strong>
                  </em>
                  B
                  <em>
                     <strong>C.</strong>
                  </em>
               </p>
            </foreword>
            <introduction displayorder="3" id="_2">
               <title id="_11">Introduction</title>
               <fmt-title depth="1" id="_35">
                  <semx element="title" source="_11">Introduction</semx>
               </fmt-title>
               <p id="C">
                  <fmt-annotation-start id="_16" source="C" target="_15" end="C" author="" date="20170108T0000"/>
                  <fmt-annotation-start id="_31" source="C" target="_30" end="" author="" date="20170108T0000"/>
                  C.
                  <fmt-annotation-end id="_32" source="" target="_30" start="C" author="" date="20170108T0000"/>
                  <fmt-annotation-end id="_23" source="C" target="_21" start="A1" author="" date="20170108T0000"/>
                  <fmt-annotation-end id="_20" source="C" target="_18" start="A" author="" date="20170108T0000"/>
                  <fmt-annotation-end id="_17" source="C" target="_15" start="C" author="" date="20170108T0000"/>
               </p>
            </introduction>
         </preface>
         <annotation-container>
            <annotation reviewer="ISO" date="20170101T0000" from="A" to="B" id="_3">
               <p original-id="_">A Foreword shall appear in each document. The generic text is shown here. It does not contain requirements, recommendations or permissions.</p>
               <p original-id="_">
                  For further information on the Foreword, see
                  <strong>ISO/IEC Directives, Part 2, 2016, Clause 12.</strong>
               </p>
            </annotation>
            <fmt-annotation-body reviewer="ISO" date="20170101T0000" from="_13" to="_14" id="_12">
               <semx element="annotation" source="_3">
                  <p id="_">A Foreword shall appear in each document. The generic text is shown here. It does not contain requirements, recommendations or permissions.</p>
                  <p id="_">
                     For further information on the Foreword, see
                     <strong>ISO/IEC Directives, Part 2, 2016, Clause 12.</strong>
                  </p>
               </semx>
            </fmt-annotation-body>
            <annotation reviewer="ISO" date="20170108T0000" from="C" to="C" id="_4">
               <p original-id="_">Second note.</p>
            </annotation>
            <fmt-annotation-body reviewer="ISO" date="20170108T0000" from="_16" to="_17" id="_15">
               <semx element="annotation" source="_4">
                  <p id="_">Second note.</p>
               </semx>
            </fmt-annotation-body>
            <annotation reviewer="ISO" date="20170108T0000" from="A" to="C" id="_5">
               <p original-id="_">Third note.</p>
            </annotation>
            <fmt-annotation-body reviewer="ISO" date="20170108T0000" from="_19" to="_20" id="_18">
               <semx element="annotation" source="_5">
                  <p id="_">Third note.</p>
               </semx>
            </fmt-annotation-body>
            <annotation reviewer="ISO" date="20170108T0000" from="A1" to="C" id="_6">
               <p original-id="_">Fourth note.</p>
            </annotation>
            <fmt-annotation-body reviewer="ISO" date="20170108T0000" from="_22" to="_23" id="_21">
               <semx element="annotation" source="_6">
                  <p id="_">Fourth note.</p>
               </semx>
            </fmt-annotation-body>
            <annotation reviewer="ISO" date="20170108T0000" from="A1" to="A1" id="B1">
               <p original-id="_">
                  <fmt-annotation-start id="_28" source="B1" target="_27" end="B1" author="" date="20170108T0000"/>
                  Fifth note.
                  <fmt-annotation-end id="_29" source="B1" target="_27" start="B1" author="" date="20170108T0000"/>
               </p>
            </annotation>
            <fmt-annotation-body reviewer="ISO" date="20170108T0000" from="_25" to="_26" id="_24">
               <semx element="annotation" source="B1">
                  <p id="_">Fifth note.</p>
               </semx>
            </fmt-annotation-body>
            <annotation reviewer="ISO" date="20170108T0000" from="B1" to="B1" id="B2">
               <p original-id="_">Sixth note.</p>
            </annotation>
            <fmt-annotation-body reviewer="ISO" date="20170108T0000" from="_28" to="_29" id="_27">
               <semx element="annotation" source="B2">
                  <p id="_">Sixth note.</p>
               </semx>
            </fmt-annotation-body>
            <annotation reviewer="ISO" date="20170108T0000" from="C" id="_7">
               <p original-id="_">Seventh note.</p>
            </annotation>
            <fmt-annotation-body reviewer="ISO" date="20170108T0000" from="_31" id="_30" to="_32">
               <semx element="annotation" source="_7">
                  <p id="_">Seventh note.</p>
               </semx>
            </fmt-annotation-body>
         </annotation-container>
      </iso-standard>
    INPUT

    pres_output = IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output))
      .to be_xml_equivalent_to presxml
    FileUtils.rm_f "test.doc"
    IsoDoc::WordConvert.new({ wordstylesheet: "spec/isodoc/assets/word.css",
                              htmlstylesheet: "spec/isodoc/assets/html.scss" })
      .convert("test", pres_output, false)
  end

  it "processes IsoXML annotations spanning list" do
    mock_uuid_increment
    FileUtils.rm_f "test.html"
    input = <<~INPUT
       <iso-standard xmlns="http://riboseinc.com/isoxml">
        <metanorma-extension><presentation-metadata><render-document-annotations>true</render-document-annotations></presentation-metadata></metanorma-extension>
       <preface>
       <foreword displayorder="1"><title>Foreword</title>
       <ol>
       <li id="A"><p>A.</p><p>A1</p></li>
       <li id="B">B.</li>
       <ul>
       <li><p>C.</p><p id="C">C1</p></li>
       <li id="D">D.</li>
       </ul>
       </ol>
       </foreword>
       <introduction displayorder="2"><title>Introduction</title>
       </introduction>
       </preface>
            <annotation-container>
        <annotation reviewer="ISO" id="_4f4dff63-23c1-4ecb-8ac6-d3ffba93c712" date="20170108T0000" from="A" to="C"><p id="_c54b9549-369f-4f85-b5b2-9db3fd3d4c08">Second note.</p></annotation>
          </annotation-container>
      </iso-standard>
    INPUT
    presxml = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <metanorma-extension>
              <presentation-metadata>
                <render-document-annotations>true</render-document-annotations>
              </presentation-metadata>
          </metanorma-extension>
          <preface>
             <clause type="toc" id="_4" displayorder="1">
                <fmt-title depth="1" id="_11">Table of contents</fmt-title>
             </clause>
             <foreword displayorder="2" id="_1">
                <title id="_6">Foreword</title>
                <fmt-title depth="1" id="_12">
                   <semx element="title" source="_6">Foreword</semx>
                </fmt-title>
                <ol type="alphabet">
                   <li id="A">
                      <fmt-name id="_13">
                         <semx element="autonum" source="A"/>
                         <span class="fmt-label-delim">)</span>
                      </fmt-name>
                      <p>
                         <fmt-annotation-start id="_9" source="A" target="_8" end="C" author="" date="20170108T0000"/>
                         A.
                      </p>
                      <p>A1</p>
                   </li>
                   <li id="B">
                      <fmt-name id="_14">
                         <semx element="autonum" source="B"/>
                         <span class="fmt-label-delim">)</span>
                      </fmt-name>
                      B.
                   </li>
                   <ul>
                      <li id="_2">
                         <fmt-name id="_15">
                            <semx element="autonum" source="_2">—</semx>
                         </fmt-name>
                         <p>C.</p>
                         <p id="C">
                            C1
                            <fmt-annotation-end id="_10" source="C" target="_8" start="A" author="" date="20170108T0000"/>
                         </p>
                      </li>
                      <li id="D">
                         <fmt-name id="_16">
                            <semx element="autonum" source="D">—</semx>
                         </fmt-name>
                         D.
                      </li>
                   </ul>
                </ol>
             </foreword>
             <introduction displayorder="3" id="_3">
                <title id="_7">Introduction</title>
                <fmt-title depth="1" id="_17">
                   <semx element="title" source="_7">Introduction</semx>
                </fmt-title>
             </introduction>
          </preface>
          <annotation-container>
             <annotation reviewer="ISO" id="_" date="20170108T0000" from="A" to="C">
                <p original-id="_">Second note.</p>
             </annotation>
             <fmt-annotation-body reviewer="ISO" date="20170108T0000" from="_9" to="_10" id="_8">
                <semx element="annotation" source="_">
                   <p id="_">Second note.</p>
                </semx>
             </fmt-annotation-body>
          </annotation-container>
       </iso-standard>
    INPUT
    pres_output = IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output))
      .to be_xml_equivalent_to presxml
    FileUtils.rm_f "test.doc"
    IsoDoc::WordConvert.new({ wordstylesheet: "spec/isodoc/assets/word.css",
                              htmlstylesheet: "spec/isodoc/assets/html.scss" })
      .convert("test", pres_output, false)
  end

  it "outputs IsoXML annotations if draft or if instructed" do
    FileUtils.rm_f "test.html"
    directive = <<~XML
      <metanorma-extension><presentation-metadata><render-document-annotations>DIRECTIVE</render-document-annotations></presentation-metadata></metanorma-extension>
    XML
    input = <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata>
        </bibdata>
        <metanorma-extension>
        <semantic-metadata>
        <stage-published>PUBLISHED</stage-published>
        </semantic-metadata>
        </metanorma-extension>
        <preface>
        <foreword displayorder="1"><title>Foreword</title>
        <p id="A"><em><strong>A.</strong></em> <bookmark id="A1"/> B <em><strong>C.</strong></em></p>
        </foreword>
        </preface>
        <annotation-container>
         <annotation reviewer="ISO" date="20170108T0000" from="A1" to="A1" id="B1"><p id="_c54b9549-369f-4f85-b5b2-9db3fd3d4c0b">Fifth note.</p></annotation>
      </annotation-container>
        </iso-standard>
    INPUT
    presxml_annotated = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <preface>
            <clause type="toc" id="_" displayorder="1">
               <fmt-title depth="1" id="_">Table of contents</fmt-title>
            </clause>
            <foreword displayorder="2" id="_">
               <title id="_">Foreword</title>
               <fmt-title depth="1" id="_">
                  <semx element="title" source="_">Foreword</semx>
               </fmt-title>
               <p id="A">
                  <em>
                     <strong>A.</strong>
                  </em>
                  <fmt-annotation-start id="_" source="A1" target="_" end="A1" author="" date="20170108T0000"/>
                  <bookmark id="A1"/>
                  <fmt-annotation-end id="_" source="A1" target="_" start="A1" author="" date="20170108T0000"/>
                  B
                  <em>
                     <strong>C.</strong>
                  </em>
               </p>
            </foreword>
         </preface>
         <annotation-container>
            <annotation reviewer="ISO" date="20170108T0000" from="A1" to="A1" id="B1">
               <p original-id="_">Fifth note.</p>
            </annotation>
            <fmt-annotation-body reviewer="ISO" date="20170108T0000" from="_" to="_" id="_">
               <semx element="annotation" source="B1">
                  <p id="_">Fifth note.</p>
               </semx>
            </fmt-annotation-body>
         </annotation-container>
      </iso-standard>
    INPUT
    presxml_unannotated = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <preface>
            <clause type="toc" id="_" displayorder="1">
               <fmt-title depth="1" id="_">Table of contents</fmt-title>
            </clause>
            <foreword displayorder="2" id="_">
               <title id="_">Foreword</title>
               <fmt-title depth="1" id="_">
                  <semx element="title" source="_">Foreword</semx>
               </fmt-title>
               <p id="A">
                  <em>
                     <strong>A.</strong>
                  </em>
                  <bookmark id="A1"/>
                  B
                  <em>
                     <strong>C.</strong>
                  </em>
               </p>
            </foreword>
         </preface>
         <annotation-container>
            <annotation reviewer="ISO" date="20170108T0000" from="A1" to="A1" id="B1">
               <p id="_">Fifth note.</p>
            </annotation>
         </annotation-container>
      </iso-standard>
    INPUT
    pres_output = Nokogiri::XML(IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input.sub("PUBLISHED", "false"), true))
    pres_output.xpath("//xmlns:localized-strings | " \
                      "//xmlns:metanorma-extension | //xmlns:bibdata")
      .each(&:remove)
    expect(strip_guid(pres_output.to_xml))
      .to be_xml_equivalent_to presxml_annotated
    pres_output = Nokogiri::XML(IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input.sub("PUBLISHED", "true"), true))
    pres_output.xpath("//xmlns:localized-strings | " \
                      "//xmlns:metanorma-extension | //xmlns:bibdata")
      .each(&:remove)
    expect(strip_guid(pres_output.to_xml))
      .to be_xml_equivalent_to presxml_unannotated
    pres_output = Nokogiri::XML(IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input.sub("PUBLISHED", "true")
      .sub("</bibdata>", "</bibdata>#{directive}")
      .sub("DIRECTIVE", "true"), true))
    pres_output.xpath("//xmlns:localized-strings | " \
                      "//xmlns:metanorma-extension | //xmlns:bibdata")
      .each(&:remove)
    expect(strip_guid(pres_output.to_xml))
      .to be_xml_equivalent_to presxml_annotated
    pres_output = Nokogiri::XML(IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input.sub("PUBLISHED", "false")
      .sub("</bibdata>", "</bibdata>#{directive}")
      .sub("DIRECTIVE", "false"), true))
    pres_output.xpath("//xmlns:localized-strings | " \
                      "//xmlns:metanorma-extension | //xmlns:bibdata")
      .each(&:remove)
    expect(strip_guid(pres_output.to_xml))
      .to be_xml_equivalent_to presxml_unannotated
  end

  it "processes footnotes with empty footnote body" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <preface>
      <foreword id="F" displayorder="1"><title>Foreword</title>
      <p>A.<fn reference="1"/></p>
      </foreword>
      </preface>
      </iso-standard>
    INPUT
    presxml = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <preface>
            <clause type="toc" id="_" displayorder="1">
               <fmt-title depth="1" id="_">Table of contents</fmt-title>
            </clause>
            <foreword id="F" displayorder="2">
               <title id="_">Foreword</title>
               <fmt-title depth="1" id="_">
                  <semx element="title" source="_">Foreword</semx>
               </fmt-title>
               <p>A.<fn reference="1" id="_" original-reference="1" target="_"><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_">1</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      </p>
            </foreword>
         </preface>
         <fmt-footnote-container>
            <fmt-fn-body id="_" target="_" reference="1">
               <semx element="fn" source="_"/>
            </fmt-fn-body>
         </fmt-footnote-container>
      </iso-standard>
    INPUT
    pres_output = IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
  end
end

RSpec.describe "table footnote identifier determinism" do
  # metanorma/isodoc#919: a table footnote lacking a reference attribute
  # used to mint its published anchor from Metanorma::Utils.random_uuid;
  # it is now derived from the node content, so compiling the same
  # document twice must produce the same anchors.
  let(:presxml) do
    <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
        <bibdata>
          <title language="en" type="main">Synthetic document</title>
          <docidentifier type="ISO">99999</docidentifier>
          <edition>1</edition>
          <language>en</language>
          <script>Latn</script>
          <status><stage>60</stage><substage>60</substage></status>
        </bibdata>
        <sections>
          <clause id="c1" displayorder="1">
            <fmt-title depth="1" id="_c1_title">Tables</fmt-title>
            <table id="_t1">
              <tbody>
                <tr>
                  <td>
                    <p id="p1">Cell<fn id="_f1" target="_fb1"><fmt-fn-label><span>a</span></fmt-fn-label></fn></p>
                  </td>
                </tr>
              </tbody>
              <fmt-footnote-container>
                <fmt-fn-body id="_fb1" target="_f1">
                  <fmt-fn-label><span>a</span></fmt-fn-label>
                  <p id="_p2">Table footnote body.</p>
                </fmt-fn-body>
              </fmt-footnote-container>
            </table>
          </clause>
        </sections>
      </iso-standard>
    XML
  end

  # metanorma/isodoc#919: the missing-anchor cases used to crash with
  # `undefined method '+' for nil` (footnotes.rb) or `nil.at` further down
  # the same path; they now raise a diagnostic naming the degenerate input.
end
