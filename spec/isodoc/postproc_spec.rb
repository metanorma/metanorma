# frozen_string_literal: true

require "spec_helper"
require "fileutils"

RSpec.describe Metanorma::Presentation do
  it "preserves ampersands in URLs" do
    input = <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <preface> <clause type="toc" id="_" displayorder="1">
        <fmt-title id="_" depth="1">Table of contents</fmt-title>
      </clause>
        <foreword id="F" displayorder="2"><fmt-title id="_">Foreword</fmt-title>
        <p id="_9782d5ef-1ae6-8e10-4236-65aa9266f060">A &amp; B</p>
        <p id="_e8684b9c-3ac2-e84f-8585-8ee224169d6f">    <link target="https://fonts.googleapis.com/css?family=Space+Mono:400,400i,700,700i&amp;display=swap"/></p>
        </foreword></preface>
        <sections>
        </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <preface>
            <foreword id="F" displayorder="1">
               <title id="_">Foreword</title>
               <fmt-title id="_" depth="1">Foreword</fmt-title>
                <p id="_">A &amp; B</p>
                <p id="_">
                   <link target="https://fonts.googleapis.com/css?family=Space+Mono:400,400i,700,700i&amp;display=swap" id="_"/>
                   <semx element="link" source="_">
                      <fmt-link target="https://fonts.googleapis.com/css?family=Space+Mono:400,400i,700,700i&amp;display=swap"/>
                   </semx>
                </p>
             </foreword>
             <clause type="toc" id="_" displayorder="2">
                <fmt-title id="_" depth="1">Table of contents</fmt-title>
             </clause>
          </preface>
          <sections>
         </sections>
       </iso-standard>
    OUTPUT
    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(Canon.format_xml(pres_output)))
      .to be_xml_equivalent_to Canon.format_xml(presxml)
  end
end
