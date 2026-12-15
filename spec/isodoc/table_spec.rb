require "spec_helper"

RSpec.describe IsoDoc do
  context "with bilingual table captions" do
    let(:input) do
      <<~XML
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata><language>zh</language><script>Hans</script></bibdata>
        <sections><clause id="c1">
        <table id="bilingual">
        <name language="en">Data</name>
        <name language="zh">数据</name>
        <tbody><tr><td>1</td></tr></tbody>
        </table>
        <p><xref target="bilingual"/></p>
        </clause></sections></iso-standard>
      XML
    end

    let(:presentation) do
      IsoDoc::PresentationXMLConvert.new(presxml_options)
        .convert("test", input, true)
    end
    let(:doc) { Nokogiri::XML(presentation).remove_namespaces! }
    let(:block) { doc.at("//table[@id='bilingual']") }
    let(:captions) { block.xpath("./fmt-name") }

    let(:word_caption) do
      word = IsoDoc::WordConvert.new({}).convert("test", presentation, true)
      Nokogiri::HTML5(word).at_css("p.TableTitle")
    end

    it "puts the document language first" do
      expect(captions.map { |n| n["language"] }).to eq %w(zh en)
    end

    it "labels both captions with the same number" do
      expect(captions.map(&:text)).to eq ["表1\u00a0— 数据",
                                          "Table 1\u00a0— Data"]
    end

    it "renders consecutive caption paragraphs in Word" do
      line = word_caption.next_element
      expect([word_caption.text, line.text, line["class"], line["lang"]])
        .to match [a_string_including("数据"),
                   a_string_including("Data"), "TableTitle", "en"]
    end

    it "retains the autonum" do
      expect(block["autonum"]).to eq "1"
    end

    it "retains the primary xref label" do
      expect(block.xpath("./fmt-xref-label").map(&:text)).to eq ["表1"]
    end

    it "references the primary label" do
      expect(doc.at("//fmt-xref[@target='bilingual']").text).to eq "表1"
    end

    it "links each caption to its semantic name" do
      languages = captions.map do |caption|
        source = caption.at("./semx[@element='name']")["source"]
        block.at("./name[@id='#{source}']")["language"]
      end
      expect(languages).to eq %w(zh en)
    end

    context "when the document language is already first" do
      let(:input) do
        super().sub(/<name.*?<\/name>\s*<name.*?<\/name>/m) do |names|
          names.scan(/<name.*?<\/name>/).reverse.join
        end
      end

      it "keeps both captions in language order" do
        expect(captions.map { |n| n["language"] }).to eq %w(zh en)
      end
    end

    context "without a name in the document language" do
      let(:input) { super().sub('language="zh"', 'language="fr"') }

      it "uses the first name as primary" do
        expect(captions.map { |n| n["language"] }).to eq %w(en fr)
      end
    end

    context "with only one name" do
      let(:input) { super().sub(/<name language="en">.*?<\/name>/, "") }

      it "preserves the untagged single caption" do
        expect(captions.map { |n| n["language"] }).to eq [nil]
      end
    end
  end

  context "with a table header" do
    let(:presentation) do
      input = <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections><clause id="c1">
        <table id="t1"><thead>
        <tr style="color:red"><th>First header</th></tr>
        <tr><td>Second header</td></tr>
        </thead><tbody><tr><th>Body header cell</th></tr>
        <tr><td>Body cell</td></tr></tbody>
        <tfoot><tr><td>Footer</td></tr></tfoot></table>
        </clause></sections></iso-standard>
      INPUT
      IsoDoc::PresentationXMLConvert.new(presxml_options)
        .convert("test", input, true)
    end

    let(:word_table) do
      Nokogiri::HTML5(IsoDoc::WordConvert.new({})
        .convert("test", presentation, true)).at("//table")
    end

    it "marks both Word header rows for repetition" do
      styles = word_table.xpath("./thead/tr").map { |row| row["style"] }
      marker = "mso-yfti-firstrow:yes;display:table-header-group;"
      expect(styles).to eq ["color: red;#{marker}", marker]
    end

    it "omits the marking from Word body and footer rows" do
      rows = word_table.xpath("./tbody/tr | ./tfoot/tr")
      styles = rows.map { |row| row["style"] }
      expect(styles).to eq [nil, nil, nil]
    end
  end

  # metanorma/metanorma-pdfa#33: a table's custom @class is ADDITIVE on the HTML
  # class (augments MsoISOTable / "plain"), and is orthogonal to bordering --
  # bordering is governed by %plain alone, so a custom class no longer strips
  # the ISO borders. The class is HTML-only; Word keeps its computed class.

  it "does not emit the custom class to Word, but keeps Word borders" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <sections><clause id="c1">
      <table id="t1" class="sortable"><tbody><tr><td>A</td></tr></tbody></table>
      </clause></sections></iso-standard>
    INPUT
    pres = IsoDoc::PresentationXMLConvert.new(presxml_options)
      .convert("test", input, true)
    t = Nokogiri::HTML5(IsoDoc::WordConvert.new({}).convert("test", pres, true))
      .at("//table")
    expect(t["class"]).not_to include "sortable"
    expect(t["style"]).to include "border-width:1px"
  end

  it "processes IsoXML tables" do
    mock_uuid_increment
    input = <<~INPUT
            <iso-standard xmlns="http://riboseinc.com/isoxml">
            <preface>
            <foreword id="fwd">
              <table id="tableD-1" alt="tool tip" summary="long desc" width="70%" keep-with-next="true" keep-lines-together="true">
          <name>Repeatability and reproducibility of <em>husked</em> rice yield<fn reference="1"><p>X</p></fn></name>
          <colgroup>
          <col width="30%"/>
          <col width="20%"/>
          <col width="20%"/>
          <col width="20%"/>
          <col width="10%"/>
          </colgroup>
          <thead>
            <tr style="background-color: red;">
              <td rowspan="2" align="left">Description</td>
              <td colspan="4" align="center">Rice sample</td>
            </tr>
            <tr>
              <td valign="top" align="left" style="background-color: green;">Arborio</td>
              <td valign="middle" align="center">Drago<fn reference="a">
          <p id="_0fe65e9a-5531-408e-8295-eeff35f41a55">Parboiled rice.</p>
        </fn></td>
              <td valign="bottom" align="center">Balilla<fn reference="a">
          <p id="_0fe65e9a-5531-408e-8295-eeff35f41a55">Parboiled rice.</p>
        </fn><fn reference="a">
          <p id="_0fe65e9a-5531-408e-8295-eeff35f41a55">Parboiled rice.</p>
        </fn></td>
              <td align="center">Thaibonnet</td>
            </tr>
            </thead>
            <tbody>
            <tr>
              <th align="left">Number of laboratories retained after eliminating outliers</th>
              <td align="center">13</td>
              <td align="center">11</td>
              <td align="center">13</td>
              <td align="center">13</td>
            </tr>
            <tr>
              <td align="left">Mean value, g/100 g</td>
              <td align="center">81,2</td>
              <td align="center">82,0</td>
              <td align="center">81,8</td>
              <td align="center">77,7</td>
            </tr>
            </tbody>
            <tfoot>
            <tr>
              <td align="left">Reproducibility limit, <stem type="AsciiMath">R</stem> (= 2,83 <stem type="AsciiMath">s_R</stem>)</td>
              <td align="center">2,89</td>
              <td align="center">0,57</td>
              <td align="center">2,26</td>
              <td align="center"><dl><dt>6,06</dt><dd>Definition</dd></dl></td>
            </tr>
          </tfoot>
          <key>
          <dl>
             <name>Key</name>
          <dt>Drago</dt>
        <dd>A type of rice</dd>
        </dl>
          </key>
              <source status="generalisation">
          <origin bibitemid="ISO712" type="inline" citeas="">
            <localityStack>
              <locality type="section">
                <referenceFrom>1</referenceFrom>
              </locality>
            </localityStack>
          </origin>
          <modification>
            <p id="_">with adjustments</p>
          </modification>
        </source>
              <source status="specialisation">
          <origin bibitemid="ISO712" type="inline" citeas="">
            <localityStack>
              <locality type="section">
                <referenceFrom>2</referenceFrom>
              </locality>
            </localityStack>
          </origin>
        </source>
        <note><p>This is a table about rice</p></note>
        </table>
        <table id="tableD-2" unnumbered="true" style="border-width:2px;">
        <tbody><tr><td>A</td></tr></tbody>
        </table>
        </foreword>
        </preface>
        <annex id="Annex1">
        <table id="AnnexTable">
        <tbody><tr><td>A</td></td></tbody>
        </table>
        <table>
        <tbody><tr><td>B</td></td></tbody>
        </table>
        </annex>
        <bibliography><references id="_normative_references" obligation="informative" normative="true"><title>Normative References</title>
        <bibitem id="ISO712" type="standard">
          <title format="text/plain">Cereals or cereal products</title>
          <title type="main" format="text/plain">Cereals and cereal products</title>
          <docidentifier type="ISO">ISO 712</docidentifier>
          <contributor>
            <role type="publisher"/>
            <organization>
              <name>International Organization for Standardization</name>
            </organization>
          </contributor>
        </bibitem>
      </bibliography>
        </iso-standard>
    INPUT

    presxml = <<~OUTPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <preface>
            <clause type="toc" id="_8" displayorder="1">
              <fmt-title depth="1" id="_25">Table of contents</fmt-title>
            </clause>
            <foreword id="fwd" displayorder="2">
              <title id="_12">Foreword</title>
              <fmt-title depth="1" id="_26">
                <semx element="title" source="_12">Foreword</semx>
              </fmt-title>
              <table id="tableD-1" alt="tool tip" summary="long desc" width="70%" keep-with-next="true" keep-lines-together="true" autonum="1">
                <name id="_15">Repeatability and reproducibility of <em>husked</em> rice yield<fn original-id="_1" original-reference="1"><p>X</p></fn>
      </name>
                <fmt-name id="_27">
                  <span class="fmt-caption-label">
                    <span class="fmt-element-name">Table</span>
                    <semx element="autonum" source="tableD-1">1</semx>
                  </span>
                  <span class="fmt-caption-delim"> — </span>
                  <semx element="name" source="_15">Repeatability and reproducibility of <em>husked</em> rice yield<fn reference="1" id="_1" original-reference="1" target="_20"><p>X</p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_1">1</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      </semx>
                </fmt-name>
                <fmt-xref-label>
                  <span class="fmt-element-name">Table</span>
                  <semx element="autonum" source="tableD-1">1</semx>
                </fmt-xref-label>
                <colgroup>
                  <col width="30%"/>
                  <col width="20%"/>
                  <col width="20%"/>
                  <col width="20%"/>
                  <col width="10%"/>
                </colgroup>
                <thead>
                  <tr style="background-color: red;">
                    <td rowspan="2" align="left">Description</td>
                    <td colspan="4" align="center">Rice sample</td>
                  </tr>
                  <tr>
                    <td valign="top" align="left" style="background-color: green;">Arborio</td>
                    <td valign="middle" align="center">Drago<fn reference="a" id="_2" target="_14"><p original-id="_">Parboiled rice.</p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_2">a</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      </td>
                    <td valign="bottom" align="center">Balilla<fn reference="a" id="_3" target="_14"><p id="_">Parboiled rice.</p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_3">a</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      <fn reference="a" id="_4" target="_14"><p id="_">Parboiled rice.</p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_4">a</semx></sup>
      </span>
      </fmt-fn-label>
      </fn>
      </td>
                    <td align="center">Thaibonnet</td>
                  </tr>
                </thead>
                <tbody>
                  <tr>
                    <th align="left">Number of laboratories retained after eliminating outliers</th>
                    <td align="center">13</td>
                    <td align="center">11</td>
                    <td align="center">13</td>
                    <td align="center">13</td>
                  </tr>
                  <tr>
                    <td align="left">Mean value, g/100 g</td>
                    <td align="center">81,2</td>
                    <td align="center">82,0</td>
                    <td align="center">81,8</td>
                    <td align="center">77,7</td>
                  </tr>
                </tbody>
                <tfoot>
                  <tr>
                    <td align="left">Reproducibility limit, <stem type="AsciiMath" id="_23">R</stem><fmt-stem type="AsciiMath"><semx element="stem" source="_23">R</semx></fmt-stem> (= 2,83 <stem type="AsciiMath" id="_24">s_R</stem><fmt-stem type="AsciiMath"><semx element="stem" source="_24">s_R</semx></fmt-stem>)</td>
                    <td align="center">2,89</td>
                    <td align="center">0,57</td>
                    <td align="center">2,26</td>
                    <td align="center">
                      <dl>
                        <dt>6,06</dt>
                        <dd>Definition</dd>
                      </dl>
                    </td>
                  </tr>
                </tfoot>
                <key>
                  <dl>
                    <name id="_19">Key</name>
                    <fmt-name id="_28">
                      <semx element="name" source="_19">Key</semx>
                    </fmt-name>
                    <dt>Drago</dt>
                    <dd>A type of rice</dd>
                  </dl>
                </key>
                <source status="generalisation" id="_5">
                  <origin bibitemid="ISO712" type="inline" citeas="">
                    <localityStack>
                      <locality type="section">
                        <referenceFrom>1</referenceFrom>
                      </locality>
                    </localityStack>
                  </origin>
                  <modification id="_6">
                    <p id="_">with adjustments</p>
                  </modification>
                </source>
                <fmt-source>[SOURCE: <semx element="source" source="_5"><origin bibitemid="ISO712" type="inline" citeas="" id="_21"><localityStack><locality type="section"><referenceFrom>1</referenceFrom></locality>
      </localityStack>
      </origin>
      <semx element="origin" source="_21"><fmt-xref type="inline" target="ISO712">ISO 712,  Section 1</fmt-xref></semx> — <semx element="modification" source="_6">with adjustments</semx></semx>; <semx element="source" source="_7"><origin bibitemid="ISO712" type="inline" citeas="" id="_22"><localityStack><locality type="section"><referenceFrom>2</referenceFrom></locality>
      </localityStack>
      </origin>
      <semx element="origin" source="_22"><fmt-xref type="inline" target="ISO712">ISO 712,  Section 2</fmt-xref></semx>
      </semx>]</fmt-source>
                <source status="specialisation" id="_7">
                  <origin bibitemid="ISO712" type="inline" citeas="">
                    <localityStack>
                      <locality type="section">
                        <referenceFrom>2</referenceFrom>
                      </locality>
                    </localityStack>
                  </origin>
                </source>
                <note>
                  <fmt-name id="_29">
                    <span class="fmt-caption-label">
                      <span class="fmt-element-name">NOTE</span>
                    </span>
                    <span class="fmt-label-delim">
                      <tab/>
                    </span>
                  </fmt-name>
                  <p>This is a table about rice</p>
                </note>
                <fmt-footnote-container>
                  <fmt-fn-body id="_14" target="_2" reference="a">
                    <semx element="fn" source="_2">
                      <p id="_"><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_2">a</semx></sup>
      </span>
      <span class="fmt-caption-delim"><tab/></span>
      </fmt-fn-label>Parboiled rice.</p>
                    </semx>
                  </fmt-fn-body>
                </fmt-footnote-container>
              </table>
              <table id="tableD-2" unnumbered="true" style="border-width:2px;">
                <tbody>
                  <tr>
                    <td>A</td>
                  </tr>
                </tbody>
              </table>
            </foreword>
          </preface>
          <sections>
            <references id="_normative_references" obligation="informative" normative="true" displayorder="3">
              <title id="_13">Normative References</title>
              <fmt-title depth="1" id="_30">
                <span class="fmt-caption-label">
                  <semx element="autonum" source="_normative_references">1</semx>
                  <span class="fmt-clause-delim">.</span>
                </span>
                <span class="fmt-caption-delim">
                  <tab/>
                </span>
                <semx element="title" source="_13">Normative References</semx>
              </fmt-title>
              <fmt-xref-label>
                <span class="fmt-element-name">Clause</span>
                <semx element="autonum" source="_normative_references">1</semx>
              </fmt-xref-label>
              <bibitem id="ISO712" type="standard">
                <biblio-tag>ISO 712, </biblio-tag>
                <formattedref><em>Cereals and cereal products</em>. International Organization for Standardization.</formattedref>
                <title format="text/plain">Cereals or cereal products</title>
                <title type="main" format="text/plain">Cereals and cereal products</title>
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
          <annex id="Annex1" autonum="A" displayorder="4">
            <variant-title type="toc">
              <span class="fmt-caption-label">
                <span class="fmt-element-name">Annex</span>
                <semx element="autonum" source="Annex1">A</semx>
              </span>
            </variant-title>
            <fmt-title id="_31">
              <strong>
                <span class="fmt-caption-label">
                  <span class="fmt-element-name">Annex</span>
                  <semx element="autonum" source="Annex1">A</semx>
                </span>
              </strong>
              <br/>
              <span class="fmt-obligation">(informative)</span>
            </fmt-title>
            <fmt-xref-label>
              <span class="fmt-element-name">Annex</span>
              <semx element="autonum" source="Annex1">A</semx>
            </fmt-xref-label>
            <table id="AnnexTable" autonum="A.1">
              <fmt-name id="_32">
                <span class="fmt-caption-label">
                  <span class="fmt-element-name">Table</span>
                  <semx element="autonum" source="Annex1">A</semx>
                  <span class="fmt-autonum-delim">.</span>
                  <semx element="autonum" source="AnnexTable">1</semx>
                </span>
              </fmt-name>
              <fmt-xref-label>
                <span class="fmt-element-name">Table</span>
                <semx element="autonum" source="Annex1">A</semx>
                <span class="fmt-autonum-delim">.</span>
                <semx element="autonum" source="AnnexTable">1</semx>
              </fmt-xref-label>
              <tbody>
                <tr>
                  <td>A</td>
                </tr>
              </tbody>
            </table>
            <table>
              <fmt-name id="_33">
                <span class="fmt-caption-label">
                  <span class="fmt-element-name">Table</span>
                </span>
              </fmt-name>
              <tbody>
                <tr>
                  <td>B</td>
                </tr>
              </tbody>
            </table>
          </annex>
          <bibliography/>
          <fmt-footnote-container>
            <fmt-fn-body id="_20" target="_1" reference="1">
              <semx element="fn" source="_1">
                <p><fmt-fn-label><span class="fmt-caption-label"><sup><semx element="autonum" source="_1">1</semx></sup>
      </span>
      <span class="fmt-caption-delim"><tab/></span>
      </fmt-fn-label>X</p>
              </semx>
            </fmt-fn-body>
          </fmt-footnote-container>
        </iso-standard>
    OUTPUT

    pres_output = IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output))
      .to be_xml_equivalent_to presxml
  end

  it "processes plain IsoXML tables" do
    mock_uuid_increment
    input = <<~INPUT
            <iso-standard xmlns="http://riboseinc.com/isoxml">
            <preface>
            <foreword id="fwd">
              <table id="tableD-1" alt="tool tip" summary="long desc" width="70%" keep-with-next="true" keep-lines-together="true" plain="true">
          <name>Repeatability and reproducibility of <em>husked</em> rice yield<fn reference="1"><p>X</p></fn></name>
          <colgroup>
          <col width="30%"/>
          <col width="20%"/>
          <col width="20%"/>
          <col width="20%"/>
          <col width="10%"/>
          </colgroup>
          <thead>
            <tr style="background-color: red;">
              <td rowspan="2" align="left">Description</td>
              <td colspan="4" align="center">Rice sample</td>
            </tr>
            <tr>
              <td valign="top" align="left" style="background-color: green;">Arborio</td>
              <td valign="middle" align="center">Drago<fn reference="a">
          <p id="_0fe65e9a-5531-408e-8295-eeff35f41a55">Parboiled rice.</p>
        </fn></td>
              <td valign="bottom" align="center">Balilla<fn reference="a">
          <p id="_0fe65e9a-5531-408e-8295-eeff35f41a55">Parboiled rice.</p>
        </fn></td>
              <td align="center">Thaibonnet</td>
            </tr>
            </thead>
            <tbody>
            <tr>
              <th align="left">Number of laboratories retained after eliminating outliers</th>
              <td align="center">13</td>
              <td align="center">11</td>
              <td align="center">13</td>
              <td align="center">13</td>
            </tr>
            <tr>
              <td align="left">Mean value, g/100 g</td>
              <td align="center">81,2</td>
              <td align="center">82,0</td>
              <td align="center">81,8</td>
              <td align="center">77,7</td>
            </tr>
            </tbody>
            <tfoot>
            <tr>
              <td align="left">Reproducibility limit, <stem type="AsciiMath">R</stem> (= 2,83 <stem type="AsciiMath">s_R</stem>)</td>
              <td align="center">2,89</td>
              <td align="center">0,57</td>
              <td align="center">2,26</td>
              <td align="center"><dl><dt>6,06</dt><dd>Definition</dd></dl></td>
            </tr>
          </tfoot>
          <key>
          <dl>
             <name>Key</name>
          <dt>Drago</dt>
        <dd>A type of rice</dd>
        </dl>
        </key>
              <source status="generalisation">
          <origin bibitemid="ISO712" type="inline" citeas="">
            <localityStack>
              <locality type="section">
                <referenceFrom>1</referenceFrom>
              </locality>
            </localityStack>
          </origin>
          <modification>
            <p id="_">with adjustments</p>
          </modification>
        </source>
              <source status="specialisation">
          <origin bibitemid="ISO712" type="inline" citeas="">
            <localityStack>
              <locality type="section">
                <referenceFrom>2</referenceFrom>
              </locality>
            </localityStack>
          </origin>
        </source>
        <note><p>This is a table about rice</p></note>
        </table>
      </foreword></preface></iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <preface>
            <clause type="toc" id="_7" displayorder="1">
               <fmt-title depth="1" id="_19">Table of contents</fmt-title>
            </clause>
            <foreword id="fwd" displayorder="2">
               <title id="_9">Foreword</title>
               <fmt-title depth="1" id="_20">
                  <semx element="title" source="_9">Foreword</semx>
               </fmt-title>
               <table id="tableD-1" alt="tool tip" summary="long desc" width="70%" keep-with-next="true" keep-lines-together="true" plain="true" autonum="1">
                  <name id="_11">
                     Repeatability and reproducibility of
                     <em>husked</em>
                     rice yield
                     <fn original-id="_1" original-reference="1">
                        <p>X</p>
                     </fn>
                  </name>
                  <fmt-name id="_21">
                     <span class="fmt-caption-label">
                        <span class="fmt-element-name">Table</span>
                        <semx element="autonum" source="tableD-1">1</semx>
                     </span>
                     <span class="fmt-caption-delim">\u00a0— </span>
                     <semx element="name" source="_11">
                        Repeatability and reproducibility of
                        <em>husked</em>
                        rice yield
                        <fn reference="1" id="_1" original-reference="1" target="_14">
                           <p>X</p>
                           <fmt-fn-label>
                              <span class="fmt-caption-label">
                                 <sup>
                                    <semx element="autonum" source="_1">1</semx>
                                 </sup>
                              </span>
                           </fmt-fn-label>
                        </fn>
                     </semx>
                  </fmt-name>
                  <fmt-xref-label>
                     <span class="fmt-element-name">Table</span>
                     <semx element="autonum" source="tableD-1">1</semx>
                  </fmt-xref-label>
                  <colgroup>
                     <col width="30%"/>
                     <col width="20%"/>
                     <col width="20%"/>
                     <col width="20%"/>
                     <col width="10%"/>
                  </colgroup>
                  <thead>
                     <tr style="background-color: red;">
                        <td rowspan="2" align="left">Description</td>
                        <td colspan="4" align="center">Rice sample</td>
                     </tr>
                     <tr>
                        <td valign="top" align="left" style="background-color: green;">Arborio</td>
                        <td valign="middle" align="center">
                           Drago
                           <fn reference="a" id="_2" target="_10">
                              <p original-id="_">Parboiled rice.</p>
                              <fmt-fn-label>
                                 <span class="fmt-caption-label">
                                    <sup>
                                       <semx element="autonum" source="_2">a</semx>
                                    </sup>
                                 </span>
                              </fmt-fn-label>
                           </fn>
                        </td>
                        <td valign="bottom" align="center">
                           Balilla
                           <fn reference="a" id="_3" target="_10">
                              <p id="_">Parboiled rice.</p>
                              <fmt-fn-label>
                                 <span class="fmt-caption-label">
                                    <sup>
                                       <semx element="autonum" source="_3">a</semx>
                                    </sup>
                                 </span>
                              </fmt-fn-label>
                           </fn>
                        </td>
                        <td align="center">Thaibonnet</td>
                     </tr>
                  </thead>
                  <tbody>
                     <tr>
                        <th align="left">Number of laboratories retained after eliminating outliers</th>
                        <td align="center">13</td>
                        <td align="center">11</td>
                        <td align="center">13</td>
                        <td align="center">13</td>
                     </tr>
                     <tr>
                        <td align="left">Mean value, g/100 g</td>
                        <td align="center">81,2</td>
                        <td align="center">82,0</td>
                        <td align="center">81,8</td>
                        <td align="center">77,7</td>
                     </tr>
                  </tbody>
                  <tfoot>
                     <tr>
                        <td align="left">
                           Reproducibility limit,
                           <stem type="AsciiMath" id="_17">R</stem>
                           <fmt-stem type="AsciiMath">
                              <semx element="stem" source="_17">R</semx>
                           </fmt-stem>
                           (= 2,83
                           <stem type="AsciiMath" id="_18">s_R</stem>
                           <fmt-stem type="AsciiMath">
                              <semx element="stem" source="_18">s_R</semx>
                           </fmt-stem>
                           )
                        </td>
                        <td align="center">2,89</td>
                        <td align="center">0,57</td>
                        <td align="center">2,26</td>
                        <td align="center">
                           <dl>
                              <dt>6,06</dt>
                              <dd>Definition</dd>
                           </dl>
                        </td>
                     </tr>
                  </tfoot>
                  <key>
                  <dl>
                     <name id="_13">Key</name>
                     <fmt-name id="_22">
                        <semx element="name" source="_13">Key</semx>
                     </fmt-name>
                     <dt>Drago</dt>
                     <dd>A type of rice</dd>
                  </dl>
                  </key>
                  <source status="generalisation" id="_4">
                     <origin bibitemid="ISO712" type="inline" citeas="">
                        <localityStack>
                           <locality type="section">
                              <referenceFrom>1</referenceFrom>
                           </locality>
                        </localityStack>
                     </origin>
                     <modification id="_5">
                        <p id="_">with adjustments</p>
                     </modification>
                  </source>
                  <fmt-source>
                     [SOURCE:
                     <semx element="source" source="_4">
                        <origin bibitemid="ISO712" type="inline" citeas="" id="_15">
                           <localityStack>
                              <locality type="section">
                                 <referenceFrom>1</referenceFrom>
                              </locality>
                           </localityStack>
                        </origin>
                        <semx element="origin" source="_15">
                           <fmt-origin bibitemid="ISO712" type="inline" citeas="">
                              <localityStack>
                                 <locality type="section">
                                    <referenceFrom>1</referenceFrom>
                                 </locality>
                              </localityStack>
                              , Section 1
                           </fmt-origin>
                        </semx>
                        —
                        <semx element="modification" source="_5">with adjustments</semx>
                     </semx>
                     ;
                     <semx element="source" source="_6">
                        <origin bibitemid="ISO712" type="inline" citeas="" id="_16">
                           <localityStack>
                              <locality type="section">
                                 <referenceFrom>2</referenceFrom>
                              </locality>
                           </localityStack>
                        </origin>
                        <semx element="origin" source="_16">
                           <fmt-origin bibitemid="ISO712" type="inline" citeas="">
                              <localityStack>
                                 <locality type="section">
                                    <referenceFrom>2</referenceFrom>
                                 </locality>
                              </localityStack>
                              , Section 2
                           </fmt-origin>
                        </semx>
                     </semx>
                     ]
                  </fmt-source>
                  <source status="specialisation" id="_6">
                     <origin bibitemid="ISO712" type="inline" citeas="">
                        <localityStack>
                           <locality type="section">
                              <referenceFrom>2</referenceFrom>
                           </locality>
                        </localityStack>
                     </origin>
                  </source>
                  <note>
                     <fmt-name id="_23">
                        <span class="fmt-caption-label">
                           <span class="fmt-element-name">NOTE</span>
                        </span>
                        <span class="fmt-label-delim">
                           <tab/>
                        </span>
                     </fmt-name>
                     <p>This is a table about rice</p>
                  </note>
                  <fmt-footnote-container>
                     <fmt-fn-body id="_10" target="_2" reference="a">
                        <semx element="fn" source="_2">
                           <p id="_">
                              <fmt-fn-label>
                                 <span class="fmt-caption-label">
                                    <sup>
                                       <semx element="autonum" source="_2">a</semx>
                                    </sup>
                                 </span>
                                 <span class="fmt-caption-delim">
                                    <tab/>
                                 </span>
                              </fmt-fn-label>
                              Parboiled rice.
                           </p>
                        </semx>
                     </fmt-fn-body>
                  </fmt-footnote-container>
               </table>
            </foreword>
         </preface>
         <fmt-footnote-container>
            <fmt-fn-body id="_14" target="_1" reference="1">
               <semx element="fn" source="_1">
                  <p>
                     <fmt-fn-label>
                        <span class="fmt-caption-label">
                           <sup>
                              <semx element="autonum" source="_1">1</semx>
                           </sup>
                        </span>
                        <span class="fmt-caption-delim">
                           <tab/>
                        </span>
                     </fmt-fn-label>
                     X
                  </p>
               </semx>
            </fmt-fn-body>
         </fmt-footnote-container>
      </iso-standard>
    OUTPUT
    pres_output = IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output))
      .to be_xml_equivalent_to presxml
  end

  it "breaks down CSS border shorthand attributes" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <foreword id="_">
        <table id="tableD-1">
        <thead>
        <tr style="color:red;border: red 1px">
        <th style="border-left:blue solid;color: purple;border-top: 2px">A</th>
        <td style="border:1px;border-color:green">B</td>
        </tr>
        </thead>
        </table>
      </foreword>
      </preface>
      </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <foreword id="_">
             <title id="_">Foreword</title>
              <fmt-title depth="1" id="_">
                <semx element="title" source="_">Foreword</semx>
             </fmt-title>
             <table id="tableD-1">
                <fmt-name id="_">
                   <span class="fmt-caption-label">
                      <span class="fmt-element-name">Table</span>
                   </span>
                </fmt-name>
                <thead>
                   <tr style="border-width: 1px; border-style: none; border-color: #FF0000; color: red;">
                      <th style="border-top-width: 2px; border-top-style: none; border-top-color: currentColor; border-left-width: medium; border-left-style: solid; border-left-color: #0000FF; color: purple;">A</th>
                      <td style="border-width: 1px; border-style: none; border-color: #008000;">B</td>
                   </tr>
                </thead>
             </table>
          </foreword>
       </iso-standard>
    OUTPUT
    pres_output = IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output))
      .to be_xml_equivalent_to presxml
  end

  it "passes on classes of tables from Presentation XML" do
    presxml = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <preface>
          <clause type="toc" displayorder="1" id="_">
      <fmt-title id="_" depth="1">Table of contents</fmtfmt--title>
      </clause>
      <foreword id="_" displayorder="2"><fmt-title id="_">Foreword</fmt-title>
        <table id="tableD-1" alt="tool tip" summary="long desc" width="70%" keep-with-next="true" keep-lines-together="true" class="modspec">
          <fmt-name id="_">Repeatability and reproducibility of <em>husked</em> rice yield</fmt-name>
        </table>
      </foreword>
      </preface>
      </iso-standard>
    INPUT
    word = <<~OUTPUT
      #{IsoDoc::SpecHelpers::WORD_HDR}
      <p class="page-break">
        <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
      </p>
             <div id="_">
               <h1 class='ForewordTitle'>Foreword</h1>
               <p class='TableTitle' style='text-align:center;'>
                 Repeatability and reproducibility of
                 <i>husked</i>
                  rice yield
               </p>
               <div align='center' class='table_container'>
                 <table id='tableD-1' class='MsoISOTable' style='mso-table-anchor-horizontal:column;mso-table-overlap:never;border-spacing:0;border-width:1px;page-break-after: avoid;page-break-inside: avoid;' title='tool tip' summary='long desc' width='70%'></table>
               </div>
             </div>
             <p>\u00a0</p>
           </div>
           <p class="section-break">
             <br clear='all' class='section'/>
           </p>
           <div class='WordSection3'>
           </div>
         </body>
       </html>
    OUTPUT
    expect(strip_guid(IsoDoc::WordConvert.new({})
      .convert("test", presxml, true)
      .gsub(/mso-bookmark:_Ref\d+/, "mso-bookmark:_Ref")))
      .to be_html4_equivalent_to word
  end

  it "processes tables with big cells" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface>
          <foreword displayorder="1"><fmt-title id="_">Foreword</fmt-title>
            <table id="tableD-1" alt="tool tip" summary="long desc" width="70%" keep-with-next="true" keep-lines-together="true">
        <fmt-name id="_">Repeatability and reproducibility of <em>husked</em> rice yield</fmt-name>
        <thead>
          <tr>
            <td>
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
      Description Description Description Description Description Description Description Description Description
            </td>
            <td>Rice sample</td>
          </tr>
        </thead>
        </table>
        </foreword>
        </preface>
        </iso-standard>
    INPUT

    output = <<~OUTPUT
      <html
        xmlns:epub="http://www.idpf.org/2007/ops"
        xmlns:v="urn:schemas-microsoft-com:vml" xmlns:o="urn:schemas-microsoft-com:office:office"
        xmlns:w="urn:schemas-microsoft-com:office:word"
        xmlns:m="http://schemas.microsoft.com/office/2004/12/omml"
        lang="en">
        <head> <meta content="text/html; charset=UTF-8" http-equiv="Content-Type"/> <style> </style> </head>
           <body lang='EN-US' link='blue' vlink='#954F72'>
             <div class='WordSection1'>
               <p>\u00a0</p>
             </div>
             <p class="section-break">
               <br clear='all' class='section'/>
             </p>
             <div class='WordSection2'>
               <p class="page-break">
                 <br clear='all' style='mso-special-character:line-break;page-break-before:always'/>
               </p>
               <div>
                 <h1 class='ForewordTitle'>Foreword</h1>
                 <p class='TableTitle' style='text-align:center;'>
                   Repeatability and reproducibility of
                   <i>husked</i>
                    rice yield
                 </p>
                 <div align='center' class='table_container'>
                   <table id='tableD-1' class='MsoISOTableBig' style='mso-table-anchor-horizontal:column;mso-table-overlap:never;border-spacing:0;border-width:1px;page-break-after: avoid;page-break-inside: avoid;' title='tool tip' summary='long desc' width='70%'>
                     <thead>
                       <tr style="mso-yfti-firstrow:yes;display:table-header-group;">
                       <td style="border-top:solid windowtext 1.5pt;mso-border-top-alt:solid windowtext 1.5pt;border-bottom:solid windowtext 1.5pt;mso-border-bottom-alt:solid windowtext 1.5pt;page-break-after:avoid;">
                            Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                           Description Description Description Description Description
                         </td>
                         <td style="border-top:solid windowtext 1.5pt;mso-border-top-alt:solid windowtext 1.5pt;border-bottom:solid windowtext 1.5pt;mso-border-bottom-alt:solid windowtext 1.5pt;page-break-after:avoid;">Rice sample</td>
                       </tr>
                     </thead>
                   </table>
                 </div>
               </div>
               <p>\u00a0</p>
             </div>
             <p class="section-break">
               <br clear='all' class='section'/>
             </p>
             <div class="WordSection3"/>
           </body>
         </html>
    OUTPUT
    expect(strip_guid(IsoDoc::WordConvert.new({})
      .convert("test", input, true))
      .gsub(/mso-bookmark:_Ref\d+/, "mso-bookmark:_Ref"))
      .to be_xml_equivalent_to output
  end

  it "processes tables with many rows" do
    input = <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <preface>
        <foreword displayorder="1"><fmt-title id="_">Foreword</fmt-title>
          <table id="tableD-1" alt="tool tip" summary="long desc" width="70%" keep-with-next="true" keep-lines-together="true">
      <fmt-name id="_">Repeatability and reproducibility of <em>husked</em> rice yield</fmt-name>
      <thead>
        <tr>
          <td>X</td>
        </tr>
      </thead>
      <tbody>
      <tr><td>1</td></tr>
      <tr><td>2</td></tr>
      <tr><td>3</td></tr>
      <tr><td>4</td></tr>
      <tr><td>5</td></tr>
      <tr><td>6</td></tr>
      <tr><td>7</td></tr>
      <tr><td>8</td></tr>
      <tr><td>9</td></tr>
      <tr><td>10</td></tr>
      </tbody>
      </table>
      </foreword>
      </preface>
      </iso-standard>
    INPUT
    output = <<~OUTPUT
      <html
        xmlns:epub="http://www.idpf.org/2007/ops"
        xmlns:v="urn:schemas-microsoft-com:vml" xmlns:o="urn:schemas-microsoft-com:office:office"
        xmlns:w="urn:schemas-microsoft-com:office:word"
        xmlns:m="http://schemas.microsoft.com/office/2004/12/omml"
        lang="en">
        <head> <meta content="text/html; charset=UTF-8" http-equiv="Content-Type"/> <style> </style> </head>
        <body lang="EN-US" link="blue" vlink="#954F72">
          <div class="WordSection1">
            <p>\u00a0</p>
          </div>
          <p class="section-break">
            <br clear="all" class="section"/>
          </p>
          <div class="WordSection2">
            <p class="page-break">
              <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
            </p>
            <div>
              <h1 class="ForewordTitle">Foreword</h1>
              <p class="TableTitle" style="text-align:center;">Repeatability and reproducibility of <i>husked</i> rice yield</p>
              <div align="center" class="table_container">
                <table id="tableD-1" class="MsoISOTable" style="mso-table-anchor-horizontal:column;mso-table-overlap:never;border-spacing:0;border-width:1px;page-break-after: avoid;page-break-inside: avoid;" title="tool tip" summary="long desc" width="70%">
                  <thead>
                    <tr style="mso-yfti-firstrow:yes;display:table-header-group;">
                      <td style="border-top:solid windowtext 1.5pt;mso-border-top-alt:solid windowtext 1.5pt;border-bottom:solid windowtext 1.5pt;mso-border-bottom-alt:solid windowtext 1.5pt;page-break-after:avoid;">X</td>
                    </tr>
                  </thead>
                  <tbody>
                    <tr>
                      <td style="border-top:solid windowtext 1.5pt;mso-border-top-alt:solid windowtext 1.5pt;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">1</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">2</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">3</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">4</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">5</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">6</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">7</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">8</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">9</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.5pt;mso-border-bottom-alt:solid windowtext 1.5pt;page-break-after:auto;">10</td>
                    </tr>
                  </tbody>
                </table>
              </div>
            </div>
            <p>\u00a0</p>
          </div>
          <p class="section-break">
            <br clear="all" class="section"/>
          </p>
          <div class="WordSection3"/>
        </body>
      </html>
    OUTPUT
    expect(strip_guid(IsoDoc::WordConvert.new({})
        .convert("test", input, true))
        .gsub(/mso-bookmark:_Ref\d+/, "mso-bookmark:_Ref"))
      .to be_xml_equivalent_to output

    input = <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <preface>
        <foreword displayorder="1"><fmt-title id="_">Foreword</fmt-title>
          <table id="tableD-1" alt="tool tip" summary="long desc" width="70%" keep-with-next="true" keep-lines-together="true">
      <fmt-name id="_">Repeatability and reproducibility of <em>husked</em> rice yield</fmt-name>
      <thead>
        <tr>
          <td>X</td>
        </tr>
      </thead>
      <tbody>
      <tr><td>1</td></tr>
      <tr><td>2</td></tr>
      <tr><td>3</td></tr>
      <tr><td>4</td></tr>
      <tr><td>5</td></tr>
      <tr><td>6</td></tr>
      <tr><td>7</td></tr>
      <tr><td>8</td></tr>
      <tr><td>9</td></tr>
      <tr><td>10</td></tr>
      <tr><td>11</td></tr>
      <tr><td>12</td></tr>
      <tbody>
      </table>
      </foreword>
      </preface>
      </iso-standard>
    INPUT
    output = <<~OUTPUT
      <html
        xmlns:epub="http://www.idpf.org/2007/ops"
        xmlns:v="urn:schemas-microsoft-com:vml" xmlns:o="urn:schemas-microsoft-com:office:office"
        xmlns:w="urn:schemas-microsoft-com:office:word"
        xmlns:m="http://schemas.microsoft.com/office/2004/12/omml"
        lang="en">
        <head> <meta content="text/html; charset=UTF-8" http-equiv="Content-Type"/> <style> </style> </head>
        <body lang="EN-US" link="blue" vlink="#954F72">
          <div class="WordSection1">
            <p>\u00a0</p>
          </div>
          <p class="section-break">
            <br clear="all" class="section"/>
          </p>
          <div class="WordSection2">
            <p class="page-break">
              <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
            </p>
            <div>
              <h1 class="ForewordTitle">Foreword</h1>
              <p class="TableTitle" style="text-align:center;">Repeatability and reproducibility of <i>husked</i> rice yield</p>
              <div align="center" class="table_container">
                <table id="tableD-1" class="MsoISOTable" style="mso-table-anchor-horizontal:column;mso-table-overlap:never;border-spacing:0;border-width:1px;page-break-after: avoid;page-break-inside: avoid;" title="tool tip" summary="long desc" width="70%">
                  <thead>
                    <tr style="mso-yfti-firstrow:yes;display:table-header-group;">
                      <td style="border-top:solid windowtext 1.5pt;mso-border-top-alt:solid windowtext 1.5pt;border-bottom:solid windowtext 1.5pt;mso-border-bottom-alt:solid windowtext 1.5pt;page-break-after:avoid;">X</td>
                    </tr>
                  </thead>
                  <tbody>
                    <tr>
                      <td style="border-top:solid windowtext 1.5pt;mso-border-top-alt:solid windowtext 1.5pt;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">1</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">2</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">3</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">4</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">5</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">6</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">7</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">8</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">9</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">10</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">11</td>
                    </tr>
                    <tr>
                      <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.5pt;mso-border-bottom-alt:solid windowtext 1.5pt;page-break-after:auto;">12</td>
                    </tr>
                    <tr/>
                  </tbody>
                </table>
              </div>
            </div>
            <p>\u00a0</p>
          </div>
          <p class="section-break">
            <br clear="all" class="section"/>
          </p>
          <div class="WordSection3"/>
        </body>
      </html>

    OUTPUT
    expect(strip_guid(IsoDoc::WordConvert.new({})
        .convert("test", input, true))
        .gsub(/mso-bookmark:_Ref\d+/, "mso-bookmark:_Ref"))
      .to be_xml_equivalent_to output
  end

  it "processes tables with large rows" do
    input = <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <preface>
        <foreword displayorder="1"><fmt-title id="_">Foreword</fmt-title>
          <table id="tableD-1" alt="tool tip" summary="long desc" width="70%" keep-with-next="true" keep-lines-together="true">
      <fmt-name id="_">Repeatability and reproducibility of <em>husked</em> rice yield</fmt-name>
      <thead>
        <tr>
          <td>X</td>
        </tr>
      </thead>
      <tbody>
      <tr><td><p>1</p><p>2</p><p>3</p></td></tr>
      <tr><td>2</td></tr>
      <tr><td><ol><li>3</li><li>3</li><li>3</li></ol></td></tr>
      <tr><td><p>1</p><p>2</p><p>3</p></td></tr>
      <tr><td><p>1</p><p>2</p><p>3</p></td></tr>
      <tr><td>5<br/>5<br/>5<br/>5</td></tr>
      </tbody>
      </table>
      </foreword>
      </preface>
      </iso-standard>
    INPUT
    output = <<~OUTPUT
      <html
        xmlns:epub="http://www.idpf.org/2007/ops"
        xmlns:v="urn:schemas-microsoft-com:vml"#{' '}
        xmlns:o="urn:schemas-microsoft-com:office:office"
        xmlns:w="urn:schemas-microsoft-com:office:word"
        xmlns:m="http://schemas.microsoft.com/office/2004/12/omml"
        lang="en">
        <head> <meta content="text/html; charset=UTF-8" http-equiv="Content-Type"/> <style> </style> </head>
               <body lang="EN-US" link="blue" vlink="#954F72">
           <div class="WordSection1">
             <p>\u00a0</p>
           </div>
           <p class="section-break">
             <br clear="all" class="section"/>
           </p>
           <div class="WordSection2">
             <p class="page-break">
               <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
             </p>
             <div>
               <h1 class="ForewordTitle">Foreword</h1>
               <p class="TableTitle" style="text-align:center;">Repeatability and reproducibility of <i>husked</i> rice yield</p>
               <div align="center" class="table_container">
                 <table id="tableD-1" class="MsoISOTable" style="mso-table-anchor-horizontal:column;mso-table-overlap:never;border-spacing:0;border-width:1px;page-break-after: avoid;page-break-inside: avoid;" title="tool tip" summary="long desc" width="70%">
                   <thead>
                     <tr style="mso-yfti-firstrow:yes;display:table-header-group;">
                       <td style="border-top:solid windowtext 1.5pt;mso-border-top-alt:solid windowtext 1.5pt;border-bottom:solid windowtext 1.5pt;mso-border-bottom-alt:solid windowtext 1.5pt;page-break-after:avoid;">X</td>
                     </tr>
                   </thead>
                   <tbody>
                     <tr>
                       <td style="border-top:solid windowtext 1.5pt;mso-border-top-alt:solid windowtext 1.5pt;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">
                         <p>1</p>
                         <p>2</p>
                         <p>3</p>
                       </td>
                     </tr>
                     <tr>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">2</td>
                     </tr>
                     <tr>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">
                       <div class="ol_wrap">
                         <ol type="a">
                           <li>3</li>
                           <li>3</li>
                           <li>3</li>
                         </ol>
                         </div>
                       </td>
                     </tr>
                     <tr>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">
                         <p>1</p>
                         <p>2</p>
                         <p>3</p>
                       </td>
                     </tr>
                     <tr>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:auto;">
                         <p>1</p>
                         <p>2</p>
                         <p>3</p>
                       </td>
                     </tr>
                     <tr>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.5pt;mso-border-bottom-alt:solid windowtext 1.5pt;page-break-after:auto;">5<br/>5<br/>5<br/>5</td>
                     </tr>
                   </tbody>
                 </table>
               </div>
             </div>
             <p>\u00a0</p>
           </div>
           <p class="section-break">
             <br clear="all" class="section"/>
           </p>
           <div class="WordSection3"/>
         </body>
       </html>
    OUTPUT
    expect(strip_guid(IsoDoc::WordConvert.new({})
      .convert("test", input, true))
      .gsub(/mso-bookmark:_Ref\d+/, "mso-bookmark:_Ref"))
      .to be_xml_equivalent_to output

    input = <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <preface>
        <foreword displayorder="1"><fmt-title id="_">Foreword</fmt-title>
          <table id="tableD-1" alt="tool tip" summary="long desc" width="70%" keep-with-next="true" keep-lines-together="true">
      <fmt-name id="_">Repeatability and reproducibility of <em>husked</em> rice yield</fmt-name>
      <thead>
        <tr>
          <td>X</td>
        </tr>
      </thead>
      <tbody>
      <tr><td><p>1</p><p>2</p></td><td><p>3</p></td></tr>
      <tr><td>2</td></tr>
      <tr><td><ol><li>3</li><li>3</li><li>3</li></ol></td></tr>
      <tr><td><p>1</p><p>2</p></td><td><p>3</p></td></tr>
      <tr><td><p>1</p><p>2</p></td><td><p>3</p></td></tr>
      <tr><td>5<br/>5</td><td><br/>5<br/>5</td></tr>
      </tbody>
      </table>
      </foreword>
      </preface>
      </iso-standard>
    INPUT
    output = <<~OUTPUT
      <html
        xmlns:epub="http://www.idpf.org/2007/ops"
        xmlns:v="urn:schemas-microsoft-com:vml" xmlns:o="urn:schemas-microsoft-com:office:office"
        xmlns:w="urn:schemas-microsoft-com:office:word"
        xmlns:m="http://schemas.microsoft.com/office/2004/12/omml"
        lang="en">
        <head> <meta content="text/html; charset=UTF-8" http-equiv="Content-Type"/> <style> </style> </head>
                     <body lang="EN-US" link="blue" vlink="#954F72">
           <div class="WordSection1">
             <p>\u00a0</p>
           </div>
           <p class="section-break">
             <br clear="all" class="section"/>
           </p>
           <div class="WordSection2">
             <p class="page-break">
               <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
             </p>
             <div>
               <h1 class="ForewordTitle">Foreword</h1>
               <p class="TableTitle" style="text-align:center;">Repeatability and reproducibility of <i>husked</i> rice yield</p>
               <div align="center" class="table_container">
                 <table id="tableD-1" class="MsoISOTable" style="mso-table-anchor-horizontal:column;mso-table-overlap:never;border-spacing:0;border-width:1px;page-break-after: avoid;page-break-inside: avoid;" title="tool tip" summary="long desc" width="70%">
                   <thead>
                     <tr style="mso-yfti-firstrow:yes;display:table-header-group;">
                       <td style="border-top:solid windowtext 1.5pt;mso-border-top-alt:solid windowtext 1.5pt;border-bottom:solid windowtext 1.5pt;mso-border-bottom-alt:solid windowtext 1.5pt;page-break-after:avoid;">X</td>
                     </tr>
                   </thead>
                   <tbody>
                     <tr>
                       <td style="border-top:solid windowtext 1.5pt;mso-border-top-alt:solid windowtext 1.5pt;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">
                         <p>1</p>
                         <p>2</p>
                       </td>
                       <td style="border-top:solid windowtext 1.5pt;mso-border-top-alt:solid windowtext 1.5pt;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">
                         <p>3</p>
                       </td>
                     </tr>
                     <tr>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">2</td>
                     </tr>
                     <tr>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">
                       <div class="ol_wrap">
                         <ol type="a">
                           <li>3</li>
                           <li>3</li>
                           <li>3</li>
                         </ol>
                         </div>
                       </td>
                     </tr>
                     <tr>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">
                         <p>1</p>
                         <p>2</p>
                       </td>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">
                         <p>3</p>
                       </td>
                     </tr>
                     <tr>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">
                         <p>1</p>
                         <p>2</p>
                       </td>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.0pt;mso-border-bottom-alt:solid windowtext 1.0pt;page-break-after:avoid;">
                         <p>3</p>
                       </td>
                     </tr>
                     <tr>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.5pt;mso-border-bottom-alt:solid windowtext 1.5pt;page-break-after:auto;">5<br/>5</td>
                       <td style="border-top:none;mso-border-top-alt:none;border-bottom:solid windowtext 1.5pt;mso-border-bottom-alt:solid windowtext 1.5pt;page-break-after:auto;"><br/>5<br/>5</td>
                     </tr>
                   </tbody>
                 </table>
               </div>
             </div>
             <p>\u00a0</p>
           </div>
           <p class="section-break">
             <br clear="all" class="section"/>
           </p>
           <div class="WordSection3"/>
         </body>
       </html>
    OUTPUT
    expect(strip_guid(IsoDoc::WordConvert.new({})
      .convert("test", input, true))
      .gsub(/mso-bookmark:_Ref\d+/, "mso-bookmark:_Ref"))
      .to be_xml_equivalent_to output
  end

  it "processes nested tables" do
    input = <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <preface>
        <clause type="toc" id="_8" displayorder="1">
               <fmt-title depth="1" id="_24">Table of contents</fmt-title>
            </clause>
        <foreword displayorder="2"><fmt-title id="_">Foreword</fmt-title>
          <table id="tableD-1" alt="tool tip" summary="long desc" width="70%" keep-with-next="true" keep-lines-together="true">
      <fmt-name id="_">Repeatability and reproducibility of <em>husked</em> rice yield</fmt-name>
      <thead>
        <tr>
          <td>X</td>
        </tr>
      </thead>
      <tbody>
      <tr><td><p>1</p></td></tr>
      <tr><td>
      <table>
      <tbody>
      <tr><td><p>2</p></td></tr>
      </tbody>
      </table>
      </td></tr>
      </tbody>
      </table>
      </foreword>
      </preface>
      </iso-standard>
    INPUT

    IsoDoc::WordConvert.new({})
      .convert("test", input, false)
  end
end

RSpec.describe IsoDoc do
  context "with an unnumbered named table" do
    let(:input) do
      <<~XML
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata><language>de</language><script>Latn</script></bibdata>
        <sections><clause id="c1">
        <table id="t1" unnumbered="true">
        <name>Bezeichnung nur</name>
        <tbody><tr><td>1</td></tr></tbody>
        </table>
        <table id="t2">
        <name>Nummerierte Tabelle</name>
        <tbody><tr><td>2</td></tr></tbody>
        </table>
        </clause></sections></iso-standard>
      XML
    end

    let(:presentation) do
      IsoDoc::PresentationXMLConvert.new(presxml_options)
        .convert("test", input, true)
    end
    let(:doc) { Nokogiri::XML(presentation).remove_namespaces! }

    it "renders the caption of an unnumbered table as its name alone" do
      name = doc.at("//table[@id='t1']/fmt-name")
      expect(name.to_xml).not_to include("fmt-caption-label")
      expect(name.to_xml).not_to include("fmt-caption-delim")
      expect(name.text).to eq("Bezeichnung nur")
    end

    it "keeps the label and delimiter for a numbered table" do
      name = doc.at("//table[@id='t2']/fmt-name")
      expect(name.at(".//span[@class = 'fmt-caption-label']").text)
        .to match(/\w+ 1/)
      expect(name.at(".//span[@class = 'fmt-caption-delim']")).not_to be_nil
    end
  end

  context "with a continued table" do
    let(:input) do
      <<~XML
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata><language>en</language><script>Latn</script></bibdata>
        <sections><clause id="c1">
          <table id="t1" continued="true"><name>Dimensions</name>
            <thead><tr><th>Width</th></tr></thead>
            <tbody><tr><td>10</td></tr></tbody>
          </table>
          <table id="t2"><name>Ordinary</name>
            <tbody><tr><td>1</td></tr></tbody>
          </table>
        </clause></sections></iso-standard>
      XML
    end

    let(:presentation) do
      IsoDoc::PresentationXMLConvert.new(presxml_options)
        .convert("test", input, true)
    end
    let(:doc) { Nokogiri::XML(presentation).remove_namespaces! }

    it "emits the localized continuation caption for a continued table" do
      expect(doc.at("//table[@id='t1']/fmt-continued").text)
        .to eq "Table 1 (continued)"
    end

    it "places the continuation caption after the table caption" do
      names = doc.at("//table[@id='t1']").element_children.map(&:name)
      expect(names.index("fmt-continued")).to eq(names.index("fmt-name") + 1)
    end

    it "does not add a continuation caption to an ordinary table" do
      expect(doc.at("//table[@id='t2']/fmt-continued")).to be_nil
    end

    it "localizes the continuation caption" do
      zh = input.sub(%r{<language>en</language><script>Latn</script>},
                     "<language>zh</language><script>Hans</script>")
      pres = IsoDoc::PresentationXMLConvert.new(presxml_options)
        .convert("test", zh, true)
      doc = Nokogiri::XML(pres).remove_namespaces!
      expect(doc.at("//table[@id='t1']/fmt-continued").text)
        .to eq "表1（续）"
    end

    it "renders the continuation caption in Word with a style hook" do
      word = IsoDoc::WordConvert.new({}).convert("test", presentation, true)
      para = Nokogiri::HTML5(word).at_css("p.TableTitleContinued")
      expect(para&.text).to eq "Table 1 (continued)"
      expect(para["style"]).to eq "text-align:center;"
    end

    it "is ignored by the document HTML engine" do
      require "metanorma/standoc/document"
      require "metanorma/html"
      xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
          <bibdata type="standard"><title language="en">T</title><docidentifier>TEST 1</docidentifier><language>en</language><script>Latn</script></bibdata>
          <sections><clause id="c"><fmt-title>1 Scope</fmt-title>
            <table id="t1" continued="true"><fmt-name>Table 1 — Dimensions</fmt-name>
              <fmt-continued>Table 1 (continued)</fmt-continued>
              <thead><tr><th>Width</th></tr></thead>
              <tbody><tr><td>CellValue</td></tr></tbody>
            </table>
          </clause></sections>
        </metanorma>
      XML
      html = Metanorma::Core::Isodoc.create(
        :standoc, presxml: false, html_engine: :document, lang: "en",
                  script: "Latn"
      ).convert("test.presentation.xml", xml, true)
      expect(html).to include "CellValue"
      expect(html).not_to include "continued"
    end
  end

  context "with a table units note" do
    let(:presentation) do
      input = <<~XML
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata><language>en</language><script>Latn</script></bibdata>
        <sections><clause id="c1">
          <table id="t1"><name>Dimensions</name>
            <note type="units"><p>mm</p></note>
            <tbody><tr><td>10</td></tr></tbody>
          </table>
        </clause></sections></iso-standard>
      XML
      IsoDoc::PresentationXMLConvert.new(presxml_options)
        .convert("test", input, true)
    end
    let(:doc) { Nokogiri::XML(presentation).remove_namespaces! }

    it "keeps the units note unlabelled and without a note xref" do
      note = doc.at("//table[@id='t1']/note[@type='units']")
      expect(note).not_to be_nil
      expect(note.at("./fmt-name")).to be_nil
      expect(note.at("./fmt-xref-label")).to be_nil
      expect(note["autonum"]).to be_nil
      expect(note.text).to eq "mm"
    end

    it "renders the units note in Word without a NOTE label" do
      word = IsoDoc::WordConvert.new({}).convert("test", presentation, true)
      html = Nokogiri::HTML5(word)
      unit = html.at_css("div.units")
      expect(unit).not_to be_nil
      expect(unit.text).to eq "mm"
      expect(html.text).not_to include "NOTE"
    end
  end
end
