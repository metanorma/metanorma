# frozen_string_literal: true

require "spec_helper"

RSpec.describe "second preferred designation merging" do
  # metanorma/suma#239: a term followed by an abbreviated preferred
  # designation renders the abbreviation on its own line per the ISO/IEC
  # Directives, Part 2 term-entry layout - never joined with the synonym
  # separator.
  def term_xml(second_expression)
    <<~SEMANTIC
      <iso-standard xmlns="http://riboseinc.com/isoxml">
         <sections>
            <terms id="H" obligation="normative"><title>Terms and Definitions</title>
               <term id="J">
                  <preferred>
                     <expression><name>standard tolerance</name></expression>
                  </preferred>
                  <preferred>
                     <expression>
                        <name>IT</name>
                        #{second_expression}
                     </expression>
                  </preferred>
               </term>
            </terms>
         </sections>
      </iso-standard>
    SEMANTIC
  end

  def presxml(second_expression)
    Metanorma::Presentation::XMLConvert.new({})
      .convert("test", term_xml(second_expression), true)
  end

  it "joins two plain synonym designations with the separator" do
    pres = presxml("")
    expect(pres.gsub(/\s+/, " "))
      .to include("standard tolerance</semx></strong></semx>; <semx")
  end

  it "renders an abbreviated designation on its own line" do
    pres = presxml("<abbreviation-type>Abbreviation</abbreviation-type>")
    expect(pres.gsub(/\s+/, " "))
      .not_to include("standard tolerance</semx></strong></semx>; <semx")
    expect(pres.gsub(/\s+/, " ")).to include("<p><semx element=\"preferred\"")
    expect(pres).to include("IT")
  end
end
