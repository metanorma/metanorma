require "spec_helper"

RSpec.describe Metanorma::Presentation do
  it "does not leak leading blank lines from a sourcecode title with inline "\
     "markup (metanorma-pdfa#67)" do
    # A <name> with inline markup makes standoc serialise the sourcecode with
    # stray newlines around <name>/<body>; these must not be lexed as leading
    # blank lines of code.
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <preface><foreword id="X">
      <sourcecode id="_" lang="xml">
      <name id="_">Title with letter <tt>A</tt></name>
      <body>&lt;P&gt;
      A
      &lt;/P&gt;</body></sourcecode>
      </foreword></preface>
      </iso-standard>
    INPUT
    pres = Metanorma::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    fmt = moxml_tree(pres).tap(&:remove_namespaces!).at_xpath("//fmt-sourcecode")
    expect(fmt.inner_xml).not_to match(/\A[\r\n]/)
  end

  it "processes sourcecode" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface><foreword id="fwd">
          <sourcecode lang="ruby" id="samplecode"><name>Ruby <em>code</em></name><body>puts x</body></sourcecode>
      <sourcecode unnumbered="true" linenums="true"><body>Hey
      Que?
      </body></sourcecode>
          </foreword></preface>
          </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">Table of contents</fmt-title>
             </clause>
             <foreword id="fwd" displayorder="2">
                <title id="_">Foreword</title>
                <fmt-title id="_" depth="1">
                   <semx element="title" source="_">Foreword</semx>
                </fmt-title>
                <sourcecode lang="ruby" id="samplecode" autonum="1">
                   <name id="_">
                      Ruby
                      <em>code</em>
                   </name>
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <span class="fmt-element-name">Figure</span>
                         <semx element="autonum" source="samplecode">1</semx>
                      </span>
                      <span class="fmt-caption-delim">\u00a0— </span>
                      <semx element="name" source="_">
                         Ruby
                         <em>code</em>
                      </semx>
                   </fmt-name>
                   <fmt-xref-label>
                      <span class="fmt-element-name">Figure</span>
                      <semx element="autonum" source="samplecode">1</semx>
                   </fmt-xref-label>
                   <body>puts x</body>
                   <fmt-sourcecode id="_" lang="ruby" autonum="1">puts x</fmt-sourcecode>
                </sourcecode>
                <sourcecode unnumbered="true" linenums="true" id="_"><body>Hey
      Que?
      </body><fmt-sourcecode id="_" unnumbered="true" linenums="true">Hey
       Que?
       </fmt-sourcecode>
                </sourcecode>
             </foreword>
          </preface>
       </iso-standard>
    OUTPUT

    pres_output = Metanorma::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output))
      .to be_xml_equivalent_to presxml
  end

  it "processes sourcecode with sourcecode highlighting" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
      <preface><foreword>
      <sourcecode lang="ruby" id="samplecode"><name>Ruby <em>code</em></name><body>puts x</body></sourcecode>
      <sourcecode unnumbered="true" linenums="true" id="A"><name>More</name><body>Hey
      Que?
      </body></sourcecode>
      </foreword></preface>
      </iso-standard>
    INPUT
    pres = Metanorma::Presentation::XMLConvert.new({ sourcehighlighter: true }
      .merge(presxml_options)).convert("test", input, true)
    expect(pres).not_to include("source-highlighter-css")
    expect(pres).not_to include("rouge-")
    expect(pres).not_to include("sl-")
    xml = moxml_tree(pres).tap(&:remove_namespaces!)
    fmt = xml.at("//sourcecode[@id='samplecode']/fmt-sourcecode")
    expect(fmt.text).to include("puts x")
    expect(fmt.at(".//span | .//table")).to be_nil
  end

  it "does not embed CSS in presentation XML" do # rubocop:disable RSpec/ExampleLength
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
      <preface><foreword>
      <sourcecode lang="ruby" id="s1"><body>puts x</body></sourcecode>
      </foreword></preface>
      <metanorma-extension><clause id="_user_css" inline-header="false" obligation="normative">
      <title>user-css</title>
      <sourcecode id="_css"><body>.green { background-color: green }</body></sourcecode>
      </clause></metanorma-extension>
      </iso-standard>
    INPUT
    pres = Metanorma::Presentation::XMLConvert.new({ sourcehighlighter: true }
      .merge(presxml_options)).convert("test", input, true)
    expect(pres).not_to include("source-highlighter-css")
  end

  it "processes sourcecode with escapes preserved, and XML sourcecode highlighting" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
      <preface><foreword>
      <sourcecode id="samplecode" lang="xml"><name>XML code</name><body>&lt;xml&gt;A&lt;b&gt;C&lt;/b&gt;&lt;/xml&gt;</body></sourcecode>
      <sourcecode id="samplecode1" lang="xml" linenums="true"><name>XML code</name><body>&lt;xml&gt;A&lt;b&gt;C&lt;/b&gt;&lt;/xml&gt;</body></sourcecode>
      </foreword></preface>
      </iso-standard>
    INPUT
    pres = Metanorma::Presentation::XMLConvert.new({ sourcehighlighter: true }
      .merge(presxml_options)).convert("test", input, true)
    xml = moxml_tree(pres).tap(&:remove_namespaces!)
    fmt = xml.at("//sourcecode[@id='samplecode']/fmt-sourcecode")
    expect(fmt.text).to eq("<xml>A<b>C</b></xml>")
    expect(fmt.at(".//span | .//table")).to be_nil
  end

  it "processes sourcecode with annotations" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
      <preface><foreword>
      <sourcecode id="_"><body>puts "Hello, world." <callout target="A">1</callout> <callout target="B">2</callout>
         %w{a b c}.each do |x|
           puts x <callout target="C">3</callout>
         end</body><callout-annotation id="A">
           <p id="_">This is <em>one</em> callout</p>
         </callout-annotation><callout-annotation id="B">
           <p id="_">This is another callout</p>
         </callout-annotation><callout-annotation id="C">
           <p id="_">This is yet another callout</p>
         </callout-annotation></sourcecode>
      </foreword></preface>
      </iso-standard>
    INPUT
    pres = Metanorma::Presentation::XMLConvert.new({ sourcehighlighter: true }
      .merge(presxml_options)).convert("test", input, true)
    xml = moxml_tree(pres).tap(&:remove_namespaces!)
    fmt = xml.at("//fmt-sourcecode")
    expect(fmt.at(".//callout[@target='A']")).not_to be_nil
    expect(fmt.at("./span")).to be_nil
  end

  it "processes sourcecode with annotations and line numbering" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
      <preface><foreword>
      <sourcecode id="_" linenums="true"><body>puts "Hello, world." <callout target="A">1</callout>
         %w{a b c}.each do |x|
           puts x <callout target="B">2</callout>
         end</body><callout-annotation id="A"><p id="_">First</p></callout-annotation>
         <callout-annotation id="B"><p id="_">Second</p></callout-annotation></sourcecode>
      </foreword></preface>
      </iso-standard>
    INPUT
    pres = Metanorma::Presentation::XMLConvert.new({ sourcehighlighter: true }
      .merge(presxml_options)).convert("test", input, true)
    expect(pres).not_to include("sourcecode-line-table")
    expect(pres).to include("<callout target=\"A\">1</callout>")
  end

  it "processes sourcecode with xml formatting" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
      <preface><foreword>
      <sourcecode id="samplecode" lang="xml" linenums="true"><name>XML</name><body>&lt;root&gt;
        &lt;child/&gt;
      &lt;/root&gt;</body></sourcecode>
      </foreword></preface>
      </iso-standard>
    INPUT
    pres = Metanorma::Presentation::XMLConvert.new({ sourcehighlighter: true }
      .merge(presxml_options)).convert("test", input, true)
    expect(pres).not_to include("sl-")
    expect(pres).not_to include("sourcecode-line-table")
  end

  it "processes pseudocode" do
    input = <<~INPUT
      <itu-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata/>
        <language>en</language>
        <preface><foreword id="fwd">
        <figure id="fig" class="pseudocode" keep-with-next="true" keep-lines-together="true"><name>Label</name><p id="_">\u00a0\u00a0<strong>A</strong><br/>
      \u00a0\u00a0\u00a0\u00a0\u00a0\u00a0\u00a0\u00a0<smallcap>B</smallcap></p>
      <p id="_">\u00a0\u00a0<em>C</em></p></figure>
      </preface></itu-standard>
    INPUT

    presxml = <<~OUTPUT
      <itu-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <bibdata/><language>en</language>
      #{'   '}
      #{'   '}
         <preface>
            <clause type="toc" id="_" displayorder="1">
               <fmt-title id="_" depth="1">Table of contents</fmt-title>
            </clause>
            <foreword id="fwd" displayorder="2">
               <title id="_">Foreword</title>
               <fmt-title id="_" depth="1">
                  <semx element="title" source="_">Foreword</semx>
               </fmt-title>
               <figure id="fig" class="pseudocode" keep-with-next="true" keep-lines-together="true" autonum="1">
                  <name id="_">Label</name>
                  <fmt-name id="_">
                     <span class="fmt-caption-label">
                        <span class="fmt-element-name">Figure</span>
                        <semx element="autonum" source="fig">1</semx>
                     </span>
                     <span class="fmt-caption-delim">\u00a0— </span>
                     <semx element="name" source="_">Label</semx>
                  </fmt-name>
                  <fmt-xref-label>
                     <span class="fmt-element-name">Figure</span>
                     <semx element="autonum" source="fig">1</semx>
                  </fmt-xref-label>
                  <p original-id="_">
                     \u00a0\u00a0
                     <strong>A</strong>
                     <br/>
                     \u00a0\u00a0\u00a0\u00a0\u00a0\u00a0\u00a0\u00a0
                     <smallcap>B</smallcap>
                  </p>
                  <p original-id="_">
                     \u00a0\u00a0
                     <em>C</em>
                  </p>
                  <fmt-figure class="pseudocode" keep-with-next="true" keep-lines-together="true" autonum="1">
                        <p id="_">
                           \u00a0\u00a0
                           <strong>A</strong>
                           <br/>
                           \u00a0\u00a0\u00a0\u00a0\u00a0\u00a0\u00a0\u00a0
                           <smallcap>B</smallcap>
                        </p>
                        <p id="_">
                           \u00a0\u00a0
                           <em>C</em>
                        </p>
                  </fmt-figure>
               </figure>
            </foreword>
         </preface>
      </itu-standard>
    OUTPUT

    pres_output = Metanorma::Presentation::XMLConvert
      .new({ sourcehighlighter: true }
      .merge(presxml_options))
      .convert("test", input, true)
    expect(strip_guid(pres_output)
      .sub(%r{<metanorma-extension>.*</metanorma-extension>}m, "")
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
  end

  it "emits theme CSS covering the semantic classes used by the backends" do
    css = Metanorma::Presentation::SourceHighlighter.css(scope: "pre.sourcecode")
    expect(css).to start_with("pre.sourcecode{color:#444444}")
    expect(css).to include("pre.sourcecode .sl-keyword{color:#0000FF}")
    expect(css).to include("pre.sourcecode .sl-string-quoted-double{color:#009C00}")
    expect(css).to include("pre.sourcecode .sl-comment-line{color:#FF0000}")
    expect(css).to include("pre.sourcecode .sl-whitespace{color:#444444}")
  end
end
