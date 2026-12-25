# frozen_string_literal: true

require "spec_helper"

# Nokogiri is a development dependency only: code in lib that needs it works
# here, where the specs load it, and fails in an installed gem.
RSpec.describe Metanorma do
  # The spec helpers are loaded by spec suites and name it in messages.
  def lib_files
    Dir[File.expand_path("../../lib/**/*.rb", __dir__)]
      .grep_v(%r{/isodoc/spec_helpers/})
  end

  it "does not use Nokogiri, which the gem does not install" do
    use = /^[^#\n]*(?:require ["']nokogiri|\bNokogiri::)/
    expect(lib_files
      .select { |file| File.read(file, encoding: "UTF-8").match?(use) })
      .to be_empty
  end
end
