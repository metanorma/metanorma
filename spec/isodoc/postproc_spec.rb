# frozen_string_literal: true

require "spec_helper"
require "fileutils"

options = { wordstylesheet: "spec/isodoc/assets/word.css",
            htmlstylesheet: "spec/isodoc/assets/html.scss" }

RSpec.describe IsoDoc do

  it "ignores Liquid markup in the document body" do
    FileUtils.rm_f "test.doc"
    FileUtils.rm_f "test.html"
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
              <bibdata>
              <fmt-title language="en">test</fmt-title>
              </bibdata>
          <preface><foreword displayorder="1"><fmt-title id="_">Foreword</fmt-title>
          <note>
        <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83f">{% elif %}These results are based on a study carried out on three different types of kernel.</p>
      </note>
          </foreword></preface>
          </iso-standard>
    INPUT
    IsoDoc::WordConvert.new({ wordstylesheet: "spec/isodoc/assets/word.css" })
      .convert("test", input, false)

    expect(File.exist?("test.doc")).to be true
  end

  it "generates Word output docs with null configuration" do
    FileUtils.rm_f "test.doc"
    FileUtils.rm_f "test.html"
    IsoDoc::WordConvert.new(
      { wordstylesheet: "spec/isodoc/assets/word.css",
        htmlstylesheet: "spec/isodoc/assets/html.scss" },
    ).convert("test", <<~INPUT, false)
              <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface><foreword displayorder="1"><fmt-title id="_">Foreword</fmt-title>
          <note>
        <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83f">These results are based on a study carried out on three different types of kernel.</p>
      </note>
          </foreword></preface>
          </iso-standard>
    INPUT
    expect(File.exist?("test.doc")).to be true
    word = File.read("test.doc")
    expect(word).to match(/one empty stylesheet/)
    expect(word).to match(/div\.table_container/)
    expect(word).not_to match(/word-override/)
  end

  it "generates Word output docs with null configuration from file" do
    FileUtils.rm_f "spec/isodoc/assets/iso.doc"
    IsoDoc::WordConvert.new(
      { wordstylesheet: "word.css",
        htmlstylesheet: "html.scss" },
    ).convert("spec/isodoc/assets/iso.xml", nil, false)
    expect(File.exist?("spec/isodoc/assets/iso.doc")).to be true
    word = File.read("spec/isodoc/assets/iso.doc")
    expect(word).to match(/one empty stylesheet/)
  end

  it "generates Word output docs with complete configuration" do
    FileUtils.rm_f "test.doc"
    FileUtils.rm_f "test.html"
    IsoDoc::WordConvert.new(
      { bodyfont: "Zapf",
        monospacefont: "Consolas",
        headerfont: "Comic Sans",
        normalfontsize: "30pt",
        monospacefontsize: "29pt",
        smallerfontsize: "28pt",
        footnotefontsize: "27pt",
        wordstylesheet: "spec/isodoc/assets/html.scss",
        wordstylesheet_override: "spec/assets/word_override.css",
        standardstylesheet: "spec/assets/std.css",
        header: "spec/assets/header.html",
        wordcoverpage: "spec/assets/wordcover.html",
        wordintropage: "spec/assets/wordintro.html",
        i18nyaml: "spec/isodoc/assets/i18n.yaml",
        ulstyle: "l1",
        olstyle: "l2" },
    ).convert("test", <<~INPUT, false)
              <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface><foreword displayorder="1"><fmt-title id="_">Foreword</fmt-title>
          <note>
        <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83f">These results are based on a study carried out on three different types of kernel.</p>
      </note>
          </foreword></preface>
          </iso-standard>
    INPUT
    word = File.read("test.doc")
    expect(word).to match(/another empty stylesheet/)
    expect(word).to match(/p \{[^}]*?font-family: "Zapf"/m)
    expect(word).to match(/code \{[^}]*?font-family: \"Consolas\"/m)
    expect(word).to match(/h1 \{[^}]*?font-family: \"Comic Sans\"/m)
    expect(word).to match(/p \{[^}]*?font-size: 30pt/m)
    expect(word).to match(/code \{[^}]*?font-size: 29pt/m)
    expect(word).to match(/p\.note \{[^}]*?font-size: 28pt/m)
    expect(word).to match(/aside \{[^}]*?font-size: 27pt/m)
    expect(word).to match(/a third empty stylesheet/)
    expect(word)
      .to match(/Content-Disposition: inline; filename="filelist.xml"/)
    expect(word).to match(/an empty word cover page/)
    expect(word).to match(/an empty word intro page/)
    expect(word).to match(%r{word-override})
  end

  it "generates Word output docs with default fonts" do
    FileUtils.rm_f "test.doc"
    FileUtils.rm_f "test.html"
    IsoDoc::WordConvert.new(
      { wordstylesheet: "spec/isodoc/assets/html.scss",
        standardstylesheet: "spec/assets/std.css",
        header: "spec/assets/header.html",
        wordcoverpage: "spec/assets/wordcover.html",
        wordintropage: "spec/assets/wordintro.html",
        i18nyaml: "spec/isodoc/assets/i18n.yaml",
        ulstyle: "l1",
        olstyle: "l2" },
    ).convert("test", <<~INPUT, false)
              <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface><foreword displayorder="1"><fmt-title id="_">Foreword</fmt-title>
          <note>
        <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83f">These results are based on a study carried out on three different types of kernel.</p>
      </note>
          </foreword></preface>
          </iso-standard>
    INPUT
    word = File.read("test.doc")
    expect(word).to match(/another empty stylesheet/)
    expect(word).to match(/p \{[^}]*?font-family: \"Arial\"/m)
    expect(word).to match(/code \{[^}]*?font-family: \"Courier New\"/m)
    expect(word).to match(/h1 \{[^}]*?font-family: \"Arial\"/m)
    expect(word).to match(/p \{[^}]*?font-size: 12pt/m)
    expect(word).to match(/code \{[^}]*?font-size: 11pt/m)
    expect(word).to match(/p\.note \{[^}]*?font-size: 10pt/m)
    expect(word).to match(/aside \{[^}]*?font-size: 9pt/m)
    expect(word).to match(/a third empty stylesheet/)
    # expect(word).to match(/<title>test<\/title>/)
    expect(word)
      .to match(/Content-Disposition: inline; filename="filelist.xml"/)
    expect(word).to match(/an empty word cover page/)
    expect(word).to match(/an empty word intro page/)
  end

  describe "mathvariant to plain" do
    context "when `mathvariant` attr equal to `script`" do
    end

    context "when complex `mathvariant` combinations" do
    end
  end

  it "does not lose HTML escapes in postprocessing" do
    FileUtils.rm_f "test.doc"
    FileUtils.rm_f "test.html"
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface><foreword displayorder="1"><fmt-title id="_">Foreword</fmt-title>
          <sourcecode id="samplecode">
          <fmt-name id="_">XML code</fmt-name><fmt-sourcecode id="_">
        &lt;xml&gt; &amp;
      </fmt-sourcecode></sourcecode>
          </foreword></preface>
          </iso-standard>
    INPUT

    FileUtils.rm_f "test.doc"
    IsoDoc::WordConvert.new(options).convert("test", input, false)
    word = File.read("test.doc")
      .sub(/^.*<div class="WordSection2">/m, '<div class="WordSection2">')
      .sub(%r{<p class="MsoNormal">\s*<br clear="all" class="section"/>\s*</p>\s*<div class="WordSection3">.*$}m, "")
    expect(strip_guid(word))
      .to be_xml_equivalent_to <<~OUTPUT
        <div class="WordSection2">
            <p class="MsoNormal">
               <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
            </p>
            <div>
               <h1 class="ForewordTitle">Foreword</h1>
               <p class="Sourcecode" style="page-break-after:avoid;">
                  <a name="samplecode" id="samplecode"/>
                  <br/>
                  \u00a0 &lt;xml&gt; &amp;
                  <br/>
               </p>
               <p class="SourceTitle" style="text-align:center;">XML code</p>
            </div>
            <p class="MsoNormal">\u00a0</p>
         </div>
      OUTPUT
  end

  it "cleans up boilerplate" do
    input = <<~INPUT
      <html>
      <head/>
      <body>
      <div class="main-section">
      <div id="boilerplate-copyright"> <h1>Copyright</h1> </div>
      <div id="boilerplate-license"> <h1>License</h1> </div>
      <div id="boilerplate-legal"> <h1>Legal</h1> </div>
      <div id="boilerplate-feedback"> <h1>Feedback</h1> </div>
      <hr/>
      <div id="boilerplate-feedback-destination"/>
      <div id="boilerplate-legal-destination"/>
      <div id="boilerplate-license-destination"/>
      <div id="boilerplate-copyright-destination"/>
      </div>
      </body>
      </html>
    INPUT
    doc = <<~OUTPUT
      <body>
        <div class='main-section'>
          <hr/>
          <div id='boilerplate-feedback'>
            <p class='TitlePageSubhead'>Feedback</p>
          </div>
          <div id='boilerplate-legal'>
            <p class='TitlePageSubhead'>Legal</p>
          </div>
          <div id='boilerplate-license'>
            <p class='TitlePageSubhead'>License</p>
          </div>
          <div id='boilerplate-copyright'>
            <p class='TitlePageSubhead'>Copyright</p>
          </div>
        </div>
      </body>
    OUTPUT
    expect(IsoDoc::WordConvert
      .new(wordstylesheet: "spec/isodoc/assets/word.css",
           htmlstylesheet: "spec/isodoc/assets/html.scss", filename: "test")
       .word_cleanup(Nokogiri::XML(input)).to_xhtml
       .sub(/^.*<body/m, "<body").sub(%r{</body>.*$}m, "</body>"))
      .to be_html4_equivalent_to doc
  end

  it "cleans up coverpage note" do
    input = <<~INPUT
      <html>
      <head/>
      <body>
      <div class="main-section">
                      <div id='FB' class='Note' coverpage='true'>
                 <p><span class='note_label'>NOTE</span>XYZ</p>
               </div>
               <div id='FC' class='Admonition' coverpage='true'>
                 <p class='AdmonitionTitle' style='text-align:center;'>WARNING</p>
                 <p>XYZ</p>
               </div>
      <hr/>
      <div id="coverpage-note-destination"/>
      </div>
      </body>
      </html>
    INPUT
    doc = <<~OUTPUT
      <body>
        <div class='main-section'>
          <hr/>
          <div id='coverpage-note-destination'>
            <div id='FB' class='Note'>
              <p>
                <span class='note_label'>NOTE</span>
                XYZ
              </p>
            </div>
            <div id='FC' class='Admonition'>
              <p class='AdmonitionTitle' style='text-align:center;'>WARNING</p>
              <p>XYZ</p>
            </div>
          </div>
        </div>
      </body>
    OUTPUT
    expect(IsoDoc::WordConvert
      .new(wordstylesheet: "spec/isodoc/assets/word.css",
           htmlstylesheet: "spec/isodoc/assets/html.scss", filename: "test")
       .word_cleanup(Nokogiri::XML(input)).to_xhtml
       .sub(/^.*<body/m, "<body").sub(%r{</body>.*$}m, "</body>"))
      .to be_xml_equivalent_to doc
  end

  it "removes coverpage note destination if unused" do
    input = <<~INPUT
      <html>
      <head/>
      <body>
      <div class="main-section">
                      <div id='FB' class='Note'>
                 <p><span class='note_label'>NOTE</span>XYZ</p>
               </div>
               <div id='FC' class='Admonition'>
                 <p class='AdmonitionTitle' style='text-align:center;'>WARNING</p>
                 <p>XYZ</p>
               </div>
      <hr/>
      <div id="coverpage-note-destination"/>
      </div>
      </body>
      </html>
    INPUT
    doc = <<~OUTPUT
      <body>
        <div class='main-section'>
          <div id='FB' class='Note'>
            <p>
              <span class='note_label'>NOTE</span>
              XYZ
            </p>
          </div>
          <div id='FC' class='Admonition'>
            <p class='AdmonitionTitle' style='text-align:center;'>WARNING</p>
            <p>XYZ</p>
          </div>
          <hr/>
        </div>
      </body>
    OUTPUT
    expect(IsoDoc::WordConvert
      .new(wordstylesheet: "spec/isodoc/assets/word.css",
           htmlstylesheet: "spec/isodoc/assets/html.scss", filename: "test")
       .word_cleanup(Nokogiri::XML(input)).to_xhtml
       .sub(/^.*<body/m, "<body").sub(%r{</body>.*$}m, "</body>"))
      .to be_xml_equivalent_to doc
  end

  it "has hex-only XML escapes" do
    FileUtils.rm_f "test.doc"
    FileUtils.rm_f "test.html"
    input = <<~INPUT
              <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface><foreword displayorder="1"><fmt-title id="_">Foreword</fmt-title>
          <note>
        <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83f">&lt;X&gt;</p>
      </note>
          </foreword></preface>
          </iso-standard>
    INPUT
    IsoDoc::WordConvert.new({ wordstylesheet: "spec/isodoc/assets/word.css" })
      .convert("test", input, false)
    expect(File.exist?("test.doc")).to be true
  end

  it "preserves ampersands in URLs" do
    FileUtils.rm_f "test.doc"
    FileUtils.rm_f "test.html"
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
    pres_output = IsoDoc::PresentationXMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(Canon.format_xml(pres_output)))
      .to be_xml_equivalent_to Canon.format_xml(presxml)
    # can't use Canon.format_xml because of raw ampersand

    IsoDoc::WordConvert.new({ wordstylesheet: "spec/isodoc/assets/word.css" })
      .convert("test", pres_output, false)
    expect(File.exist?("test.doc")).to be true
  end

  private

  def have_cdata_in_script_tags(html)
    # Split on <script> tags
    parts = html.split(/<script[^>]*>/)

    # For each part (except the first, which is before any script tag)
    parts[1..].each do |part|
      # Get content before closing </script> tag
      script_content = part.split("</script>").first
      next unless script_content

      # Check if CDATA appears in the script content
      return true if script_content.include?("CDATA")
    end

    false
  end

  def have_cdata_in_style_tags(html)
    # Split on <style> tags
    parts = html.split(/<style[^>]*>/)

    # For each part (except the first, which is before any style tag)
    parts[1..].each do |part|
      # Get content before closing </style> tag
      style_content = part.split("</style>").first
      next unless style_content

      # Check if CDATA appears in the style content
      return true if style_content.include?("CDATA")
    end

    false
  end
end
