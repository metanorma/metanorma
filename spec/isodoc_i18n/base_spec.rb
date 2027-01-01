require "spec_helper"

RSpec.describe Metanorma::I18n do
  it "has a version number" do
    expect(Metanorma::I18n::VERSION).not_to be nil
  end

  it "loads the packs from metanorma/i18n-yaml" do
    expect(Metanorma::I18n.pack_tags).to include("en", "ja", "zh-Hans")
    expect(Metanorma::I18n.pack_path("en"))
      .to end_with("lib/metanorma/i18n-yaml/i18n-en.yaml")
    expect(Metanorma::Requirements::I18n.new("en", "Latn").get["requirements"])
      .not_to be_empty
  end

  it "loads language files" do
    c = Metanorma::I18n.new("en", "Latn")
    expect(c.text).to eq "text"
    expect(c.at).to eq "at"
    expect(c.language).to eq "en"
    expect(c.script).to eq "Latn"
    expect(c.get["punct"]["period"]).to eq "."
    expect(c.get["punct"]["comma"]).to eq ","
  end

  it "manipulates i18n class" do
    c = Metanorma::I18n.new("en", "Latn")
    expect(c.get["text"]).to eq "text"
    expect(c.get["fred"]).to be_nil
    c.set("fred", "frederic")
    expect(c.get["fred"]).to eq "frederic"
    c.merge({ "punct" => { "comma" => "X" } })
    expect(c.get["punct"]["period"]).to eq "."
    expect(c.get["punct"]["comma"]).to eq "X"
  end

  it "loads default for missing language files" do
    c = Metanorma::I18n.new("tlh", "Klin")
    expect(c.text).to eq "text"
    expect(c.at).to eq "at"
    expect(c.language).to eq "tlh"
    expect(c.script).to eq "Klin"
  end

  it "loads language file overrides" do
    c = Metanorma::I18n.new("en", "Latn", i18nyaml: "spec/isodoc_i18n/assets/new.yaml")
    expect(c.text).to eq "text2"
    expect(c.labels["text"]).to eq("text2")
    expect(c.at).to eq "at"
    expect(c.hashx).to eq({ "key1" => "val1", "key2" => "val2" })
    expect(c.arrx).to eq(["arr1", "arr2"])
    expect(c.labels["arrx"]).to eq(["arr1", "arr2"])
    expect(c.get).not_to eq("text2")
    expect(c.labels["get"]).to eq("ABC")
    expect(c.edition).to eq "édition"

    c = Metanorma::I18n.new("en", "Latn", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")
    expect(c.text).to eq "text"
    expect(c.edition).to eq "Auflage"

    c = Metanorma::I18n.new("en", "Latn", i18nyaml: ["spec/isodoc_i18n/assets/new.yaml",
                                                  "spec/isodoc_i18n/assets/zh-Hans.yaml"])
    expect(c.text).to eq "text2"
    expect(c.edition).to eq "Auflage"
  end

  it "silently skips i18nyaml entries that aren't real YAML paths" do
    binary = (+"\xff\xfe blob.yaml").force_encoding("ASCII-8BIT")
    bad_inputs = [
      "",
      "some label key",
      "multi\nline\nyaml: value",
      "with-null\x00byte.yaml",
      "with-tab\tin-name.yaml",
      "no-extension",
      "wrong.txt",
      binary,
      { not: "a string" },
      42,
    ]

    bad_inputs.each do |bad|
      expect { Metanorma::I18n.new("en", "Latn", i18nyaml: bad) }
        .not_to raise_error
      mixed = ["spec/isodoc_i18n/assets/new.yaml", bad]
      c = nil
      expect { c = Metanorma::I18n.new("en", "Latn", i18nyaml: mixed) }
        .not_to raise_error
      expect(c.text).to eq "text2"
    end
  end

  it "loads language hash overrides" do
    c = Metanorma::I18n.new("en", "Latn",
                         i18nhash: YAML.load_file("spec/isodoc_i18n/assets/new.yaml"))
    expect(c.text).to eq "text2"
    expect(c.at).to eq "at"
    expect(c.hashx).to eq({ "key1" => "val1", "key2" => "val2" })
    expect(c.arrx).to eq ["arr1", "arr2"]
  end

  it "does English localisation" do
    c = Metanorma::I18n.new("en", "Latn")
    expect(c.l10n("Code (hello, world.)"))
      .to be_xml_equivalent_to "Code (hello, world.)"
    expect(c.l10n("<a>Code (he<b>l</b>lo, world.)</a>"))
      .to be_xml_equivalent_to "<a>Code (he<b>l</b>lo, world.)</a>"
    expect(c.l10n("<a>Code (he<esc><b>l</b>lo</esc>, world.)</a>"))
      .to be_xml_equivalent_to "<a>Code (he<b>l</b>lo, world.)</a>"
  end

  it "does Traditional Chinese localisation" do
    c = Metanorma::I18n.new("zh", "Hant", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")
    expect(c.l10n("&lt;&lt;a&gt;&gt;"))
      .to be_xml_equivalent_to "&lt;&lt;a&gt;&gt;"
    expect(c.l10n("Code (hello, world.)"))
      .to be_xml_equivalent_to "Code （hello， world。）"
    expect(c.l10n("计算机代码 (你好, 世界.)"))
      .to be_xml_equivalent_to "计算机代码（你好，世界。）"
    expect(c.l10n("<a>计算机代码</a> (<b>你好,</b> 世界.)"))
      .to be_xml_equivalent_to "<a>计算机代码</a>（<b>你好，</b> 世界。）"
    expect(c.l10n("3–9a, 算3–9, 壹–贰,  三–三"))
      .to be_xml_equivalent_to "3〜9a，算3〜9，壹〜贰，三〜三"
    expect(c.l10n("Paris–New York, 巴黎–纽约"))
      .to be_xml_equivalent_to "Paris–New York，巴黎–纽约"
    expect(c.l10n("3<span>)</span>算<span>)</span>3)<span>算)</span>3"))
      .to be_xml_equivalent_to "3<span>）</span>算<span>）</span>3）<span>算）</span>3"
    expect(c.l10n("<span>)</span>算<span>)</span>)<span>算)</span>"))
      .to be_xml_equivalent_to "<span>）</span>算<span>）</span>）<span>算）</span>"
    expect(c.l10n("第    1〜1表"))
      .to be_xml_equivalent_to "第1〜1表"
  end

  it "does Simplified Chinese localisation" do
    c = Metanorma::I18n.new("zh", "Hans", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")
    expect(c.l10n("Code (hello, world.)"))
      .to be_xml_equivalent_to "Code （hello， world。）"
    expect(c.l10n("计算机代码 (你好, 世界.)"))
      .to be_xml_equivalent_to "计算机代码（你好，世界。）"
    expect(c.l10n("<a>计算机代码</a> (<b>你好,</b> 世界.)"))
      .to be_xml_equivalent_to "<a>计算机代码</a>（<b>你好，</b> 世界。）"
  end

  it "does Japanese localisation" do
    c = Metanorma::I18n.new("ja", "Jpan", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")
    expect(c.l10n("Code (hello, world.)"))
      .to be_xml_equivalent_to "Code （hello， world。）"
    expect(c.l10n("计算机代码 (你好, 世界.)"))
      .to be_xml_equivalent_to "计算机代码（你好，世界。）"
    expect(c.l10n("<a>计算机代码</a> (<b>你好,</b> 世界.)"))
      .to be_xml_equivalent_to "<a>计算机代码</a>（<b>你好，</b> 世界。）"
  end

  it "does Chinese localisation with esc tags" do
    c = Metanorma::I18n.new("zh", "Hans", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")

    # Text inside <esc> should not be processed,
    # and <esc> tags should be stripped
    # Without cjk-latin-separator (commented out in zh-Hans.yaml),
    # spaces are preserved
    # because the complex regex requires Latin to be directly followed by CJK
    expect(c.l10n("你好 <esc>a<u>b</u>c</esc> 世界"))
      .to be_xml_equivalent_to "你好 a<u>b</u>c 世界"
    # Input without spaces - output should also have no spaces
    expect(c.l10n("计算机代码<esc>(hello, world.)</esc>你好"))
      .to be_xml_equivalent_to "计算机代码(hello, world.)你好"

    # With cjk-latin-separator set to "", simpler regex patterns are used
    # and spaces between CJK and Latin are removed correctly
    punct = c.get["punct"]
    punct["cjk-latin-separator"] = ""
    c.set("punct", punct)

    expect(c.l10n("你好 <esc>a<u>b</u>c</esc> 世界"))
      .to be_xml_equivalent_to "你好a<u>b</u>c世界"
    # Input with spaces - with cjk-latin-separator="", spaces are removed
    # because the regex skips punctuation to find Latin context
    expect(c.l10n("计算机代码 <esc>(hello, world.)</esc> 你好"))
      .to be_xml_equivalent_to "计算机代码(hello, world.)你好"
    expect(c.l10n("你好, <esc>world</esc> 世界."))
      .to be_xml_equivalent_to "你好，world世界。"

    # Test with namespaced XML (esc inside elements with xmlns)
    input = '<semx xmlns="http://riboseinc.com/isoxml" element="source">' \
            '<esc><origin bibitemid="ISO7301" type="inline" citeas="ISO 7301:2011">' \
            '<locality type="clause"><referenceFrom>3.1</referenceFrom></locality>' \
            '</origin></esc>、を一部変更し，<semx element="modification">' \
            'The term "cargo rice" （および類似の用語） is shown as deprecated' \
            "</semx></semx>"
    # The <origin> content inside <esc> should not be localized
    # The Japanese comma 、 and text outside <esc> should be localized
    # Space between ） and "is" is removed due to cjk-latin-separator=""
    expected = '<semx xmlns="http://riboseinc.com/isoxml" element="source">' \
               '<origin bibitemid="ISO7301" type="inline" citeas="ISO 7301:2011">' \
               '<locality type="clause"><referenceFrom>3.1</referenceFrom></locality>' \
               '</origin>、を一部変更し，<semx element="modification">' \
               'The term "cargo rice" （および類似の用語）is shown as deprecated' \
               "</semx></semx>"
    expect(c.l10n(input)).to be_xml_equivalent_to expected
  end

  it "skips punctuation localisation inside <tt> (auto-wraps in <esc>)" do
    # Regression: https://github.com/metanorma/mn-samples-plateau/issues/530
    # In a `ja` document, the Latin colon inside `<tt>gml:id</tt>` was being
    # converted to the fullwidth `：` by `l10n_zh_punct`, because `<tt>`
    # content was walked as ordinary text. `<tt>` is by definition a
    # literal/code inline span; its children must be skipped by l10n.
    c = Metanorma::I18n.new("ja", "Jpan", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")

    # Colon inside <tt> is preserved (the bug case), even though the
    # surrounding Japanese context would otherwise license conversion.
    # Surrounding caption-delim colon is still allowed to localise.
    expect(c.l10n("留意事項 2: <tt>gml:id</tt>の付与ルール"))
      .to be_xml_equivalent_to "留意事項2： <tt>gml:id</tt>の付与ルール"

    # Other Latin punctuation inside <tt> is likewise preserved.
    expect(c.l10n("see <tt>foo, bar; baz.</tt> 説明"))
      .to be_xml_equivalent_to "see <tt>foo, bar; baz.</tt> 説明"

    # <tt> with nested markup: inner markup and inner Latin colon both kept.
    expect(c.l10n("<tt>a<u>b:c</u>d</tt>"))
      .to be_xml_equivalent_to "<tt>a<u>b:c</u>d</tt>"

    # Pre-existing <esc> inside <tt> is idempotent — no double-wrap, no leak.
    expect(c.l10n("<tt><esc>gml:id</esc></tt>"))
      .to be_xml_equivalent_to "<tt>gml:id</tt>"

    # French: same protection, since l10n_fr shares l10n_prep.
    c_fr = Metanorma::I18n.new("fr", "Latn")
    expect(c_fr.l10n("voir <tt>gml:id</tt> ici"))
      .to be_xml_equivalent_to "voir <tt>gml:id</tt> ici"
  end

  it "localises a nil expression to empty text without raising" do
    # Regression: l10n_prep tested text.include?("tt") unguarded, so a nil
    # caption expression in a French (or CJK) figure crashed the
    # presentation pass.
    c_fr = Metanorma::I18n.new("fr", "Latn")
    expect(c_fr.l10n(nil)).to eq("")
    c = Metanorma::I18n.new("ja", "Jpan", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")
    expect(c.l10n(nil)).to eq("")
  end

  it "does CJK script mixing localisation" do
    c = Metanorma::I18n.new("ja", "Jpan", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")
    expect(c.l10n("计算机代码： Japan"))
      .to be_xml_equivalent_to "计算机代码： Japan"
    expect(c.l10n("Japan：计算机代码"))
      .to be_xml_equivalent_to "Japan：计算机代码"
    expect(c.l10n("(Japan), 计算机代码"))
      .to be_xml_equivalent_to "（Japan），计算机代码"
    expect(c.l10n("(计算机代码), Japan"))
      .to be_xml_equivalent_to "（计算机代码）， Japan"
    expect(c.l10n("Japan, (计算机代码)"))
      .to be_xml_equivalent_to "Japan，（计算机代码）"
    expect(c.l10n("计算机代码, (Japan)"))
      .to be_xml_equivalent_to "计算机代码，（Japan）"
    expect(c.l10n("计算机代码 123"))
      .to be_xml_equivalent_to "计算机代码123"
    expect(c.l10n("123 计算机代码"))
      .to be_xml_equivalent_to "123 计算机代码"
    expect(c.l10n("版本 2.0 发布"))
      .to be_xml_equivalent_to "版本2.0 发布" # decimals keep the ASCII period
    expect(c.l10n("1,"))
      .to be_xml_equivalent_to "1，"

    expect(c.l10n("Code (hello, world.)", "ja", "Jpan",
                  { proportional_mixed_cjk: true }))
      .to be_xml_equivalent_to "Code (hello, world.)"
    expect(c.l10n("计算机代码: Japan", "ja", "Jpan",
                  { proportional_mixed_cjk: true }))
      .to be_xml_equivalent_to "计算机代码： Japan"
    expect(c.l10n("Japan: 计算机代码", "ja", "Jpan",
                  { proportional_mixed_cjk: true }))
      .to be_xml_equivalent_to "Japan: 计算机代码"
    expect(c.l10n("(Japan), 计算机代码", "ja", "Jpan",
                  { proportional_mixed_cjk: true }))
      .to be_xml_equivalent_to "(Japan), 计算机代码"
    expect(c.l10n("(计算机代码), Japan", "ja", "Jpan",
                  { proportional_mixed_cjk: true }))
      .to be_xml_equivalent_to "（计算机代码）， Japan"
    expect(c.l10n("Japan, (计算机代码)", "ja", "Jpan",
                  { proportional_mixed_cjk: true }))
      .to be_xml_equivalent_to "Japan, （计算机代码）"
    expect(c.l10n("计算机代码, (Japan)", "ja", "Jpan",
                  { proportional_mixed_cjk: true }))
      .to be_xml_equivalent_to "计算机代码， (Japan)"
    expect(c.l10n("计算机代码 123", "ja", "Jpan",
                  { proportional_mixed_cjk: true }))
      .to be_xml_equivalent_to "计算机代码123"
    expect(c.l10n("123 计算机代码", "ja", "Jpan",
                  { proportional_mixed_cjk: true }))
      .to be_xml_equivalent_to "123 计算机代码"
    expect(c.l10n("版本 2.0 发布", "ja", "Jpan",
                  { proportional_mixed_cjk: true }))
      .to be_xml_equivalent_to "版本2.0 发布"
    expect(c.l10n("1,"))
      .to be_xml_equivalent_to "1，"

    c = Metanorma::I18n.new("ja", "Jpan", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")
    punct = c.get["punct"]
    punct["cjk-latin-separator"] = "$"
    c.set("punct", punct)
    expect(c.l10n("计算机代码: Japan"))
      .to be_xml_equivalent_to "计算机代码：$Japan"
    expect(c.l10n("Japan：计算机代码"))
      .to be_xml_equivalent_to "Japan：计算机代码"
    expect(c.l10n("(Japan), 计算机代码"))
      .to be_xml_equivalent_to "（Japan），计算机代码"
    expect(c.l10n("(计算机代码), Japan"))
      .to be_xml_equivalent_to "（计算机代码），$Japan"
    expect(c.l10n("Japan, (计算机代码)"))
      .to be_xml_equivalent_to "Japan，（计算机代码）"
    expect(c.l10n("计算机代码, (Japan)"))
      .to be_xml_equivalent_to "计算机代码，（Japan）"
    expect(c.l10n("计算机代码 123"))
      .to be_xml_equivalent_to "计算机代码$123"
    expect(c.l10n("123 计算机代码"))
      .to be_xml_equivalent_to "123$计算机代码"
    expect(c.l10n("版本 2.0 发布"))
      .to be_xml_equivalent_to "版本$2.0$发布" # decimals keep the ASCII period
    expect(c.l10n("1,"))
      .to be_xml_equivalent_to "1，"
  end

  it "does Hebrew RTL localisation" do
    c = Metanorma::I18n.new("en", "Hebr")
    expect(c.l10n("Code (hello, world.)"))
      .to be_xml_equivalent_to "Code (hello, world.)"
    expect(c.l10n("Code (hello, world.)", "en", "Latn"))
      .to be_xml_equivalent_to "&#x200e;Code (hello, world.)&#x200e;"
    c = Metanorma::I18n.new("en", "Latn")
    expect(c.l10n("Code (hello, world.)", "en", "Hebr"))
      .to be_xml_equivalent_to "&#x200f;Code (hello, world.)&#x200f;"
  end

  it "does Arabic RTL localisation" do
    c = Metanorma::I18n.new("en", "Arab")
    expect(c.l10n("Code (hello, world.)"))
      .to be_xml_equivalent_to "Code (hello, world.)"
    expect(c.l10n("Code (hello, world.)", "en", "Latn"))
      .to be_xml_equivalent_to "&#x200e;Code (hello, world.)&#x200e;"
    c = Metanorma::I18n.new("en", "Latn")
    expect(c.l10n("Code (hello, world.)", "en", "Arab"))
      .to be_xml_equivalent_to "&#x61c;Code (hello, world.)&#x61c;"
  end

  it "does French localisation" do
    e = HTMLEntities.new
    c = Metanorma::I18n.new("fr", "Latn")
    expect(c.l10n("&lt;&lt;a&gt;&gt;"))
      .to be_xml_equivalent_to "&lt;&lt;a&gt;&gt;"
    expect(e.encode(c.l10n("Code; «code» and: code!"), :hexadecimal))
      .to be_xml_equivalent_to "Code&#x202f;; &#xab;&#x202f;code&#x202f;&#xbb; " \
                           "and&#xa0;: code&#x202f;!"
    expect(e.encode(c.l10n("Code; &#xab;code&#xbb; and: code!"), :hexadecimal))
      .to be_xml_equivalent_to "Code&#x202f;; &#xab;&#x202f;code&#x202f;&#xbb; " \
                           "and&#xa0;: code&#x202f;!"
    expect(e.encode(c.l10n("Code; « code&#x202f;» and: code !"), :hexadecimal))
      .to be_xml_equivalent_to "Code&#x202f;; &#xab; code&#x202f;&#xbb; " \
                           "and&#xa0;: code !"
    c = Metanorma::I18n.new("fr", "Latn", locale: "FR")
    expect(e.encode(c.l10n("Code; «code» and: code!"), :hexadecimal))
      .to be_xml_equivalent_to "Code&#x202f;; &#xab;&#x202f;code&#x202f;&#xbb; " \
                           "and&#xa0;: code&#x202f;!"
    expect(c.l10n("<a>Code</a>;<a> </a><a>«</a><a>c</a>ode» and: code!"))
      .to be_xml_equivalent_to "<a>Code</a>\u202f;<a> </a><a>«\u202f</a><a>c</a>ode\u202f» and\u00a0: code\u202f!"
    c = Metanorma::I18n.new("fr", "Latn", locale: "CH")
    expect(e.encode(c.l10n("Code; «code» and: code!"), :hexadecimal))
      .to be_xml_equivalent_to "Code&#x202f;; &#xab;&#x202f;code&#x202f;&#xbb; " \
                           "and&#x202f;: code&#x202f;!"
    expect(c.l10n("<a>Code</a>;<a> </a><a>«</a><a>c</a>ode» and: code!"))
      .to be_xml_equivalent_to "<a>Code</a>\u202f;<a> </a><a>«\u202f</a><a>c</a>ode\u202f» and\u202f: code\u202f!"
    expect(e.encode(c.l10n("http://xyz a;b"), :hexadecimal))
      .to be_xml_equivalent_to "http://xyz a;b"
  end

  it "does French localisation with esc tags" do
    e = HTMLEntities.new
    c = Metanorma::I18n.new("fr", "Latn")
    # Text inside <esc> should not be processed, and <esc> tags should be stripped
    expect(c.l10n("hello <esc>a<em>b</em>c</esc> d"))
      .to be_xml_equivalent_to "hello a<em>b</em>c d"
    expect(e.encode(c.l10n("Code; <esc>«code»</esc> and: code!"), :hexadecimal))
      .to be_xml_equivalent_to "Code&#x202f;; &#xab;code&#xbb; and&#xa0;: code&#x202f;!"
    expect(e.encode(c.l10n("Text: <esc>word</esc> more!"), :hexadecimal))
      .to be_xml_equivalent_to "Text&#xa0;: word more&#x202f;!"
  end

  it "does French localisation with options hash" do
    e = HTMLEntities.new
    c = Metanorma::I18n.new("fr", "Latn")
    # Test that passing locale in options hash works the same as setting it in constructor
    expect(e.encode(
             c.l10n("Code; «code» and: code!", "fr", "Latn",
                    { locale: "CH" }), :hexadecimal
           ))
      .to be_xml_equivalent_to "Code&#x202f;; &#xab;&#x202f;code&#x202f;&#xbb; " \
                           "and&#x202f;: code&#x202f;!"
    # Compare with constructor-set locale
    c_ch = Metanorma::I18n.new("fr", "Latn", locale: "CH")
    expect(e.encode(c_ch.l10n("Code; «code» and: code!"), :hexadecimal))
      .to be_xml_equivalent_to "Code&#x202f;; &#xab;&#x202f;code&#x202f;&#xbb; " \
                           "and&#x202f;: code&#x202f;!"
  end

  it "does boolean conjunctions in English" do
    c = Metanorma::I18n.new("en", "Latn")
    expect(c.boolean_conj([], "and")).to eq ""
    expect(c.boolean_conj(%w(a), "and")).to eq "a"
    expect(c.boolean_conj(%w(a b), "and")).to eq "a <conn>and</conn> b"
    expect(c.boolean_conj(%w(a b c),
                          "and")).to eq "a<enum-comma>,</enum-comma> b<enum-comma>,</enum-comma> <conn>and</conn> c"
    expect(c.boolean_conj(%w(a b c d),
                          "and")).to eq "a<enum-comma>,</enum-comma> b<enum-comma>,</enum-comma> c<enum-comma>,</enum-comma> <conn>and</conn> d"
  end

  it "does boolean conjunctions in Traditional Chinese" do
    c = Metanorma::I18n.new("zh", "Hant",
                         i18nhash: YAML.load_file("spec/isodoc_i18n/assets/zh-Hans.yaml"))
    expect(c.boolean_conj([], "and")).to eq ""
    expect(c.boolean_conj(%w(a), "and")).to eq "a"
    expect(c.boolean_conj(%w(a b), "and")).to eq "a <conn>and</conn> b"
    expect(c.boolean_conj(%w(a b c),
                          "and")).to eq "a<enum-comma>、</enum-comma>b<conn>與</conn>c"
    expect(c.boolean_conj(%w(a b c d),
                          "and")).to eq "a<enum-comma>、</enum-comma>b<enum-comma>、</enum-comma>c<conn>與</conn>d"
  end

  def expect_catalog_join(lang, script, items, conn, expected)
    c = described_class.new(lang, script)
    expect(c.boolean_conj(items, conn)).to eq expected
  end

  def expect_no_rhoella_join(lang, script, items, conn)
    c = described_class.new(lang, script)
    expect(c.rhoella_boolean_conj(items, conn)).to be_nil
  end

  def catalog_joins
    {
      ["ja", "Jpan", %w(a b c), "and"] =>
        "a<enum-comma>・</enum-comma>b<enum-comma>・</enum-comma>c",
      ["zh", "Hans", %w(a b c), "and"] =>
        "a<enum-comma>、</enum-comma>b" \
        "<enum-comma>、</enum-comma><conn>和</conn>c",
      ["fr", "Latn", %w(a b c), "and"] =>
        "a<enum-comma>,</enum-comma> b" \
        "<enum-comma>,</enum-comma> <conn>et</conn> c",
      ["de", "Latn", %w(a b c), "and"] =>
        "a<enum-comma>,</enum-comma> b" \
        "<enum-comma>,</enum-comma> <conn>und</conn> c",
      ["es", "Latn", %w(a b), "and"] => "a <conn>y<//conn> b",
      ["ru", "Cyrl", %w(a b c), "and"] =>
        "a<enum-comma>,</enum-comma> b" \
        "<enum-comma>,</enum-comma> <conn>и</conn> c",
    }
  end

  it "serves the English join from Rhoella::Cldr.list" do
    c = described_class.new("en", "Latn")
    expect(c.rhoella_boolean_conj(%w(a b c), "and")).to eq(
      "a<enum-comma>,</enum-comma> b" \
      "<enum-comma>,</enum-comma> <conn>and</conn> c",
    )
  end

  it "uses the rhoella join where the catalog agrees" do
    c = described_class.new("en", "Latn")
    expect(c.boolean_conj(%w(a b c), "and"))
      .to eq c.rhoella_boolean_conj(%w(a b c), "and")
  end

  it "confirms the CLDR list pattern drives the join" do
    expect(Rhoella::Cldr.list(%w(a b c), locale: "en", conj: "and"))
      .to eq "a, b, and c"
  end

  it "serves the English or-join from Rhoella::Cldr.list" do
    c = described_class.new("en", "Latn")
    expect(c.rhoella_boolean_conj(%w(a b), "or"))
      .to eq "a <conn>or</conn> b"
  end

  it "serves the English enumeration comma from Rhoella::Cldr.list" do
    expect(described_class.new("en", "Latn").rhoella_enum_comma)
      .to eq "<enum-comma>,</enum-comma> "
  end

  it "keeps the catalog join bytes where Rhoella::Cldr.list diverges" do
    catalog_joins.each do |(lang, script, items, conn), expected|
      expect_catalog_join(lang, script, items, conn, expected)
    end
    expect_no_rhoella_join("ja", "Jpan", %w(a b c), "and")
    expect_no_rhoella_join("fr", "Latn", %w(a b c), "and")
  end

  it "keeps the Japanese enumeration comma on the catalog mark" do
    ja = described_class.new("ja", "Jpan")
    expect(ja.rhoella_enum_comma).to be_nil
  end

  it "uses the catalog enumeration comma mark where rhoella diverges" do
    expect(described_class.new("ja", "Jpan").enum_comma)
      .to eq "<enum-comma>・</enum-comma>"
  end

  it "does German ordinals" do
    c = Metanorma::I18n.new("de", "Latn", i18nyaml: "spec/isodoc_i18n/assets/de.yaml")
    term = c.inflection[c.edition]["grammar"]
    expect(c.inflect_ordinal(5, term, "SpelloutRules"))
      .to eq "fünfte"
  end

  it "does Chinese ordinals" do
    c = Metanorma::I18n.new("zh", "Hans", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")
    term = c.inflection[c.edition]
    expect(c.inflect_ordinal(5, term, "SpelloutRules"))
      .to eq "第五"
    c = Metanorma::I18n.new("zh", "Hant", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")
    term = c.inflection[c.edition]
    expect(c.inflect_ordinal(5, term, "SpelloutRules"))
      .to eq "第五"
  end

  it "does Klingon ordinals" do
    c = Metanorma::I18n.new("tlh", "Hans", i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")
    term = c.inflection[c.edition]
    expect(c.inflect_ordinal(5, term, "SpelloutRules"))
      .to eq "fifth"
  end

  it "does inflections" do
    c = Metanorma::I18n.new("en", "Latn", i18nyaml: "spec/isodoc_i18n/assets/new.yaml")
    expect(c.inflect("John", number: "sg")).to eq "John"
    expect(c.inflect("Fred", number: "sg")).to eq "Fred"
    expect(c.inflect("Fred", number: "pl")).to eq "Freds"
    expect(c.inflect("Fred", number: "du")).to eq "Fred"
    expect(c.inflect("Fred", tense: "pres")).to eq "Fred"
    expect(c.inflect("Man", case: "dat")).to eq "viri"
    expect(c.inflect("Man", number: "sg", case: "dat")).to eq "viri"
    expect(c.inflect("Man", number: "pl", case: "acc")).to eq "virem"
    expect(c.inflect("Woman", number: "pl", case: "gen")).to eq "mulierum"
    expect(c.inflect("Good", number: "pl", case: "gen")).to eq "bonorum"
    expect(c.inflect("Good", number: "pl", case: "gen", gender: "f"))
      .to eq "bonarum"
    expect(c.inflect("Walk", person: "2nd")).to eq "ambulas"
    expect(c.inflect("Walk", person: "2nd", number: "pl", mood: "subj"))
      .to eq "ambuletis"
  end

  it "interleaves space in CJK" do
    c = Metanorma::I18n.new("en", "Latn")
    expect(c.cjk_extend("解題")).to eq "解　題"
    expect(c.cjk_extend("解——題")).to eq "解　——　題"
    expect(c.cjk_extend("解　題")).to eq "解　題"
    expect(c.cjk_extend("解題ific解題")).to eq "解　題　ific　解　題"
    expect(c.cjk_extend("解題29")).to eq "解　題　29"
    expect(c.cjk_extend("(解(題)解題)")).to eq "(解　(題)　解　題)"
    expect(c.cjk_extend("解!題")).to eq "解!題"
  end

  it "uses prev and foll context parameters" do
    c = Metanorma::I18n.new("zh", "Hans",
                         i18nyaml: "spec/isodoc_i18n/assets/zh-Hans.yaml")

    # Test that context parameters are properly extracted and used
    # The comma should be converted when surrounded by CJK context
    expect(c.l10n(",", "zh", "Hans", { prev: "计算机代码", foll: "计算机代码" }))
      .to eq "，"

    # Test with only prev context
    expect(c.l10n(",", "zh", "Hans", { prev: "计算机代码" }))
      .to eq "，"

    # Test with only foll context
    expect(c.l10n(",", "zh", "Hans", { foll: "计算机代码" }))
      .to eq "，"

    # Test without context using English - should not convert
    c_en = Metanorma::I18n.new("en", "Latn")
    expect(c_en.l10n(",")).to eq ","

    # Test French with context parameters (should still work)
    c_fr = Metanorma::I18n.new("fr", "Latn")
    result = c_fr.l10n(":", "fr", "Latn", { prev: "Code", foll: "end" })
    expect(result).to include(":") # Should still apply French spacing rules
  end

  it "parses dates" do
    c = Metanorma::I18n.new("en", "Latn")
    expect(c.date("2011-02-03", "%F")).to eq "2011-02-03"
    expect(c.date("2011-02-03", "%-m%_%Y")).to eq "2 2011"
    expect(c.date("2011-02-03T09:04:05", "%F%_%T")).to eq "2011-02-03 09:04:05"
    expect(c.date("2011-02-03T09:04:05", "%F%_%l%_%p")).to eq "2011-02-03  9 AM"
    expect(c.date("2011-02-03T21:04:05", "%F%_%l%_%p")).to eq "2011-02-03  9 PM"
    expect(c.date("2011-02-03T09:04:05", "%F%_%l%_%P")).to eq "2011-02-03  9 am"
    expect(c.date("2011-02-03T21:04:05", "%F%_%l%_%P")).to eq "2011-02-03  9 pm"
    expect(c.date("2011-02-03", "%A%_%B")).to eq "Thursday February"
    expect(c.date("2011-02-03", "%^A%_%^B")).to eq "THURSDAY FEBRUARY"
    expect(c.date("2011-02-03", "%a%_%b")).to eq "Thu Feb"
    expect(c.date("2011-02-03", "%^a%_%^b")).to eq "THU FEB"
    expect(c.date("2011-02-03", "%a%_%h")).to eq "Thu Feb"
    expect(c.date("2011-02-03", "%^a%_%^h")).to eq "THU FEB"
  end

  it "parses dates in a locale rhoella-cldr does not carry (gd falls back to English)" do
    # rhoella-cldr does not bake gd, so the calendar falls back to
    # English data — the fallback the formatter resolves at the
    # CldrError boundary to keep the long-standing behaviour.
    c = Metanorma::I18n.new("gd", "Latn")
    expect(c.date("2011-02-03", "%F")).to eq "2011-02-03"
    expect(c.date("2011-02-03", "%-m%_%Y")).to eq "2 2011"
    expect(c.date("2011-02-03T09:04:05", "%F%_%T")).to eq "2011-02-03 09:04:05"
    expect(c.date("2011-02-03T09:04:05",
                  "%F%_%l%_%p")).to eq "2011-02-03  9 AM"
    expect(c.date("2011-02-03T21:04:05",
                  "%F%_%l%_%p")).to eq "2011-02-03  9 PM"
    expect(c.date("2011-02-03T09:04:05",
                  "%F%_%l%_%P")).to eq "2011-02-03  9 am"
    expect(c.date("2011-02-03T21:04:05",
                  "%F%_%l%_%P")).to eq "2011-02-03  9 pm"
    expect(c.date("2011-02-03", "%A%_%B")).to eq "Thursday February"
    expect(c.date("2011-02-03", "%^A%_%^B")).to eq "THURSDAY FEBRUARY"
    expect(c.date("2011-02-03", "%a%_%b")).to eq "Thu Feb"
    expect(c.date("2011-02-03", "%^a%_%^b")).to eq "THU FEB"
    expect(c.date("2011-02-03", "%a%_%h")).to eq "Thu Feb"
    expect(c.date("2011-02-03", "%^a%_%^h")).to eq "THU FEB"
  end

  it "parses dates in a locale rhoella-cldr bakes natively (ga)" do
    # rhoella-cldr 0.2 bakes ga: Irish month, day and period data.
    c = Metanorma::I18n.new("ga", "Latn")
    expect(c.date("2011-02-03", "%B")).to eq "Feabhra"
    expect(c.date("2011-02-03", "%b")).to eq "Feabh"
    expect(c.date("2011-02-03T09:04:05",
                  "%F%_%l%_%p")).to eq "2011-02-03  9 R.N."
    expect(c.date("2011-02-03T21:04:05",
                  "%F%_%l%_%p")).to eq "2011-02-03  9 I.N."
    expect(c.date("2011-02-03T09:04:05",
                  "%F%_%l%_%P")).to eq "2011-02-03  9 r.n."
    expect(c.date("2011-02-03T21:04:05",
                  "%F%_%l%_%P")).to eq "2011-02-03  9 i.n."
    expect(c.date("2011-02-03", "%A%_%B")).to eq "Déardaoin Feabhra"
    expect(c.date("2011-02-03", "%^A%_%^B")).to eq "DÉARDAOIN FEABHRA"
    expect(c.date("2011-02-03", "%a%_%b")).to eq "Déar Feabh"
    expect(c.date("2011-02-03", "%^a%_%^b")).to eq "DÉAR FEABH"
  end

  it "populates variables through Liquid" do
    c = Metanorma::I18n.new("en", "Latn", i18nyaml: "spec/isodoc_i18n/assets/new.yaml")
    expect(c.populate("text_liquid", { "var2" => "44", "var3" => "55" }))
      .to eq "C 44 D 55 E"
    expect(c.populate("text_liquid", { "var1" => "33" }))
      .to eq "C  D  E"
    expect(c.populate(["hash_liquid", "key1"], { "var1" => "33" }))
      .to eq "A 33 B"
    expect(c.populate(["hash_liquid", "key1"], { "var2" => "44" }))
      .to eq "A  B"
  end

  it "uses Liquid inflect filter" do
    c = Metanorma::I18n.new("en", "Latn", i18nyaml: "spec/isodoc_i18n/assets/new.yaml")
    # man_liquid: "{{ 'Man' | inflect: 'case:acc' }}"
    # women_liquid: "{{ 'Woman' | inflect: 'number:pl, case:gen' }}"
    # woman_liquid: "{{ labels['woman'] | inflect: 'case:gen' }}"
    # woman2_liquid: "{{ labels['woman'] | inflect: 'case:abl' }}"
    expect(c.populate("man_liquid"))
      .to eq "virem"
    expect(c.populate("women_liquid"))
      .to eq "mulierum"
    expect(c.populate("woman_liquid"))
      .to eq "mulieris"
    expect(c.populate("woman2_liquid"))
      .to eq "Woman"
  end

  it "uses Liquid ordinal filters" do
    c = Metanorma::I18n.new("fr", "Latn", i18nyaml: "spec/isodoc_i18n/assets/new.yaml")
    # ordinal_num_blank_blank: "{{ var1 | ordinal_num: '', '' }}"
    # ordinal_word_blank_blank: "{{ var1 | ordinal_word: '', '' }}"
    # ordinal_num_man_blank: "{{ var1 | ordinal_num: 'man', '' }}"
    # ordinal_word_man_blank: "{{ var1 | ordinal_word: 'man', '' }}"
    # ordinal_num_woman_blank: "{{ var1 | ordinal_num: 'woman', '' }}"
    # ordinal_word_woman_blank: "{{ var1 | ordinal_word: 'woman', '' }}"
    # ordinal_num_blank_nsg: "{{ var1 | ordinal_num: '', 'gender:f,number:pl' }}"
    # ordinal_word_blank_nsg: "{{ var1 | ordinal_word: '', 'gender:f,number:pl' }}"
    # ordinal_num_masc_pl: "{{ var1 | ordinal_num: 'man', 'number:pl' }}"
    # ordinal_word_masc_pl: "{{ var1 | ordinal_word: 'man', 'number:pl' }}"
    expect(c.populate("ordinal_num_blank_blank", { "var1" => 31 }))
      .to eq "31e"
    expect(c.populate("ordinal_word_blank_blank", { "var1" => 31 }))
      .to eq "trente-et-unième"
    expect(c.populate("ordinal_num_man_blank", { "var1" => 1 }))
      .to eq "1er"
    expect(c.populate("ordinal_word_man_blank", { "var1" => 1 }))
      .to eq "premier"
    expect(c.populate("ordinal_num_woman_blank", { "var1" => 1 }))
      .to eq "1re"
    expect(c.populate("ordinal_word_woman_blank", { "var1" => 1 }))
      .to eq "première"
    expect(c.populate("ordinal_num_blank_nsg", { "var1" => 31 }))
      .to eq "31es"
    expect(c.populate("ordinal_word_blank_nsg", { "var1" => 31 }))
      .to eq "trente-et-unièmes"
    expect(c.populate("ordinal_num_masc_pl", { "var1" => 1 }))
      .to eq "1ers"
    expect(c.populate("ordinal_word_masc_pl", { "var1" => 1 }))
      .to eq "premiers"
  end

  it "uses Liquid date_i18n filter" do
    c = Metanorma::I18n.new("en", "Latn", i18nyaml: "spec/isodoc_i18n/assets/new.yaml")
    d = { "var1" => "2024-09-30" }
    expect(c.populate("date_i18n_plain", d))
      .to eq "2024-09-30"
    expect(c.populate("date_i18n_long_en", d))
      .to eq "30 September 2024"
    expect(c.populate("date_i18n_roman_month", d))
      .to eq "30.IX.2024"
    expect(c.populate("date_i18n_ja_arabic", d))
      .to eq "令和6年9月30日"
    expect(c.populate("date_i18n_ja_spellout", d))
      .to eq "令和六年九月三十日"
    expect(c.populate("date_i18n_calendar_override", d))
      .to eq "令和6年9月30日"
    expect(c.populate("date_i18n_empty", {}))
      .to eq "[]"
  end

  it "switches between multiple i18n instances correctly" do
    # Create two instances with different languages
    # Both use the new.yaml which has inflection definitions
    c_fr = Metanorma::I18n.new("fr", "Latn", i18nyaml: "spec/isodoc_i18n/assets/new.yaml")
    c_en = Metanorma::I18n.new("en", "Latn", i18nyaml: "spec/isodoc_i18n/assets/new.yaml")

    # Test alternating between instances using inflect filter
    # Each instance should use its own inflection rules
    expect(c_fr.populate("man_liquid"))
      .to eq "virem"
    expect(c_en.populate("man_liquid"))
      .to eq "virem"

    # Test with ordinals - French has proper ordinal support
    expect(c_fr.populate("ordinal_num_blank_blank", { "var1" => 31 }))
      .to eq "31e"
    expect(c_fr.populate("ordinal_num_man_blank", { "var1" => 1 }))
      .to eq "1er"

    # Switch back and forth rapidly
    expect(c_en.populate("woman_liquid"))
      .to eq "mulieris"
    expect(c_fr.populate("woman_liquid"))
      .to eq "mulieris"

    # Test ordinal words
    expect(c_fr.populate("ordinal_word_blank_blank", { "var1" => 31 }))
      .to eq "trente-et-unième"
    expect(c_fr.populate("ordinal_word_woman_blank", { "var1" => 1 }))
      .to eq "première"
    expect(c_fr.populate("ordinal_num_woman_blank", { "var1" => 1 }))
      .to eq "1re"

    # Final check to ensure instance switching works
    expect(c_en.populate("women_liquid"))
      .to eq "mulierum"
    expect(c_fr.populate("women_liquid"))
      .to eq "mulierum"
  end

  it "maps language and script via yaml_lang for flavor I18n subclasses" do
    c = Metanorma::I18n.new("en", "Latn")
    expect(c.yaml_lang("en", "Latn")).to eq "en"
    expect(c.yaml_lang("fr", "Latn")).to eq "fr"
    expect(c.yaml_lang("ja", "Jpan")).to eq "ja"
    expect(c.yaml_lang("zh", "Hans")).to eq "zh-Hans"
    expect(c.yaml_lang("zh", "Hant")).to eq "zh-Hant"
    expect(c.yaml_lang("zh", nil)).to eq "zh-Hans"
    expect(c.yaml_lang("tlh", "Klin")).to be_nil

    flavor_i18n = Class.new(Metanorma::I18n) do
      def load_yaml1(lang, script)
        @resolved_yaml_lang = yaml_lang(lang, script)
        super
      end

      attr_reader :resolved_yaml_lang
    end

    sub = flavor_i18n.new("en", "Latn")
    expect(sub.resolved_yaml_lang).to eq "en"
  end
end

RSpec.describe "CJK decimal guard" do
  it "does not convert periods between digits to full-width" do
    yaml = File.expand_path("assets/zh-Hans.yaml", __dir__)
    i18n = Metanorma::I18n.new("zh", "Hans", i18nyaml: yaml)
    out = i18n.l10n("IFC2x3 CV2.0", "zh", "Hans")
    expect(out).to eq("IFC2x3 CV2.0")
    out = i18n.l10n("标准说明 1.0 版", "zh", "Hans")
    expect(out).to include("1.0")
    expect(out).not_to include("1。0")
  end

  it "still converts sentence periods and number dashes in CJK context" do
    yaml = File.expand_path("assets/zh-Hans.yaml", __dir__)
    i18n = Metanorma::I18n.new("zh", "Hans", i18nyaml: yaml)
    out = i18n.l10n("文档结束. 下一个", "zh", "Hans")
    expect(out).to include("。")
    out = i18n.l10n("算3–9", "zh", "Hans")
    expect(out).to include("3〜9")
  end
end
