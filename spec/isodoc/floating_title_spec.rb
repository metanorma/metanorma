require "spec_helper"

RSpec.describe Metanorma::Presentation do
  it "processes floating titles" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
      <preface>
        <floating-title depth="1" id="F1">A0</p>
        <introduction id="B" obligation="informative">
        <title>Introduction</title>
        <floating-title depth="1" id="F2">A</p>
        <clause id="B1" obligation="informative">
         <title>Introduction Subsection</title>
        <floating-title depth="2" id="F3">B</p>
        <clause id="B2" obligation="informative">
         <title>Introduction Sub-subsection</title>
        <floating-title depth="1" id="F4">C</p>
       </clause>
       </clause>
       </introduction>
       </preface>
       <sections>
        <clause id="C" obligation="informative">
        <title>Introduction</title>
        <floating-title depth="1">A</p>
        <clause id="C1" obligation="informative">
         <title>Introduction Subsection</title>
        <floating-title depth="2">B</p>
        <clause id="C2" obligation="informative">
         <title>Introduction Sub-subsection</title>
        <floating-title depth="1">C</p>
       </clause>
       </clause>
       </clause>
        <floating-title depth="1">D</p>
       <clause id="C4"><title>Clause 2</title></clause>
       </sections>
       </iso-standard>
    INPUT

    presxml = <<~PRESXML
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <preface>
            <clause type="toc" id="_" displayorder="1">
               <fmt-title id="_" depth="1">Table of contents</fmt-title>
            </clause>
            <floating-title depth="1" original-id="F1">A0</floating-title>
            <p depth="1" id="F1" type="floating-title" displayorder="2">
               <semx element="floating-title" source="F1">A0</semx>
            </p>
            <introduction id="B" obligation="informative" displayorder="3">
               <title id="_">Introduction</title>
               <fmt-title id="_" depth="1">
                  <semx element="title" source="_">Introduction</semx>
               </fmt-title>
               <floating-title depth="1" original-id="F2">A</floating-title>
               <p depth="1" id="F2" type="floating-title">
                  <semx element="floating-title" source="F2">A</semx>
               </p>
               <clause id="B1" obligation="informative">
                  <title id="_">Introduction Subsection</title>
                  <fmt-title id="_" depth="2">
                     <semx element="title" source="_">Introduction Subsection</semx>
                  </fmt-title>
                  <floating-title depth="2" original-id="F3">B</floating-title>
                  <p depth="2" id="F3" type="floating-title">
                     <semx element="floating-title" source="F3">B</semx>
                  </p>
                  <clause id="B2" obligation="informative">
                     <title id="_">Introduction Sub-subsection</title>
                     <fmt-title id="_" depth="3">
                        <semx element="title" source="_">Introduction Sub-subsection</semx>
                     </fmt-title>
                     <floating-title depth="1" original-id="F4">C</floating-title>
                     <p depth="1" id="F4" type="floating-title">
                        <semx element="floating-title" source="F4">C</semx>
                     </p>
                  </clause>
               </clause>
            </introduction>
         </preface>
         <sections>
            <clause id="C" obligation="informative" displayorder="4">
               <title id="_">Introduction</title>
               <fmt-title id="_" depth="1">
                  <span class="fmt-caption-label">
                     <semx element="autonum" source="C">1</semx>
                     <span class="fmt-clause-delim">.</span>
                  </span>
                  <span class="fmt-caption-delim">
                     <tab/>
                  </span>
                  <semx element="title" source="_">Introduction</semx>
               </fmt-title>
               <fmt-xref-label>
                  <span class="fmt-element-name">Clause</span>
                  <semx element="autonum" source="C">1</semx>
               </fmt-xref-label>
               <floating-title depth="1" original-id="_">A</floating-title>
               <p depth="1" id="_" type="floating-title">
                  <semx element="floating-title" source="_">A</semx>
               </p>
               <clause id="C1" obligation="informative">
                  <title id="_">Introduction Subsection</title>
                  <fmt-title id="_" depth="2">
                     <span class="fmt-caption-label">
                        <semx element="autonum" source="C">1</semx>
                        <span class="fmt-autonum-delim">.</span>
                        <semx element="autonum" source="C1">1</semx>
                        <span class="fmt-clause-delim">.</span>
                     </span>
                     <span class="fmt-caption-delim">
                        <tab/>
                     </span>
                     <semx element="title" source="_">Introduction Subsection</semx>
                  </fmt-title>
                  <fmt-xref-label>
                     <span class="fmt-element-name">Clause</span>
                     <semx element="autonum" source="C">1</semx>
                     <span class="fmt-autonum-delim">.</span>
                     <semx element="autonum" source="C1">1</semx>
                  </fmt-xref-label>
                  <floating-title depth="2" original-id="_">B</floating-title>
                  <p depth="2" id="_" type="floating-title">
                     <semx element="floating-title" source="_">B</semx>
                  </p>
                  <clause id="C2" obligation="informative">
                     <title id="_">Introduction Sub-subsection</title>
                     <fmt-title id="_" depth="3">
                        <span class="fmt-caption-label">
                           <semx element="autonum" source="C">1</semx>
                           <span class="fmt-autonum-delim">.</span>
                           <semx element="autonum" source="C1">1</semx>
                           <span class="fmt-autonum-delim">.</span>
                           <semx element="autonum" source="C2">1</semx>
                           <span class="fmt-clause-delim">.</span>
                        </span>
                        <span class="fmt-caption-delim">
                           <tab/>
                        </span>
                        <semx element="title" source="_">Introduction Sub-subsection</semx>
                     </fmt-title>
                     <fmt-xref-label>
                        <span class="fmt-element-name">Clause</span>
                        <semx element="autonum" source="C">1</semx>
                        <span class="fmt-autonum-delim">.</span>
                        <semx element="autonum" source="C1">1</semx>
                        <span class="fmt-autonum-delim">.</span>
                        <semx element="autonum" source="C2">1</semx>
                     </fmt-xref-label>
                     <floating-title depth="1" original-id="_">C</floating-title>
                     <p depth="1" id="_" type="floating-title">
                        <semx element="floating-title" source="_">C</semx>
                     </p>
                  </clause>
               </clause>
            </clause>
            <floating-title depth="1" original-id="_">D</floating-title>
            <p depth="1" id="_" type="floating-title" displayorder="5">
               <semx element="floating-title" source="_">D</semx>
            </p>
            <clause id="C4" displayorder="6">
               <title id="_">Clause 2</title>
               <fmt-title id="_" depth="1">
                  <span class="fmt-caption-label">
                     <semx element="autonum" source="C4">2</semx>
                     <span class="fmt-clause-delim">.</span>
                  </span>
                  <span class="fmt-caption-delim">
                     <tab/>
                  </span>
                  <semx element="title" source="_">Clause 2</semx>
               </fmt-title>
               <fmt-xref-label>
                  <span class="fmt-element-name">Clause</span>
                  <semx element="autonum" source="C4">2</semx>
               </fmt-xref-label>
            </clause>
         </sections>
      </iso-standard>
    PRESXML

    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output))
      .to be_xml_equivalent_to presxml
  end

  it "leaves alone floating titles if preface sections already sorted" do
    input = <<~INPUT
      <standard-document xmlns="https://www.metanorma.org/ns/standoc" type="semantic">
            <bibdata/>
      <preface>
      <floating-title>FL 1</p>
      <floating-title>FL 2</p>
      <abstract/>
      <floating-title>FL 3</p>
      <floating-title>FL 4</p>
      <foreword/>
      <floating-title>FL 5</p>
      <floating-title>FL 6</p>
      <introduction/>
      <floating-title>FL 7</p>
      <acknowledgements/>
      <floating-title>FL 8</p>
      <executivesummary/>
      </preface>
      </standard-document>
    INPUT
    presxml = <<~OUTPUT
      <standard-document xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
         <bibdata/>
         <preface>
            <clause type="toc" id="_" displayorder="1">
               <fmt-title id="_" depth="1">Table of contents</fmt-title>
            </clause>
            <floating-title original-id="_">FL 1</floating-title>
            <p id="_" type="floating-title" displayorder="2">
               <semx element="floating-title" source="_">FL 1</semx>
            </p>
            <floating-title original-id="_">FL 2</floating-title>
            <p id="_" type="floating-title" displayorder="3">
               <semx element="floating-title" source="_">FL 2</semx>
            </p>
            <abstract displayorder="4" id="_"/>
            <floating-title original-id="_">FL 3</floating-title>
            <p id="_" type="floating-title" displayorder="5">
               <semx element="floating-title" source="_">FL 3</semx>
            </p>
            <floating-title original-id="_">FL 4</floating-title>
            <p id="_" type="floating-title" displayorder="6">
               <semx element="floating-title" source="_">FL 4</semx>
            </p>
            <foreword displayorder="7" id="_">
               <title id="_">Foreword</title>
               <fmt-title id="_" depth="1">
                  <semx element="title" source="_">Foreword</semx>
               </fmt-title>
            </foreword>
            <floating-title original-id="_">FL 5</floating-title>
            <p id="_" type="floating-title" displayorder="8">
               <semx element="floating-title" source="_">FL 5</semx>
            </p>
            <floating-title original-id="_">FL 6</floating-title>
            <p id="_" type="floating-title" displayorder="9">
               <semx element="floating-title" source="_">FL 6</semx>
            </p>
            <introduction displayorder="10" id="_"/>
            <floating-title original-id="_">FL 7</floating-title>
            <p id="_" type="floating-title" displayorder="11">
               <semx element="floating-title" source="_">FL 7</semx>
            </p>
            <acknowledgements displayorder="12" id="_"/>
          <floating-title original-id="_">FL 8</floating-title>
          <p id="_" type="floating-title" displayorder="13">
            <semx element="floating-title" source="_">FL 8</semx>
          </p>
          <executivesummary id="_" displayorder="14"/>
            </preface>
      </standard-document>
    OUTPUT
    expect(strip_guid(Metanorma::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
       .sub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to presxml
  end
end
