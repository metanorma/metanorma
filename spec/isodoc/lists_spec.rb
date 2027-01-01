require "spec_helper"

RSpec.describe Metanorma::Presentation do
  it "processes unordered lists" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface>
          <clause type="toc" id="_" displayorder="1"> <fmt-title id="_" depth="1">Table of contents</fmt-title> </clause>
          <foreword displayorder="2" id="fwd"><fmt-title id="_">Foreword</fmt-title>
          <ul id="_61961034-0fb1-436b-b281-828857a59ddb"  keep-with-next="true" keep-lines-together="true">
          <name>Caption</name>
        <li>
          <p id="_cb370dd3-8463-4ec7-aa1a-96f644e2e9a2">Level 1</p>
        </li>
        <li>
          <p id="_60eb765c-1f6c-418a-8016-29efa06bf4f9">deletion of 4.3.</p>
          <ul id="_61961034-0fb1-436b-b281-828857a59ddc"  keep-with-next="true" keep-lines-together="true">
          <li>
          <p id="_cb370dd3-8463-4ec7-aa1a-96f644e2e9a3">Level 2</p>
          <ul id="_61961034-0fb1-436b-b281-828857a59ddc"  keep-with-next="true" keep-lines-together="true">
          <li>
          <p id="_cb370dd3-8463-4ec7-aa1a-96f644e2e9a3">Level 3</p>
          <ul id="_61961034-0fb1-436b-b281-828857a59ddc"  keep-with-next="true" keep-lines-together="true">
          <li>
          <p id="_cb370dd3-8463-4ec7-aa1a-96f644e2e9a3">Level 4</p>
        </li>
        </ul>
        </li>
        </ul>
        </li>
          </ul>
        </li>
      </ul>
      </foreword></preface>
      </iso-standard>
    INPUT
    presxml = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <preface>
             <foreword displayorder="1" id="fwd">
                <title id="_">Foreword</title>
                <fmt-title id="_" depth="1">Foreword</fmt-title>
                <ul id="_" keep-with-next="true" keep-lines-together="true">
                   <name id="_">Caption</name>
                   <fmt-name id="_">
                      <semx element="name" source="_">Caption</semx>
                   </fmt-name>
                   <li id="_">
                      <fmt-name id="_">
                         <semx element="autonum" source="_">—</semx>
                      </fmt-name>
                      <p id="_">Level 1</p>
                   </li>
                   <li id="_">
                      <fmt-name id="_">
                         <semx element="autonum" source="_">—</semx>
                      </fmt-name>
                      <p id="_">deletion of 4.3.</p>
                      <ul id="_" keep-with-next="true" keep-lines-together="true">
                         <li id="_">
                            <fmt-name id="_">
                               <semx element="autonum" source="_">—</semx>
                            </fmt-name>
                            <p id="_">Level 2</p>
                            <ul id="_" keep-with-next="true" keep-lines-together="true">
                               <li id="_">
                                  <fmt-name id="_">
                                     <semx element="autonum" source="_">—</semx>
                                  </fmt-name>
                                  <p id="_">Level 3</p>
                                  <ul id="_" keep-with-next="true" keep-lines-together="true">
                                     <li id="_">
                                        <fmt-name id="_">
                                           <semx element="autonum" source="_">—</semx>
                                        </fmt-name>
                                        <p id="_">Level 4</p>
                                     </li>
                                  </ul>
                               </li>
                            </ul>
                         </li>
                      </ul>
                   </li>
                </ul>
             </foreword>
             <clause type="toc" id="_" displayorder="2">
                <fmt-title id="_" depth="1">Table of contents</fmt-title>
             </clause>
          </preface>
       </iso-standard>
    INPUT
    pres_output = Metanorma::Presentation::XMLConvert.new({})
      .convert("test", input, true)
    expect(strip_guid(pres_output
      .sub(%r{<metanorma-extension>.*</metanorma-extension>}m, "")))
      .to be_xml_equivalent_to presxml
  end

  it "processes ordered lists" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface>
          <foreword id="_" displayorder="2">
          <ol id="_ae34a226-aab4-496d-987b-1aa7b6314026" type="alphabet"  keep-with-next="true" keep-lines-together="true">
          <name>Caption</name>
        <li>
          <p id="_0091a277-fb0e-424a-aea8-f0001303fe78">Level 1</p>
          </li>
          </ol>
        <ol id="A">
        <li>
          <p id="_0091a277-fb0e-424a-aea8-f0001303fe78">Level 1</p>
          </li>
        <li>
          <p id="_8a7b6299-db05-4ff8-9de7-ff019b9017b2">Level 1</p>
        <ol>
        <li>
          <p id="_ea248b7f-839f-460f-a173-a58a830b2abe">Level 2</p>
        <ol start="3">
        <li>
          <p id="_ea248b7f-839f-460f-a173-a58a830b2abe">Level 3</p>
        <ol>
        <li>
          <p id="_ea248b7f-839f-460f-a173-a58a830b2abe">Level 4</p>
        </li>
        </ol>
        </li>
        </ol>
        </li>
        </ol>
        </li>
        </ol>
        </li>
      </ol>
      </foreword></preface>
      </iso-standard>
    INPUT
    presxml = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <preface>
            <clause type="toc" id="_" displayorder="1">
               <fmt-title id="_" depth="1">Table of contents</fmt-title>
            </clause>
            <foreword id="_" displayorder="2">
               <title id="_">Foreword</title>
               <fmt-title id="_" depth="1">
                  <semx element="title" source="_">Foreword</semx>
               </fmt-title>
               <ol id="_" type="alphabet" keep-with-next="true" keep-lines-together="true" autonum="1">
                  <name id="_">Caption</name>
                  <fmt-name id="_">
                     <semx element="name" source="_">Caption</semx>
                  </fmt-name>
                  <li id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">a</semx>
                        <span class="fmt-label-delim">)</span>
                     </fmt-name>
                     <p id="_">Level 1</p>
                  </li>
               </ol>
               <ol id="A" type="alphabet">
                  <li id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">a</semx>
                        <span class="fmt-label-delim">)</span>
                     </fmt-name>
                     <p id="_">Level 1</p>
                  </li>
                  <li id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">b</semx>
                        <span class="fmt-label-delim">)</span>
                     </fmt-name>
                     <p id="_">Level 1</p>
                     <ol type="arabic">
                        <li id="_">
                           <fmt-name id="_">
                              <semx element="autonum" source="_">1</semx>
                              <span class="fmt-label-delim">)</span>
                           </fmt-name>
                           <p id="_">Level 2</p>
                           <ol type="roman" start="3">
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">iii</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 <p id="_">Level 3</p>
                                 <ol type="alphabet_upper">
                                    <li id="_">
                                       <fmt-name id="_">
                                          <semx element="autonum" source="_">A</semx>
                                          <span class="fmt-label-delim">.</span>
                                       </fmt-name>
                                       <p id="_">Level 4</p>
                                    </li>
                                 </ol>
                              </li>
                           </ol>
                        </li>
                     </ol>
                  </li>
               </ol>
            </foreword>
         </preface>
      </iso-standard>
    INPUT

    pres_output = Metanorma::Presentation::XMLConvert.new({})
      .convert("test", input, true)
    expect(strip_guid(pres_output
      .sub(%r{<metanorma-extension>.*</metanorma-extension>}m, "")))
      .to be_xml_equivalent_to presxml
  end

  it "degrades gracefully on ol types outside the named-template set" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <preface>
      <foreword id="F" displayorder="2">
      <ol id="A" type="R%d">
      <li id="L1"><p id="P1">Level 1</p></li>
      </ol>
      </foreword></preface>
      </iso-standard>
    INPUT
    pres_output = Metanorma::Presentation::XMLConvert.new({})
      .convert("test", input, true)
    xml = moxml_tree(pres_output)
    xml.remove_namespaces!
    lbl = xml.at("//ol[@id = 'A']/li/fmt-name")
    expect(lbl).not_to be_nil
    expect(lbl.at("./semx[@element = 'autonum']")).not_to be_nil
    expect(lbl.at(".//span[@class = 'fmt-label-delim']")).to be_nil
  end

  it "processes mixed ordered and unordered lists" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface>
          <foreword id="_" displayorder="2">
        <ul id="A">
        <li id="A1">
          <p id="_0091a277-fb0e-424a-aea8-f0001303fe78">Level 1</p>
          </li>
        <li id="A2">
          <p id="_8a7b6299-db05-4ff8-9de7-ff019b9017b2">Level 1</p>
        <ol id="B">
        <li id="B1">
          <p id="_ea248b7f-839f-460f-a173-a58a830b2abe">Level 2</p>
        <ol start="3" id="C">
        <li id="C1">
          <p id="_ea248b7f-839f-460f-a173-a58a830b2abe">Level 3</p>
        <ul id="D">
        <li id="D1">
          <p id="_ea248b7f-839f-460f-a173-a58a830b2abe">Level 4</p>
        </li>
        </ul>
        </li>
        </ol>
        </li>
        </ol>
        </li>
        </ul>
      </foreword></preface>
      </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title depth="1" id="_">Table of contents</fmt-title>
             </clause>
             <foreword id="_" displayorder="2">
                <title id="_">Foreword</title>
                <fmt-title depth="1" id="_">
                   <semx element="title" source="_">Foreword</semx>
                </fmt-title>
                <ul id="A">
                   <li id="A1">
                      <fmt-name id="_">
                         <semx element="autonum" source="A1">—</semx>
                      </fmt-name>
                      <p id="_">Level 1</p>
                   </li>
                   <li id="A2">
                      <fmt-name id="_">
                         <semx element="autonum" source="A2">—</semx>
                      </fmt-name>
                      <p id="_">Level 1</p>
                      <ol id="B" type="arabic">
                         <li id="B1">
                            <fmt-name id="_">
                               <semx element="autonum" source="B1">1</semx>
                               <span class="fmt-label-delim">)</span>
                            </fmt-name>
                            <p id="_">Level 2</p>
                            <ol start="3" id="C" type="roman">
                               <li id="C1">
                                  <fmt-name id="_">
                                     <semx element="autonum" source="C1">iii</semx>
                                     <span class="fmt-label-delim">)</span>
                                  </fmt-name>
                                  <p id="_">Level 3</p>
                                  <ul id="D">
                                     <li id="D1">
                                        <fmt-name id="_">
                                           <semx element="autonum" source="D1">—</semx>
                                        </fmt-name>
                                        <p id="_">Level 4</p>
                                     </li>
                                  </ul>
                               </li>
                            </ol>
                         </li>
                      </ol>
                   </li>
                </ul>
             </foreword>
          </preface>
       </iso-standard>
    OUTPUT
    pres_output = Metanorma::Presentation::XMLConvert.new({})
      .convert("test", input, true)
    expect(strip_guid(pres_output
      .sub(%r{<metanorma-extension>.*</metanorma-extension>}m, "")))
      .to be_xml_equivalent_to presxml
  end

  it "processes definition lists" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface>
          <foreword id="_" displayorder="2">
          <dl id="_732d3f57-4f88-40bf-9ae9-633891edc395"  keep-with-next="true" keep-lines-together="true">
          <name>Caption</name>
        <dt>
          W
        </dt>
        <dd>
          <p id="_05d81174-3a41-44af-94d8-c78b8d2e175d">mass fraction of gelatinized kernels, expressed in per cent</p>
        </dd>
        <dt><stem type="AsciiMath">w</stem></dt>
        <dd><p>??</p></dd>
        <note><p>This is a note</p></note>
        </dl>
      </foreword></preface>
      </iso-standard>
    INPUT
    presxml = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <preface>
            <clause type="toc" id="_" displayorder="1">
               <fmt-title id="_" depth="1">Table of contents</fmt-title>
            </clause>
            <foreword id="_" displayorder="2">
               <title id="_">Foreword</title>
               <fmt-title id="_" depth="1">
                  <semx element="title" source="_">Foreword</semx>
               </fmt-title>
               <dl id="_" keep-with-next="true" keep-lines-together="true" autonum="">
                  <name id="_">Caption</name>
                  <fmt-name id="_">
                     <semx element="name" source="_">Caption</semx>
                  </fmt-name>
                  <dt>
          W
        </dt>
                  <dd>
                     <p id="_">mass fraction of gelatinized kernels, expressed in per cent</p>
                  </dd>
                  <dt>
             <stem type="AsciiMath" id="_">w</stem>
             <fmt-stem type="AsciiMath">
                <semx element="stem" source="_">w</semx>
             </fmt-stem>
                  </dt>
                  <dd>
                     <p>??</p>
                  </dd>
                  <note>
                     <fmt-name id="_">
                        <span class="fmt-caption-label">
                           <span class="fmt-element-name">NOTE</span>
                        </span>
                        <span class="fmt-label-delim">
                           <tab/>
                        </span>
                     </fmt-name>
                     <p>This is a note</p>
                  </note>
               </dl>
            </foreword>
         </preface>
      </iso-standard>
    INPUT
    pres_output = Metanorma::Presentation::XMLConvert.new({})
      .convert("test", input, true)
    expect(strip_guid(pres_output
      .sub(%r{<metanorma-extension>.*</metanorma-extension>}m, "")))
      .to be_xml_equivalent_to presxml
  end

  it "converts simple lists to tables" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
        <sections>
           <clause id='A' inline-header='false' obligation='normative'>
             <title>Clause</title>
             <ol id="B1" display="table">
             <name>List Title</name>
             <li>A1
             <ul><li>B1</li>
             <li>B2</li>
             <li>B3</li>
             </ul>
             </li>
             <li>A2
             <ol>
             <li>B4
             <ol>
             <li>
             <ol>
             <li>C1</li>
             <li>C2</li>
             <li>C3</li>
             </ol>
             </li>
             <li>B5</li>
             </ol>
             </li>
             <li>B6
             </li>
             </ol>
             </li>
             </ol>
           </clause>
         </sections>
       </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <clause id="A" inline-header="false" obligation="normative" displayorder="2">
         <title id="_">Clause</title>
         <fmt-title depth="1" id="_">
            <span class="fmt-caption-label">
               <semx element="autonum" source="A">1</semx>
               <span class="fmt-clause-delim">.</span>
            </span>
            <span class="fmt-caption-delim">
               <tab/>
            </span>
            <semx element="title" source="_">Clause</semx>
         </fmt-title>
         <fmt-xref-label>
            <span class="fmt-element-name">Clause</span>
            <semx element="autonum" source="A">1</semx>
         </fmt-xref-label>
         <ol id="B1" display="table" type="alphabet" autonum="">
            <name id="_">List Title</name>
            <li id="_">
               <fmt-name id="_">
                  <semx element="autonum" source="_">a</semx>
                  <span class="fmt-label-delim">)</span>
               </fmt-name>
               A1
               <ul>
                  <li original-id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">—</semx>
                     </fmt-name>
                     B1
                  </li>
                  <li original-id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">—</semx>
                     </fmt-name>
                     B2
                  </li>
                  <li original-id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">—</semx>
                     </fmt-name>
                     B3
                  </li>
               </ul>
            </li>
            <li id="_">
               <fmt-name id="_">
                  <semx element="autonum" source="_">b</semx>
                  <span class="fmt-label-delim">)</span>
               </fmt-name>
               A2
               <ol type="arabic">
                  <li id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">1</semx>
                        <span class="fmt-label-delim">)</span>
                     </fmt-name>
                     B4
                     <ol type="roman">
                        <li id="_">
                           <fmt-name id="_">
                              <semx element="autonum" source="_">i</semx>
                              <span class="fmt-label-delim">)</span>
                           </fmt-name>
                           <ol type="alphabet_upper">
                              <li original-id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">A</semx>
                                    <span class="fmt-label-delim">.</span>
                                 </fmt-name>
                                 C1
                              </li>
                              <li original-id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">B</semx>
                                    <span class="fmt-label-delim">.</span>
                                 </fmt-name>
                                 C2
                              </li>
                              <li original-id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">C</semx>
                                    <span class="fmt-label-delim">.</span>
                                 </fmt-name>
                                 C3
                              </li>
                           </ol>
                        </li>
                        <li id="_">
                           <fmt-name id="_">
                              <semx element="autonum" source="_">ii</semx>
                              <span class="fmt-label-delim">)</span>
                           </fmt-name>
                           B5
                        </li>
                     </ol>
                  </li>
                  <li id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">2</semx>
                        <span class="fmt-label-delim">)</span>
                     </fmt-name>
                     B6
                  </li>
               </ol>
            </li>
            <fmt-ol>
               <table>
                  <fmt-name id="_">
                     <semx element="name" source="_">List Title</semx>
                  </fmt-name>
                  <tbody>
                     <tr>
                        <td>
                           <ol start="1" type="alphabet">
                              <li>
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">a</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 A1
                              </li>
                           </ol>
                        </td>
                        <td colspan="3">
                           <ul>
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">—</semx>
                                 </fmt-name>
                                 B1
                              </li>
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">—</semx>
                                 </fmt-name>
                                 B2
                              </li>
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">—</semx>
                                 </fmt-name>
                                 B3
                              </li>
                           </ul>
                        </td>
                     </tr>
                     <tr>
                        <td rowspan="3">
                           <ol start="2" type="alphabet">
                              <li>
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">b</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 A2
                              </li>
                           </ol>
                        </td>
                        <td rowspan="2">
                           <ol start="1" type="arabic">
                              <li>
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">1</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 B4
                              </li>
                           </ol>
                        </td>
                        <td>
                           <ol start="1" type="roman">
                              <li>
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">i</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                              </li>
                           </ol>
                        </td>
                        <td>
                           <ol type="alphabet_upper">
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">A</semx>
                                    <span class="fmt-label-delim">.</span>
                                 </fmt-name>
                                 C1
                              </li>
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">B</semx>
                                    <span class="fmt-label-delim">.</span>
                                 </fmt-name>
                                 C2
                              </li>
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">C</semx>
                                    <span class="fmt-label-delim">.</span>
                                 </fmt-name>
                                 C3
                              </li>
                           </ol>
                        </td>
                     </tr>
                     <tr>
                        <td colspan="2">
                           <ol start="2" type="roman">
                              <li>
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">ii</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 B5
                              </li>
                           </ol>
                        </td>
                     </tr>
                     <tr>
                        <td colspan="3">
                           <ol start="2" type="arabic">
                              <li>
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">2</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 B6
                              </li>
                           </ol>
                        </td>
                     </tr>
                  </tbody>
               </table>
            </fmt-ol>
         </ol>
      </clause>
    OUTPUT
    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(moxml_tree(pres_output)
          .at("//xmlns:clause[@id = 'A']").to_xml))
      .to be_xml_equivalent_to (presxml)
  end

  it "converts complex lists to tables" do
    input = <<~INPUT
            <iso-standard xmlns="http://riboseinc.com/isoxml">
            <bibdata/>
              <sections>
                 <clause id='A' inline-header='false' obligation='normative'>
                   <title>Clause</title>
      <ol id="A1" display="table" display-directives="colgroup='25,30,25'">
      <name id="_3f6e6ed6-a66c-c79f-a9dd-3234f354a073">Targets for productive capacity (area A)</name>
      <li><p id="_29296f80-85f7-7c9f-5bb4-da7c16ff3c22">increased value addition in natural resource-based industries</p>
      <ul id="_0104e57a-0637-6f97-518e-be980c51f149">
      <name id="_9eb9640d-4c6d-239b-ea98-a073ee855d5e">Indicator</name>
      <li><p id="_35657daa-b366-b773-c791-25f0d38d7e3f">industry, value added (constant 2000 USD)</p>
      </li>
      <li><p id="_268496b0-3b65-b955-a2a1-a56b3abe565d">industry, value added (annual % growth)</p>
      </li>
      <li><p id="_e2e11bfd-182e-5e3d-6acf-ed64ae0f73e2">GDP per person employed</p>
      </li>
      <li><p id="_c4a1b276-bc7c-c64a-7a55-1393cf1bd1d2">employment in industry</p>
      </li>
      </ul>
      </li>
      <li><p id="_0777cb28-19e7-cdb1-9092-3c845c2b3322">another list</p>
      <ol id="_6162b1fd-1edf-5677-7e0f-d061c1790ffd" display=""><li><p id="_ae83a10b-ef9e-279b-c985-32f4d173be97">another sublist entry 1</p>
      </li>
      <li><p id="_f597840a-a5d2-f13c-3716-51722776fa3d">another sublist entry 2</p>
      <ol id="_3688ec57-b3d8-6a58-c534-91cc4d9f0f5e" display=""><li><p id="_011f6d7f-78e2-b9e2-10fc-f7e17c43982f">subsublist 1</p>
      </li>
      <li><p id="_a86733e8-9444-aa4d-2ee4-5311be1b4c65">subsublist 2</p>
      </li>
      <li><p id="_96554ff3-69e1-99fd-7a7a-034c72ae5732">subsublist 3</p>
      </li>
      </ol>
      </li>
      </ol>
      </li>
      </ol>
      </clause>
      </sections>
      </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <clause id="A" inline-header="false" obligation="normative" displayorder="2">
         <title id="_">Clause</title>
         <fmt-title depth="1" id="_">
            <span class="fmt-caption-label">
               <semx element="autonum" source="A">1</semx>
               <span class="fmt-clause-delim">.</span>
            </span>
            <span class="fmt-caption-delim">
               <tab/>
            </span>
            <semx element="title" source="_">Clause</semx>
         </fmt-title>
         <fmt-xref-label>
            <span class="fmt-element-name">Clause</span>
            <semx element="autonum" source="A">1</semx>
         </fmt-xref-label>
         <ol id="A1" display="table" display-directives="colgroup='25,30,25'" type="alphabet" autonum="">
            <name id="_">Targets for productive capacity (area A)</name>
            <fmt-name id="_">
               <semx element="name" source="_">Targets for productive capacity (area A)</semx>
            </fmt-name>
            <li id="_">
               <fmt-name id="_">
                  <semx element="autonum" source="_">a</semx>
                  <span class="fmt-label-delim">)</span>
               </fmt-name>
               <p original-id="_">increased value addition in natural resource-based industries</p>
               <ul original-id="_">
                  <name id="_">Indicator</name>
                  <fmt-name id="_">
                     <semx element="name" source="_">Indicator</semx>
                  </fmt-name>
                  <li original-id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">—</semx>
                     </fmt-name>
                     <p original-id="_">industry, value added (constant 2000 USD)</p>
                  </li>
                  <li original-id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">—</semx>
                     </fmt-name>
                     <p original-id="_">industry, value added (annual % growth)</p>
                  </li>
                  <li original-id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">—</semx>
                     </fmt-name>
                     <p original-id="_">GDP per person employed</p>
                  </li>
                  <li original-id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">—</semx>
                     </fmt-name>
                     <p original-id="_">employment in industry</p>
                  </li>
               </ul>
            </li>
            <li id="_">
               <fmt-name id="_">
                  <semx element="autonum" source="_">b</semx>
                  <span class="fmt-label-delim">)</span>
               </fmt-name>
               <p original-id="_">another list</p>
               <ol id="_" display="" type="arabic">
                  <li id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">1</semx>
                        <span class="fmt-label-delim">)</span>
                     </fmt-name>
                     <p original-id="_">another sublist entry 1</p>
                  </li>
                  <li id="_">
                     <fmt-name id="_">
                        <semx element="autonum" source="_">2</semx>
                        <span class="fmt-label-delim">)</span>
                     </fmt-name>
                     <p original-id="_">another sublist entry 2</p>
                     <ol original-id="_" display="" type="roman">
                        <li original-id="_">
                           <fmt-name id="_">
                              <semx element="autonum" source="_">i</semx>
                              <span class="fmt-label-delim">)</span>
                           </fmt-name>
                           <p original-id="_">subsublist 1</p>
                        </li>
                        <li original-id="_">
                           <fmt-name id="_">
                              <semx element="autonum" source="_">ii</semx>
                              <span class="fmt-label-delim">)</span>
                           </fmt-name>
                           <p original-id="_">subsublist 2</p>
                        </li>
                        <li original-id="_">
                           <fmt-name id="_">
                              <semx element="autonum" source="_">iii</semx>
                              <span class="fmt-label-delim">)</span>
                           </fmt-name>
                           <p original-id="_">subsublist 3</p>
                        </li>
                     </ol>
                  </li>
               </ol>
            </li>
            <fmt-ol>
               <table>
                  <colgroup>
                     <col width="31.25%"/>
                     <col width="37.5%"/>
                     <col width="31.25%"/>
                  </colgroup>
                  <thead>
                     <tr>
                        <th>
                           <fmt-name id="_">
                              <semx element="name" source="_">Targets for productive capacity (area A)</semx>
                           </fmt-name>
                        </th>
                        <th>
                           <fmt-name id="_">
                              <semx element="name" source="_">Indicator</semx>
                           </fmt-name>
                        </th>
                        <th/>
                     </tr>
                  </thead>
                  <tbody>
                     <tr>
                        <td>
                           <ol start="1" type="alphabet">
                              <li>
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">a</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 <p id="_">increased value addition in natural resource-based industries</p>
                              </li>
                           </ol>
                        </td>
                        <td colspan="2">
                           <ul id="_">
                              <fmt-name id="_">
                                 <semx element="name" source="_">Indicator</semx>
                              </fmt-name>
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">—</semx>
                                 </fmt-name>
                                 <p id="_">industry, value added (constant 2000 USD)</p>
                              </li>
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">—</semx>
                                 </fmt-name>
                                 <p id="_">industry, value added (annual % growth)</p>
                              </li>
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">—</semx>
                                 </fmt-name>
                                 <p id="_">GDP per person employed</p>
                              </li>
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">—</semx>
                                 </fmt-name>
                                 <p id="_">employment in industry</p>
                              </li>
                           </ul>
                        </td>
                     </tr>
                     <tr>
                        <td rowspan="2">
                           <ol start="2" type="alphabet">
                              <li>
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">b</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 <p id="_">another list</p>
                              </li>
                           </ol>
                        </td>
                        <td colspan="2">
                           <ol start="1" type="arabic">
                              <li>
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">1</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 <p id="_">another sublist entry 1</p>
                              </li>
                           </ol>
                        </td>
                     </tr>
                     <tr>
                        <td>
                           <ol start="2" type="arabic">
                              <li>
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">2</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 <p id="_">another sublist entry 2</p>
                              </li>
                           </ol>
                        </td>
                        <td>
                           <ol id="_" display="" type="roman">
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">i</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 <p id="_">subsublist 1</p>
                              </li>
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">ii</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 <p id="_">subsublist 2</p>
                              </li>
                              <li id="_">
                                 <fmt-name id="_">
                                    <semx element="autonum" source="_">iii</semx>
                                    <span class="fmt-label-delim">)</span>
                                 </fmt-name>
                                 <p id="_">subsublist 3</p>
                              </li>
                           </ol>
                        </td>
                     </tr>
                  </tbody>
               </table>
            </fmt-ol>
         </ol>
      </clause>
    OUTPUT
    expect(strip_guid(Canon.format_xml(moxml_tree(Metanorma::Presentation::XMLConvert
          .new(presxml_options)
          .convert("test", input, true))
          .at("//xmlns:clause[@id = 'A']").to_xml)))
      .to be_xml_equivalent_to Canon.format_xml(presxml)

    # undercount, overcount colgroup
    expect(strip_guid(Canon.format_xml(moxml_tree(Metanorma::Presentation::XMLConvert
            .new(presxml_options)
      .convert("test", input.sub("25,30,25", "25,30,25,25"), true))
            .at("//xmlns:colgroup").to_xml)))
      .to be_xml_equivalent_to <<~XML
           <colgroup>
           <col width="31.25%"/>
           <col width="37.5%"/>
           <col width="31.25%"/>
        </colgroup>
      XML

    expect(strip_guid(Canon.format_xml(moxml_tree(Metanorma::Presentation::XMLConvert
          .new(presxml_options)
    .convert("test", input.sub("25,30,25", "80"), true))
          .at("//xmlns:colgroup").to_xml)))
      .to be_xml_equivalent_to <<~XML
           <colgroup>
           <col width="80.0%"/>
           <col width="10.0%"/>
           <col width="10.0%"/>
        </colgroup>
      XML
  end

  it "does not duplicate ids when converting lists to tables" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
        <sections>
           <clause id="A" inline-header="false" obligation="normative">
             <title>Clause</title>
             <ol id="T1" display="table">
               <name id="N1">Table list</name>
               <li id="L1">
                 <p id="P1">one</p>
                 <ul id="U1">
                   <li id="L2"><p id="P2">two</p></li>
                   <li id="L3"><p id="P3">three</p></li>
                 </ul>
               </li>
               <li id="L4">
                 <p id="P4">four</p>
                 <ol id="O1">
                   <li id="L5"><p id="P5">five</p>
                     <ol id="O2"><li id="L6"><p id="P6">six</p></li></ol>
                   </li>
                 </ol>
               </li>
             </ol>
           </clause>
         </sections>
       </iso-standard>
    INPUT
    log = Metanorma::Utils::Log.new
    pres_output = IsoDoc::PresentationXMLConvert
      .new(presxml_options.merge(log: log))
      .convert("test", input, true)
    duplicate_ids = log.messages
      .select { |m| m[:error_id] == "STANDOC_36" }
    expect(duplicate_ids).to be_empty

    xml = Nokogiri::XML(pres_output)
    xml.remove_namespaces!
    ids = xml.xpath("//*[@id]").map { |x| x["id"] }
    expect(ids).to eq(ids.uniq)

    copied = %w(P1 U1 L2 P2 L3 P3 P4 P5 O2 L6 P6)
    copied.each do |id|
      rendered = xml.at("//fmt-ol//*[@id = '#{id}']")
      expect(rendered).not_to be_nil, id
      source = xml.at("//*[@original-id = '#{id}']")
      expect(source).not_to be_nil, id
      expect(source["id"]).to be_nil, id
      expect(source.ancestors.none? { |a| a.name == "table" }).to be(true), id
    end
    expect(xml.at("//fmt-ol//*[@id = 'P1']").text).to eq("one")
    expect(xml.at("//fmt-ol//*[@id = 'P6']").text).to eq("six")
  end

  it "preserves bulletless list types in presentation XML" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <preface>
      <foreword id="F" displayorder="1">
      <ul id="U1" type="nobullet">
      <li id="U1L1"><p id="P1">No bullets</p></li>
      </ul>
      <ol id="O1" type="no-bullet">
      <li id="O1L1"><p id="P2">No numbers</p></li>
      </ol>
      <ol id="O2" type="none">
      <li id="O2L1"><p id="P3">None style</p></li>
      </ol>
      </foreword></preface>
      </iso-standard>
    INPUT
    pres_output = Metanorma::Presentation::XMLConvert.new({})
      .convert("test", input, true)
    xml = moxml_tree(pres_output)
    xml.remove_namespaces!
    expect(xml.at("//ul[@id = 'U1']")["type"]).to eq("nobullet")
    expect(xml.at("//ol[@id = 'O1']")["type"]).to eq("no-bullet")
    expect(xml.at("//ol[@id = 'O2']")["type"]).to eq("none")
    # no numbering decoration is applied to bulletless ordered lists
    expect(xml.at("//ol[@id = 'O1']/li/fmt-name/span")).to be_nil
    expect(xml.at("//ol[@id = 'O2']/li/fmt-name/span")).to be_nil
  end
end

RSpec.describe Metanorma::Presentation do
  it "applies ul-label-list presentation metadata across multiple lists" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <presentation-metadata>
          <ul-label-list>first</ul-label-list>
          <ul-label-list>second</ul-label-list>
        </presentation-metadata>
        <preface>
          <foreword displayorder="1" id="fwd">
            <ul id="outer">
              <li><p id="p1">One</p>
                <ul id="inner">
                  <li><p id="p2">Two</p></li>
                </ul>
              </li>
            </ul>
            <ul id="another">
              <li><p id="p3">Three</p></li>
            </ul>
          </foreword>
        </preface>
      </iso-standard>
    INPUT
    doc = Metanorma::Presentation::XMLConvert
      .new({}).convert("test", input, true)
    labels = moxml_tree(doc)
      .xpath("//*[local-name()='li']/*[local-name()='fmt-name']/*[local-name()='semx']")
      .map(&:text)
    expect(labels).to eq(%w[first second first])
  end

  context "with boxed ordered lists" do
    let(:input) do
      <<~XML
        <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface><foreword id="fwd" displayorder="1">
            <ol id="outer" type="boxed" class="custom">
              <li id="one"><p id="p1">One</p>
                <ol id="inner" type="boxed">
                  <li id="nested-one"><p id="p2">Nested one</p></li>
                  <li id="nested-two"><p id="p3">Nested two</p></li>
                </ol>
              </li>
              <li id="two"><p id="p4">Two</p></li>
            </ol>
          </foreword></preface>
        </iso-standard>
      XML
    end

    let(:presentation) do
      Metanorma::Presentation::XMLConvert.new({}).convert("test", input, true)
    end

    it "wraps arabic labels in boxed spans and restarts nested numbering" do
      xml = moxml_tree(presentation).remove_namespaces!
      expect(xml.xpath("//li/fmt-name/span[@class='fmt-label-boxed']/semx")
        .map(&:text)).to eq(%w(1 1 2 2))
    end
  end

  context "with ol-label-list presentation metadata" do
    let(:input) do
      <<~XML
        <iso-standard xmlns="http://riboseinc.com/isoxml">
          <presentation-metadata>
            <ol-label-list>boxed</ol-label-list>
            <ol-label-list>alphabet</ol-label-list>
            <ol-label-list>roman</ol-label-list>
          </presentation-metadata>
          <preface><foreword id="fwd" displayorder="1">
            <ol id="l1">
              <li id="l1i1"><p id="p1">One</p>
                <ol id="l2">
                  <li id="l2i1"><p id="p2">Two</p>
                    <ol id="l3">
                      <li id="l3i1"><p id="p3">Three</p>
                        <ol id="l4">
                          <li id="l4i1"><p id="p4">Four</p></li>
                        </ol>
                      </li>
                    </ol>
                  </li>
                </ol>
              </li>
              <li id="l1i2">
                <p id="p5">Explicit</p>
                <ol id="l2b" type="arabic">
                  <li id="l2bi1"><p id="p6">Nested explicit</p></li>
                </ol>
              </li>
            </ol>
          </foreword></preface>
        </iso-standard>
      XML
    end

    let(:presentation) do
      Metanorma::Presentation::XMLConvert.new({}).convert("test", input, true)
    end

    it "applies the ol-label-list sequence by nesting depth, cycling" do
      xml = moxml_tree(presentation).remove_namespaces!
      expect(xml.xpath("//ol").to_h { |o| [o["id"], o["type"]] })
        .to eq("l1" => "boxed", "l2" => "alphabet", "l3" => "roman",
               "l4" => "boxed", "l2b" => "arabic")
      expect(xml.xpath("//li[@id='l1i1']/fmt-name/span[@class='fmt-label-boxed']/semx")
        .map(&:text)).to eq(["1"])
      expect(xml.at("//li[@id='l2i1']/fmt-name/semx").text).to eq("a")
      expect(xml.at("//li[@id='l2i1']/fmt-name/span[@class='fmt-label-delim']").text)
        .to eq(")")
      expect(xml.at("//li[@id='l3i1']/fmt-name/semx").text).to eq("i")
      expect(xml.at("//li[@id='l4i1']/fmt-name/span[@class='fmt-label-boxed']/semx")
        .text).to eq("1")
    end

    it "lets an explicit ol/@type override the metadata sequence" do
      xml = moxml_tree(presentation).remove_namespaces!
      li = xml.at("//li[@id='l2bi1']")
      expect(li.parent["type"]).to eq("arabic")
      expect(li.at("fmt-name/semx").text).to eq("1")
      expect(li.at("fmt-name/span[@class='fmt-label-boxed']")).to be_nil
    end
  end
end
