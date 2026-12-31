# frozen_string_literal: true

require "spec_helper"
require "metanorma/core"

RSpec.describe Metanorma::Core::Flavors do
  before do
    @flavor_floor = described_class.table
                                .instance_variable_get(:@flavors).length
  end

  after do
    flavors = described_class.table.instance_variable_get(:@flavors)
    flavors.pop while flavors.length > @flavor_floor
  end

  it "registers and resolves flavors" do
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_flavor, model_root: "String", renderers: { html: Object },
    ))
    expect(described_class.find(:rspec_flavor)).not_to be_nil
    expect(described_class.renderer_for("", format: :html)).to eq(Object)
  end

  it "treats a model root that raises while loading as unresolved" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "rspec_broken_flavor_model_root.rb")
      File.write(path, "class RspecBrokenFlavorModelRoot < RspecMissingFlavorSuperclass\nend\n")
      Object.autoload(:RspecBrokenFlavorModelRoot, path)

      broken = Metanorma::Core::Flavor.new(
        name: :rspec_broken, model_root: "RspecBrokenFlavorModelRoot",
        renderers: { html: ->(_doc, **_o) { :broken } },
      )
      described_class.register(Metanorma::Core::Flavor.new(
        name: :rspec_flavor, model_root: "String", renderers: { html: Object },
      ))
      described_class.register(broken)

      document = Class.new(String).new("")
      expect { expect(broken.model_root_class).to be_nil }
        .to output(/flavor :rspec_broken model root/).to_stderr
      expect { expect(broken.matches?(String, document)).to be(false) }
        .to output(/flavor :rspec_broken model root/).to_stderr
      expect { expect(described_class.flavor_for(document).name).to eq(:rspec_flavor) }
        .to output(/flavor :rspec_broken model root/).to_stderr
    ensure
      if Object.const_defined?(:RspecBrokenFlavorModelRoot, false)
        Object.send(:remove_const, :RspecBrokenFlavorModelRoot)
      end
    end
  end

  it "does not cache a model root lookup that failed to load" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "rspec_broken_flavor_model_root.rb")
      File.write(path, "class RspecBrokenFlavorModelRoot < RspecMissingFlavorSuperclass\nend\n")
      Object.autoload(:RspecBrokenFlavorModelRoot, path)
      flavor = Metanorma::Core::Flavor.new(
        name: :rspec_broken, model_root: "RspecBrokenFlavorModelRoot",
      )

      expect { expect(flavor.model_root_class).to be_nil }
        .to output(/flavor :rspec_broken model root/).to_stderr

      Object.send(:remove_const, :RspecBrokenFlavorModelRoot)
      fixed = Module.new
      Object.const_set(:RspecBrokenFlavorModelRoot, fixed)
      expect(flavor.model_root_class).to equal(fixed)
    ensure
      if Object.const_defined?(:RspecBrokenFlavorModelRoot, false)
        Object.send(:remove_const, :RspecBrokenFlavorModelRoot)
      end
    end
  end

  it "chains tastes to canonical flavors" do
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_flavor, model_root: "String", renderers: { html: Object },
    ))
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_taste, base_flavor: :rspec_flavor,
    ))
    canonical = described_class.table.canonical(:rspec_taste)
    expect(canonical.name).to eq(:rspec_flavor)
    expect(described_class.tastes_of(:rspec_flavor).map(&:name)).to eq([:rspec_taste])
  end

  it "falls through a taste without renderers to the base flavor" do
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_flavor, model_root: "String", renderers: { html: Object },
    ))
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_taste, base_flavor: :rspec_flavor, model_root: "String",
      renderers: { html: ->(_doc, **_o) { nil } },
    ))
    expect(described_class.renderer_for("", format: :html)).to eq(Object)
  end

  it "resolves a taste over its base regardless of registration order" do
    # Production inversion: metanorma-taste loads before the base flavor
    # gem self-registers, so the taste sits BEFORE its base in the table.
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_taste, base_flavor: :rspec_flavor, model_root: "String",
      renderers: { html: ->(_doc, **_o) { :taste_renderer } },
    ))
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_flavor, model_root: "String", renderers: { html: Object },
    ))
    expect(described_class.flavor_for("").name).to eq(:rspec_taste)
    expect(described_class.renderer_for("", format: :html)).to eq(:taste_renderer)
  end

  it "falls through a base-registered-last taste without renderers" do
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_taste, base_flavor: :rspec_flavor, model_root: "String",
      renderers: { html: ->(_doc, **_o) { nil } },
    ))
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_flavor, model_root: "String", renderers: { html: Object },
    ))
    expect(described_class.renderer_for("", format: :html)).to eq(Object)
  end

  it "discriminates same-base tastes by the bibdata publisher" do
    role = Struct.new(:type)
    org = Struct.new(:abbreviation)
    contributor = Struct.new(:role, :organization)
    bibdata = Struct.new(:contributor)
    bib = bibdata.new([contributor.new([role.new("author")], org.new("WMO"))])
    document = Class.new(String).new("")
    document.define_singleton_method(:bibdata) { bib }

    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_taste, base_flavor: :rspec_flavor, model_root: "String",
      publisher_abbr: "IALA",
    ))
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_taste2, base_flavor: :rspec_flavor, model_root: "String",
      publisher_abbr: "WMO",
    ))
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_flavor, model_root: "String", renderers: { html: Object },
    ))
    expect(described_class.flavor_for(document).name).to eq(:rspec_taste2)
  end

  it "does not claim a document whose bibdata names no author abbreviation" do
    role = Struct.new(:type)
    org = Struct.new(:abbreviation)
    contributor = Struct.new(:role, :organization)
    bibdata = Struct.new(:contributor)
    bib = bibdata.new([contributor.new([role.new("author")], org.new(nil))])
    document = Class.new(String).new("")
    document.define_singleton_method(:bibdata) { bib }

    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_taste, base_flavor: :rspec_flavor, model_root: "String",
      publisher_abbr: "IALA",
    ))
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_flavor, model_root: "String", renderers: { html: Object },
    ))
    expect(described_class.flavor_for(document).name).to eq(:rspec_flavor)
  end

  it "does not claim a document that has no bibdata" do
    document = Class.new(String).new("")
    document.define_singleton_method(:bibdata) { nil }

    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_taste, base_flavor: :rspec_flavor, model_root: "String",
      publisher_abbr: "IALA",
      renderers: { html: ->(_doc, **_o) { :taste_renderer } },
    ))
    described_class.register(Metanorma::Core::Flavor.new(
      name: :rspec_flavor, model_root: "String", renderers: { html: Object },
    ))
    expect(described_class.flavor_for(document).name).to eq(:rspec_flavor)
    expect(described_class.renderer_for(document, format: :html)).to eq(Object)
  end

  # A flavor's label style is a profile path, or a resolver selecting
  # the profile by the document (a document family that numbers its own
  # way, as IHO's S-4 Part documents do).
  module RspecLabelStyles
    DEFAULT = "default_label_style.lml".freeze
    S4 = "s4_label_style.lml".freeze

    RESOLVER = ->(document) { document.nil? ? DEFAULT : S4 }
  end

  it "answers a declared profile path for every document" do
    flavor = Metanorma::Core::Flavor.new(name: :rspec_flavor, model_root: "String",
                                         label_style: RspecLabelStyles::DEFAULT)
    expect(flavor.label_style_for(nil)).to eq(RspecLabelStyles::DEFAULT)
    expect(flavor.label_style_for("document")).to eq(RspecLabelStyles::DEFAULT)
  end

  it "lets a flavor select its profile by the document" do
    flavor = Metanorma::Core::Flavor.new(name: :rspec_flavor, model_root: "String",
                                         label_style: RspecLabelStyles::RESOLVER)
    expect(flavor.label_style_for(nil)).to eq(RspecLabelStyles::DEFAULT)
    expect(flavor.label_style_for("document")).to eq(RspecLabelStyles::S4)
  end

  it "declares no label style by default" do
    flavor = Metanorma::Core::Flavor.new(name: :rspec_flavor, model_root: "String")
    expect(flavor.label_style_for("document")).to be_nil
  end

  it "publishes a shareable resolver, and the default profile of one that is not" do
    shareable = Metanorma::Core::Flavor.new(name: :rspec_flavor, model_root: "String",
                                            label_style: RspecLabelStyles::RESOLVER)
    descriptor = described_class.send(:flavor_descriptor, shareable)
    expect(descriptor[:label_style].call("document")).to eq(RspecLabelStyles::S4)

    captured = +"captured.lml"
    unshareable = Metanorma::Core::Flavor.new(name: :rspec_flavor, model_root: "String",
                                              label_style: ->(_document) { captured })
    descriptor = described_class.send(:flavor_descriptor, unshareable)
    expect(descriptor[:label_style]).to eq("captured.lml")
  end
end
