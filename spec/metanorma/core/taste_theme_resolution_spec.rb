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

  # Flavor gems are consumer-declared, not this gem's dependencies
  # (spec/support/legacy_spec_sandbox.rb): an example that needs one skips
  # when it is missing. Flavors this gem ships (standoc, generic) never skip.
  def require_flavour(gem)
    return if LegacySpecSandbox.flavour_in_bundle?(gem)

    skip "#{gem} is not in this bundle: the flavour is consumer-declared"
  end

  # The flavor gem that owns the model root of a taste or base flavor.
  def root_gem(name)
    base = Metanorma::Core::Flavors.find(name)&.base_flavor || name
    gem = "metanorma-#{base}"
    gem if LegacySpecSandbox::CONSUMER_FLAVOURS.include?(gem)
  end

  # A theme may extend a parent shipped by a flavor gem (oiml-cs extends
  # oiml, registered by metanorma-oiml): skip only when that gem is missing.
  def load_theme(name)
    Metanorma::Html::Theme.load(name)
  rescue ArgumentError => e
    parent = e.message[/\AUnknown HTML theme: (\S+)/, 1]
    gem = "metanorma-#{parent}"
    raise if parent.nil? || parent == name.to_s ||
      !LegacySpecSandbox::CONSUMER_FLAVOURS.include?(gem)

    require_flavour(gem)
    Metanorma::Html::Theme.load(name)
  end

  def render(flavor_name, xml)
    Metanorma::Core::DocumentHtmlConverter.new(flavor_name)
      .configure(lang: "en", script: "Latn")
      .convert("unused.presentation.xml", xml, true)
  end

  shared_examples "renders its own theme" do |name, publisher_abbr|
    let(:root_class) { flavors.model_root_class_for(name) }
    let(:xml) { presentation_xml(root_class, publisher_abbr: publisher_abbr) }
    let(:theme) { load_theme(name) }
    let(:html) { render(name, xml) }

    before do
      gem = root_gem(name)
      require_flavour(gem) if gem
    end

    it "has a loaded model root" do
      expect(root_class).not_to be_nil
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
