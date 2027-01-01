# frozen_string_literal: true

require "spec_helper"

# The STS HTML reader chrome resolves from the shared document i18n
# table (IsoDoc::I18n packs): a zh-Hans document renders 目次 and the
# other chrome strings, while an English document keeps the shared
# English wording.
RSpec.describe "STS HTML reader chrome i18n" do
  let(:renderer_class) { Metanorma::Document::Sts::HtmlRenderer::Ruby }

  def sts_xml(lang: nil, content_language: nil, title: "Test document",
              heading: "Scope")
    lang_attr = lang ? %( lang="#{lang}") : ""
    meta_lang = content_language ?
      "<content-language>#{content_language}</content-language>" : ""
    <<~XML
      <standard#{lang_attr}>
        <front><std-meta>
          <title-wrap><main>#{title}</main></title-wrap>
          #{meta_lang}
        </std-meta></front>
        <body>
          <sec id="s1">
            <label>1</label>
            <title>#{heading}</title>
            <p>Body</p>
          </sec>
        </body>
      </standard>
    XML
  end

  def render(xml)
    renderer_class.new.render(xml)
  end

  describe "an English document" do
    let(:html) { render(sts_xml(lang: "en")) }

    it "keeps the English chrome defaults" do
      expect(html).to include('<html lang="en">')
      expect(html).to include('aria-label="Contents"')
      expect(html).to include('>Contents</h2>')
      expect(html).to include('aria-label="Show contents"')
      expect(html).to include('title="Contents"')
      expect(html).to include('aria-label="Breadcrumb"')
      expect(html).to include('aria-label="Back to top"')
      expect(html).to include('aria-label="Link to this section"')
      expect(html).to include('aria-label="Toggle light and dark mode"')
      expect(html).to include('title="Toggle light / dark mode"')
    end
  end

  describe "a zh-Hans document" do
    let(:html) do
      render(sts_xml(lang: "zh", title: "测试文档", heading: "范围"))
    end

    it "renders the zh-Hans reader chrome from the i18n table" do
      expect(html).to include('<html lang="zh">')
      expect(html).to include('aria-label="目次"')
      expect(html).to include('>目次</h2>')
      expect(html).to include('aria-label="打开目次"')
      expect(html).to include('title="目次"')
      expect(html).to include('aria-label="导航路径"')
      expect(html).to include('aria-label="返回顶部"')
      expect(html).to include('aria-label="链接到本节"')
      expect(html).to include('aria-label="切换浅色/深色模式"')
    end

    it "emits the reader label map with the zh-Hans chrome strings" do
      expect(html).to include('"contents":"目次"')
      expect(html).to include('"switch_to_dark":"切换到深色模式"')
    end
  end

  describe "a zh-Hans tag carrying the script subtag" do
    let(:html) { render(sts_xml(lang: "zh-Hans", title: "测试文档")) }

    it "resolves the zh-Hans table" do
      expect(html).to include('<html lang="zh-Hans">')
      expect(html).to include('aria-label="目次"')
      expect(html).to include('>目次</h2>')
    end
  end

  describe "a document whose language comes from content-language" do
    let(:html) do
      render(sts_xml(content_language: "zh", title: "测试文档",
                     heading: "范围"))
    end

    it "uses that language for the chrome" do
      expect(html).to include('<html lang="zh">')
      expect(html).to include('>目次</h2>')
    end
  end

  describe "full_document: false (fragment mode)" do
    it "still localizes the section anchor labels" do
      fragment = renderer_class.new.render(
        sts_xml(lang: "zh", heading: "范围"), full_document: false
      )
      expect(fragment).to include('aria-label="链接到本节"')
    end
  end
end
