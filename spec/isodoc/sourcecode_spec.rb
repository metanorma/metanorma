require "spec_helper"
require "rouge"

RSpec.describe IsoDoc do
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
    pres = IsoDoc::PresentationXMLConvert.new(presxml_options)
      .convert("test", input, true)
    fmt = Nokogiri::XML(pres).tap(&:remove_namespaces!).at_xpath("//fmt-sourcecode")
    expect(fmt.inner_html).not_to match(/\A[\r\n]/)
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

    html = <<~OUTPUT
      #{HTML_HDR}
            <br/>
            <div id="fwd">
              <h1 class="ForewordTitle">Foreword</h1>
              <figure id="samplecode" class="sourcecode" spellcheck="false" translation="no">
                <pre>puts x</pre>
                <figcaption class="SourceTitle">
                    Figure 1\u00a0— Ruby
                    <i>code</i>
                </figcaption>
              </figure>
              <figure id="_" class="sourcecode" spellcheck="false" translation="no">
                <pre>Hey<br/>Que?<br/></pre>
              </figure>
            </div>
          </div>
        </body>
      </html>
    OUTPUT

    doc = <<~OUTPUT
      #{WORD_HDR}
               <p class="page-break">
                  <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
               </p>
               <div id="fwd">
                  <h1 class="ForewordTitle">Foreword</h1>
                  <p id="samplecode" class="Sourcecode">puts x</p>
                  <p class="SourceTitle" style="text-align:center;">
                     Figure 1\u00a0— Ruby
                     <i>code</i>
                  </p>
                  <p id="_" class="Sourcecode">
                     Hey
                     <br/>
                     Que?
                     <br/>
                  </p>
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
    pres_output = IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output))
      .to be_xml_equivalent_to presxml
    expect(strip_guid(IsoDoc::HtmlConvert.new({})
      .convert("test", pres_output, true)))
      .to be_html5_equivalent_to html
    expect(strip_guid(IsoDoc::WordConvert.new({})
      .convert("test", pres_output, true)))
      .to be_html4_equivalent_to doc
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
      <sourcecode unnumbered="true" linenums="true" id="B"><name>More</name><body>Hey
      Que?
      </body></sourcecode>
          </foreword></preface>
          </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
        <bibdata/>
        <metanorma-extension>
          <source-highlighter-css>sourcecode table td { padding: 5px; }
      sourcecode table pre { margin: 0; }
      sourcecode, sourcecode .w {
        color: #444444;
      }
      sourcecode .cp {
        color: #CC00A3;
      }
      sourcecode .cs {
        color: #CC00A3;
      }
      sourcecode .c, sourcecode .ch, sourcecode .cd, sourcecode .cm, sourcecode .cpf, sourcecode .c1 {
        color: #FF0000;
      }
      sourcecode .kc {
        color: #C34E00;
      }
      sourcecode .kd {
        color: #0000FF;
      }
      sourcecode .kr {
        color: #007575;
      }
      sourcecode .k, sourcecode .kn, sourcecode .kp, sourcecode .kt, sourcecode .kv {
        color: #0000FF;
      }
      sourcecode .s, sourcecode .sb, sourcecode .sc, sourcecode .ld, sourcecode .sd, sourcecode .s2, sourcecode .se, sourcecode .sh, sourcecode .si, sourcecode .sx, sourcecode .sr, sourcecode .s1, sourcecode .ss {
        color: #009C00;
      }
      sourcecode .sa {
        color: #0000FF;
      }
      sourcecode .nb, sourcecode .bp {
        color: #C34E00;
      }
      sourcecode .nt {
        color: #0000FF;
      }
      /* Rouge 5 lexer token classes beyond the original Rouge 4-era set.
         Grouped as in the reference theme at https://rouge.jneen.ca/css/theme.css;
         colors reuse the palette above. Only color, font-style, font-weight and
         background-color are used, as those are the properties the PDF stylesheet
         maps to XSL-FO (metanorma#base.standard.xsl, mode="css" allow-list). */
      sourcecode .err {
        color: #FEFEEC;
        background-color: #CC0000;
      }
      sourcecode .esc {
        color: #009C00;
      }
      sourcecode .m, sourcecode .mb, sourcecode .mf, sourcecode .mh, sourcecode .mi, sourcecode .il, sourcecode .mo, sourcecode .mx, sourcecode .l {
        color: #C34E00;
      }
      sourcecode .dl {
        color: #009C00;
      }
      sourcecode .n, sourcecode .na, sourcecode .nc, sourcecode .nd, sourcecode .ne, sourcecode .nf, sourcecode .fm, sourcecode .ni, sourcecode .nl, sourcecode .nn, sourcecode .no, sourcecode .nx, sourcecode .py, sourcecode .nv, sourcecode .vc, sourcecode .vg, sourcecode .vi, sourcecode .vm {
        color: #007575;
      }
      sourcecode .o, sourcecode .ow {
        font-weight: bold;
      }
      sourcecode .p, sourcecode .pi, sourcecode .g, sourcecode .x {
        color: #444444;
      }
      sourcecode .ge {
        font-style: italic;
      }
      sourcecode .ges {
        font-weight: bold;
        font-style: italic;
      }
      sourcecode .gs {
        font-weight: bold;
      }
      sourcecode .gh, sourcecode .gu, sourcecode .gp {
        font-weight: bold;
        color: #C34E00;
      }
      sourcecode .gd {
        color: #FF0000;
      }
      sourcecode .gi {
        color: #009C00;
      }
      sourcecode .gl, sourcecode .go, sourcecode .gt {
        color: #808080;
      }
      sourcecode .gr {
        font-weight: bold;
        font-style: italic;
        color: #FF0000;
      }

      </source-highlighter-css>
        </metanorma-extension>
        <preface>
          <clause type="toc" id="_" displayorder="1">
            <fmt-title depth="1" id="_">Table of contents</fmt-title>
          </clause>
          <foreword id="_" displayorder="2">
            <title id="_">Foreword</title>
            <fmt-title depth="1" id="_">
              <semx element="title" source="_">Foreword</semx>
            </fmt-title>
            <sourcecode lang="ruby" id="samplecode" autonum="1">
              <name id="_">Ruby <em>code</em></name>
              <fmt-name id="_">
                <span class="fmt-caption-label">
                  <span class="fmt-element-name">Figure</span>
                  <semx element="autonum" source="samplecode">1</semx>
                </span>
                <span class="fmt-caption-delim"> — </span>
                <semx element="name" source="_">Ruby <em>code</em></semx>
              </fmt-name>
              <fmt-xref-label>
                <span class="fmt-element-name">Figure</span>
                <semx element="autonum" source="samplecode">1</semx>
              </fmt-xref-label>
              <body>puts x</body>
              <fmt-sourcecode lang="ruby" autonum="1" id="_">
                <span class="nb">puts</span>
                <span class="n">x</span>
              </fmt-sourcecode>
            </sourcecode>
            <sourcecode unnumbered="true" linenums="true" id="A">
              <name id="_">More</name>
              <fmt-name id="_">
                <semx element="name" source="_">More</semx>
              </fmt-name>
              <body>Hey
      Que?
      </body>
              <fmt-sourcecode unnumbered="true" linenums="true" id="_">
                <table class="rouge-line-table">
                  <tbody>
                    <tr id="A_line-1" class="lineno">
                      <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                        <pre>1</pre>
                      </td>
                      <td class="rouge-code">
                        <sourcecode>Hey</sourcecode>
                      </td>
                    </tr>
                    <tr id="A_line-2" class="lineno">
                      <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                        <pre>2</pre>
                      </td>
                      <td class="rouge-code">
                        <sourcecode>Que?</sourcecode>
                      </td>
                    </tr>
                  </tbody>
                </table>
              </fmt-sourcecode>
            </sourcecode>
            <sourcecode unnumbered="true" linenums="true" id="B">
              <name id="_">More</name>
              <fmt-name id="_">
                <semx element="name" source="_">More</semx>
              </fmt-name>
              <body>Hey
      Que?
      </body>
              <fmt-sourcecode unnumbered="true" linenums="true" id="_">
                <table class="rouge-line-table">
                  <tbody>
                    <tr id="B_line-1" class="lineno">
                      <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                        <pre>1</pre>
                      </td>
                      <td class="rouge-code">
                        <sourcecode>Hey</sourcecode>
                      </td>
                    </tr>
                    <tr id="B_line-2" class="lineno">
                      <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                        <pre>2</pre>
                      </td>
                      <td class="rouge-code">
                        <sourcecode>Que?</sourcecode>
                      </td>
                    </tr>
                  </tbody>
                </table>
              </fmt-sourcecode>
            </sourcecode>
          </foreword>
        </preface>
      </iso-standard>
    OUTPUT

    html = <<~OUTPUT
      #{HTML_HDR}
                   <br/>
                                <div id="_">
                   <h1 class="ForewordTitle">Foreword</h1>
                   <figure id="samplecode" class="sourcecode" spellcheck="false" translation="no">
                   <pre><span class="nb">puts</span> <span class="n">x</span></pre>
                   <figcaption class="SourceTitle">
                      Figure 1\u00a0— Ruby
                      <i>code</i>
                   </figcaption>
                   </figure>
                   <figure id="A" class="sourcecode" spellcheck="false" translation="no">
                      <table class="rouge-line-table">
                         <tbody>
                            <tr>
                               <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;" class="rouge-gutter gl">
                                  <pre>1</pre>
                               </td>
                               <td style="" class="rouge-code">
                                  <pre class="sourcecode" spellcheck="false" translation="no">Hey</pre>
                               </td>
                            </tr>
                            <tr>
                               <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;" class="rouge-gutter gl">
                                  <pre>2</pre>
                               </td>
                               <td style="" class="rouge-code">
                                  <pre class="sourcecode" spellcheck="false" translation="no">Que?</pre>
                               </td>
                            </tr>
                         </tbody>
                      </table>
                   <figcaption class="SourceTitle">More</figcaption>
                   </figure>
                   <figure id="B" class="sourcecode" spellcheck="false" translation="no">
                      <table class="rouge-line-table">
                         <tbody>
                            <tr>
                               <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;" class="rouge-gutter gl">
                                  <pre>1</pre>
                               </td>
                               <td style="" class="rouge-code">
                                  <pre class="sourcecode" spellcheck="false" translation="no">Hey</pre>
                               </td>
                            </tr>
                            <tr>
                               <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;" class="rouge-gutter gl">
                                  <pre>2</pre>
                               </td>
                               <td style="" class="rouge-code">
                                  <pre class="sourcecode" spellcheck="false" translation="no">Que?</pre>
                               </td>
                            </tr>
                         </tbody>
                      </table>
                   <figcaption class="SourceTitle">More</figcaption>
                   </figure>
                </div>
             </div>
          </body>
       </html>
    OUTPUT

    doc = <<~OUTPUT
      <body lang="EN-US" link="blue" vlink="#954F72" xml:lang="EN-US">
         <div class="WordSection2">
            <p class="MsoNormal">
               <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
            </p>
            <div>
               <a name="_" id="_"></a>
               <h1 class="ForewordTitle">Foreword</h1>
               <p class="Sourcecode" style="page-break-after:avoid;"><a name="samplecode" id="samplecode"></a><span class="nb">puts</span> <span class="n">x</span></p>
               <p class="SourceTitle" style="text-align:center;">
                  Figure 1\u00a0— Ruby
                  <i>code</i>
               </p>
               <div align="center" class="table_container" style="page-break-after:avoid;">
                  <a name="A" id="A"></a>
                  <table class="rouge-line-table" style="mso-table-anchor-horizontal:column;mso-table-overlap:never;">
                     <tbody>
                        <tr>
                           <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;page-break-after:avoid;" class="rouge-gutter gl">
                              <pre style="page-break-after:avoid">1</pre>
                           </td>
                           <td style="page-break-after:avoid;" class="rouge-code">
                              <p class="Sourcecode" style="page-break-after:avoid">Hey</p>
                           </td>
                        </tr>
                        <tr>
                           <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;page-break-after:auto;" class="rouge-gutter gl">
                              <pre style="page-break-after:auto">2</pre>
                           </td>
                           <td style="page-break-after:auto;" class="rouge-code">
                              <p class="Sourcecode" style="page-break-after:auto">Que?</p>
                           </td>
                        </tr>
                     </tbody>
                  </table>
               </div>
               <p class="SourceTitle" style="text-align:center;">More</p>
               <div align="center" class="table_container" style="page-break-after:avoid;">
                  <a name="B" id="B"></a>
                  <table class="rouge-line-table" style="mso-table-anchor-horizontal:column;mso-table-overlap:never;">
                     <tbody>
                        <tr>
                           <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;page-break-after:avoid;" class="rouge-gutter gl">
                              <pre style="page-break-after:avoid">1</pre>
                           </td>
                           <td style="page-break-after:avoid;" class="rouge-code">
                              <p class="Sourcecode" style="page-break-after:avoid">Hey</p>
                           </td>
                        </tr>
                        <tr>
                           <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;page-break-after:auto;" class="rouge-gutter gl">
                              <pre style="page-break-after:auto">2</pre>
                           </td>
                           <td style="page-break-after:auto;" class="rouge-code">
                              <p class="Sourcecode" style="page-break-after:auto">Que?</p>
                           </td>
                        </tr>
                     </tbody>
                  </table>
               </div>
               <p class="SourceTitle" style="text-align:center;">More</p>
            </div>
            <p class="MsoNormal">\u00a0</p>
         </div>
         <p class="MsoNormal">
            <br clear="all" class="section"/>
         </p>
         <div class="WordSection3"></div>
         <div style="mso-element:footnote-list"></div>
      </body>
    OUTPUT
    pres_output = IsoDoc::PresentationXMLConvert
      .new({ sourcehighlighter: true }
      .merge(presxml_options))
      .convert("test", input, true)
    expect(strip_guid(pres_output)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
    expect(strip_guid(IsoDoc::HtmlConvert.new({})
      .convert("test", pres_output, true)))
      .to be_html5_equivalent_to html
    FileUtils.rm_f("test.doc")
    IsoDoc::WordConvert.new({}).convert("test", pres_output, false)
    expect(strip_guid(File.read("test.doc")
      .gsub(%r{^.*<body }m, "<body ")
      .gsub(%r{</body>.*}m, "</body>")))
      .to be_html4_equivalent_to doc
  end

  it "combines sourcecode highlighting stylesheet with user-css" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
      <metanorma-extension><clause id="_user_css" inline-header="false" obligation="normative">
      <title>user-css</title>
      <sourcecode id="_2d494494-0538-c337-37ca-6d083d748646"><body>.green { background-color: green }</body></sourcecode>
      </clause>
      </metanorma-extension>
      <preface><foreword>
      <sourcecode lang="ruby" id="samplecode"><body>
          puts x
      </body></sourcecode>
      </foreword></preface>
      </iso-standard>
    INPUT
    output = <<~OUTPUT
      <metanorma-extension>
              <clause id="_user_css" inline-header="false" obligation="normative">
      <title id="_">user-css</title>
      <fmt-title id="_" depth="1">
            <semx element="title" source="_">user-css</semx>
      </fmt-title>
             <sourcecode id="_"><body>.green { background-color: green }</body></sourcecode>
           </clause>
           <source-highlighter-css>sourcecode table td { padding: 5px; }
       sourcecode table pre { margin: 0; }
       sourcecode, sourcecode .w {
         color: #444444;
       }
       sourcecode .cp {
         color: #CC00A3;
       }
       sourcecode .cs {
         color: #CC00A3;
       }
       sourcecode .c, sourcecode .ch, sourcecode .cd, sourcecode .cm, sourcecode .cpf, sourcecode .c1 {
         color: #FF0000;
       }
       sourcecode .kc {
         color: #C34E00;
       }
       sourcecode .kd {
         color: #0000FF;
       }
       sourcecode .kr {
         color: #007575;
       }
       sourcecode .k, sourcecode .kn, sourcecode .kp, sourcecode .kt, sourcecode .kv {
         color: #0000FF;
       }
       sourcecode .s, sourcecode .sb, sourcecode .sc, sourcecode .ld, sourcecode .sd, sourcecode .s2, sourcecode .se, sourcecode .sh, sourcecode .si, sourcecode .sx, sourcecode .sr, sourcecode .s1, sourcecode .ss {
         color: #009C00;
       }
       sourcecode .sa {
         color: #0000FF;
       }
       sourcecode .nb, sourcecode .bp {
         color: #C34E00;
       }
       sourcecode .nt {
         color: #0000FF;
       }
       /* Rouge 5 lexer token classes beyond the original Rouge 4-era set.
          Grouped as in the reference theme at https://rouge.jneen.ca/css/theme.css;
          colors reuse the palette above. Only color, font-style, font-weight and
          background-color are used, as those are the properties the PDF stylesheet
          maps to XSL-FO (metanorma#base.standard.xsl, mode="css" allow-list). */
       sourcecode .err {
         color: #FEFEEC;
         background-color: #CC0000;
       }
       sourcecode .esc {
         color: #009C00;
       }
       sourcecode .m, sourcecode .mb, sourcecode .mf, sourcecode .mh, sourcecode .mi, sourcecode .il, sourcecode .mo, sourcecode .mx, sourcecode .l {
         color: #C34E00;
       }
       sourcecode .dl {
         color: #009C00;
       }
       sourcecode .n, sourcecode .na, sourcecode .nc, sourcecode .nd, sourcecode .ne, sourcecode .nf, sourcecode .fm, sourcecode .ni, sourcecode .nl, sourcecode .nn, sourcecode .no, sourcecode .nx, sourcecode .py, sourcecode .nv, sourcecode .vc, sourcecode .vg, sourcecode .vi, sourcecode .vm {
         color: #007575;
       }
       sourcecode .o, sourcecode .ow {
         font-weight: bold;
       }
       sourcecode .p, sourcecode .pi, sourcecode .g, sourcecode .x {
         color: #444444;
       }
       sourcecode .ge {
         font-style: italic;
       }
       sourcecode .ges {
         font-weight: bold;
         font-style: italic;
       }
       sourcecode .gs {
         font-weight: bold;
       }
       sourcecode .gh, sourcecode .gu, sourcecode .gp {
         font-weight: bold;
         color: #C34E00;
       }
       sourcecode .gd {
         color: #FF0000;
       }
       sourcecode .gi {
         color: #009C00;
       }
       sourcecode .gl, sourcecode .go, sourcecode .gt {
         color: #808080;
       }
       sourcecode .gr {
         font-weight: bold;
         font-style: italic;
         color: #FF0000;
       }


       .green { background-color: green }</source-highlighter-css>
         </metanorma-extension>
    OUTPUT
    xml = Nokogiri::XML(IsoDoc::PresentationXMLConvert
      .new({ sourcehighlighter: true }
      .merge(presxml_options))
      .convert("test", input, true))
      .at("//xmlns:metanorma-extension")
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to output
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
    presxml = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
      <bibdata/>
      <preface>    <clause type="toc" id="_" displayorder="1">
      <fmt-title id="_" depth="1">Table of contents</fmt-title>
      </clause>
      <foreword id="_" displayorder="2">
               <title id="_">Foreword</title>
         <fmt-title id="_" depth="1">
               <semx element="title" source="_">Foreword</semx>
         </fmt-title>
                  <sourcecode id="samplecode" lang="xml" autonum="1"><name id="_">XML code</name><fmt-name id="_">
               <span class="fmt-caption-label">
                  <span class="fmt-element-name">Figure</span>
                  <semx element="autonum" source="samplecode">1</semx>
                  </span>
                  <span class="fmt-caption-delim">\u00a0— </span>
                  <semx element="name" source="_">XML code</semx>
            </fmt-name><fmt-xref-label>
               <span class="fmt-element-name">Figure</span>
               <semx element="autonum" source="samplecode">1</semx>
            </fmt-xref-label><body>&lt;xml&gt;A&lt;b&gt;C&lt;/b&gt;&lt;/xml&gt;</body><fmt-sourcecode id="_" lang="xml" autonum="1"><span class="nt">&lt;xml&gt;</span>A<span class="nt">&lt;b&gt;</span>C<span class="nt">&lt;/b&gt;&lt;/xml&gt;</span></fmt-sourcecode></sourcecode>
                     <sourcecode id="samplecode1" lang="xml" linenums="true" autonum="2">
            <name id="_">XML code</name>
            <fmt-name id="_">
               <span class="fmt-caption-label">
                  <span class="fmt-element-name">Figure</span>
                  <semx element="autonum" source="samplecode1">2</semx>
                  </span>
                  <span class="fmt-caption-delim">\u00a0— </span>
                  <semx element="name" source="_">XML code</semx>
            </fmt-name>
            <fmt-xref-label>
               <span class="fmt-element-name">Figure</span>
               <semx element="autonum" source="samplecode1">2</semx>
            </fmt-xref-label><body>&lt;xml&gt;A&lt;b&gt;C&lt;/b&gt;&lt;/xml&gt;</body>
               <fmt-sourcecode id="_" lang="xml" linenums="true" autonum="2"><table class="rouge-line-table">
                                <tbody>
                   <tr id="samplecode1_line-1" class="lineno">
                     <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                       <pre>1</pre>
                     </td>
                     <td class="rouge-code">
                       <sourcecode><span class="nt">&lt;xml&gt;</span>A<span class="nt">&lt;b&gt;</span>C<span class="nt">&lt;/b&gt;&lt;/xml&gt;</span></sourcecode>
                     </td>
                   </tr>
                 </tbody>
               </table></fmt-sourcecode>
             </sourcecode>
           </foreword>
         </preface>
       </iso-standard>
    INPUT
    output = <<~OUTPUT
      #{HTML_HDR}
                  <br/>
                               <div id="_">
               <h1 class="ForewordTitle">Foreword</h1>
               <figure id="samplecode" class="sourcecode" spellcheck="false" translation="no">
                <pre><span class="nt">&lt;xml&gt;</span>A<span class="nt">&lt;b&gt;</span>C<span class="nt">&lt;/b&gt;&lt;/xml&gt;</span></pre>
                <figcaption class="SourceTitle">Figure 1\u00a0— XML code</figcaption>
               </figure>
               <figure id="samplecode1" class="sourcecode" spellcheck="false" translation="no">
                <table class="rouge-line-table">
                  <tbody>
                    <tr>
                      <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;" class="rouge-gutter gl">
                        <pre>1</pre>
                      </td>
                      <td style="" class="rouge-code">
                        <pre class="sourcecode"  spellcheck="false" translation="no"><span class="nt">&lt;xml&gt;</span>A<span class="nt">&lt;b&gt;</span>C<span class="nt">&lt;/b&gt;&lt;/xml&gt;</span></pre>
                      </td>
                    </tr>
                  </tbody>
                </table>
               <figcaption class="SourceTitle">Figure 2\u00a0— XML code</figcaption>
               </figure>
             </div>
           </div>
         </body>
       </html>
    OUTPUT
    pres_output = IsoDoc::PresentationXMLConvert
      .new({ sourcehighlighter: true }
      .merge(presxml_options))
      .convert("test", input, true)
    expect(strip_guid(pres_output)
     .sub(%r{<metanorma-extension>.*</metanorma-extension>}m, "")
     .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
    expect(strip_guid(IsoDoc::HtmlConvert.new({})
      .convert("test", pres_output, true)))
      .to be_html5_equivalent_to output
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
    presxml = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <bibdata/>
      #{'   '}
      #{'   '}
         <preface>
            <clause type="toc" id="_" displayorder="1">
               <fmt-title id="_" depth="1">Table of contents</fmt-title>
            </clause>
            <foreword id="_" displayorder="2">
               <title id="_">Foreword</title>
               <fmt-title id="_" depth="1">
                  <semx element="title" source="_">Foreword</semx>
               </fmt-title>
               <sourcecode id="_" autonum="1">
                  <fmt-name id="_">
                     <span class="fmt-caption-label">
                        <span class="fmt-element-name">Figure</span>
                        <semx element="autonum" source="_">1</semx>
                     </span>
                  </fmt-name>
                  <fmt-xref-label>
                     <span class="fmt-element-name">Figure</span>
                     <semx element="autonum" source="_">1</semx>
                  </fmt-xref-label><body>puts "Hello, world." <callout target="A">1</callout>
                  <callout target="B">2</callout>
         %w{a b c}.each do |x|
           puts x <callout target="C">3</callout>
         end</body><callout-annotation original-id="A" id="_">
                     <p original-id="_">
                        This is
                        <em>one</em>
                        callout
                     </p>
                  </callout-annotation>
                  <callout-annotation original-id="B" id="_">
                     <p original-id="_">This is another callout</p>
                  </callout-annotation>
                  <callout-annotation original-id="C" id="_">
                     <p original-id="_">This is yet another callout</p>
                  </callout-annotation>
                  <fmt-sourcecode id="_" autonum="1">
                        puts "Hello, world."
                        <span class="c">
                           <callout target="A">1</callout>
                        </span>
                        <span class="c">
                           <callout target="B">2</callout>
                        </span>
                        %w{a b c}.each do |x|
           puts x <span class="c">
                           <callout target="C">3</callout>
                        </span>
                        end
                        <dl>
                           <name id="_">Key</name>
                           <fmt-name id="_">
                              <semx element="name" source="_">Key</semx>
                           </fmt-name>
                           <dt id="A">
                              <span class="c">1</span>
                           </dt>
                           <dd>
                              <semx element="callout-annotation" source="_">
                                 <p original-id="_">
                                    This is
                                    <em>one</em>
                                    callout
                                 </p>
                              </semx>
                           </dd>
                           <dt id="B">
                              <span class="c">2</span>
                           </dt>
                           <dd>
                              <semx element="callout-annotation" source="_">
                                 <p original-id="_">This is another callout</p>
                              </semx>
                           </dd>
                           <dt id="C">
                              <span class="c">3</span>
                           </dt>
                           <dd>
                              <semx element="callout-annotation" source="_">
                                 <p original-id="_">This is yet another callout</p>
                              </semx>
                           </dd>
                        </dl>
                  </fmt-sourcecode>
               </sourcecode>
            </foreword>
         </preface>
      </iso-standard>
    INPUT
    html = <<~OUTPUT
      #{HTML_HDR}
          <br/>
          <div id="_">
            <h1 class="ForewordTitle">Foreword</h1>
            <figure id="_" class="sourcecode" spellcheck="false" translation="no">
            <pre>puts "Hello, world." <span class="c"> &lt;1&gt;</span> <span class="c"> &lt;2&gt;</span> <br/>   %w{a b c}.each do |x|<br/>     puts x <span class="c"> &lt;3&gt;</span> <br/>   end</pre>
                       <div class="annotation">
                       <div class="figdl">
          <p class="ListTitle">Key</p>
          <dl>
            <dt id="A">
              <span class="c">1</span>
            </dt>
            <dd>
              <p>This is <i>one</i> callout</p>
            </dd>
            <dt id="B">
              <span class="c">2</span>
            </dt>
            <dd>
              <p>This is another callout</p>
            </dd>
            <dt id="C">
              <span class="c">3</span>
            </dt>
            <dd>
              <p>This is yet another callout</p>
            </dd>
          </dl>
          </div>
        </div>
               <figcaption class="SourceTitle">Figure 1</figcaption>
               </figure>
             </div>
           </div>
         </body>
       </html>
    OUTPUT
    doc = <<~OUTPUT
      #{WORD_HDR}
               <p class="page-break">
                 <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
               </p>
                <div id="_">
                   <h1 class="ForewordTitle">Foreword</h1>
                   <p id="_" class="Sourcecode">
                      puts "Hello, world."
                      <span class="c"> &lt;1&gt;</span>
                      <span class="c"> &lt;2&gt;</span>
                      <br/>
                      \u00a0\u00a0 %w{a b c}.each do |x|
                      <br/>
                      \u00a0\u00a0\u00a0\u00a0 puts x
                      <span class="c"> &lt;3&gt;</span>
                      <br/>
                      \u00a0\u00a0 end
                   </p>
                   <div class="annotation">
                      <div align="left">
                         <p class="ListTitle">Key</p>
                         <table class="dl">
                            <tr>
                               <td valign="top" align="left">
                                  <p align="left" style="margin-left:0pt;text-align:left;">
                                     <span class="c">1</span>
                                  </p>
                               </td>
                               <td valign="top">
                                  <p>
                                     This is
                                     <i>one</i>
                                     callout
                                  </p>
                               </td>
                            </tr>
                            <tr>
                               <td valign="top" align="left">
                                  <p align="left" style="margin-left:0pt;text-align:left;">
                                     <span class="c">2</span>
                                  </p>
                               </td>
                               <td valign="top">
                                  <p>This is another callout</p>
                               </td>
                            </tr>
                            <tr>
                               <td valign="top" align="left">
                                  <p align="left" style="margin-left:0pt;text-align:left;">
                                     <span class="c">3</span>
                                  </p>
                               </td>
                               <td valign="top">
                                  <p>This is yet another callout</p>
                               </td>
                            </tr>
                            <tr>
                               <td colspan="2"/>
                            </tr>
                         </table>
                      </div>
                   </div>
                   <p class="SourceTitle" style="text-align:center;">Figure 1</p>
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
    pres_output = IsoDoc::PresentationXMLConvert
      .new({ sourcehighlighter: true }
      .merge(presxml_options))
      .convert("test", input, true)
    expect(strip_guid(pres_output)
     .sub(%r{<metanorma-extension>.*</metanorma-extension>}m, "")
     .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
    expect(strip_guid(IsoDoc::HtmlConvert.new({})
      .convert("test", pres_output, true)))
      .to be_html5_equivalent_to html
    expect(strip_guid(IsoDoc::WordConvert.new({})
      .convert("test", pres_output, true)))
      .to be_html4_equivalent_to doc
  end

  it "processes sourcecode with annotations and line numbering" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
          <bibdata/>
      <preface><foreword>
      <sourcecode id="_" linenums="true"><body>puts "Hello, world." <callout target="A">1</callout> <callout target="B">2</callout>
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
    presxml = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <bibdata/>
      #{'   '}
      #{'   '}
         <preface>
            <clause type="toc" id="_" displayorder="1">
               <fmt-title depth="1" id="_">Table of contents</fmt-title>
            </clause>
            <foreword id="_" displayorder="2">
               <title id="_">Foreword</title>
               <fmt-title depth="1" id="_">
                  <semx element="title" source="_">Foreword</semx>
               </fmt-title>
               <sourcecode id="_" linenums="true" autonum="1">
                  <fmt-name id="_">
                     <span class="fmt-caption-label">
                        <span class="fmt-element-name">Figure</span>
                        <semx element="autonum" source="_">1</semx>
                     </span>
                  </fmt-name>
                  <fmt-xref-label>
                     <span class="fmt-element-name">Figure</span>
                     <semx element="autonum" source="_">1</semx>
                  </fmt-xref-label>
                  <body>puts "Hello, world." <callout target="A">1</callout>
                     <callout target="B">2</callout>
         %w{a b c}.each do |x|
           puts x <callout target="C">3</callout>
         end</body>
                  <callout-annotation original-id="A" id="_">
                     <p original-id="_">
                        This is
                        <em>one</em>
                        callout
                     </p>
                  </callout-annotation>
                  <callout-annotation original-id="B" id="_">
                     <p original-id="_">This is another callout</p>
                  </callout-annotation>
                  <callout-annotation original-id="C" id="_">
                     <p original-id="_">This is yet another callout</p>
                  </callout-annotation>
                  <fmt-sourcecode linenums="true" autonum="1" id="_">
                     <table class="rouge-line-table">
                        <tbody>
                           <tr id="__line-1" class="lineno">
                              <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                                 <pre>1</pre>
                              </td>
                              <td class="rouge-code">
                                 <sourcecode>
                                    puts "Hello, world."
                                    <span class="c">
                                       <callout target="A">1</callout>
                                    </span>
                                    <span class="c">
                                       <callout target="B">2</callout>
                                    </span>
                                 </sourcecode>
                              </td>
                           </tr>
                           <tr id="__line-2" class="lineno">
                              <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                                 <pre>2</pre>
                              </td>
                              <td class="rouge-code">
                                 <sourcecode>   %w{a b c}.each do |x|</sourcecode>
                              </td>
                           </tr>
                           <tr id="__line-3" class="lineno">
                              <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                                 <pre>3</pre>
                              </td>
                              <td class="rouge-code">
                                 <sourcecode>
                                    puts x
                                    <span class="c">
                                       <callout target="C">3</callout>
                                    </span>
                                 </sourcecode>
                              </td>
                           </tr>
                           <tr id="__line-4" class="lineno">
                              <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                                 <pre>4</pre>
                              </td>
                              <td class="rouge-code">
                                 <sourcecode>   end</sourcecode>
                              </td>
                           </tr>
                        </tbody>
                     </table>
                     <dl>
                        <name id="_">Key</name>
                        <fmt-name id="_">
                           <semx element="name" source="_">Key</semx>
                        </fmt-name>
                        <dt id="A">
                           <span class="c">1</span>
                        </dt>
                        <dd>
                           <semx element="callout-annotation" source="_">
                              <p original-id="_">
                                 This is
                                 <em>one</em>
                                 callout
                              </p>
                           </semx>
                        </dd>
                        <dt id="B">
                           <span class="c">2</span>
                        </dt>
                        <dd>
                           <semx element="callout-annotation" source="_">
                              <p original-id="_">This is another callout</p>
                           </semx>
                        </dd>
                        <dt id="C">
                           <span class="c">3</span>
                        </dt>
                        <dd>
                           <semx element="callout-annotation" source="_">
                              <p original-id="_">This is yet another callout</p>
                           </semx>
                        </dd>
                     </dl>
                  </fmt-sourcecode>
               </sourcecode>
            </foreword>
         </preface>
      </iso-standard>
    INPUT
    html = <<~OUTPUT
      #{HTML_HDR}
                   <br/>
                <div id="_">
                   <h1 class="ForewordTitle">Foreword</h1>
                   <figure id="_" class="sourcecode" spellcheck="false" translation="no">
                      <table class="rouge-line-table">
                         <tbody>
                            <tr>
                               <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;" class="rouge-gutter gl">
                                  <pre>1</pre>
                               </td>
                               <td style="" class="rouge-code">
                                  <pre class="sourcecode" spellcheck="false"
                           translation="no">puts "Hello, world." <span class="c"> &lt;1&gt;</span>  <span class="c"> &lt;2&gt;</span> </pre>
                               </td>
                            </tr>
                            <tr>
                               <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;" class="rouge-gutter gl">
                                  <pre>2</pre>
                               </td>
                               <td style="" class="rouge-code">
                                  <pre class="sourcecode" spellcheck="false"
                           translation="no">\u00a0\u00a0 %w{a b c}.each do |x|</pre>
                               </td>
                            </tr>
                            <tr>
                               <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;" class="rouge-gutter gl">
                                  <pre>3</pre>
                               </td>
                               <td style="" class="rouge-code">
                                  <pre class="sourcecode" spellcheck="false"
                           translation="no">\u00a0\u00a0\u00a0\u00a0 puts x <span class="c"> &lt;3&gt;</span> </pre>
                               </td>
                            </tr>
                            <tr>
                               <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;" class="rouge-gutter gl">
                                  <pre>4</pre>
                               </td>
                               <td style="" class="rouge-code">
                                  <pre class="sourcecode" spellcheck="false"
                           translation="no">\u00a0\u00a0 end</pre>
                               </td>
                            </tr>
                         </tbody>
                      </table>
                   <div class="annotation">
                      <div class="figdl">
                         <p class="ListTitle">Key</p>
                         <dl>
                            <dt id="A">
                               <span class="c">1</span>
                            </dt>
                            <dd>
                               <p>
                                  This is
                                  <i>one</i>
                                  callout
                               </p>
                            </dd>
                            <dt id="B">
                               <span class="c">2</span>
                            </dt>
                            <dd>
                               <p>This is another callout</p>
                            </dd>
                            <dt id="C">
                               <span class="c">3</span>
                            </dt>
                            <dd>
                               <p>This is yet another callout</p>
                            </dd>
                         </dl>
                      </div>
                   </div>
                   <figcaption class="SourceTitle">Figure 1</figcaption>
                </figure>
             </div>
          </body>
       </html>
    OUTPUT
    doc = <<~OUTPUT
      #{WORD_HDR}
      <p class="page-break">
        <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
      </p>
                <div id="_">
                   <h1 class="ForewordTitle">Foreword</h1>
                   <p id="_" class="Sourcecode">
                      <div align="center" class="table_container">
                         <table class="rouge-line-table" style="mso-table-anchor-horizontal:column;mso-table-overlap:never;">
                            <tbody>
                               <tr>
                                  <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;page-break-after:avoid;" class="rouge-gutter gl">
                                     <pre>1</pre>
                                  </td>
                                  <td style="page-break-after:avoid;" class="rouge-code">
                                     <p class="Sourcecode">
                                        puts "Hello, world."
                                        <span class="c"> &lt;1&gt;</span>
                                        \u00a0
                                        <span class="c"> &lt;2&gt;</span>
                                     </p>
                                  </td>
                               </tr>
                               <tr>
                                  <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;page-break-after:avoid;" class="rouge-gutter gl">
                                     <pre>2</pre>
                                  </td>
                                  <td style="page-break-after:avoid;" class="rouge-code">
                                     <p class="Sourcecode">\u00a0\u00a0 %w{a b c}.each do |x|</p>
                                  </td>
                               </tr>
                               <tr>
                                  <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;page-break-after:avoid;" class="rouge-gutter gl">
                                     <pre>3</pre>
                                  </td>
                                  <td style="page-break-after:avoid;" class="rouge-code">
                                     <p class="Sourcecode">
                                        \u00a0\u00a0\u00a0\u00a0 puts x
                                        <span class="c"> &lt;3&gt;</span>
                                     </p>
                                  </td>
                               </tr>
                               <tr>
                                  <td style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;;page-break-after:auto;" class="rouge-gutter gl">
                                     <pre>4</pre>
                                  </td>
                                  <td style="page-break-after:auto;" class="rouge-code">
                                     <p class="Sourcecode">\u00a0\u00a0 end</p>
                                  </td>
                               </tr>
                            </tbody>
                         </table>
                      </div>
                   </p>
                   <div class="annotation">
                      <div align="left">
                         <p class="ListTitle">Key</p>
                         <table class="dl">
                            <tr>
                               <td valign="top" align="left">
                                  <p align="left" style="margin-left:0pt;text-align:left;">
                                     <span class="c">1</span>
                                  </p>
                               </td>
                               <td valign="top">
                                  <p>
                                     This is
                                     <i>one</i>
                                     callout
                                  </p>
                               </td>
                            </tr>
                            <tr>
                               <td valign="top" align="left">
                                  <p align="left" style="margin-left:0pt;text-align:left;">
                                     <span class="c">2</span>
                                  </p>
                               </td>
                               <td valign="top">
                                  <p>This is another callout</p>
                               </td>
                            </tr>
                            <tr>
                               <td valign="top" align="left">
                                  <p align="left" style="margin-left:0pt;text-align:left;">
                                     <span class="c">3</span>
                                  </p>
                               </td>
                               <td valign="top">
                                  <p>This is yet another callout</p>
                               </td>
                            </tr>
                            <tr>
                               <td colspan="2"/>
                            </tr>
                         </table>
                      </div>
                   </div>
                   <p class="SourceTitle" style="text-align:center;">Figure 1</p>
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
    pres_output = IsoDoc::PresentationXMLConvert
      .new({ sourcehighlighter: true }
      .merge(presxml_options))
      .convert("test", input, true)
    expect(strip_guid(pres_output)
     .sub(%r{<metanorma-extension>.*</metanorma-extension>}m, "")
     .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
    expect(strip_guid(IsoDoc::HtmlConvert.new({})
      .convert("test", pres_output, true)))
      .to be_html5_equivalent_to html
    expect(strip_guid(IsoDoc::WordConvert.new({})
      .convert("test", pres_output, true)))
      .to be_html4_equivalent_to doc
  end

  it "processes sourcecode with xml formatting" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
          <bibdata/>
      <preface><foreword id="X">
      <sourcecode id="_" lang="ruby" linenums="true"><body>puts "Hello, world." <callout target="A">1</callout> <callout target="B">2</callout>
         %w{a b c}.each do |x|
           <strong>puts</strong> <xref target="X">x</xref> <callout target="C">3</callout>
         end</body><callout-annotation id="A">
           <p id="A1">This is <em>one</em> callout</p>
         </callout-annotation>
         </sourcecode>
      </foreword></preface>
      </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <bibdata/>
      #{'   '}
      #{'   '}
         <preface>
            <clause type="toc" id="_" displayorder="1">
               <fmt-title depth="1" id="_">Table of contents</fmt-title>
            </clause>
            <foreword id="X" displayorder="2">
               <title id="_">Foreword</title>
               <fmt-title depth="1" id="_">
                  <semx element="title" source="_">Foreword</semx>
               </fmt-title>
               <sourcecode id="_" lang="ruby" linenums="true" autonum="1">
                  <fmt-name id="_">
                     <span class="fmt-caption-label">
                        <span class="fmt-element-name">Figure</span>
                        <semx element="autonum" source="_">1</semx>
                     </span>
                  </fmt-name>
                  <fmt-xref-label>
                     <span class="fmt-element-name">Figure</span>
                     <semx element="autonum" source="_">1</semx>
                  </fmt-xref-label>
                  <body>puts "Hello, world." <callout target="A">1</callout>
                     <callout target="B">2</callout>
         %w{a b c}.each do |x|
           <strong>puts</strong>
                     <xref target="X" id="_">x</xref>
                     <semx element="xref" source="_">
                        <fmt-xref target="X">x</fmt-xref>
                     </semx>
                     <callout target="C">3</callout>
         end</body>
                  <callout-annotation original-id="A" id="_">
                     <p id="A1">
                        This is
                        <em>one</em>
                        callout
                     </p>
                  </callout-annotation>
                  <fmt-sourcecode lang="ruby" linenums="true" autonum="1" id="_">
                     <table class="rouge-line-table">
                        <tbody>
                           <tr id="__line-1" class="lineno">
                              <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                                 <pre>1</pre>
                              </td>
                              <td class="rouge-code">
                                 <sourcecode>
                                    <span class="nb">puts</span>
                                    <span class="s2">"Hello, world."</span>
                                    <span class="c">
                                       <callout target="A">1</callout>
                                    </span>
                                    <span class="c">
                                       <callout target="B">2</callout>
                                    </span>
                                 </sourcecode>
                              </td>
                           </tr>
                           <tr id="__line-2" class="lineno">
                              <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                                 <pre>2</pre>
                              </td>
                              <td class="rouge-code">
                                 <sourcecode>
                                    <span class="sx">%w{a b c}</span>
                                    <span class="p">.</span>
                                    <span class="nf">each</span>
                                    <span class="k">do</span>
                                    <span class="o">|</span>
                                    <span class="n">x</span>
                                    <span class="o">|</span>
                                 </sourcecode>
                              </td>
                           </tr>
                           <tr id="__line-3" class="lineno">
                              <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                                 <pre>3</pre>
                              </td>
                              <td class="rouge-code">
                                 <sourcecode>
                                    <strong>
                                       <span class="nb">puts</span>
                                    </strong>
                                    <xref target="X" id="_">
                                       <span class="n">x</span>
                                    </xref>
                                    <semx element="xref" source="_">
                                       <fmt-xref target="X">
                                          <span class="n">x</span>
                                       </fmt-xref>
                                    </semx>
                                    <span class="c">
                                       <callout target="C">3</callout>
                                    </span>
                                 </sourcecode>
                              </td>
                           </tr>
                           <tr id="__line-4" class="lineno">
                              <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                                 <pre>4</pre>
                              </td>
                              <td class="rouge-code">
                                 <sourcecode>
                                    <span class="k">end</span>
                                 </sourcecode>
                              </td>
                           </tr>
                           <tr id="__line-5" class="lineno">
                              <td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">
                                 <pre>5</pre>
                              </td>
                              <td class="rouge-code">
                                 <sourcecode/>
                              </td>
                           </tr>
                        </tbody>
                     </table>
                     <dl>
                        <name id="_">Key</name>
                        <fmt-name id="_">
                           <semx element="name" source="_">Key</semx>
                        </fmt-name>
                        <dt id="A">
                           <span class="c">1</span>
                        </dt>
                        <dd>
                           <semx element="callout-annotation" source="_">
                              <p original-id="A1">
                                 This is
                                 <em>one</em>
                                 callout
                              </p>
                           </semx>
                        </dd>
                     </dl>
                  </fmt-sourcecode>
               </sourcecode>
            </foreword>
         </preface>
      </iso-standard>
    OUTPUT
    expect(strip_guid(IsoDoc::PresentationXMLConvert
      .new({ sourcehighlighter: true }
      .merge(presxml_options))
      .convert("test", input, true))
      .sub(%r{<metanorma-extension>.*</metanorma-extension>}m, "")
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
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

    html = <<~OUTPUT
      #{HTML_HDR}
            <br/>
            <div id="fwd">
              <h1 class="ForewordTitle">Foreword</h1>
              <figure id="fig" class="pseudocode" style='page-break-after: avoid;page-break-inside: avoid;'>
                <p id="_">\u00a0\u00a0<b>A</b><br/>
                \u00a0\u00a0\u00a0\u00a0\u00a0\u00a0\u00a0\u00a0<span style="font-variant:small-caps;">B</span>
                </p>
                <p id="_">\u00a0\u00a0<i>C</i></p>
                <figcaption class="SourceTitle">Figure 1\u00a0&#x2014; Label</figcaption>
              </figure>
            </div>
          </div>
        </body>
      </html>
    OUTPUT

    #  FileUtils.rm_f "test.doc"
    pres_output = IsoDoc::PresentationXMLConvert
      .new({ sourcehighlighter: true }
      .merge(presxml_options))
      .convert("test", input, true)
    expect(strip_guid(pres_output)
      .sub(%r{<metanorma-extension>.*</metanorma-extension>}m, "")
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml
    expect(strip_guid(IsoDoc::HtmlConvert.new({})
      .convert("test", pres_output, true)))
      .to be_html5_equivalent_to html
    IsoDoc::WordConvert.new({}).convert("test", pres_output, false)
    expect(strip_guid(File.read("test.doc")
      .gsub(%r{^.*<h1 class="ForewordTitle">Foreword</h1>}m, "")
      .gsub(%r{</div>.*}m, "</div>")))
      .to be_html4_equivalent_to <<~OUTPUT
             <div class="pseudocode"  style='page-break-after: avoid;page-break-inside: avoid;'><a name="fig" id="fig"></a><p class="pseudocode"><a name="_" id="_"></a>\u00a0\u00a0<b>A</b><br/>
        \u00a0\u00a0\u00a0\u00a0\u00a0\u00a0\u00a0\u00a0<span style="font-variant:small-caps;">B</span></p>
        <p class="pseudocode" style="page-break-after:avoid;"><a name="_" id="_"></a>\u00a0\u00a0<i>C</i></p><p class="SourceTitle" style="text-align:center;">Figure 1\u00a0&#x2014; Label</p></div>
      OUTPUT
  end

  it "keeps multi-line embedded markup on one line under line numbering" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
      <preface><foreword id="F">
      <sourcecode id="A" linenums="true" lang="xml"><body>line one
      <em>
        <strong>
          marked up
        </strong>
      </em> tail
      line three
      </body></sourcecode>
      </foreword></preface>
      </iso-standard>
    INPUT
    pres_output = IsoDoc::PresentationXMLConvert
      .new({ sourcehighlighter: true }
      .merge(presxml_options))
      .convert("test", input, true)
    xml = Nokogiri::XML(pres_output)
    xml.remove_namespaces!
    expect(xml.xpath("//td//tr")).to be_empty
    expect(xml.at("//tr[td/sourcecode[.//strong]]")).not_to be_nil
    expect do
      IsoDoc::HtmlConvert.new({}).convert("test", pres_output, true)
    end.not_to raise_error
  end

  it "renders a bare tr outside table context without crashing" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
      <preface><clause type="toc" id="_" displayorder="1"><fmt-title id="_" depth="1">Contents</fmt-title></clause>
      <foreword id="F" displayorder="2"><fmt-title id="_">Foreword</fmt-title>
      <table id="T"><tbody><tr><td>cell
      <tr id="stray"><td>orphan row</td></tr>
      </td></tr></tbody></table>
      </foreword></preface>
      </iso-standard>
    INPUT
    expect do
      IsoDoc::HtmlConvert.new({}).convert("test", input, true)
    end.not_to raise_error
  end

  # Every token class the released Rouge can emit must map to a style rule in
  # rouge.css: the same stylesheet drives HTML (embedded as code_css) and the
  # PDF render (parsed by the XSL into fo:inline properties), so an uncovered
  # class renders unstyled in both (metanorma-pdfa#127).
  it "styles every token class the released Rouge lexers can emit" do
    css = File.read(
      File.join(File.dirname(__FILE__), "../../lib/isodoc/base_style/rouge.css"),
    )
    covered = css.scan(/\.([a-z][a-z0-9]*)\b/).flatten.uniq
    tokens = []
    seen = {}
    walk = lambda do |tok|
      next if seen[tok.qualname]

      seen[tok.qualname] = true
      tokens << tok.shortname.to_s
      tok.sub_tokens.each_value { |st| walk.call(st) }
    end
    Rouge::Token::Tokens.constants.map do |c|
      Rouge::Token::Tokens.const_get(c)
    end.uniq.each do |t|
      next unless t.is_a?(Class)

      walk.call(t)
    end
    missing = tokens.uniq.reject(&:empty?).sort - covered
    expect(missing).to be_empty
  end
end
