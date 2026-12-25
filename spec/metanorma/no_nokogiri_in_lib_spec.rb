# frozen_string_literal: true

require "spec_helper"

# metanorma/core loads Nokogiri for the flavor gems alone, until they are
# ported to Moxml. Core code that needs it would break when that line goes.
RSpec.describe Metanorma do
  # The spec helpers are loaded by spec suites and name it in messages.
  # The SVG mapping hands Vectory the Nokogiri document that it reads.
  def lib_files
    Dir[File.expand_path("../../lib/**/*.rb", __dir__)]
      .grep_v(%r{/isodoc/spec_helpers/|/metanorma/core\.rb\z|/renderer/svg\.rb\z})
  end

  it "does not use Nokogiri itself" do
    use = /^[^#\n]*(?:require ["']nokogiri|\bNokogiri::)/
    expect(lib_files
      .select { |file| File.read(file, encoding: "UTF-8").match?(use) })
      .to be_empty
  end
end
