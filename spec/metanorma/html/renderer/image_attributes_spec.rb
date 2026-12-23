# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require "spec_helper"
require "metanorma/html"

# HTML width/height attributes accept non-negative integers only; the
# document's dimensions in CSS units (mm, %) are carried in the style
# attribute, and an inline SVG gets its declared size on the wrapper plus
# an accessible name from the image's alt text.
RSpec.describe "HTML renderer image dimensions and inline SVG" do
  def render_figure(image, localdir: nil)
    render_figures(image, localdir: localdir)
  end

  def render_figures(*images, localdir: nil)
    figures = images.each_with_index.map do |image, i|
      %(<figure id="f#{i}">#{image}</figure>)
    end.join("\n")
    root = Metanorma::Standoc::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">Doc</title><language>en</language></bibdata>
        <sections><clause id="c"><title>C</title>
          #{figures}
        </clause></sections>
      </metanorma>
    XML
    Metanorma::Html::StandardRenderer.new.generate_full_document(
      root, localdir: localdir,
    )
  end

  def raster(attrs)
    %(<image mimetype="image/png" src="data:image/png;base64,AAAA" ) +
      %(alt="A picture" #{attrs}/>)
  end

  def img_tag(html)
    html[%r{<img[^>]*alt="A picture"[^>]*>}]
  end

  def figure_svg_span(html)
    html[%r{<span[^>]*class="figure-svg"[^>]*>}]
  end

  def figure_svg_content(html)
    html[%r{<span[^>]*class="figure-svg"[^>]*>(.*?)</span>}m, 1]
  end

  it "moves millimetre dimensions to the style attribute" do
    html = render_figure(raster(%(width="77.2mm" height="auto")))

    aggregate_failures do
      expect(img_tag(html)).to include(%(style="width: 77.2mm"))
      expect(img_tag(html)).not_to include(%(width="77.2mm"))
      expect(img_tag(html)).not_to include(%(height="auto"))
    end
  end

  it "keeps integer pixel dimensions as width and height attributes" do
    tag = img_tag(render_figure(raster(%(width="37" height="37"))))

    aggregate_failures do
      expect(tag).to include(%(width="37"))
      expect(tag).to include(%(height="37"))
      expect(tag).not_to include("style=")
    end
  end

  it "eager-loads the first image and defers lazy decoding for the rest" do
    html = render_figures(raster(%(width="37" height="37")),
                          raster(%(width="37" height="37")))
    tags = html.scan(%r{<img[^>]*alt="A picture"[^>]*>})

    aggregate_failures do
      expect(tags[0]).to include(%(loading="eager"))
      expect(tags[1]).to include(%(loading="lazy"))
      expect(tags[1]).to include(%(decoding="async"))
    end
  end

  it "reserves the aspect ratio from a local image's intrinsic size" do
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "images"))
      File.binwrite(File.join(dir, "images", "fig.png"), png_header(3, 2))
      image = %(<image mimetype="image/png" src="images/fig.png" ) +
        %(alt="A picture" width="77.2mm" height="auto"/>)
      tag = img_tag(render_figure(image, localdir: dir))

      aggregate_failures do
        expect(tag).to include(%(width="3"))
        expect(tag).to include(%(height="2"))
        expect(tag).to include(%(style="width: 77.2mm"))
      end
    end
  end

  def png_header(width, height)
    "\x89PNG\r\n\x1A\n".b + [13].pack("N") + "IHDR" +
      [width, height].pack("NN") + "\x08\x06\x00\x00\x00".b
  end

  it "omits auto dimensions" do
    tag = img_tag(render_figure(raster(%(width="auto" height="auto"))))

    aggregate_failures do
      expect(tag).not_to be_nil
      expect(tag).not_to include(%(width="auto"))
      expect(tag).not_to include(%(height="auto"))
    end
  end

  def inline_svg(image_attrs: %(width="22mm" height="22mm"), alt: "QR code",
                 svg_attrs: %(width="22mm" height="22mm" preserveaspectratio="xMidYMin slice"))
    render_figure(
      %(<image src="" mimetype="image/svg+xml" alt="#{alt}" #{image_attrs}>) +
        %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 37 37" #{svg_attrs}>) +
        %(<rect width="37" height="37" fill="#fff"/></svg></image>),
    )
  end

  it "sizes the inline SVG on its wrapper and names it from the alt text" do
    html = inline_svg
    span = figure_svg_span(html)
    content = figure_svg_content(html)

    aggregate_failures do
      expect(span).to include(%(style="width: 22mm; height: 22mm"))
      expect(span).to include(%(role="img"))
      expect(span).to include(%(aria-label="QR code"))
      expect(content).not_to include("preserveaspectratio")
      expect(content).not_to include("preserveAspectRatio")
      expect(content).not_to match(/<svg[^>]*\swidth=/)
      expect(content).not_to match(/<svg[^>]*\sheight=/)
    end
  end

  it "strips camel-case preserveAspectRatio from the inline SVG" do
    content = figure_svg_content(
      inline_svg(svg_attrs: %(preserveAspectRatio="xMidYMin slice")),
    )

    expect(content).not_to include("preserveAspectRatio")
  end

  it "emits no role or label for an inline SVG without alt text" do
    span = figure_svg_span(inline_svg(alt: ""))

    aggregate_failures do
      expect(span).not_to be_nil
      expect(span).not_to include(%(role="img"))
      expect(span).not_to include("aria-label")
    end
  end

  it "leaves an auto-sized inline SVG without a wrapper width" do
    span = figure_svg_span(
      inline_svg(image_attrs: %(width="auto" height="auto"),
                 svg_attrs: %(preserveAspectRatio="xMidYMin slice")),
    )

    expect(span).not_to include("style=")
  end

  it "falls back to the SVG root dimensions when the image has none" do
    html = inline_svg(image_attrs: "")

    expect(figure_svg_span(html))
      .to include(%(style="width: 22mm; height: 22mm"))
  end
end
