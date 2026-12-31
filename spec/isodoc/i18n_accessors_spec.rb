require "spec_helper"

RSpec.describe Metanorma::I18n do
  describe "label accessors" do
    it "predefines the shipped packs' accessors as real methods" do
      described_class.define_pack_label_accessors!
      i18n = described_class.new("en", nil)
      expect(i18n.index).to be_a(String)
      expect(i18n.method(:index).owner).to eq(described_class)
    end

    it "resolves a label key added after init through method_missing" do
      i18n = described_class.new("en", nil)
      i18n.set("brand_new_label_key", "hello")
      expect(i18n.brand_new_label_key).to eq("hello")
      expect(i18n).to respond_to(:brand_new_label_key)
    end

    it "still raises NoMethodError for unknown methods" do
      i18n = described_class.new("en", nil)
      expect { i18n.no_such_method_at_all }.to raise_error(NoMethodError)
    end
  end
end
