require "fileutils"
require "open3"
require "tmpdir"

load File.expand_path("../../script/full_flow_check", __dir__)

RSpec.describe FullFlowCheck do
  let(:script) { File.expand_path("../../script/full_flow_check", __dir__) }

  let(:root) { Dir.mktmpdir("full-flow") }
  # Invoke the Ruby stub explicitly because Windows cannot run a shebang.
  let(:launcher) do
    file = File.join(root, "launcher.rb")
    File.write(file, <<~'RUBY')
      compiler = ARGV.shift
      load ARGV.shift
      Open3.singleton_class.prepend(Module.new do
        define_method(:capture2e) do |env, executable, *args, **options|
          abort "Unexpected compiler: #{executable}" unless executable == "metanorma"
          super(env, RbConfig.ruby, compiler, *args, **options)
        end
      end)
      exit(FullFlowCheck.run?(ARGV))
    RUBY
    file
  end

  after { FileUtils.remove_entry(root) }

  def stub_compiler(source)
    helper = <<~'RUBY'
      require "fileutils"
      def write_artifacts(directory, suffixes)
        FileUtils.mkdir_p(directory)
        suffixes.each do |suffix|
          File.write(File.join(directory, "sample.#{suffix}"), "output")
        end
      end
    RUBY
    File.join(root, "compiler.rb").tap do |file|
      File.write(file, helper + source)
    end
  end

  def run_check(compiler, *args)
    Open3.capture2e({ "TMPDIR" => root }, RbConfig.ruby, launcher, compiler,
                    script, *args,
                    chdir: root)
  end

  # These subprocess examples include the compiler stub and fixture setup.
  # rubocop:disable RSpec/ExampleLength
  it "reports each checkout, keeps the first failure, and exits nonzero" do
    %w[iso iec].each { |flavor| Dir.mkdir(File.join(root, flavor)) }
    bin = stub_compiler(<<~RUBY)
      expected = File.join(Dir.pwd, "_site")
      abort "Error: wrong invocation" unless ARGV.first(2) == %w[site generate] &&
        ARGV[ARGV.index("-o") + 1] == expected && ARGV.include?("--strict")
      formats = ARGV[ARGV.index("-x") + 1].split(",")
      if File.basename(Dir.pwd) == "iso"
        abort "Error: missing ISO STS" unless formats.include?("sts")
        write_artifacts("_site/documents", %w[html docx alt.html pdf rxl sts.xml])
      else
        warn "Compiling IEC"
        warn "Error: IEC sample failed"
        abort "Error: another error"
      end
    RUBY

    output, status = run_check(bin, "iso=iso", "iec=iec", "iala=missing")

    expected = [
      "Flavor | Formats | Result | First error",
      "iso | html,doc,html_alt,pdf,rxl,sts | PASS |",
      "iec | doc,html,pdf,rxl | FAIL | Error: IEC sample failed",
      "iala | html,doc,pdf,rxl | FAIL | missing checkout: missing",
    ]
    expect([status.exitstatus, output.lines.map(&:strip)]).to eq([1, expected])
  end

  it "fails a successful site build missing required document formats" do
    Dir.mkdir(File.join(root, "iso"))
    compiler = stub_compiler(<<~RUBY)
      write_artifacts("_site", %w[html])
      write_artifacts("_site/documents", %w[docx alt.html pdf rxl iso.sts.xml])
      File.write("_site/documents/empty.sts.xml", "")
    RUBY

    output, status = run_check(compiler, "iso=iso")

    expected = "iso | html,doc,html_alt,pdf,rxl,sts | FAIL | " \
               "missing output formats: html,sts"
    expect([status.exitstatus, output.lines.last.strip]).to eq([1, expected])
  end

  it "fails when only one of two site documents produces a PDF" do
    Dir.mkdir(File.join(root, "iec"))
    compiler = stub_compiler(<<~'RUBY')
      write_artifacts("_site/documents", %w[html doc pdf rxl])
      %w[html doc rxl].each do |suffix|
        File.write("_site/documents/b.#{suffix}", "output")
      end
    RUBY

    output, status = run_check(compiler, "iec=iec")

    expected = "iec | doc,html,pdf,rxl | FAIL | b: missing output formats: pdf"
    expect([status.exitstatus, output.lines.last.strip]).to eq([1, expected])
  end

  it "keeps pipes in compiler errors within one report column" do
    Dir.mkdir(File.join(root, "iec"))
    compiler = stub_compiler('abort "Error: bad | column"')

    output, status = run_check(compiler, "iec=iec")
    cells = output.lines.last.strip.split(" | ")

    expect([status.exitstatus, cells]).to eq(
      [1, ["iec", "doc,html,pdf,rxl", "FAIL", "Error: bad &#124; column"]],
    )
  end

  it "rejects HTML error logs as document HTML for ISO and WMO" do
    FileUtils.mkdir_p(File.join(root, "iso"))
    source = File.join(root, "wmo/sources")
    FileUtils.mkdir_p(source)
    File.write(File.join(source, "sample.adoc"),
               "= WMO sample\n:mn-document-class: wmo\n")
    compiler = stub_compiler(<<~RUBY)
      if ARGV.first == "site"
        write_artifacts("_site/documents", %w[doc alt.html pdf rxl sts.xml err.html])
      else
        write_artifacts(ARGV[ARGV.index("-o") + 1], %w[doc pdf err.html])
      end
    RUBY

    output, status = run_check(compiler, "iso=iso", "wmo=wmo")

    missing = "missing output formats: html"
    expected = [
      "iso | html,doc,html_alt,pdf,rxl,sts | FAIL | #{missing}",
      "wmo | html,doc,pdf | FAIL | sources/sample.adoc: #{missing}",
    ]
    expect([status.exitstatus, output.lines.drop(1).map(&:strip)])
      .to eq([1, expected])
  end

  it "reports invalid UTF-8 in a WMO header and continues to the next flavor" do
    source = File.join(root, "wmo/sources")
    FileUtils.mkdir_p(source)
    Dir.mkdir(File.join(root, "iso"))
    File.binwrite(File.join(source, "sample.adoc"),
                  "= WMO sample\n:mn-document-class: wmo\n:author: Ren\xE9\n")
    compiler = stub_compiler(<<~RUBY)
      write_artifacts("_site/documents", %w[html doc alt.html pdf rxl sts.xml])
    RUBY

    output, status = run_check(compiler, "wmo=wmo", "iso=iso")

    expected = [
      "wmo | html,doc,pdf | FAIL | invalid UTF-8 in WMO header: sample.adoc",
      "iso | html,doc,html_alt,pdf,rxl,sts | PASS |",
    ]
    expect([status.exitstatus, output.lines.drop(1).map(&:strip)])
      .to eq([1, expected])
  end

  it "removes working copies after repeated builds and keeps their artifacts" do
    checkout = File.join(root, "iso")
    Dir.mkdir(checkout)
    File.write(File.join(checkout, "source.adoc"), "original")
    compiler = stub_compiler(<<~RUBY)
      abort "missing input" unless File.exist?("source.adoc")
      write_artifacts("_site/documents", %w[html doc alt.html pdf rxl sts.xml])
    RUBY

    statuses = Array.new(2) { run_check(compiler, "iso=iso").last.exitstatus }
    copies = runner_files("source.adoc")
    artifacts = runner_files("sample.pdf")

    expect([statuses, copies.size, artifacts.size]).to eq([[0, 0], 0, 2])
  end

  def runner_files(name)
    Dir.glob(File.join(root, "metanorma-full-flow-*/**/#{name}"))
  end

  it "uses the WMO override and confines output to _site" do
    source = File.join(root, "wmo/sources/PS")
    FileUtils.mkdir_p(source)
    File.write(File.join(source, "document.adoc"), <<~ADOC)
      = WMO sample
      :mn-document-class: wmo
      :mn-output-extensions: xml,html,pdf

      Sample text.
    ADOC
    bin = stub_compiler(<<~RUBY)
      expected = File.join(Dir.pwd, "_site/sources/PS/document")
      abort "Error: wrong invocation" unless ARGV == [
        "compile", "sources/PS/document.adoc", "-x", "xml,html,pdf",
        "-o", expected, "--strict",
      ] && File.directory?(expected)
      write_artifacts(expected, %w[xml html pdf])
    RUBY

    output, status = run_check(bin, "wmo=wmo")

    expect([status.exitstatus, output.lines.last.strip])
      .to eq([0, "wmo | html,doc,pdf | PASS |"])
  end

  it "checks the overridden WMO formats even when compilation exits zero" do
    source = File.join(root, "wmo/sources")
    FileUtils.mkdir_p(source)
    File.write(File.join(source, "sample.adoc"),
               "= WMO sample\n:mn-document-class: wmo\n:formats: html,pdf\n")
    compiler = stub_compiler(<<~RUBY)
      write_artifacts(ARGV[ARGV.index("-o") + 1], %w[html])
    RUBY

    output, status = run_check(compiler, "wmo=wmo")

    expected = "wmo | html,doc,pdf | FAIL | sources/sample.adoc: " \
               "missing output formats: pdf"
    expect([status.exitstatus, output.lines.last.strip]).to eq([1, expected])
  end

  it "keeps compiler side effects and logs under output", :aggregate_failures do
    checkout = File.join(root, "iso")
    FileUtils.mkdir_p(File.join(checkout, "_site"))
    File.write(File.join(checkout, "source.adoc"), "original")
    File.write(File.join(checkout, "_site/stale.html"), "previous run")
    bin = stub_compiler(<<~RUBY)
      abort "Error: stale output copied" if File.exist?("_site/stale.html")
      File.write("source.adoc", "compiler side effect")
      File.write("local-cache", "bibliography cache")
      write_artifacts("_site/documents", %w[html doc alt.html pdf rxl sts.xml])
      puts "Compile complete"
    RUBY

    output, status = run_check(bin, "iso=#{checkout}")
    logs = runner_files("full-flow.log")

    expect(status.exitstatus).to eq(0), output
    expect(File.read(File.join(checkout, "source.adoc"))).to eq("original")
    expect(File.exist?(File.join(checkout, "local-cache"))).to be(false)
    expect(Dir.children(File.join(checkout, "_site"))).to eq(["stale.html"])
    expect(logs.map { |log| File.read(log) }).to eq(["Compile complete\n"])
  end

  it "leaves checkout output symlinks alone and checks both flavors",
     :aggregate_failures do
    checkout = File.join(root, "iso")
    outside = File.join(root, "outside")
    [checkout, outside, File.join(root, "iec")].each { |dir| Dir.mkdir(dir) }
    File.symlink(outside, File.join(checkout, "_site"))
    bin = stub_compiler(<<~RUBY)
      if File.basename(Dir.pwd) == "iso"
        write_artifacts("_site/documents", %w[html doc alt.html pdf rxl sts.xml])
      end
      write_artifacts("_site/documents", %w[html doc pdf rxl])
    RUBY

    output, status = run_check(bin, "iso=iso", "iec=iec")

    expect(status.exitstatus).to eq(0)
    expect(output).to include("iso | html,doc,html_alt,pdf,rxl,sts | PASS |",
                              "iec | doc,html,pdf,rxl | PASS |")
    expect(Dir.children(outside)).to be_empty
  end

  it "rejects source symlinks to protect originals", :aggregate_failures do
    checkout = File.join(root, "iso")
    Dir.mkdir(checkout)
    source = File.join(root, "original.adoc")
    File.write(source, "original")
    File.symlink(source, File.join(checkout, "document.adoc"))
    bin = stub_compiler('File.write("document.adoc", "modified")')

    output, status = run_check(bin, "iso=iso")

    expect(status.exitstatus).to eq(1)
    expect(output).to include("FAIL |", "symlink in checkout")
    expect(File.read(source)).to eq("original")
  end

  it "uses WMO CRLF defaults and reports missing fonts", :aggregate_failures do
    source = File.join(root, "wmo/sources")
    FileUtils.mkdir_p(source)
    File.binwrite(File.join(source, "document.adoc"),
                  "= WMO sample\r\n:mn-document-class: wmo\r\n\r\nText.\r\n")
    bin = stub_compiler(<<~RUBY)
      abort "Error: wrong formats" unless ARGV[ARGV.index("-x") + 1] == "html,doc,pdf"
      abort "Error: MissingFontError: Stone Sans ITC TT"
    RUBY

    output, status = run_check(bin, "wmo=wmo")

    expect(status.exitstatus).to eq(1)
    expect(output).to include("FAIL | sources/document.adoc: font setup:",
                              "MissingFontError: Stone Sans ITC TT")
  end

  it "fails an empty WMO checkout", :aggregate_failures do
    Dir.mkdir(File.join(root, "wmo"))
    bin = stub_compiler('abort "Error: compiler should not run"')

    output, status = run_check(bin, "wmo=wmo")

    expect(status.exitstatus).to eq(1)
    expect(output)
      .to include("FAIL | no WMO sample documents found under sources/")
  end

  it "builds WMO documents after leading comments and blank lines" do
    source = File.join(root, "wmo/sources")
    FileUtils.mkdir_p(source)
    header = "= WMO sample\n:mn-document-class: wmo\n\nText.\n"
    File.write(File.join(source, "a.adoc"), header)
    File.write(File.join(source, "b.adoc"), "// Copyright WMO\n\n#{header}")
    compiler = stub_compiler(<<~RUBY)
      abort "Error: B failed" if ARGV[1] == "sources/b.adoc"
      write_artifacts(ARGV[ARGV.index("-o") + 1], %w[html doc pdf])
    RUBY

    output, status = run_check(compiler, "wmo=wmo")

    expected = "wmo | html,doc,pdf | FAIL | sources/b.adoc: Error: B failed"
    expect([status.exitstatus, output.lines.last.strip]).to eq([1, expected])
  end

  it "checks default WMO formats when the header override is empty" do
    source = File.join(root, "wmo/sources")
    FileUtils.mkdir_p(source)
    File.write(File.join(source, "doc.adoc"),
               "= WMO\n:mn-document-class: wmo\n:formats:\n\nText.\n")
    compiler = stub_compiler("")

    output, status = run_check(compiler, "wmo=wmo")

    expected = "wmo | html,doc,pdf | FAIL | sources/doc.adoc: " \
               "missing output formats: html,doc,pdf"
    expect([status.exitstatus, output.lines.last.strip]).to eq([1, expected])
  end

  it "reports a fatal diagnostic instead of a progress line naming a file" do
    Dir.mkdir(File.join(root, "iec"))
    compiler = stub_compiler(<<~RUBY)
      warn "Compiling sources/error-codes.adoc"
      abort "Fatal: Relaton fetch timeout for ISO 1234"
    RUBY

    output, status = run_check(compiler, "iec=iec")

    expected = "iec | doc,html,pdf,rxl | FAIL | " \
               "Fatal: Relaton fetch timeout for ISO 1234"
    expect([status.exitstatus, output.lines.last.strip]).to eq([1, expected])
  end

  it "reports a system error ahead of compiler progress" do
    Dir.mkdir(File.join(root, "iso"))
    compiler = stub_compiler(<<~RUBY)
      warn "Resolving dependencies..."
      abort "Operation not permitted - fontist index (Errno::EPERM)"
    RUBY

    output, status = run_check(compiler, "iso=iso")

    expected = "iso | html,doc,html_alt,pdf,rxl,sts | FAIL | " \
               "Operation not permitted - fontist index (Errno::EPERM)"
    expect([status.exitstatus, output.lines.last.strip]).to eq([1, expected])
  end

  it "reports the first mn2pdf failure ahead of compiler progress" do
    Dir.mkdir(File.join(root, "iso"))
    compiler = stub_compiler(<<~RUBY)
      warn "[info]: Compiling iso/document.adoc ..."
      warn "[mn2pdf] Fatal error!"
      abort "StandardError: mn2pdf failed!"
    RUBY

    output, status = run_check(compiler, "iso=iso")

    expected = "iso | html,doc,html_alt,pdf,rxl,sts | FAIL | " \
               "[mn2pdf] Fatal error!"
    expect([status.exitstatus, output.lines.last.strip]).to eq([1, expected])
  end

  it "reports unknown flavors and malformed arguments" do
    bin = stub_compiler('abort "Error: compiler should not run"')

    output, status = run_check(bin, "unknown=missing", "iso")

    expected = [
      "Flavor | Formats | Result | First error",
      "unknown |  | FAIL | unknown flavor",
      "iso | html,doc,html_alt,pdf,rxl,sts | FAIL | expected flavor=path",
    ]
    expect([status.exitstatus, output.lines.map(&:strip)]).to eq([1, expected])
  end
  # rubocop:enable RSpec/ExampleLength

  it "skips metanorma stage lines when no line looks like an error" do
    lines = ["[metanorma] Info: Stage semantic (doc.adoc): 1.0s",
             "conversion stopped"]
    expect(described_class.first_error(lines)).to eq "conversion stopped"
  end
end
