# frozen_string_literal: true

require "spec_helper"

# metanorma parses with Moxml (leptris); Nokogiri is not a dependency of
# this gem. Neither lib nor spec code may require or name it.
RSpec.describe Metanorma do
  def source_files
    Dir[File.expand_path("../../{lib,spec}/**/*.{rb,rake}", __dir__)]
  end

  it "does not use Nokogiri in lib or spec" do
    # Built from its parts so this file's own pattern text does not match.
    name = %w[Noko giri].join
    use = /^[^#\n]*(?:require ["']#{name}|\b#{name}::)/
    expect(source_files
      .select { |file| File.read(file, encoding: "UTF-8").match?(use) })
      .to be_empty
  end
end
