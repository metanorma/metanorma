require "spec_helper"

RSpec.describe Metanorma::Presentation do
  let(:input) { <<~INPUT }
    <iso-standard xmlns="http://riboseinc.com/isoxml">
    <bibdata>
    <language>LANGUAGE</language>
          <script>SCRIPT</script>
                <status>
          <stage>published</stage>
          <substage>withdrawn</substage>
          </status>
          <edition>2</edition>
          <ext>
          <doctype>brochure</doctype>
          </ext>
    </bibdata>
    <preface>
    <foreword obligation="informative">
       <title>Foreword</title>
       <p id="A">See <xref target="M"/></p>
             <p id="A">See <xref target="tab"/></p>
             <table id="tab"/>
     </foreword>
      <introduction id="B" obligation="informative"><title>Introduction</title><clause id="C" inline-header="false" obligation="informative">
       <title>Introduction Subsection</title>
     </clause>
     </introduction></preface><sections>
     <clause id="D" obligation="normative" type="scope">
       <title>Scope</title>
       <p id="E"><eref type="inline" bibitemid="ISO712"><locality type="table"><referenceFrom>1</referenceFrom><referenceTo>1</referenceTo></locality></eref></p>
     </clause>

     <clause id="H" obligation="normative"><title>Terms, definitions, symbols and abbreviated terms</title><terms id="I" obligation="normative">
       <title>Normal Terms</title>
       <term id="J">
       <preferred><expression><name>Term2</name></expression></preferred>
     </term>
     </terms>
     <definitions id="K">
       <dl>
       <dt>Symbol</dt>
       <dd>Definition</dd>
       </dl>
     </definitions>
     </clause>
     <definitions id="L">
       <dl>
       <dt>Symbol</dt>
       <dd>Definition</dd>
       </dl>
     </definitions>
     <clause id="M" inline-header="false" obligation="normative"><title>Clause 4</title><clause id="N" inline-header="false" obligation="normative">
       <title>Introduction</title>
       <note id="M-n1"/>
     </clause>
     <clause id="O" inline-header="false" obligation="normative">
       <title>Clause 4.2</title>
     </clause></clause>

     </sections><annex id="P" inline-header="false" obligation="normative">
       <title>Annex</title>
       <clause id="Q" inline-header="false" obligation="normative">
       <title>Annex A.1</title>
       <clause id="Q1" inline-header="false" obligation="normative">
       <title>Annex A.1a</title>
       </clause>
     </clause>
     </annex><bibliography><references id="R" obligation="informative" normative="true">
       <title>Normative References</title>
                      <bibitem id="ISO712" type="standard">
      <title format="text/plain">Cereals and cereal products</title>
      <docidentifier>ISO 712</docidentifier>
      <contributor>
        <role type="publisher"/>
        <organization>
          <abbreviation>ISO</abbreviation>
        </organization>
      </contributor>
    </bibitem>
     </references><clause id="S" obligation="informative">
       <title>Bibliography</title>
       <references id="T" obligation="informative" normative="false">
       <title>Bibliography Subsection</title>
     </references>
     </clause>
     </bibliography>
     </iso-standard>
  INPUT

  it "processes English" do
    presxml = <<~PRESXML
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <bibdata>
           <language current="true">en</language>
           <script current="true">Latn</script>
           <status>
             <stage>published</stage>
             <substage>withdrawn</substage>
           </status>
           <edition language="">2</edition>
           <edition language="en">second edition</edition>
           <ext>
             <doctype>brochure</doctype>
           </ext>
         </bibdata>
         <preface>
           <clause type="toc" id="_" displayorder="1">
             <fmt-title depth="1" id="_">Table of contents</fmt-title>
           </clause>
           <foreword obligation="informative" id="_" displayorder="2">
             <title id="_">Foreword</title>
             <fmt-title depth="1" id="_">
               <semx element="title" source="_">Foreword</semx>
             </fmt-title>
             <p id="A">See <xref target="M" id="_"/><semx element="xref" source="_"><fmt-xref target="M"><span class="fmt-element-name">Clause</span><semx element="autonum" source="M">5</semx></fmt-xref></semx></p>
             <p id="A">See <xref target="tab" id="_"/><semx element="xref" source="_"><fmt-xref target="tab"><span class="fmt-element-name">Table</span><semx element="autonum" source="tab">1</semx></fmt-xref></semx></p>
             <table id="tab" autonum="1">
               <fmt-name id="_">
                 <span class="fmt-caption-label">
                   <span class="fmt-element-name">Table</span>
                   <semx element="autonum" source="tab">1</semx>
                 </span>
               </fmt-name>
               <fmt-xref-label>
                 <span class="fmt-element-name">Table</span>
                 <semx element="autonum" source="tab">1</semx>
               </fmt-xref-label>
             </table>
           </foreword>
           <introduction id="B" obligation="informative" displayorder="3">
             <title id="_">Introduction</title>
             <fmt-title depth="1" id="_">
               <semx element="title" source="_">Introduction</semx>
             </fmt-title>
             <clause id="C" inline-header="false" obligation="informative">
               <title id="_">Introduction Subsection</title>
               <fmt-title depth="2" id="_">
                 <semx element="title" source="_">Introduction Subsection</semx>
               </fmt-title>
             </clause>
           </introduction>
         </preface>
         <sections>
           <clause id="D" obligation="normative" type="scope" displayorder="4">
             <title id="_">Scope</title>
             <fmt-title depth="1" id="_">
               <span class="fmt-caption-label">
                 <semx element="autonum" source="D">1</semx>
                 <span class="fmt-clause-delim">.</span>
               </span>
               <span class="fmt-caption-delim">
                 <tab/>
               </span>
               <semx element="title" source="_">Scope</semx>
             </fmt-title>
             <fmt-xref-label>
               <span class="fmt-element-name">Clause</span>
               <semx element="autonum" source="D">1</semx>
             </fmt-xref-label>
             <p id="E">
               <eref type="inline" bibitemid="ISO712" id="_">
                 <locality type="table">
                   <referenceFrom>1</referenceFrom>
                   <referenceTo>1</referenceTo>
                 </locality>
               </eref>
               <semx element="eref" source="_">
                 <fmt-xref type="inline" target="ISO712">ISO 712,  Table 1–1</fmt-xref>
               </semx>
             </p>
           </clause>
           <clause id="H" obligation="normative" displayorder="6">
             <title id="_">Terms, definitions, symbols and abbreviated terms</title>
             <fmt-title depth="1" id="_">
               <span class="fmt-caption-label">
                 <semx element="autonum" source="H">3</semx>
                 <span class="fmt-clause-delim">.</span>
               </span>
               <span class="fmt-caption-delim">
                 <tab/>
               </span>
               <semx element="title" source="_">Terms, definitions, symbols and abbreviated terms</semx>
             </fmt-title>
             <fmt-xref-label>
               <span class="fmt-element-name">Clause</span>
               <semx element="autonum" source="H">3</semx>
             </fmt-xref-label>
             <terms id="I" obligation="normative">
               <title id="_">Normal Terms</title>
               <fmt-title depth="2" id="_">
                 <span class="fmt-caption-label">
                   <semx element="autonum" source="H">3</semx>
                   <span class="fmt-autonum-delim">.</span>
                   <semx element="autonum" source="I">1</semx>
                   <span class="fmt-clause-delim">.</span>
                 </span>
                 <span class="fmt-caption-delim">
                   <tab/>
                 </span>
                 <semx element="title" source="_">Normal Terms</semx>
               </fmt-title>
               <fmt-xref-label>
                 <span class="fmt-element-name">Clause</span>
                 <semx element="autonum" source="H">3</semx>
                 <span class="fmt-autonum-delim">.</span>
                 <semx element="autonum" source="I">1</semx>
               </fmt-xref-label>
               <term id="J">
                 <fmt-name id="_">
                   <span class="fmt-caption-label">
                     <semx element="autonum" source="H">3</semx>
                     <span class="fmt-autonum-delim">.</span>
                     <semx element="autonum" source="I">1</semx>
                     <span class="fmt-autonum-delim">.</span>
                     <semx element="autonum" source="J">1</semx>
                     <span class="fmt-clause-delim">.</span>
                   </span>
                 </fmt-name>
                 <fmt-xref-label>
                   <span class="fmt-element-name">Clause</span>
                   <semx element="autonum" source="H">3</semx>
                   <span class="fmt-autonum-delim">.</span>
                   <semx element="autonum" source="I">1</semx>
                   <span class="fmt-autonum-delim">.</span>
                   <semx element="autonum" source="J">1</semx>
                 </fmt-xref-label>
                 <preferred id="_">
                   <expression>
                     <name id="_">Term2</name>
                   </expression>
                 </preferred>
                 <fmt-preferred>
                   <p>
                     <semx element="preferred" source="_">
                       <strong>
                         <semx element="expression/name" source="_">Term2</semx>
                       </strong>
                     </semx>
                   </p>
                 </fmt-preferred>
               </term>
             </terms>
             <definitions id="K">
               <title id="_">Symbols</title>
               <fmt-title depth="2" id="_">
                 <span class="fmt-caption-label">
                   <semx element="autonum" source="H">3</semx>
                   <span class="fmt-autonum-delim">.</span>
                   <semx element="autonum" source="K">2</semx>
                   <span class="fmt-clause-delim">.</span>
                 </span>
                 <span class="fmt-caption-delim">
                   <tab/>
                 </span>
                 <semx element="title" source="_">Symbols</semx>
               </fmt-title>
               <fmt-xref-label>
                 <span class="fmt-element-name">Clause</span>
                 <semx element="autonum" source="H">3</semx>
                 <span class="fmt-autonum-delim">.</span>
                 <semx element="autonum" source="K">2</semx>
               </fmt-xref-label>
               <dl>
                 <dt>Symbol</dt>
                 <dd>Definition</dd>
               </dl>
             </definitions>
           </clause>
           <definitions id="L" displayorder="7">
             <title id="_">Symbols</title>
             <fmt-title depth="1" id="_">
               <span class="fmt-caption-label">
                 <semx element="autonum" source="L">4</semx>
                 <span class="fmt-clause-delim">.</span>
               </span>
               <span class="fmt-caption-delim">
                 <tab/>
               </span>
               <semx element="title" source="_">Symbols</semx>
             </fmt-title>
             <fmt-xref-label>
               <span class="fmt-element-name">Clause</span>
               <semx element="autonum" source="L">4</semx>
             </fmt-xref-label>
             <dl>
               <dt>Symbol</dt>
               <dd>Definition</dd>
             </dl>
           </definitions>
           <clause id="M" inline-header="false" obligation="normative" displayorder="8">
             <title id="_">Clause 4</title>
             <fmt-title depth="1" id="_">
               <span class="fmt-caption-label">
                 <semx element="autonum" source="M">5</semx>
                 <span class="fmt-clause-delim">.</span>
               </span>
               <span class="fmt-caption-delim">
                 <tab/>
               </span>
               <semx element="title" source="_">Clause 4</semx>
             </fmt-title>
             <fmt-xref-label>
               <span class="fmt-element-name">Clause</span>
               <semx element="autonum" source="M">5</semx>
             </fmt-xref-label>
             <clause id="N" inline-header="false" obligation="normative">
               <title id="_">Introduction</title>
               <fmt-title depth="2" id="_">
                 <span class="fmt-caption-label">
                   <semx element="autonum" source="M">5</semx>
                   <span class="fmt-autonum-delim">.</span>
                   <semx element="autonum" source="N">1</semx>
                   <span class="fmt-clause-delim">.</span>
                 </span>
                 <span class="fmt-caption-delim">
                   <tab/>
                 </span>
                 <semx element="title" source="_">Introduction</semx>
               </fmt-title>
               <fmt-xref-label>
                 <span class="fmt-element-name">Clause</span>
                 <semx element="autonum" source="M">5</semx>
                 <span class="fmt-autonum-delim">.</span>
                 <semx element="autonum" source="N">1</semx>
               </fmt-xref-label>
               <note id="M-n1" autonum="">
                 <fmt-name id="_">
                   <span class="fmt-caption-label">
                     <span class="fmt-element-name">NOTE</span>
                   </span>
                   <span class="fmt-label-delim">
                     <tab/>
                   </span>
                 </fmt-name>
                 <fmt-xref-label>
                   <span class="fmt-element-name">Note</span>
                 </fmt-xref-label>
                 <fmt-xref-label container="N">
                   <span class="fmt-xref-container">
                     <span class="fmt-element-name">Clause</span>
                     <semx element="autonum" source="M">5</semx>
                     <span class="fmt-autonum-delim">.</span>
                     <semx element="autonum" source="N">1</semx>
                   </span>
                   <span class="fmt-comma">,</span>
                   <span class="fmt-element-name">Note</span>
                 </fmt-xref-label>
               </note>
             </clause>
             <clause id="O" inline-header="false" obligation="normative">
               <title id="_">Clause 4.2</title>
               <fmt-title depth="2" id="_">
                 <span class="fmt-caption-label">
                   <semx element="autonum" source="M">5</semx>
                   <span class="fmt-autonum-delim">.</span>
                   <semx element="autonum" source="O">2</semx>
                   <span class="fmt-clause-delim">.</span>
                 </span>
                 <span class="fmt-caption-delim">
                   <tab/>
                 </span>
                 <semx element="title" source="_">Clause 4.2</semx>
               </fmt-title>
               <fmt-xref-label>
                 <span class="fmt-element-name">Clause</span>
                 <semx element="autonum" source="M">5</semx>
                 <span class="fmt-autonum-delim">.</span>
                 <semx element="autonum" source="O">2</semx>
               </fmt-xref-label>
             </clause>
           </clause>
           <references id="R" obligation="informative" normative="true" displayorder="5">
             <title id="_">Normative References</title>
             <fmt-title depth="1" id="_">
               <span class="fmt-caption-label">
                 <semx element="autonum" source="R">2</semx>
                 <span class="fmt-clause-delim">.</span>
               </span>
               <span class="fmt-caption-delim">
                 <tab/>
               </span>
               <semx element="title" source="_">Normative References</semx>
             </fmt-title>
             <fmt-xref-label>
               <span class="fmt-element-name">Clause</span>
               <semx element="autonum" source="R">2</semx>
             </fmt-xref-label>
             <bibitem id="ISO712" type="standard">
               <biblio-tag>ISO 712, </biblio-tag>
               <formattedref><em>Cereals and cereal products</em>.</formattedref>
               <title format="text/plain">Cereals and cereal products</title>
               <docidentifier>ISO 712</docidentifier>
               <docidentifier scope="biblio-tag">ISO 712</docidentifier>
               <contributor>
                 <role type="publisher"/>
                 <organization>
                   <abbreviation>ISO</abbreviation>
                 </organization>
               </contributor>
             </bibitem>
           </references>
         </sections>
         <annex id="P" inline-header="false" obligation="normative" autonum="A" displayorder="9">
           <title id="_">Annex</title>
           <fmt-title id="_">
             <strong>
               <span class="fmt-caption-label">
                 <span class="fmt-element-name">Annex</span>
                 <semx element="autonum" source="P">A</semx>
               </span>
             </strong>
             <br/>
             <span class="fmt-obligation">(normative)</span>
             <span class="fmt-caption-delim">
               <br/>
               <br/>
             </span>
             <semx element="title" source="_">
               <strong>Annex</strong>
             </semx>
           </fmt-title>
           <fmt-xref-label>
             <span class="fmt-element-name">Annex</span>
             <semx element="autonum" source="P">A</semx>
           </fmt-xref-label>
           <variant-title type="toc">
             <span class="fmt-caption-label">
               <span class="fmt-element-name">Annex</span>
               <semx element="autonum" source="P">A</semx>
             </span>
             <span class="fmt-caption-delim">
               <tab/>
             </span>
             <semx element="title" source="_">Annex</semx>
           </variant-title>
           <clause id="Q" inline-header="false" obligation="normative" autonum="A.1">
             <title id="_">Annex A.1</title>
             <fmt-title depth="2" id="_">
               <span class="fmt-caption-label">
                 <semx element="autonum" source="P">A</semx>
                 <span class="fmt-autonum-delim">.</span>
                 <semx element="autonum" source="Q">1</semx>
                 <span class="fmt-clause-delim">.</span>
               </span>
               <span class="fmt-caption-delim">
                 <tab/>
               </span>
               <semx element="title" source="_">Annex A.1</semx>
             </fmt-title>
             <fmt-xref-label>
               <span class="fmt-element-name">Annex</span>
               <semx element="autonum" source="P">A</semx>
               <span class="fmt-autonum-delim">.</span>
               <semx element="autonum" source="Q">1</semx>
             </fmt-xref-label>
             <clause id="Q1" inline-header="false" obligation="normative" autonum="A.1.1">
               <title id="_">Annex A.1a</title>
               <fmt-title depth="3" id="_">
                 <span class="fmt-caption-label">
                   <semx element="autonum" source="P">A</semx>
                   <span class="fmt-autonum-delim">.</span>
                   <semx element="autonum" source="Q">1</semx>
                   <span class="fmt-autonum-delim">.</span>
                   <semx element="autonum" source="Q1">1</semx>
                   <span class="fmt-clause-delim">.</span>
                 </span>
                 <span class="fmt-caption-delim">
                   <tab/>
                 </span>
                 <semx element="title" source="_">Annex A.1a</semx>
               </fmt-title>
               <fmt-xref-label>
                 <span class="fmt-element-name">Annex</span>
                 <semx element="autonum" source="P">A</semx>
                 <span class="fmt-autonum-delim">.</span>
                 <semx element="autonum" source="Q">1</semx>
                 <span class="fmt-autonum-delim">.</span>
                 <semx element="autonum" source="Q1">1</semx>
               </fmt-xref-label>
             </clause>
           </clause>
         </annex>
         <bibliography>
           <clause id="S" obligation="informative" displayorder="10">
             <title id="_">Bibliography</title>
             <fmt-title depth="1" id="_">
               <semx element="title" source="_">Bibliography</semx>
             </fmt-title>
             <references id="T" obligation="informative" normative="false">
               <title id="_">Bibliography Subsection</title>
               <fmt-title depth="2" id="_">
                 <semx element="title" source="_">Bibliography Subsection</semx>
               </fmt-title>
             </references>
           </clause>
         </bibliography>
       </iso-standard>
    PRESXML

    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input.sub("LANGUAGE", "en").sub("SCRIPT", "Latn"), true)
    expect(strip_guid(pres_output)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
  end

  it "defaults to English" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata>
      <language>tlh</language>
                  <status>
            <stage>published</stage>
            <substage>withdrawn</substage>
            </status>
            <edition>2</edition>
            <ext>
            <doctype>brochure</doctype>
            </ext>
      </bibdata>
      <preface>
      <foreword obligation="informative" id="A">
         <title>Foreword</title>
         <p>See <xref target="A"/></p>
       </foreword>
       </preface>
       </iso-standard>
    INPUT
    output = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <bibdata>
             <language current="true">tlh</language>
             <status>
                <stage>published</stage>
                <substage>withdrawn</substage>
             </status>
             <edition language="">2</edition>
             <edition language="tlh">second edition</edition>
             <ext>
                <doctype>brochure</doctype>
             </ext>
          </bibdata>
                    <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">Table of contents</fmt-title>
             </clause>
             <foreword obligation="informative" id="A" displayorder="2">
                <title id="_">Foreword</title>
                <fmt-title id="_" depth="1">
                      <semx element="title" source="_">Foreword</semx>
                </fmt-title>
                <p>
                   See
            <xref target="A" id="_"/>
            <semx element="xref" source="_">
               <fmt-xref target="A">
                  <semx element="foreword" source="A">Foreword</semx>
               </fmt-xref>
            </semx>
                </p>
             </foreword>
          </preface>
       </iso-standard>
    OUTPUT
    expect(strip_guid(Canon.format_xml(Metanorma::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))))
      .to be_xml_equivalent_to Canon.format_xml(output)
  end

  it "processes French" do
    presxml = <<~PRESXML
           <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
              <bibdata>
                 <language current="true">fr</language>
                 <script current="true">Latn</script>
                 <status>
                    <stage>published</stage>
                    <substage>withdrawn</substage>
                 </status>
                 <edition language="">2</edition>
                 <edition language="fr">deuxième édition</edition>
                 <ext>
                    <doctype>brochure</doctype>
                 </ext>
              </bibdata>
              <preface>
                 <clause type="toc" id="_" displayorder="1">
                    <fmt-title depth="1" id="_">Sommaire</fmt-title>
                 </clause>
                 <foreword obligation="informative" id="_" displayorder="2">
                    <title id="_">Foreword</title>
                    <fmt-title depth="1" id="_">
                       <semx element="title" source="_">Foreword</semx>
                    </fmt-title>
                    <p id="A">
                       See
                       <xref target="M" id="_"/>
                       <semx element="xref" source="_">
                          <fmt-xref target="M">
                             <span class="fmt-element-name">Article</span>
                             <semx element="autonum" source="M">5</semx>
                          </fmt-xref>
                       </semx>
                    </p>
                    <p id="A">
                       See
                       <xref target="tab" id="_"/>
                       <semx element="xref" source="_">
                          <fmt-xref target="tab">
                             <span class="fmt-element-name">Tableau</span>
                             <semx element="autonum" source="tab">1</semx>
                          </fmt-xref>
                       </semx>
                    </p>
                    <table id="tab" autonum="1">
                       <fmt-name id="_">
                          <span class="fmt-caption-label">
                             <span class="fmt-element-name">Tableau</span>
                             <semx element="autonum" source="tab">1</semx>
                          </span>
                       </fmt-name>
                       <fmt-xref-label>
                          <span class="fmt-element-name">Tableau</span>
                          <semx element="autonum" source="tab">1</semx>
                       </fmt-xref-label>
                    </table>
                 </foreword>
                 <introduction id="B" obligation="informative" displayorder="3">
                    <title id="_">Introduction</title>
                    <fmt-title depth="1" id="_">
                       <semx element="title" source="_">Introduction</semx>
                    </fmt-title>
                    <clause id="C" inline-header="false" obligation="informative">
                       <title id="_">Introduction Subsection</title>
                       <fmt-title depth="2" id="_">
                          <semx element="title" source="_">Introduction Subsection</semx>
                       </fmt-title>
                    </clause>
                 </introduction>
              </preface>
              <sections>
                 <clause id="D" obligation="normative" type="scope" displayorder="4">
                    <title id="_">Scope</title>
                    <fmt-title depth="1" id="_">
                       <span class="fmt-caption-label">
                          <semx element="autonum" source="D">1</semx>
                          <span class="fmt-clause-delim">.</span>
                       </span>
                       <span class="fmt-caption-delim">
                          <tab/>
                       </span>
                       <semx element="title" source="_">Scope</semx>
                    </fmt-title>
                    <fmt-xref-label>
                       <span class="fmt-element-name">Article</span>
                       <semx element="autonum" source="D">1</semx>
                    </fmt-xref-label>
                    <p id="E">
                       <eref type="inline" bibitemid="ISO712" id="_">
                          <locality type="table">
                             <referenceFrom>1</referenceFrom>
                             <referenceTo>1</referenceTo>
                          </locality>
                       </eref>
                       <semx element="eref" source="_">
                          <fmt-xref type="inline" target="ISO712">ISO\u00a0712,  Tableau 1–1</fmt-xref>
                       </semx>
                    </p>
                 </clause>
                 <clause id="H" obligation="normative" displayorder="6">
                    <title id="_">Terms, definitions, symbols and abbreviated terms</title>
                    <fmt-title depth="1" id="_">
                       <span class="fmt-caption-label">
                          <semx element="autonum" source="H">3</semx>
                          <span class="fmt-clause-delim">.</span>
                       </span>
                       <span class="fmt-caption-delim">
                          <tab/>
                       </span>
                       <semx element="title" source="_">Terms, definitions, symbols and abbreviated terms</semx>
                    </fmt-title>
                    <fmt-xref-label>
                       <span class="fmt-element-name">Article</span>
                       <semx element="autonum" source="H">3</semx>
                    </fmt-xref-label>
                    <terms id="I" obligation="normative">
                       <title id="_">Normal Terms</title>
                       <fmt-title depth="2" id="_">
                          <span class="fmt-caption-label">
                             <semx element="autonum" source="H">3</semx>
                             <span class="fmt-autonum-delim">.</span>
                             <semx element="autonum" source="I">1</semx>
                             <span class="fmt-clause-delim">.</span>
                          </span>
                          <span class="fmt-caption-delim">
                             <tab/>
                          </span>
                          <semx element="title" source="_">Normal Terms</semx>
                       </fmt-title>
                       <fmt-xref-label>
                          <span class="fmt-element-name">Article</span>
                          <semx element="autonum" source="H">3</semx>
                          <span class="fmt-autonum-delim">.</span>
                          <semx element="autonum" source="I">1</semx>
                       </fmt-xref-label>
                       <term id="J">
                          <fmt-name id="_">
                             <span class="fmt-caption-label">
                                <semx element="autonum" source="H">3</semx>
                                <span class="fmt-autonum-delim">.</span>
                                <semx element="autonum" source="I">1</semx>
                                <span class="fmt-autonum-delim">.</span>
                                <semx element="autonum" source="J">1</semx>
                                <span class="fmt-clause-delim">.</span>
                             </span>
                          </fmt-name>
                          <fmt-xref-label>
                             <span class="fmt-element-name">Article</span>
                             <semx element="autonum" source="H">3</semx>
                             <span class="fmt-autonum-delim">.</span>
                             <semx element="autonum" source="I">1</semx>
                             <span class="fmt-autonum-delim">.</span>
                             <semx element="autonum" source="J">1</semx>
                          </fmt-xref-label>
                          <preferred id="_">
                             <expression>
                                <name id="_">Term2</name>
                             </expression>
                          </preferred>
                          <fmt-preferred>
                             <p>
                                <semx element="preferred" source="_">
                                   <strong>
                                      <semx element="expression/name" source="_">Term2</semx>
                                   </strong>
                                </semx>
                             </p>
                          </fmt-preferred>
                       </term>
                    </terms>
                    <definitions id="K">
                       <title id="_">Symboles</title>
                       <fmt-title depth="2" id="_">
                          <span class="fmt-caption-label">
                             <semx element="autonum" source="H">3</semx>
                             <span class="fmt-autonum-delim">.</span>
                             <semx element="autonum" source="K">2</semx>
                             <span class="fmt-clause-delim">.</span>
                          </span>
                          <span class="fmt-caption-delim">
                             <tab/>
                          </span>
                          <semx element="title" source="_">Symboles</semx>
                       </fmt-title>
                       <fmt-xref-label>
                          <span class="fmt-element-name">Article</span>
                          <semx element="autonum" source="H">3</semx>
                          <span class="fmt-autonum-delim">.</span>
                          <semx element="autonum" source="K">2</semx>
                       </fmt-xref-label>
                       <dl>
                          <dt>Symbol</dt>
                          <dd>Definition</dd>
                       </dl>
                    </definitions>
                 </clause>
                 <definitions id="L" displayorder="7">
                    <title id="_">Symboles</title>
                    <fmt-title depth="1" id="_">
                       <span class="fmt-caption-label">
                          <semx element="autonum" source="L">4</semx>
                          <span class="fmt-clause-delim">.</span>
                       </span>
                       <span class="fmt-caption-delim">
                          <tab/>
                       </span>
                       <semx element="title" source="_">Symboles</semx>
                    </fmt-title>
                    <fmt-xref-label>
                       <span class="fmt-element-name">Article</span>
                       <semx element="autonum" source="L">4</semx>
                    </fmt-xref-label>
                    <dl>
                       <dt>Symbol</dt>
                       <dd>Definition</dd>
                    </dl>
                 </definitions>
                 <clause id="M" inline-header="false" obligation="normative" displayorder="8">
                    <title id="_">Clause 4</title>
                    <fmt-title depth="1" id="_">
                       <span class="fmt-caption-label">
                          <semx element="autonum" source="M">5</semx>
                          <span class="fmt-clause-delim">.</span>
                       </span>
                       <span class="fmt-caption-delim">
                          <tab/>
                       </span>
                       <semx element="title" source="_">Clause 4</semx>
                    </fmt-title>
                    <fmt-xref-label>
                       <span class="fmt-element-name">Article</span>
                       <semx element="autonum" source="M">5</semx>
                    </fmt-xref-label>
                    <clause id="N" inline-header="false" obligation="normative">
                       <title id="_">Introduction</title>
                       <fmt-title depth="2" id="_">
                          <span class="fmt-caption-label">
                             <semx element="autonum" source="M">5</semx>
                             <span class="fmt-autonum-delim">.</span>
                             <semx element="autonum" source="N">1</semx>
                             <span class="fmt-clause-delim">.</span>
                          </span>
                          <span class="fmt-caption-delim">
                             <tab/>
                          </span>
                          <semx element="title" source="_">Introduction</semx>
                       </fmt-title>
                       <fmt-xref-label>
                          <span class="fmt-element-name">Article</span>
                          <semx element="autonum" source="M">5</semx>
                          <span class="fmt-autonum-delim">.</span>
                          <semx element="autonum" source="N">1</semx>
                       </fmt-xref-label>
                       <note id="M-n1" autonum="">
                          <fmt-name id="_">
                             <span class="fmt-caption-label">
                                <span class="fmt-element-name">NOTE</span>
                             </span>
                             <span class="fmt-label-delim">
                                <tab/>
                             </span>
                          </fmt-name>
                          <fmt-xref-label>
                             <span class="fmt-element-name">Note</span>
                          </fmt-xref-label>
                          <fmt-xref-label container="N">
                             <span class="fmt-xref-container">
                                <span class="fmt-element-name">Article</span>
                                <semx element="autonum" source="M">5</semx>
                                <span class="fmt-autonum-delim">.</span>
                                <semx element="autonum" source="N">1</semx>
                             </span>
                             <span class="fmt-comma">,</span>
                             <span class="fmt-element-name">Note</span>
                          </fmt-xref-label>
                       </note>
                    </clause>
                    <clause id="O" inline-header="false" obligation="normative">
                       <title id="_">Clause 4.2</title>
                       <fmt-title depth="2" id="_">
                          <span class="fmt-caption-label">
                             <semx element="autonum" source="M">5</semx>
                             <span class="fmt-autonum-delim">.</span>
                             <semx element="autonum" source="O">2</semx>
                             <span class="fmt-clause-delim">.</span>
                          </span>
                          <span class="fmt-caption-delim">
                             <tab/>
                          </span>
                          <semx element="title" source="_">Clause 4.2</semx>
                       </fmt-title>
                       <fmt-xref-label>
                          <span class="fmt-element-name">Article</span>
                          <semx element="autonum" source="M">5</semx>
                          <span class="fmt-autonum-delim">.</span>
                          <semx element="autonum" source="O">2</semx>
                       </fmt-xref-label>
                    </clause>
                 </clause>
                 <references id="R" obligation="informative" normative="true" displayorder="5">
                    <title id="_">Normative References</title>
                    <fmt-title depth="1" id="_">
                       <span class="fmt-caption-label">
                          <semx element="autonum" source="R">2</semx>
                          <span class="fmt-clause-delim">.</span>
                       </span>
                       <span class="fmt-caption-delim">
                          <tab/>
                       </span>
                       <semx element="title" source="_">Normative References</semx>
                    </fmt-title>
                    <fmt-xref-label>
                       <span class="fmt-element-name">Article</span>
                       <semx element="autonum" source="R">2</semx>
                    </fmt-xref-label>
                    <bibitem id="ISO712" type="standard">
                       <biblio-tag>ISO\u00a0712, </biblio-tag>
                       <formattedref>
                          <em>Cereals and cereal products</em>
                          .
                       </formattedref>
                       <title format="text/plain">Cereals and cereal products</title>
                       <docidentifier>ISO\u00a0712</docidentifier>
                       <docidentifier scope="biblio-tag">ISO\u00a0712</docidentifier>
                       <contributor>
                          <role type="publisher"/>
                          <organization>
                             <abbreviation>ISO</abbreviation>
                          </organization>
                       </contributor>
                    </bibitem>
                 </references>
              </sections>
              <annex id="P" inline-header="false" obligation="normative" autonum="A" displayorder="9">
                 <title id="_">Annex</title>
                 <fmt-title id="_">
                    <strong>
                       <span class="fmt-caption-label">
                          <span class="fmt-element-name">Annexe</span>
                          <semx element="autonum" source="P">A</semx>
                       </span>
                    </strong>
                    <br/>
                    <span class="fmt-obligation">(normative)</span>
                    <span class="fmt-caption-delim">
                       <br/>
                       <br/>
                    </span>
                    <semx element="title" source="_">
                       <strong>Annex</strong>
                    </semx>
                 </fmt-title>
                 <fmt-xref-label>
                    <span class="fmt-element-name">Annexe</span>
                    <semx element="autonum" source="P">A</semx>
                 </fmt-xref-label>
                 <variant-title type="toc">
                    <span class="fmt-caption-label">
                       <span class="fmt-element-name">Annexe</span>
                       <semx element="autonum" source="P">A</semx>
                    </span>
                    <span class="fmt-caption-delim">
                       <tab/>
                    </span>
                    <semx element="title" source="_">Annex</semx>
                 </variant-title>
                 <clause id="Q" inline-header="false" obligation="normative" autonum="A.1">
                    <title id="_">Annex A.1</title>
                    <fmt-title depth="2" id="_">
                       <span class="fmt-caption-label">
                          <semx element="autonum" source="P">A</semx>
                          <span class="fmt-autonum-delim">.</span>
                          <semx element="autonum" source="Q">1</semx>
                          <span class="fmt-clause-delim">.</span>
                       </span>
                       <span class="fmt-caption-delim">
                          <tab/>
                       </span>
                       <semx element="title" source="_">Annex A.1</semx>
                    </fmt-title>
                    <fmt-xref-label>
                       <span class="fmt-element-name">Annexe</span>
                       <semx element="autonum" source="P">A</semx>
                       <span class="fmt-autonum-delim">.</span>
                       <semx element="autonum" source="Q">1</semx>
                    </fmt-xref-label>
                    <clause id="Q1" inline-header="false" obligation="normative" autonum="A.1.1">
                       <title id="_">Annex A.1a</title>
                       <fmt-title depth="3" id="_">
                          <span class="fmt-caption-label">
                             <semx element="autonum" source="P">A</semx>
                             <span class="fmt-autonum-delim">.</span>
                             <semx element="autonum" source="Q">1</semx>
                             <span class="fmt-autonum-delim">.</span>
                             <semx element="autonum" source="Q1">1</semx>
                             <span class="fmt-clause-delim">.</span>
                          </span>
                          <span class="fmt-caption-delim">
                             <tab/>
                          </span>
                          <semx element="title" source="_">Annex A.1a</semx>
                       </fmt-title>
                       <fmt-xref-label>
                          <span class="fmt-element-name">Annexe</span>
                          <semx element="autonum" source="P">A</semx>
                          <span class="fmt-autonum-delim">.</span>
                          <semx element="autonum" source="Q">1</semx>
                          <span class="fmt-autonum-delim">.</span>
                          <semx element="autonum" source="Q1">1</semx>
                       </fmt-xref-label>
                    </clause>
                 </clause>
              </annex>
              <bibliography>
                 <clause id="S" obligation="informative" displayorder="10">
                    <title id="_">Bibliography</title>
                    <fmt-title depth="1" id="_">
                       <semx element="title" source="_">Bibliography</semx>
                    </fmt-title>
                    <references id="T" obligation="informative" normative="false">
                       <title id="_">Bibliography Subsection</title>
                       <fmt-title depth="2" id="_">
                          <semx element="title" source="_">Bibliography Subsection</semx>
                       </fmt-title>
                    </references>
                 </clause>
              </bibliography>
           </iso-standard>
    PRESXML

    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input.sub("LANGUAGE", "fr").sub("SCRIPT", "Latn"), true)
    expect(strip_guid(pres_output)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
  end

  it "processes Simplified Chinese" do
    presxml = <<~PRESXML
        <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <bibdata>
            <language current="true">zh</language>
            <script current="true">Hans</script>
            <status>
              <stage>published</stage>
              <substage>withdrawn</substage>
            </status>
            <edition language="">2</edition>
            <edition language="zh">第第二版</edition>
            <ext>
              <doctype>brochure</doctype>
            </ext>
          </bibdata>
          <preface>
            <clause type="toc" id="_" displayorder="1">
              <fmt-title depth="1" id="_">目　次</fmt-title>
            </clause>
            <foreword obligation="informative" id="_" displayorder="2">
              <title id="_">Foreword</title>
              <fmt-title depth="1" id="_">
                <semx element="title" source="_">Foreword</semx>
              </fmt-title>
              <p id="A">See <xref target="M" id="_"/><semx element="xref" source="_"><fmt-xref target="M"><span class="fmt-element-name">条</span><semx element="autonum" source="M">5</semx></fmt-xref>
      </semx>
      </p>
              <p id="A">See <xref target="tab" id="_"/><semx element="xref" source="_"><fmt-xref target="tab"><span class="fmt-element-name">表</span><semx element="autonum" source="tab">1</semx></fmt-xref>
      </semx>
      </p>
              <table id="tab" autonum="1">
                <fmt-name id="_">
                  <span class="fmt-caption-label">
                    <span class="fmt-element-name">表</span>
                    <semx element="autonum" source="tab">1</semx>
                  </span>
                </fmt-name>
                <fmt-xref-label>
                  <span class="fmt-element-name">表</span>
                  <semx element="autonum" source="tab">1</semx>
                </fmt-xref-label>
              </table>
            </foreword>
            <introduction id="B" obligation="informative" displayorder="3">
              <title id="_">Introduction</title>
              <fmt-title depth="1" id="_">
                <semx element="title" source="_">Introduction</semx>
              </fmt-title>
              <clause id="C" inline-header="false" obligation="informative">
                <title id="_">Introduction Subsection</title>
                <fmt-title depth="2" id="_">
                  <semx element="title" source="_">Introduction Subsection</semx>
                </fmt-title>
              </clause>
            </introduction>
          </preface>
          <sections>
            <clause id="D" obligation="normative" type="scope" displayorder="4">
              <title id="_">Scope</title>
              <fmt-title depth="1" id="_">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="D">1</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_">Scope</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">条</span>
                <semx element="autonum" source="D">1</semx>
              </fmt-xref-label>
              <p id="E">
                <eref type="inline" bibitemid="ISO712" id="_">
                  <locality type="table">
                    <referenceFrom>1</referenceFrom>
                    <referenceTo>1</referenceTo>
                  </locality>
                </eref>
                <semx element="eref" source="_">
                  <fmt-xref type="inline" target="ISO712">ISO 712，  表1～1</fmt-xref>
                </semx>
              </p>
            </clause>
            <clause id="H" obligation="normative" displayorder="6">
              <title id="_">Terms, definitions, symbols and abbreviated terms</title>
              <fmt-title depth="1" id="_">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="H">3</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_">Terms, definitions, symbols and abbreviated terms</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">条</span>
                <semx element="autonum" source="H">3</semx>
              </fmt-xref-label>
              <terms id="I" obligation="normative">
                <title id="_">Normal Terms</title>
                <fmt-title depth="2" id="_">
                  <span class="fmt-caption-label">
                    <semx element="autonum" source="H">3</semx>
                    <span class="fmt-autonum-delim">.</span>
                    <semx element="autonum" source="I">1</semx>
                    <span class="fmt-clause-delim">.</span>
                  </span>
                  <span class="fmt-caption-delim">
                    <tab/>
                  </span>
                  <semx element="title" source="_">Normal Terms</semx>
                </fmt-title>
                <fmt-xref-label>
                  <span class="fmt-element-name">条</span>
                  <semx element="autonum" source="H">3</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="I">1</semx>
                </fmt-xref-label>
                <term id="J">
                  <fmt-name id="_">
                    <span class="fmt-caption-label">
                      <semx element="autonum" source="H">3</semx>
                      <span class="fmt-autonum-delim">.</span>
                      <semx element="autonum" source="I">1</semx>
                      <span class="fmt-autonum-delim">.</span>
                      <semx element="autonum" source="J">1</semx>
                      <span class="fmt-clause-delim">.</span>
                    </span>
                  </fmt-name>
                  <fmt-xref-label>
                    <span class="fmt-element-name">条</span>
                    <semx element="autonum" source="H">3</semx>
                    <span class="fmt-autonum-delim">.</span>
                    <semx element="autonum" source="I">1</semx>
                    <span class="fmt-autonum-delim">.</span>
                    <semx element="autonum" source="J">1</semx>
                  </fmt-xref-label>
                  <preferred id="_">
                    <expression>
                      <name id="_">Term2</name>
                    </expression>
                  </preferred>
                  <fmt-preferred>
                    <p>
                      <semx element="preferred" source="_">
                        <strong>
                          <semx element="expression/name" source="_">Term2</semx>
                        </strong>
                      </semx>
                    </p>
                  </fmt-preferred>
                </term>
              </terms>
              <definitions id="K">
                <title id="_">符号</title>
                <fmt-title depth="2" id="_">
                  <span class="fmt-caption-label">
                    <semx element="autonum" source="H">3</semx>
                    <span class="fmt-autonum-delim">.</span>
                    <semx element="autonum" source="K">2</semx>
                    <span class="fmt-clause-delim">.</span>
                  </span>
                  <span class="fmt-caption-delim">
                    <tab/>
                  </span>
                  <semx element="title" source="_">符号</semx>
                </fmt-title>
                <fmt-xref-label>
                  <span class="fmt-element-name">条</span>
                  <semx element="autonum" source="H">3</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="K">2</semx>
                </fmt-xref-label>
                <dl>
                  <dt>Symbol</dt>
                  <dd>Definition</dd>
                </dl>
              </definitions>
            </clause>
            <definitions id="L" displayorder="7">
              <title id="_">符号</title>
              <fmt-title depth="1" id="_">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="L">4</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_">符号</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">条</span>
                <semx element="autonum" source="L">4</semx>
              </fmt-xref-label>
              <dl>
                <dt>Symbol</dt>
                <dd>Definition</dd>
              </dl>
            </definitions>
            <clause id="M" inline-header="false" obligation="normative" displayorder="8">
              <title id="_">Clause 4</title>
              <fmt-title depth="1" id="_">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="M">5</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_">Clause 4</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">条</span>
                <semx element="autonum" source="M">5</semx>
              </fmt-xref-label>
              <clause id="N" inline-header="false" obligation="normative">
                <title id="_">Introduction</title>
                <fmt-title depth="2" id="_">
                  <span class="fmt-caption-label">
                    <semx element="autonum" source="M">5</semx>
                    <span class="fmt-autonum-delim">.</span>
                    <semx element="autonum" source="N">1</semx>
                    <span class="fmt-clause-delim">.</span>
                  </span>
                  <span class="fmt-caption-delim">
                    <tab/>
                  </span>
                  <semx element="title" source="_">Introduction</semx>
                </fmt-title>
                <fmt-xref-label>
                  <span class="fmt-element-name">条</span>
                  <semx element="autonum" source="M">5</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="N">1</semx>
                </fmt-xref-label>
                <note id="M-n1" autonum="">
                  <fmt-name id="_">
                    <span class="fmt-caption-label">
                      <span class="fmt-element-name">注</span>
                    </span>
                    <span class="fmt-label-delim">
                      <tab/>
                    </span>
                  </fmt-name>
                  <fmt-xref-label>
                    <span class="fmt-element-name">注</span>
                  </fmt-xref-label>
                  <fmt-xref-label container="N">
                    <span class="fmt-xref-container">
                      <span class="fmt-element-name">条</span>
                      <semx element="autonum" source="M">5</semx>
                      <span class="fmt-autonum-delim">.</span>
                      <semx element="autonum" source="N">1</semx>
                    </span>
                    <span class="fmt-comma">，</span>
                    <span class="fmt-element-name">注</span>
                  </fmt-xref-label>
                </note>
              </clause>
              <clause id="O" inline-header="false" obligation="normative">
                <title id="_">Clause 4.2</title>
                <fmt-title depth="2" id="_">
                  <span class="fmt-caption-label">
                    <semx element="autonum" source="M">5</semx>
                    <span class="fmt-autonum-delim">.</span>
                    <semx element="autonum" source="O">2</semx>
                    <span class="fmt-clause-delim">.</span>
                  </span>
                  <span class="fmt-caption-delim">
                    <tab/>
                  </span>
                  <semx element="title" source="_">Clause 4.2</semx>
                </fmt-title>
                <fmt-xref-label>
                  <span class="fmt-element-name">条</span>
                  <semx element="autonum" source="M">5</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="O">2</semx>
                </fmt-xref-label>
              </clause>
            </clause>
            <references id="R" obligation="informative" normative="true" displayorder="5">
              <title id="_">Normative References</title>
              <fmt-title depth="1" id="_">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="R">2</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_">Normative References</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">条</span>
                <semx element="autonum" source="R">2</semx>
              </fmt-xref-label>
              <bibitem id="ISO712" type="standard">
                <biblio-tag>ISO 712， </biblio-tag>
                <formattedref><em>Cereals and cereal products</em>.</formattedref>
                <title format="text/plain">Cereals and cereal products</title>
                <docidentifier>ISO 712</docidentifier>
                <docidentifier scope="biblio-tag">ISO 712</docidentifier>
                <contributor>
                  <role type="publisher"/>
                  <organization>
                    <abbreviation>ISO</abbreviation>
                  </organization>
                </contributor>
              </bibitem>
            </references>
          </sections>
          <annex id="P" inline-header="false" obligation="normative" autonum="A" displayorder="9">
            <title id="_">Annex</title>
            <fmt-title id="_">
              <strong>
                <span class="fmt-caption-label">
                  <span class="fmt-element-name">附件</span>
                  <semx element="autonum" source="P">A</semx>
                </span>
              </strong>
              <br/>
              <span class="fmt-obligation">（规范性附录）</span>
              <span class="fmt-caption-delim">
                <br/>
                <br/>
              </span>
              <semx element="title" source="_">
                <strong>Annex</strong>
              </semx>
            </fmt-title>
            <fmt-xref-label>
              <span class="fmt-element-name">附件</span>
              <semx element="autonum" source="P">A</semx>
            </fmt-xref-label>
            <variant-title type="toc">
              <span class="fmt-caption-label">
                <span class="fmt-element-name">附件</span>
                <semx element="autonum" source="P">A</semx>
              </span>
              <span class="fmt-caption-delim">
                <tab/>
              </span>
              <semx element="title" source="_">Annex</semx>
            </variant-title>
            <clause id="Q" inline-header="false" obligation="normative" autonum="A.1">
              <title id="_">Annex A.1</title>
              <fmt-title depth="2" id="_">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="P">A</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="Q">1</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_">Annex A.1</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">附件</span>
                <semx element="autonum" source="P">A</semx>
                <span class="fmt-autonum-delim">.</span>
                <semx element="autonum" source="Q">1</semx>
              </fmt-xref-label>
              <clause id="Q1" inline-header="false" obligation="normative" autonum="A.1.1">
                <title id="_">Annex A.1a</title>
                <fmt-title depth="3" id="_">
                  <span class="fmt-caption-label">
                    <semx element="autonum" source="P">A</semx>
                    <span class="fmt-autonum-delim">.</span>
                    <semx element="autonum" source="Q">1</semx>
                    <span class="fmt-autonum-delim">.</span>
                    <semx element="autonum" source="Q1">1</semx>
                    <span class="fmt-clause-delim">.</span>
                  </span>
                  <span class="fmt-caption-delim">
                    <tab/>
                  </span>
                  <semx element="title" source="_">Annex A.1a</semx>
                </fmt-title>
                <fmt-xref-label>
                  <span class="fmt-element-name">附件</span>
                  <semx element="autonum" source="P">A</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="Q">1</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="Q1">1</semx>
                </fmt-xref-label>
              </clause>
            </clause>
          </annex>
          <bibliography>
            <clause id="S" obligation="informative" displayorder="10">
              <title id="_">Bibliography</title>
              <fmt-title depth="1" id="_">
                <semx element="title" source="_">Bibliography</semx>
              </fmt-title>
              <references id="T" obligation="informative" normative="false">
                <title id="_">Bibliography Subsection</title>
                <fmt-title depth="2" id="_">
                  <semx element="title" source="_">Bibliography Subsection</semx>
                </fmt-title>
              </references>
            </clause>
          </bibliography>
        </iso-standard>
    PRESXML

    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input.sub("LANGUAGE", "zh").sub("SCRIPT", "Hans"), true)
    expect(strip_guid(pres_output)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
  end

  it "processes i18n file" do
    mock_i18n
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
        <bibdata>
          <language current="true">eo</language>
          <script current="true">Latn</script>
          <status>
            <stage language="">published</stage>
            <stage language="eo">publikigita</stage>
            <substage language="">withdrawn</substage>
            <substage language="eo">fortirita</substage>
          </status>
          <edition language="">2</edition>
          <edition language="eo">eldono dua</edition>
          <ext>
            <doctype language="">brochure</doctype>
            <doctype language="eo">broŝuro</doctype>
          </ext>
        </bibdata>
        <preface>
          <clause type="toc" id="_" displayorder="1">
            <fmt-title depth="1" id="_"/>
          </clause>
          <foreword obligation="informative" id="_" displayorder="2">
            <title id="_">Foreword</title>
            <fmt-title depth="1" id="_">
              <semx element="title" source="_">Foreword</semx>
            </fmt-title>
            <p id="A">See <xref target="M" id="_"/><semx element="xref" source="_"><fmt-xref target="M"><span class="fmt-element-name">klaŭzo</span><semx element="autonum" source="M">5</semx></fmt-xref></semx></p>
            <p id="A">See <xref target="tab" id="_"/><semx element="xref" source="_"><fmt-xref target="tab"><span class="fmt-element-name">tabelo</span><semx element="autonum" source="tab">1</semx></fmt-xref></semx></p>
            <table id="tab" autonum="1">
              <fmt-name id="_">
                <span class="fmt-caption-label">
                  <span class="fmt-element-name">Tabelo</span>
                  <semx element="autonum" source="tab">1</semx>
                </span>
              </fmt-name>
              <fmt-xref-label>
                <span class="fmt-element-name">tabelo</span>
                <semx element="autonum" source="tab">1</semx>
              </fmt-xref-label>
            </table>
          </foreword>
          <introduction id="B" obligation="informative" displayorder="3">
            <title id="_">Introduction</title>
            <fmt-title depth="1" id="_">
              <semx element="title" source="_">Introduction</semx>
            </fmt-title>
            <clause id="C" inline-header="false" obligation="informative">
              <title id="_">Introduction Subsection</title>
              <fmt-title depth="2" id="_">
                <semx element="title" source="_">Introduction Subsection</semx>
              </fmt-title>
            </clause>
          </introduction>
        </preface>
        <sections>
          <clause id="D" obligation="normative" type="scope" displayorder="4">
            <title id="_">Scope</title>
            <fmt-title depth="1" id="_">
              <span class="fmt-caption-label">
                <semx element="autonum" source="D">1</semx>
                <span class="fmt-clause-delim">.</span>
              </span>
              <span class="fmt-caption-delim">
                <tab/>
              </span>
              <semx element="title" source="_">Scope</semx>
            </fmt-title>
            <fmt-xref-label>
              <span class="fmt-element-name">klaŭzo</span>
              <semx element="autonum" source="D">1</semx>
            </fmt-xref-label>
            <p id="E">
              <eref type="inline" bibitemid="ISO712" id="_">
                <locality type="table">
                  <referenceFrom>1</referenceFrom>
                  <referenceTo>1</referenceTo>
                </locality>
              </eref>
              <semx element="eref" source="_">
                <fmt-xref type="inline" target="ISO712">ISO 712,  Tabelo 1–1</fmt-xref>
              </semx>
            </p>
          </clause>
          <clause id="H" obligation="normative" displayorder="6">
            <title id="_">Terms, definitions, symbols and abbreviated terms</title>
            <fmt-title depth="1" id="_">
              <span class="fmt-caption-label">
                <semx element="autonum" source="H">3</semx>
                <span class="fmt-clause-delim">.</span>
              </span>
              <span class="fmt-caption-delim">
                <tab/>
              </span>
              <semx element="title" source="_">Terms, definitions, symbols and abbreviated terms</semx>
            </fmt-title>
            <fmt-xref-label>
              <span class="fmt-element-name">klaŭzo</span>
              <semx element="autonum" source="H">3</semx>
            </fmt-xref-label>
            <terms id="I" obligation="normative">
              <title id="_">Normal Terms</title>
              <fmt-title depth="2" id="_">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="H">3</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="I">1</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_">Normal Terms</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">klaŭzo</span>
                <semx element="autonum" source="H">3</semx>
                <span class="fmt-autonum-delim">.</span>
                <semx element="autonum" source="I">1</semx>
              </fmt-xref-label>
              <term id="J">
                <fmt-name id="_">
                  <span class="fmt-caption-label">
                    <semx element="autonum" source="H">3</semx>
                    <span class="fmt-autonum-delim">.</span>
                    <semx element="autonum" source="I">1</semx>
                    <span class="fmt-autonum-delim">.</span>
                    <semx element="autonum" source="J">1</semx>
                    <span class="fmt-clause-delim">.</span>
                  </span>
                </fmt-name>
                <fmt-xref-label>
                  <span class="fmt-element-name">klaŭzo</span>
                  <semx element="autonum" source="H">3</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="I">1</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="J">1</semx>
                </fmt-xref-label>
                <preferred id="_">
                  <expression>
                    <name id="_">Term2</name>
                  </expression>
                </preferred>
                <fmt-preferred>
                  <p>
                    <semx element="preferred" source="_">
                      <strong>
                        <semx element="expression/name" source="_">Term2</semx>
                      </strong>
                    </semx>
                  </p>
                </fmt-preferred>
              </term>
            </terms>
            <definitions id="K">
              <title id="_">Simboloj kai mallongigitaj terminoj</title>
              <fmt-title depth="2" id="_">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="H">3</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="K">2</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_">Simboloj kai mallongigitaj terminoj</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">klaŭzo</span>
                <semx element="autonum" source="H">3</semx>
                <span class="fmt-autonum-delim">.</span>
                <semx element="autonum" source="K">2</semx>
              </fmt-xref-label>
              <dl>
                <dt>Symbol</dt>
                <dd>Definition</dd>
              </dl>
            </definitions>
          </clause>
          <definitions id="L" displayorder="7">
            <title id="_">Simboloj kai mallongigitaj terminoj</title>
            <fmt-title depth="1" id="_">
              <span class="fmt-caption-label">
                <semx element="autonum" source="L">4</semx>
                <span class="fmt-clause-delim">.</span>
              </span>
              <span class="fmt-caption-delim">
                <tab/>
              </span>
              <semx element="title" source="_">Simboloj kai mallongigitaj terminoj</semx>
            </fmt-title>
            <fmt-xref-label>
              <span class="fmt-element-name">klaŭzo</span>
              <semx element="autonum" source="L">4</semx>
            </fmt-xref-label>
            <dl>
              <dt>Symbol</dt>
              <dd>Definition</dd>
            </dl>
          </definitions>
          <clause id="M" inline-header="false" obligation="normative" displayorder="8">
            <title id="_">Clause 4</title>
            <fmt-title depth="1" id="_">
              <span class="fmt-caption-label">
                <semx element="autonum" source="M">5</semx>
                <span class="fmt-clause-delim">.</span>
              </span>
              <span class="fmt-caption-delim">
                <tab/>
              </span>
              <semx element="title" source="_">Clause 4</semx>
            </fmt-title>
            <fmt-xref-label>
              <span class="fmt-element-name">klaŭzo</span>
              <semx element="autonum" source="M">5</semx>
            </fmt-xref-label>
            <clause id="N" inline-header="false" obligation="normative">
              <title id="_">Introduction</title>
              <fmt-title depth="2" id="_">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="M">5</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="N">1</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_">Introduction</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">klaŭzo</span>
                <semx element="autonum" source="M">5</semx>
                <span class="fmt-autonum-delim">.</span>
                <semx element="autonum" source="N">1</semx>
              </fmt-xref-label>
              <note id="M-n1" autonum="">
                <fmt-name id="_">
                  <span class="fmt-caption-label">
                    <span class="fmt-element-name">NOTO</span>
                  </span>
                  <span class="fmt-label-delim">
                    <tab/>
                  </span>
                </fmt-name>
                <fmt-xref-label>
                  <span class="fmt-element-name">noto</span>
                </fmt-xref-label>
                <fmt-xref-label container="N">
                  <span class="fmt-xref-container">
                    <span class="fmt-element-name">klaŭzo</span>
                    <semx element="autonum" source="M">5</semx>
                    <span class="fmt-autonum-delim">.</span>
                    <semx element="autonum" source="N">1</semx>
                  </span>
                  <span class="fmt-comma">—</span>
                  <span class="fmt-element-name">noto</span>
                </fmt-xref-label>
              </note>
            </clause>
            <clause id="O" inline-header="false" obligation="normative">
              <title id="_">Clause 4.2</title>
              <fmt-title depth="2" id="_">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="M">5</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="O">2</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_">Clause 4.2</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">klaŭzo</span>
                <semx element="autonum" source="M">5</semx>
                <span class="fmt-autonum-delim">.</span>
                <semx element="autonum" source="O">2</semx>
              </fmt-xref-label>
            </clause>
          </clause>
          <references id="R" obligation="informative" normative="true" displayorder="5">
            <title id="_">Normative References</title>
            <fmt-title depth="1" id="_">
              <span class="fmt-caption-label">
                <semx element="autonum" source="R">2</semx>
                <span class="fmt-clause-delim">.</span>
              </span>
              <span class="fmt-caption-delim">
                <tab/>
              </span>
              <semx element="title" source="_">Normative References</semx>
            </fmt-title>
            <fmt-xref-label>
              <span class="fmt-element-name">klaŭzo</span>
              <semx element="autonum" source="R">2</semx>
            </fmt-xref-label>
            <bibitem id="ISO712" type="standard">
              <biblio-tag>ISO 712, </biblio-tag>
              <formattedref><em>Cereals and cereal products</em>.</formattedref>
              <title format="text/plain">Cereals and cereal products</title>
              <docidentifier>ISO 712</docidentifier>
              <docidentifier scope="biblio-tag">ISO 712</docidentifier>
              <contributor>
                <role type="publisher"/>
                <organization>
                  <abbreviation>ISO</abbreviation>
                </organization>
              </contributor>
            </bibitem>
          </references>
        </sections>
        <annex id="P" inline-header="false" obligation="normative" autonum="A" displayorder="9">
          <title id="_">Annex</title>
          <fmt-title id="_">
            <strong>
              <span class="fmt-caption-label">
                <span class="fmt-element-name">
                  <strong>Aldono</strong>
                </span>
                <semx element="autonum" source="P">A</semx>
              </span>
            </strong>
            <br/>
            <span class="fmt-obligation">(normative)</span>
            <span class="fmt-caption-delim">
              <br/>
              <br/>
            </span>
            <semx element="title" source="_">
              <strong>Annex</strong>
            </semx>
          </fmt-title>
          <fmt-xref-label>
            <span class="fmt-element-name">
              <strong>aldono</strong>
            </span>
            <semx element="autonum" source="P">A</semx>
          </fmt-xref-label>
          <variant-title type="toc">
            <span class="fmt-caption-label">
              <span class="fmt-element-name">Aldono</span>
              <semx element="autonum" source="P">A</semx>
            </span>
            <span class="fmt-caption-delim">
              <tab/>
            </span>
            <semx element="title" source="_">Annex</semx>
          </variant-title>
          <clause id="Q" inline-header="false" obligation="normative" autonum="A.1">
            <title id="_">Annex A.1</title>
            <fmt-title depth="2" id="_">
              <span class="fmt-caption-label">
                <semx element="autonum" source="P">A</semx>
                <span class="fmt-autonum-delim">.</span>
                <semx element="autonum" source="Q">1</semx>
                <span class="fmt-clause-delim">.</span>
              </span>
              <span class="fmt-caption-delim">
                <tab/>
              </span>
              <semx element="title" source="_">Annex A.1</semx>
            </fmt-title>
            <fmt-xref-label>
              <span class="fmt-element-name">
                <strong>aldono</strong>
              </span>
              <semx element="autonum" source="P">A</semx>
              <span class="fmt-autonum-delim">.</span>
              <semx element="autonum" source="Q">1</semx>
            </fmt-xref-label>
            <clause id="Q1" inline-header="false" obligation="normative" autonum="A.1.1">
              <title id="_">Annex A.1a</title>
              <fmt-title depth="3" id="_">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="P">A</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="Q">1</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="Q1">1</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_">Annex A.1a</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">
                  <strong>aldono</strong>
                </span>
                <semx element="autonum" source="P">A</semx>
                <span class="fmt-autonum-delim">.</span>
                <semx element="autonum" source="Q">1</semx>
                <span class="fmt-autonum-delim">.</span>
                <semx element="autonum" source="Q1">1</semx>
              </fmt-xref-label>
            </clause>
          </clause>
        </annex>
        <bibliography>
          <clause id="S" obligation="informative" displayorder="10">
            <title id="_">Bibliography</title>
            <fmt-title depth="1" id="_">
              <semx element="title" source="_">Bibliography</semx>
            </fmt-title>
            <references id="T" obligation="informative" normative="false">
              <title id="_">Bibliography Subsection</title>
              <fmt-title depth="2" id="_">
                <semx element="title" source="_">Bibliography Subsection</semx>
              </fmt-title>
            </references>
          </clause>
        </bibliography>
      </iso-standard>
    OUTPUT

    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options
      .merge({ i18nyaml: "spec/isodoc/assets/i18n.yaml" }))
      .convert("test", input.sub("LANGUAGE", "eo").sub("SCRIPT", "Latn"), true)
    expect(strip_guid(pres_output
    .sub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to presxml
  end

  it "internationalises doctype and stage" do
    mock_i18n
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata>
      <language>eo</language>
      <script>Latn</script>
      <status>
      <stage>published</stage>
      <substage>withdrawn</substage>
      </status>
      <ext>
      <doctype>brochure</doctype>
      </ext>
      </bibdata>
      </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <bibdata>
            <language current="true">eo</language>
            <script current="true">Latn</script>
            <status>
         <stage language="">published</stage>
         <stage language="eo">publikigita</stage>
         <substage language="">withdrawn</substage>
         <substage language="eo">fortirita</substage>
      </status>
            <ext>
               <doctype language="">brochure</doctype>
               <doctype language="eo">broŝuro</doctype>
            </ext>
         </bibdata>
      </iso-standard>
    OUTPUT

    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options
        .merge({ i18nyaml: "spec/isodoc/assets/i18n.yaml" }))
      .convert("test", input, true)
    expect(strip_guid(pres_output
    .sub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to presxml

    ext = <<~EXT
         <metanorma-extension>
      <presentation-metadata>
      <doctype-alias>conference proceedings</doctype-alias>
      <stage-alias>circulated</stage-alias>
      </presentation-metadata>
      </metanorma-extension>
    EXT
    presxml = <<~OUTPUT
       <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <bibdata>
             <language current="true">eo</language>
             <script current="true">Latn</script>
                  <status>
         <stage language="">published</stage>
         <stage language="eo">eldonita</stage>
         <substage language="">withdrawn</substage>
         <substage language="eo">fortirita</substage>
      </status>
             <ext>
                <doctype language="">brochure</doctype>
                <doctype language="eo">konferencaktoj</doctype>
             </ext>
          </bibdata>
             <metanorma-extension>
              <presentation-metadata>
                 <doctype-alias>conference proceedings</doctype-alias>
                 <stage-alias>circulated</stage-alias>
              </presentation-metadata>
           </metanorma-extension>
       </iso-standard>
    OUTPUT

    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options
        .merge({ i18nyaml: "spec/isodoc/assets/i18n.yaml" }))
      .convert("test", input.sub("</bibdata>", "</bibdata>#{ext}"), true)
    expect(strip_guid(pres_output
    .sub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to presxml
  end

  it "configures admonitions icons" do
    mock_i18n
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
          <bibdata>
      <language>eo</language>
      <script>Latn</script>
      </bibdata>
          <preface><foreword id="fwd">
          <admonition id="_70234f78-64e5-4dfc-8b6f-f3f037348b69" type="caution">
        <p id="_e94663cc-2473-4ccc-9a72-983a74d989f2">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
      </admonition>
          <admonition id="_70234f78-64e5-4dfc-8b6f-f3f037348b6a" type="caution">
          <name>Title</name>
        <p id="_e94663cc-2473-4ccc-9a72-983a74d989f2">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
      </admonition>
          <admonition id="_70234f78-64e5-4dfc-8b6f-f3f037348b6b" type="caution" notag="true">
        <p id="_e94663cc-2473-4ccc-9a72-983a74d989f2">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
      </admonition>
          </foreword></preface>
          </iso-standard>
    INPUT
    presxml = <<~INPUT
      <foreword id="fwd" displayorder="2">
        <title id="_">Antaŭparolo</title>
        <fmt-title depth="1" id="_">
          <semx element="title" source="_">Antaŭparolo</semx>
        </fmt-title>
        <admonition id="_" type="caution">
          <fmt-name id="_">
            <span class="fmt-caption-label">
              <span class="fmt-element-name">
                <span class="fmt-admonition-icon">⚠️</span>
              </span>
            </span>
          </fmt-name>
          <p id="_">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
        </admonition>
        <admonition id="_" type="caution">
          <name id="_">Title</name>
          <fmt-name id="_">
            <span class="fmt-caption-label">
              <span class="fmt-admonition-icon">⚠️</span>
            </span>
            <span class="fmt-caption-delim"/>
            <semx element="name" source="_">Title</semx>
          </fmt-name>
          <p id="_">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
        </admonition>
        <admonition id="_" type="caution" notag="true">
          <p id="_">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
        </admonition>
      </foreword>
    INPUT
    expect(strip_guid(moxml_tree(Metanorma::Presentation::XMLConvert
      .new({ i18nyaml: "spec/isodoc/assets/i18n.yaml" }
      .merge(presxml_options))
      .convert("test", input, true))
      .at("//xmlns:foreword").to_xml))
      .to be_xml_equivalent_to presxml
  end

  it "internationalises locality" do
    mock_i18n
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata>
      <language>eo</language>
      <script>Latn</script>
      <status>
      <stage>published</stage>
      <substage>withdrawn</substage>
      </status>
      <edition>2</edition>
      <ext>
      <doctype>brochure</doctype>
      </ext>
      </bibdata>
      <preface>
      <foreword obligation="informative" id="_">
         <title>Foreword</title>
         <p id="A"><eref type="inline" bibitemid="ISO712"><locality type="locality:prelude"><referenceFrom>7</referenceFrom></locality></eref></p>
       </foreword>
       </preface>
       <bibliography><references id="_normative_references" obligation="informative" normative="true"><title>Normative References</title>
      <bibitem id="ISO712" type="standard">
        <title format="text/plain">Cereals and cereal products</title>
        <docidentifier>ISO 712</docidentifier>
        <contributor>
          <role type="publisher"/>
          <organization>
            <abbreviation>ISO</abbreviation>
          </organization>
        </contributor>
      </bibitem>
          </references>
          </bibliography>
      </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <p id="A">
         <eref type="inline" bibitemid="ISO712" id="_">
            <locality type="locality:prelude">
               <referenceFrom>7</referenceFrom>
            </locality>
         </eref>
         <semx element="eref" source="_">
            <fmt-xref type="inline" target="ISO712">ISO\u00a0712, Preludo 7</fmt-xref>
         </semx>
      </p>
    OUTPUT
    expect(strip_guid(moxml_tree(Metanorma::Presentation::XMLConvert
      .new({ i18nyaml: "spec/isodoc/assets/i18n.yaml" }
      .merge(presxml_options))
      .convert("test", input, true))
      .at("//xmlns:p[@id='A']").to_xml))
      .to be_xml_equivalent_to presxml
  end

  it "internationalises non-numeric edition" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata>
      <language>LANGUAGE</language>
      <script>SCRIPT</script>
      <edition>2.1</edition>
      </bibdata>
      </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <bibdata>
            <language current="true">en</language>
            <script current="true">Latn</script>
            <edition language="">2.1</edition>
            <edition language="en">edition 2.1</edition>
         </bibdata>
      </iso-standard>
    OUTPUT
    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input.sub("LANGUAGE", "en").sub("SCRIPT", "Latn"), true)
    expect(strip_guid(pres_output)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <bibdata>
            <language current="true">zh</language>
            <script current="true">Hans</script>
            <edition language="">2.1</edition>
            <edition language="zh">第2.1版</edition>
         </bibdata>
      </iso-standard>
    OUTPUT
    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input.sub("LANGUAGE", "zh").sub("SCRIPT", "Hans"), true)
    expect(strip_guid(pres_output)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
  end

  it "processes LTR within RTL" do
    c = Metanorma::Presentation::Convert.new({})
    c.convert_init(<<~INPUT, "test", false)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata type="standard">
      <language>fa</language>
      <script>Arab</script>
      </bibdata>
      </iso-standard>
    INPUT
    expect(c.i18n.l10n("hello!", "en", "Latn")).to eq "&#x200e;hello!&#x200e;"
  end

  it "processes Hebrew RTL within LTR" do
    c = Metanorma::Presentation::Convert.new({})
    c.convert_init(<<~INPUT, "test", false)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata type="standard">
      <language>en</language>
      </bibdata>
      </iso-standard>
    INPUT
    expect(c.i18n.l10n("hello!", "he", "Hebr")).to eq "&#x200f;hello!&#x200f;"
  end

  it "processes Arabic RTL within LTR" do
    c = Metanorma::Presentation::Convert.new({})
    c.convert_init(<<~INPUT, "test", false)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata type="standard">
      <language>en</language>
      </bibdata>
      </iso-standard>
    INPUT
    expect(c.i18n.l10n("hello!", "fa", "Arab")).to eq "&#x61c;hello!&#x61c;"
  end

  it "does extended titles in CJK" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata><language>zh</language><script>Hans</script></bibdata>
        <boilerplate>
          <copyright-statement>
          <clause>
            <title>版權</title>
          </clause>
          <clause>
            <title>版權聲明</title>
          </clause>
          <clause language="en">
            <title>版權</title>
          </clause>
          </copyright-statement>
        </boilerplate>
        <preface>
        <floating-title>樣板</floating-title>
        <abstract obligation="informative" language="jp">
           <title>解題</title>
        </abstract>
        <foreword obligation="informative">
           <title>文件序言</title>
           <p id="A">This is a preamble</p>
         </foreword>
        <floating-title>介紹性陳述</floating-title>
          <introduction id="B" obligation="informative">
           <title>簡介</title>
           <clause id="C" inline-header="false" obligation="informative">
           <title>引言部分</title>
           <clause id="C" inline-header="false" obligation="informative">
           <title>附則</title>
         </clause>
         </introduction>
         <clause id="D"><title language="en">Ad</title></clause>
         </preface>
        </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <bibdata>
             <language current="true">zh</language>
             <script current="true">Hans</script>
          </bibdata>
          <boilerplate>
             <copyright-statement>
                <clause id="_">
                   <title id="_">版權</title>
                   <fmt-title id="_" depth="1">
                      <semx element="title" source="_">版\u3000權</semx>
                   </fmt-title>
                </clause>
                <clause id="_">
                   <title id="_">版權聲明</title>
                   <fmt-title id="_" depth="1">
                      <semx element="title" source="_">版權聲明</semx>
                   </fmt-title>
                </clause>
                <clause language="en" id="_">
                   <title id="_">版權</title>
                   <fmt-title id="_" depth="1">
                      <semx element="title" source="_">版\u3000權</semx>
                   </fmt-title>
                </clause>
             </copyright-statement>
          </boilerplate>
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">目\u3000次</fmt-title>
             </clause>
             <floating-title original-id="_">樣\u3000板</floating-title>
             <p id="_" type="floating-title" displayorder="2">
                <semx element="floating-title" source="_">樣\u3000板</semx>
             </p>
             <abstract obligation="informative" language="jp" displayorder="3" id="_">
                <title id="_">解題</title>
                <fmt-title id="_" depth="1">
                   <semx element="title" source="_">解\u3000題</semx>
                </fmt-title>
             </abstract>
             <foreword obligation="informative" displayorder="4" id="_">
                <title id="_">文件序言</title>
                <fmt-title id="_" depth="1">
                   <semx element="title" source="_">文件序言</semx>
                </fmt-title>
                <p id="A">This is a preamble</p>
             </foreword>
             <floating-title original-id="_">介紹性陳述</floating-title>
             <p id="_" type="floating-title" displayorder="5">
                <semx element="floating-title" source="_">介紹性陳述</semx>
             </p>
             <introduction id="B" obligation="informative" displayorder="6">
                <title id="_">簡介</title>
                <fmt-title id="_" depth="1">
                   <semx element="title" source="_">簡\u3000介</semx>
                </fmt-title>
                <clause id="C" inline-header="false" obligation="informative">
                   <title id="_">引言部分</title>
                   <fmt-title id="_" depth="3">
                      <semx element="title" source="_">引言部分</semx>
                   </fmt-title>
                   <clause id="C" inline-header="false" obligation="informative">
                      <title id="_">附則</title>
                      <fmt-title id="_" depth="3">
                         <semx element="title" source="_">附則</semx>
                      </fmt-title>
                   </clause>
                </clause>
                <clause id="D">
                   <title language="en" id="_">Ad</title>
                   <fmt-title id="_" depth="2">
                      <semx element="title" source="_">Ad</semx>
                   </fmt-title>
                </clause>
             </introduction>
          </preface>
       </iso-standard>
    OUTPUT
    expect(strip_guid(Metanorma::Presentation::XMLConvert
      .new(presxml_options).convert("test", input, true)
      .sub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to presxml
  end

  it "inserts localized-strings" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata type="standard">
      <language>ja</language>
      </bibdata>
      </iso-standard>
    INPUT
    xml = moxml_tree(Metanorma::Presentation::XMLConvert
      .new(presxml_options).convert("test", input, true))
    expect(xml.at("//xmlns:localized-string[@language = 'ja']")).not_to be nil
    expect(xml.at("//xmlns:localized-string[@language = 'en']")).to be nil
    expect(xml.at("//xmlns:localized-string[@language = 'fr']")).to be nil
    expect(xml.at("//xmlns:localized-string[@language = 'ja'][@key = 'scope']").text).to eq "適用範囲"

    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata type="standard">
        <title language="en">Title</title>
      <language>ja</language>
      </bibdata>
      </iso-standard>
    INPUT
    xml = moxml_tree(Metanorma::Presentation::XMLConvert
      .new(presxml_options).convert("test", input, true))
    expect(xml.at("//xmlns:localized-string[@language = 'ja']")).not_to be nil
    expect(xml.at("//xmlns:localized-string[@language = 'en']")).not_to be nil
    expect(xml.at("//xmlns:localized-string[@language = 'fr']")).to be nil
    expect(xml.at("//xmlns:localized-string[@language = 'ja'][@key = 'scope']").text).to eq "適用範囲"
    expect(xml.at("//xmlns:localized-string[@language = 'en'][@key = 'scope']").text).to eq "Scope"
  end

  it "names the term source in Chinese" do
    expect(Metanorma::I18n.new("zh", "Hans").source).to eq("来源")
    expect(Metanorma::I18n.new("zh", "Hant").source).to eq("來源")
  end

  it "keeps a short CJK bibdata title as authored, spacing its presentation slots" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata><language>zh</language><script>Hans</script>
          <title language="zh" type="title-main">棉短绒</title>
        </bibdata>
        <preface><foreword obligation="informative"><title>前言</title>
          <p id="A">Text</p></foreword></preface>
        <sections><clause id="D" obligation="normative" type="scope">
          <title>范围</title><p id="E">Text</p></clause></sections>
      </iso-standard>
    INPUT
    presxml = moxml_tree(Metanorma::Presentation::XMLConvert.new({})
      .convert("test", input, true))
    presxml.remove_namespaces!
    expect(presxml.at("//bibdata/title").text).to eq("棉短绒")
    expect(presxml.at("//foreword/fmt-title").text).to eq("前\u3000言")
  end

  private

  def mock_i18n
    allow_any_instance_of(Metanorma::I18n)
      .to receive(:load_yaml)
      .with("eo", "Latn", nil, anything)
      .and_return(Metanorma::I18n.new("eo", "Latn")
      .normalise_hash(YAML.load_file("spec/isodoc/assets/i18n.yaml")))
    allow_any_instance_of(Metanorma::I18n)
      .to receive(:load_yaml)
      .with("eo", "Latn", "spec/isodoc/assets/i18n.yaml", anything)
      .and_return(Metanorma::I18n.new("eo", "Latn")
      .normalise_hash(YAML.load_file("spec/isodoc/assets/i18n.yaml")))
    allow_any_instance_of(Metanorma::I18n)
      .to receive(:load_yaml)
      .with("eo", "Latn", anything, kind_of(Hash))
      .and_return(Metanorma::I18n.new("eo", "Latn")
      .normalise_hash(YAML.load_file("spec/isodoc/assets/i18n.yaml")))
  end
end
