require "spec_helper"

RSpec.describe Metanorma::Standoc do
  it "processes simple lists" do
    output = Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{ASCIIDOC_BLANK_HDR}
      .Unordered list
      * List 1
      * List 2
      * List 3

      * [*] checked
      * [x] also checked
      * [ ] not checked

      .Ordered list
      . List A
      . List B
      . List C

      .Definition list
      List D:: List E
      List F:: List G

    INPUT
    expect(strip_guid(output)).to be_xml_equivalent_to <<~"OUTPUT"
        #{BLANK_HDR}
        <sections>
          <ul id='_'>
            <name id="_">Unordered list</name>
            <li>
              <p id='_'>List 1</p>
            </li>
            <li>
              <p id='_'>List 2</p>
            </li>
            <li>
              <p id='_'>List 3</p>
            </li>
            <li uncheckedcheckbox='false' checkedcheckbox='true'>
              <p id='_'>checked</p>
            </li>
            <li uncheckedcheckbox='false' checkedcheckbox='true'>
              <p id='_'>also checked</p>
            </li>
            <li uncheckedcheckbox='true' checkedcheckbox='false'>
              <p id='_'>not checked</p>
              </li>
              </ul>
              <ol id='_' type='arabic'>
                <name id="_">Ordered list</name>
                <li>
                  <p id='_'>List A</p>
                </li>
                <li>
                  <p id='_'>List B</p>
                </li>
                <li>
                  <p id='_'>List C</p>
                  </li>
                  </ol>
                  <dl id='_'>
                    <name id="_">Definition list</name>
                    <dt>List D</dt>
                    <dd id="_">
                      <p id='_'>List E</p>
                    </dd>
                    <dt>List F</dt>
                    <dd id="_">
                      <p id='_'>List G</p>
                    </dd>
                  </dl>
        </sections>
      </metanorma>
    OUTPUT
  end

  it "passes the custom class attribute through on lists (ul, ol, dl)" do
    output = Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{ASCIIDOC_BLANK_HDR}
      [class="ul-class"]
      * List 1
      * List 2

      [class="ol-class"]
      . List A
      . List B

      [class="dl-class"]
      List D:: List E
      List F:: List G
    INPUT
    expect(strip_guid(output)).to be_xml_equivalent_to <<~"OUTPUT"
        #{BLANK_HDR}
        <sections>
          <ul id="_" class="ul-class">
            <li><p id="_">List 1</p></li>
            <li><p id="_">List 2</p></li>
          </ul>
          <ol id="_" type="arabic" class="ol-class">
            <li><p id="_">List A</p></li>
            <li><p id="_">List B</p></li>
          </ol>
          <dl id="_" class="dl-class">
            <dt>List D</dt>
            <dd id="_"><p id="_">List E</p></dd>
            <dt>List F</dt>
            <dd id="_"><p id="_">List G</p></dd>
          </dl>
        </sections>
      </metanorma>
    OUTPUT
  end

  it "processes complex lists" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [[id]]
      [keep-with-next=true,keep-lines-together=true,tag=X,multilingual-rendering=common,display='table',display-directives="colgroup='20,10,20'"]
      * First
      * Second
      +
      --
      entry1

      entry2
      --

      [[id1]]
      [keep-with-next=true,keep-lines-together=true,tag=X,multilingual-rendering=common,display='table',display-directives="colgroup='20,10,20'"]
      [loweralpha]
      . First
      . Second
      [upperalpha,start=3]
      .. Third
      .. Fourth
      . Fifth
      . Sixth

      * A
      * B
      a. C
      b. D

      [lowerroman]
      . A
      . B
      [upperroman]
      .. C
      .. D
      [arabic]
      ... E
      ... F
      [keep-with-next=true,keep-lines-together=true,tag=X,multilingual-rendering=common]
      Notes1::
      Notes::  Note 1.
      +
      Note 2.
      +
      Note 3.

      [%key]
      a:: b

    INPUT
    output = <<~OUTPUT
                 #{BLANK_HDR}
          <sections>
             <ul id="_" anchor="id" tag="X" multilingual-rendering="common" keep-with-next="true" keep-lines-together="true" display="table" display-directives="colgroup='20,10,20'">
                <li>
                   <p id="_">First</p>
                </li>
                <li>
                   <p id="_">Second</p>
                   <p id="_">entry1</p>
                   <p id="_">entry2</p>
                </li>
             </ul>
             <ol id="_" anchor="id1" tag="X" multilingual-rendering="common" keep-with-next="true" keep-lines-together="true" type="alphabet" display="table" display-directives="colgroup='20,10,20'">
                <li>
                   <p id="_">First</p>
                </li>
                <li>
                   <p id="_">Second</p>
                   <ol id="_" type="alphabet_upper" start="3">
                      <li>
                         <p id="_">Third</p>
                      </li>
                      <li>
                         <p id="_">Fourth</p>
                      </li>
                   </ol>
                </li>
                <li>
                   <p id="_">Fifth</p>
                </li>
                <li>
                   <p id="_">Sixth</p>
                   <ul id="_">
                      <li>
                         <p id="_">A</p>
                      </li>
                      <li>
                         <p id="_">B</p>
                         <ol id="_" type="alphabet">
                            <li>
                               <p id="_">C</p>
                            </li>
                            <li>
                               <p id="_">D</p>
                            </li>
                         </ol>
                      </li>
                   </ul>
                </li>
             </ol>
             <ol id="_" type="roman">
                <li>
                   <p id="_">A</p>
                </li>
                <li>
                   <p id="_">B</p>
                   <ol id="_" type="roman_upper">
                      <li>
                         <p id="_">C</p>
                      </li>
                      <li>
                         <p id="_">D</p>
                         <ol id="_" type="arabic">
                            <li>
                               <p id="_">E</p>
                            </li>
                            <li>
                               <p id="_">F</p>
                               <dl id="_" tag="X" multilingual-rendering="common" keep-with-next="true" keep-lines-together="true">
                                  <dt>Notes1</dt>
                                  <dd/>
                                  <dt>Notes</dt>
                                  <dd id="_">
                                     <p id="_">Note 1.</p>
                                     <p id="_">Note 2.</p>
                                     <p id="_">Note 3.</p>
                                  </dd>
                               </dl>
                            </li>
                         </ol>
                      </li>
                   </ol>
                </li>
             </ol>
             <key>
                <dl id="_">
                   <dt>a</dt>
                   <dd id="_">
                      <p id="_">b</p>
                   </dd>
                </dl>
             </key>
          </sections>
       </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "anchors lists and list items" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [[id1]]
      * [[id2]] List item
      * Hello [[id3]] List item

      [[id4]]
      [[id5]]a:: [[id6]]b
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR}
      <sections>
      <ul id="_" anchor="id1">
        <li id="_" anchor="id2">
          <p id="_">List item</p>
        </li>
        <li>
          <p id="_">Hello <bookmark id="_" anchor="id3"/> List item</p>
        </li>
      </ul>
      <dl id="_" anchor="id4">
          <dt id="_" anchor="id5">a</dt>
          <dd id="_">
            <p id='_'>
              <bookmark id="_" anchor="id6"/>
              b
            </p>
          </dd>
        </dl>
      </sections>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "processes a nobullet unordered list" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [.nobullet]
      * List 1
      * List 2

      [options="nobullet"]
      * List 3
      * List 4
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR}
      <sections>
        <ul id="_" type="nobullet">
          <li>
            <p id="_">List 1</p>
          </li>
          <li>
            <p id="_">List 2</p>
          </li>
          <li>
            <p id="_">List 3</p>
          </li>
          <li>
            <p id="_">List 4</p>
          </li>
        </ul>
      </sections>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "processes nobullet ordered lists" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [.nobullet]
      . List 1
      . List 2

      [options="no-bullet"]
      . List 3
      . List 4

      [.no-bullet]
      . List 5
      . List 6
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR}
      <sections>
        <ol id="_" type="nobullet">
          <li>
            <p id="_">List 1</p>
          </li>
          <li>
            <p id="_">List 2</p>
          </li>
        </ol>
        <ol id="_" type="no-bullet">
          <li>
            <p id="_">List 3</p>
          </li>
          <li>
            <p id="_">List 4</p>
          </li>
          <li>
            <p id="_">List 5</p>
          </li>
          <li>
            <p id="_">List 6</p>
          </li>
        </ol>
      </sections>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "keeps the none ordered list style as type=none" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [none]
      . List 1
      . List 2
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR}
      <sections>
        <ol id="_" type="none">
          <li>
            <p id="_">List 1</p>
          </li>
          <li>
            <p id="_">List 2</p>
          </li>
        </ol>
      </sections>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "passes the boxed ordered list style through as type=boxed" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [boxed]
      . List 1
      . List 2
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR}
      <sections>
        <ol id="_" type="boxed">
          <li>
            <p id="_">List 1</p>
          </li>
          <li>
            <p id="_">List 2</p>
          </li>
        </ol>
      </sections>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "records the boxed ordered list style as explicit-type before cleanup" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR.sub(':novalid:', ":novalid:\n:nocleanup:")}
      [boxed]
      . List 1
      . List 2
    INPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml.remove_namespaces!
    expect(xml.at("//ol").attributes.transform_values(&:value))
      .to include("type" => "boxed", "explicit-type" => "boxed")
  end

  it "validates the boxed ordered list style against the grammar" do
    dir = Dir.mktmpdir
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :output_dir: #{dir}
      :nodoc:
      :no-isobib:
      :docnumber: 1000
      :copyright-year: 2026
      :publisher: Ribose

      == Clause 1

      [boxed]
      . List 1
      . List 2
    INPUT
    # "Syntax Valid!" is only emitted when schema validation ran and
    # found no errors
    expect { Asciidoctor.convert(input, *OPTIONS) }
      .to output(/Syntax Valid!/).to_stderr
  ensure
    FileUtils.remove_entry(dir) if dir
  end

  it "declares the ordered list label sequence through presentation metadata" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR.sub(":docfile: test.adoc",
                              ":docfile: test.adoc\n:presentation-metadata-ol-label-list: boxed, alphabet, roman")}
      . List 1
      . List 2
    INPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml.remove_namespaces!
    expect(xml.xpath("//presentation-metadata/ol-label-list").map(&:text))
      .to eq(%w(boxed alphabet roman))
  end
end
