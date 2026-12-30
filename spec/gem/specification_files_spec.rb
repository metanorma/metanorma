# frozen_string_literal: true

require "spec_helper"

RSpec.describe Gem::Specification, "#files" do
  it "keeps generated parity coverage out of the metanorma gem" do
    Dir.chdir(File.expand_path("../..", __dir__)) do
      files = described_class.load("metanorma.gemspec").files
      expect(files.grep(%r{\Atmp/parity-coverage/})).to be_empty
    end
  end

  it "keeps generated diagnostics out of the metanorma gem" do
    Dir.chdir(File.expand_path("../..", __dir__)) do
      files = described_class.load("metanorma.gemspec").files
      expect(files.grep(/\.diagnostics\.json\z/)).to be_empty
    end
  end
end
