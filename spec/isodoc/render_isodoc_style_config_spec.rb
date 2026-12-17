require "spec_helper"
require "tmpdir"

RSpec.describe Relaton::Render::IsoDoc::General do
  def write_file(dir, name, content)
    path = File.join(dir, name)
    File.write(path, content)
    path
  end

  def item
    Relaton::Bib::Item.from_xml(<<~XML)
      <bibitem type="book">
        <title type="main">A title</title>
        <docidentifier type="ISBN">978-0-00-000000-0</docidentifier>
        <date type="published"><on>2020</on></date>
      </bibitem>
    XML
  end

  it "takes a CitationStyle instance passed as relaton-render-config" do
    Dir.mktmpdir do |dir|
      path = write_file(dir, "style.yml", <<~YAML)
        name: "Test PDFA style"
        extends: author-date
        templates:
          titleOpen: "<strong>"
          titleClose: "</strong>"
        perType:
          - type: monograph
            template: "CUSTOM {{title}}"
      YAML
      renderer = described_class.new(language: "en", config: path)
      expect(renderer.render(item)).to include("CUSTOM <strong>A title</strong>")
    end
  end

  it "keeps ignoring a retired 1.x liquid config and uses the IsoDoc style" do
    Dir.mktmpdir do |dir|
      path = write_file(dir, "config.yml", <<~YAML)
        nametemplate:
          one: "{{surname}}"
      YAML
      renderer = described_class.new(language: "en", config: path)
      expect(renderer.render(item)).to include("<em>A title</em>")
    end
  end
end
