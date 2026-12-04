# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Standoc::Cleanup do
  describe "CLEANUP_PASSES" do
    subject(:passes) { described_class::CLEANUP_PASSES }

    it "is frozen and non-empty" do
      expect(passes).to be_frozen
      expect(passes).not_to be_empty
    end

    it "names only public cleanup methods" do
      missing = passes.reject { |name| described_class.public_method_defined?(name) }
      expect(missing).to be_empty
    end

    it "applies passes in the recorded order, with repeats preserved" do
      expect(passes.first).to eq(:element_name_cleanup)
      expect(passes.last).to eq(:metadata_cleanup_final)
      expect(passes.count(:element_name_cleanup)).to eq(3)
      expect(passes.count(:xref_cleanup)).to eq(2)
    end
  end
end
