require "spec_helper"
require "nokogiri"

RSpec.describe IsoDoc do
  it "cleans up admonitions" do
    input = <<~INPUT
      <html>
      <body>
        <div class="Admonition">
          <title>Warning</title>
          <p>Text</p>
        </div>
      </body>
      </html>
    INPUT
    output = <<~OUTPUT
      <html>
      <body>
        <div class="Admonition">

          <p>Warning&#x2014;Text</p>
        </div>
      </body>
      </html>
    OUTPUT
    expect(IsoDoc::WordConvert.new({})
      .cleanup(Nokogiri::XML(input)).to_s).to be_xml_equivalent_to output
  end

  it "cleans up inline headers" do
    input = <<~INPUT
            <html xmlns:epub="http://www.idpf.org/2007/ops">
        <head>
          <title>test</title>
          <body lang="EN-US" link="blue" vlink="#954F72">
            <div class="WordSection1">
              <p>&#160;</p>
            </div>
            <br clear="all" class="section"/>
            <div class="WordSection2">
              <p>&#160;</p>
            </div>
            <br clear="all" class="section"/>
            <div class="WordSection3">
              <p class="zzSTDTitle1"/>
              <div id="M">
                <h1>4.<span style="mso-tab-count:1">&#160; </span>Clause 4</h1>
                <div id="N">
         <h2>4.1. Introduction</h2>
       </div>
                <div id="O">
         <span class="zzMoveToFollowing"><b>4.2. Clause 4.2 </b></span>
       </div>
                <div id="P">
         <span class="zzMoveToFollowing"><b>4.3. Clause 4.3 </b></span>
         <p>text</p>
       </div>
              </div>
            </div>
          </body>
        </head>
      </html>
    INPUT
    output = <<~OUTPUT
      <html xmlns:epub="http://www.idpf.org/2007/ops">
        <head>
          <title>test</title>
          <body lang="EN-US" link="blue" vlink="#954F72">
            <div class="WordSection1">
              <p>&#xA0;</p>
            </div>
            <br clear="all" class="section"/>
            <div class="WordSection2">
              <p>&#xA0;</p>
            </div>
            <br clear="all" class="section"/>
            <div class="WordSection3">
              <p class="zzSTDTitle1"/>
              <div id="M">
                <h1>4.<span style="mso-tab-count:1">&#xA0; </span>Clause 4</h1>
                <div id="N">
         <h2>4.1. Introduction</h2>
       </div>
                <div id="O">
         <p><b>4.2. Clause 4.2 </b></p>
       </div>
        <div id="P">

         <p><span><b>4.3. Clause 4.3 </b></span>text</p>
       </div>
              </div>
            </div>
          </body>
        </head>
      </html>
    OUTPUT
    expect(IsoDoc::WordConvert.new({})
      .cleanup(Nokogiri::XML(input)).to_s).to be_xml_equivalent_to output
  end

  it "cleans up footnotes (Word)" do
    input = <<~INPUT
      <html xmlns:epub="http://www.idpf.org/2007/ops" lang="en">
          <head/>
            <body lang="EN-US" link="blue" vlink="#954F72">
              <div class="WordSection1">
                <p>&#160;</p>
              </div>
              <p><br clear="all" class="section"/></p>
              <div class="WordSection2">
                <p><br clear="all" style="mso-special-character:line-break;page-break-before:always"/></p>
                <div>
                  <h1 class="ForewordTitle">Foreword</h1>
                  <p>A.<a href="#ftn1" epub:type="footnote"><sup>1</sup></a></p>
                  <p>B.<a href="#ftn2" epub:type="footnote"><sup>2</sup></a></p>
                  <p>C.<a href="#ftn3" epub:type="footnote"><sup>3</sup></a></p>
                </div>
                <p>&#160;</p>
              </div>
              <p><br clear="all" class="section"/></p>
              <div class="WordSection3">
                <p class="zzSTDTitle1"/>
                <aside id="ftn1">
          <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Formerly denoted as 15 % (m/m).</p>
        </aside>
                <aside id="ftn2">
          <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Formerly denoted as 15 % (m/m).</p>
        </aside>
                <aside id="ftn3">
          <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Hello! denoted as 15 % (m/m).</p>
        </aside>
              </div>
            </body>
        </html>
    INPUT
    output = <<~OUTPUT
      <?xml version="1.0"?>
          <html xmlns:epub="http://www.idpf.org/2007/ops" lang="en">
              <head/>
                <body lang="EN-US" link="blue" vlink="#954F72">
                  <div class="WordSection1">
                    <p>&#xA0;</p>
                  </div>
                  <p><br clear="all" class="section"/></p>
                  <div class="WordSection2">
                    <p><br clear="all" style="mso-special-character:line-break;page-break-before:always"/></p>
                    <div>
                      <h1 class="ForewordTitle">Foreword</h1>
                      <p>A.<a href="#ftn1" epub:type="footnote"><sup>1</sup></a></p>
                      <p>B.<a href="#ftn2" epub:type="footnote"><sup>2</sup></a></p>
                      <p>C.<a href="#ftn3" epub:type="footnote"><sup>3</sup></a></p>
                    </div>
                    <p>&#xA0;</p>
                  </div>
                  <p><br clear="all" class="section"/></p>
                  <div class="WordSection3">
                    <p class="zzSTDTitle1"/>
                    <aside id="ftn1">
              <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Formerly denoted as 15 % (m/m).</p>
            </aside>
                    <aside id="ftn2">
              <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Formerly denoted as 15 % (m/m).</p>
            </aside>
                    <aside id="ftn3">
              <p id="_1e228e29-baef-4f38-b048-b05a051747e4">Hello! denoted as 15 % (m/m).</p>
            </aside>
                  </div>
                </body>
            </html>
    OUTPUT
    expect(IsoDoc::WordConvert.new({})
      .cleanup(Nokogiri::XML(input)).to_s).to be_xml_equivalent_to output
  end
end
