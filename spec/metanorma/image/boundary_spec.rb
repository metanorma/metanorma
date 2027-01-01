# frozen_string_literal: true

RSpec.describe "image processing boundary" do
  root = File.expand_path("../../..", __dir__)
  library = File.join(root, "lib")
  adapter = File.join(library, "metanorma", "image")
  retired = %w[Vec tory].join
  direct_libraries = [%w[clar icle].join, %w[eiko gram/svg].join,
                      %w[image _size].join].freeze

  def ruby_sources(root)
    Dir.glob(File.join(root, "{lib,spec}", "**", "*.rb"))
      .reject { |path| path.include?("/fixtures/") }
  end

  it "has no retired vector references in the library, specs or gemspec" do
    files = ruby_sources(root) + [File.join(root, "metanorma.gemspec")]
    files = files.reject { |path| File.expand_path(path) == __FILE__ }
    pattern = Regexp.new(retired, Regexp::IGNORECASE)
    offenders = files.select { |path| File.read(path).match?(pattern) }
    expect(offenders).to be_empty
  end

  it "reaches the direct image libraries only through the image adapter" do
    files = Dir.glob(File.join(library, "**", "*.rb")).reject do |path|
      path == File.join(library, "metanorma", "image.rb") ||
        path.start_with?("#{adapter}/")
    end
    pattern = Regexp.new(
      "^\\s*require\\s+[\"'](?:#{direct_libraries.join("|")})[\"']",
    )
    offenders = files.select { |path| File.read(path).match?(pattern) }
    expect(offenders).to be_empty
  end

  it "does not define the retired vector constant" do
    expect(Object.const_defined?(retired, false)).to be false
  end

  it "exposes the image service entry points from Metanorma::Image" do
    expect(Metanorma::Image).to respond_to(:datauri, :dimensions, :convert,
                                           :svgmap, :disambiguate_ids,
                                           :suffix_ids, :datauri_from_bytes)
  end
end
