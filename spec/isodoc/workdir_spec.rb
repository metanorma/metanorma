require "spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe "work root lifecycle" do
  # The compile driver supplies the work root and owns its lifecycle; a
  # standalone converter owns an isolated root, removed with the conversion.
  let(:presxml) do
    <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
        <bibdata>
          <title language="en" type="main">Synthetic document</title>
          <docidentifier type="ISO">99999</docidentifier>
          <edition>1</edition>
          <language>en</language>
          <script>Latn</script>
          <status><stage>60</stage><substage>60</substage></status>
        </bibdata>
        <sections>
          <clause id="scope" obligation="normative" displayorder="1">
            <fmt-title depth="1" id="_scope_title">Scope</fmt-title>
            <p id="p-scope">This document is a synthetic test.</p>
          </clause>
        </sections>
      </iso-standard>
    XML
  end

  def compile_in(workdir: nil, debug: false)
    opts = {}
    opts[:workdir] = workdir if workdir
    Dir.mktmpdir("isodoc-work") do |outdir|
      Dir.chdir(outdir) do
        converter = IsoDoc::HtmlConvert.new(opts)
        yield converter.convert("test", presxml, debug), outdir, converter
      end
    end
  end

  it "uses a driver-supplied work root and leaves it in place" do
    Dir.mktmpdir("isodoc-root") do |root|
      compile_in(workdir: root) do |_ret, outdir|
        expect(Dir.exist?(File.join(root, "assets"))).to be(true)
        expect(Dir.exist?(File.join(root, "html_convert", "files")))
          .to be(true)
        expect(File.exist?(File.join(outdir, "test.html"))).to be(true)
        # the root survives the conversion: the driver tears it down
        expect(Dir.exist?(root)).to be(true)
      end
    end
  end

  it "removes a converter-derived root with the conversion" do
    compile_in do |_ret, outdir, converter|
      expect(File.exist?(File.join(outdir, "test.html"))).to be(true)
      expect(Dir.exist?(File.dirname(converter.leg_workdir))).to be(false)
    end
  end

  it "renders without creating work root content in debug mode" do
    compile_in(debug: true) do |result, _outdir, converter|
      expect(result).to include("Scope")
      expect(Dir.exist?(File.dirname(converter.leg_workdir))).to be(false)
    end
  end

  context "with overlapping Word conversions of identical content" do
    let(:first) { IsoDoc::WordConvert.new({}) }
    let(:second) { IsoDoc::WordConvert.new({}) }
    let(:outdir) { Dir.mktmpdir("isodoc-overlap") }

    before do
      allow(first).to receive(:postprocess).and_wrap_original do |method, *args|
        second.convert(File.join(outdir, "second"), presxml)
        method.call(*args)
      end
      first.convert(File.join(outdir, "first"), presxml)
    end

    after { FileUtils.rm_rf(outdir) }

    it "finishes both conversions" do
      outputs = Dir.glob(File.join(outdir, "*.doc"))
        .map { |path| File.basename(path) }
      expect(outputs).to contain_exactly("first.doc", "second.doc")
    end

    it "isolates their scratch directories" do
      expect(first.leg_workdir).not_to eq(second.leg_workdir)
    end

    it "removes both standalone roots" do
      roots = [first, second].map { |conv| File.dirname(conv.leg_workdir) }
      expect(roots.map { |root| Dir.exist?(root) }).to eq([false, false])
    end
  end

  it "removes its standalone root when postprocessing fails",
     :aggregate_failures do
    converter = IsoDoc::HtmlConvert.new({})
    allow(converter).to receive(:postprocess).and_raise("postprocess failed")

    expect { converter.convert("test", presxml) }
      .to raise_error(RuntimeError, "postprocess failed")
    expect(Dir.exist?(File.dirname(converter.leg_workdir))).to be(false)
  end
end
