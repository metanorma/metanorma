# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"

# metanorma-taste registers its themes while metanorma-core loads, which
# happens inside `require "metanorma/html"`: the theme seam must be there
# by then, or swf and pdfa raise "Unknown HTML theme".
RSpec.describe "metanorma-taste theme registration" do
  def load_taste_themes_after(entry)
    lib = File.expand_path("../../../lib", __dir__)
    script = <<~RUBY
      require "#{entry}"
      require "metanorma/html"
      Metanorma::Html::Theme.load("swf")
    RUBY
    Open3.capture2e(RbConfig.ruby, "-I", lib, "-e", script)
  end

  %w[metanorma/document metanorma/html].each do |entry|
    it "resolves the taste themes when #{entry} loads first" do
      output, status = load_taste_themes_after(entry)
      expect(status).to be_success, output
    end
  end
end
