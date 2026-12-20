# frozen_string_literal: true

require "spec_helper"
require "cgi"
require "metanorma/html"
require "metanorma/core/document_html_converter"

# End to end: a real taste document (base model root, bibdata author
# abbreviation = the taste's publisher_abbr) resolves to the taste in the
# flavor table, and the HTML engine, given no theme option, renders that
# taste's theme rather than its base flavor's. Base flavors keep their own.
# It spans the flavor table, the theme loader and the HTML converter, so it
# names the behaviour rather than one class.
RSpec.describe "taste and flavor HTML theme resolution" do # rubocop:disable RSpec/DescribeClass
  let(:flavors) { Metanorma::Core::Flavors }

  def presentation_xml(root_class, publisher_abbr: nil)
    contributor = if publisher_abbr
                    "<contributor><role type=\"author\"/><organization>" \
                      "<name>Publisher</name>" \
                      "<abbreviation>#{publisher_abbr}</abbreviation>" \
                      "</organization></contributor>"
                  end
    namespace = root_class.mappings_for(:xml).namespace_uri
    <<~XML
      <metanorma xmlns="#{namespace}" type="presentation">
        <bibdata type="standard"><title language="en">Theme candidate</title><docidentifier>TEST 1</docidentifier>#{contributor}<language>en</language><script>Latn</script></bibdata>
        <sections><clause id="scope"><fmt-title>1 Scope</fmt-title><p id="sample">Theme resolution sentinel</p></clause></sections>
      </metanorma>
    XML
  end

  # A theme may extend a parent shipped by a flavor gem outside this
  # bundle (oiml-cs extends oiml, registered by metanorma-oiml): that is
  # a missing gem here, not a resolution fault. Its own name missing is.
  def load_theme(name)
    Metanorma::Html::Theme.load(name)
  rescue ArgumentError => e
    parent = e.message[/\AUnknown HTML theme: (\S+)/, 1]
    raise if parent.nil? || parent == name.to_s

    skip "#{name}: parent theme #{parent} is not loaded in this bundle"
  end

  def render(flavor_name, xml)
    Metanorma::Core::DocumentHtmlConverter.new(flavor_name)
      .configure(lang: "en", script: "Latn")
      .convert("unused.presentation.xml", xml, true)
  end

  # The model root the entry (or its base) declares, for the skip reason.
  def declared_root(name)
    entry = flavors.find(name)
    base = entry&.base_flavor && flavors.find(entry.base_flavor)
    entry&.model_root || base&.model_root
  end

  shared_examples "renders its own theme" do |name, publisher_abbr|
    let(:root_class) { flavors.model_root_class_for(name) }
    let(:xml) { presentation_xml(root_class, publisher_abbr: publisher_abbr) }
    let(:theme) { load_theme(name) }
    let(:html) { render(name, xml) }

    before do
      unless root_class
        root = declared_root(name) || "(flavor not registered)"
        skip "#{name}: model root #{root} is not loaded in this bundle"
      end
    end

    it "is the flavor the table resolves for the document" do
      expect(flavors.flavor_for(root_class.from_xml(xml))&.name)
        .to eq(name)
    end

    it "renders the theme's CSS root with no theme option" do
      expect(html).to include(theme.to_css_root)
    end

    it "renders the theme's publisher name with no theme option" do
      skip "#{name}: theme names no publisher" unless theme.publisher_name

      expect(html).to include(CGI.escapeHTML(theme.publisher_name))
    end
  end

  describe "registered tastes" do
    it "registers at least one taste" do
      expect(flavors.available_tastes).not_to be_empty
    end

    Metanorma::Core::Flavors.available_tastes.each do |name|
      context name.to_s do
        let(:taste) { flavors.find(name) }

        it "carries a publisher abbreviation to tell its documents apart" do
          expect(taste.publisher_abbr.to_s).not_to be_empty
        end

        it "loads its own HTML theme" do
          expect(load_theme(name)).to be_a(Metanorma::Html::Theme)
        end

        it "has a theme distinct from its base flavor's" do
          own = load_theme(name)
          base = load_theme(taste.base_flavor)
          expect([own.to_css_root, own.publisher_name])
            .not_to eq([base.to_css_root, base.publisher_name])
        end

        it_behaves_like "renders its own theme", name,
                        Metanorma::Core::Flavors.find(name).publisher_abbr
      end
    end
  end

  describe "base flavors" do
    %i[iso iho ribose generic standoc].each do |name|
      context name.to_s do
        it_behaves_like "renders its own theme", name, nil
      end
    end
  end
end
