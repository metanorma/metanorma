# frozen_string_literal: true

require "spec_helper"

# FontistHelper and FontWeights are registered when lib/metanorma/util.rb
# loads. metanorma-core defines Metanorma::Util without them, so a
# registration that depends on an autoload declared before the module exists
# is lost on every path that reaches the core first (the NameError of
# 2.5.34). Each path loads in its own process, because the order is global.
RSpec.describe "Util member registration" do
  def fontist_helper_name_through(*requires)
    program = "#{requires.map { |r| "require #{r.inspect}" }.join("; ")}; " \
              "print Metanorma::Util::FontistHelper.name"
    output = IO.popen([Gem.ruby, "-e", program], err: [:child, :out], &:read)
    [$CHILD_STATUS.success?, output]
  end

  it "follows the compile legs when the entry file is not loaded" do
    expect(fontist_helper_name_through("metanorma/compile/compile"))
      .to eq([true, "Metanorma::Util::FontistHelper"])
  end

  it "follows the collection renderer when the entry file is not loaded" do
    expect(fontist_helper_name_through("metanorma/collection/renderer/renderer"))
      .to eq([true, "Metanorma::Util::FontistHelper"])
  end

  it "follows the entry file when metanorma-core loaded first" do
    expect(fontist_helper_name_through("metanorma-core", "metanorma"))
      .to eq([true, "Metanorma::Util::FontistHelper"])
  end
end
