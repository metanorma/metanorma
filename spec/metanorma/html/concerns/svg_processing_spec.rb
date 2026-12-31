# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma/html"

# rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
RSpec.describe Metanorma::Html::Concerns::SvgProcessing do
  around do |example|
    saved = Metanorma::Context.current
    Metanorma::Context.current = Metanorma::Context.new
    example.run
  ensure
    Metanorma::Context.current = saved
  end

  let(:dir) { Dir.mktmpdir("logo-cache") }

  after { FileUtils.remove_entry(dir) }

  def write_logo(path, radius)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, <<~SVG)
      <?xml version="1.0"?>
      <!-- probe -->
      <svg xmlns="http://www.w3.org/2000/svg" width="10" height="10" id="root"><circle r="#{radius}"/></svg>
    SVG
  end

  def renderer_for(dir)
    File.write(File.join(dir, "theme.yaml"), "{}\n")
    renderer = Metanorma::Html::BaseRenderer.new
    renderer.theme = Metanorma::Html::Theme.from_theme_dir(dir)
    renderer
  end

  it "normalizes a logo and reuses it while path, mtime and height match" do
    path = File.join(dir, "assets", "probe.svg")
    write_logo(path, 1)
    t1 = Time.at(1_700_000_000)
    File.utime(t1, t1, path)
    renderer = renderer_for(dir)

    first = renderer.load_logo_svg("probe.svg", height: 16)
    expect(first).to include('class="header-logo"')
    expect(first).to include('height="16"')
    expect(first).to include('r="1"')
    expect(first).not_to include('width="10"')
    expect(first).not_to include('id="root"')
    expect(renderer.load_logo_svg("probe.svg", height: 16)).to equal(first)

    # Different content at the same mtime is the same cache entry.
    write_logo(path, 2)
    File.utime(t1, t1, path)
    expect(renderer.load_logo_svg("probe.svg", height: 16)).to equal(first)

    # A new mtime invalidates the entry.
    write_logo(path, 3)
    t2 = Time.at(1_700_000_100)
    File.utime(t2, t2, path)
    refreshed = renderer.load_logo_svg("probe.svg", height: 16)
    expect(refreshed).not_to equal(first)
    expect(refreshed).to include('r="3"')

    tall = renderer.load_logo_svg("probe.svg", height: 24)
    expect(tall).not_to equal(refreshed)
    expect(tall).to include('height="24"')
  end

  it "returns nil for a missing logo" do
    renderer = renderer_for(dir)
    expect(renderer.load_logo_svg("absent.svg")).to be_nil
  end
end
