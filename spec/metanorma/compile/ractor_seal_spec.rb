require_relative "../../spec_helper"
require "open3"

# RactorSeal freezes process-global constants and prepends overrides for
# exclusive use by non-main Ractors; the main Ractor's state cannot be
# un-frozen afterwards. Every example therefore runs in a child Ruby
# process (the same pattern as spec/compile/json_spec.rb) so the RSpec
# process keeps its unsealed globals.
RSpec.describe Metanorma::Compile::RactorSeal do
  def run_script(body)
    script = <<~RUBY
      require "timeout"
      require "metanorma"
      require "metanorma/generic"
      #{body}
    RUBY
    Open3.capture2e(RbConfig.ruby, "-e", script)
  end

  it "lets a non-main Ractor read the sealed Asciidoctor globals" do
    out, status = run_script(<<~'RUBY')
      Metanorma::Compile::RactorSeal.seal!
      main_converter = Asciidoctor::Converter.for("generic").name
      main_groups = Asciidoctor::Extensions.groups.keys

      probe = proc do
        out = {}
        begin
          out[:converter] = Asciidoctor::Converter.for("generic").name
          out[:groups] = Asciidoctor::Extensions.groups.keys
          out[:safe_mode] = Asciidoctor::SafeMode.name_for_value(20)
          out[:logger] = Asciidoctor::LoggerManager.logger.class.name
          out[:attributes_frozen] = Asciidoctor::DEFAULT_ATTRIBUTES.frozen?
          out[:macro_rx] = Asciidoctor::Extensions::InlineMacroProcessor
            .allocate.resolve_regexp("xref", nil).is_a?(Regexp)
        rescue Exception => e
          out[:error] = [e.class.name, e.message]
        end
        out
      end
      ractor = Ractor.new(&probe)
      got = Timeout.timeout(60) do
        defined?(Ractor::Port) ? ractor.value : ractor.take
      end
      raise got.inspect unless got[:error].nil?
      raise "converter #{got[:converter].inspect}" unless got[:converter] == main_converter
      raise "groups #{got[:groups].inspect}" unless got[:groups] == main_groups
      raise "safe_mode" unless got[:safe_mode] == "secure"
      raise "logger" unless got[:logger] == "Logger"
      raise "attributes" unless got[:attributes_frozen]
      raise "macro_rx" unless got[:macro_rx]
      puts "SEAL_OK"
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("SEAL_OK")
  end

  it "leaves the main Ractor's Asciidoctor convert unchanged after sealing" do
    out, status = run_script(<<~'RUBY')
      Metanorma::Compile::RactorSeal.seal!
      src = "= T\nA\n:docfile: t.adoc\n:novalid:\n:no-isobib:\n\n== C\n\nText *x*.\n"
      result = Asciidoctor.convert(src, backend: :generic, header_footer: true,
        syntax_highlighter_factory: Metanorma::Core::NullSyntaxHighlighterFactory)
      raise "short output" unless result.to_s.bytesize > 100
      puts "MAIN_OK"
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("MAIN_OK")
  end

  it "republishes Lutaml model metadata for workers after imports" do
    out, status = run_script(<<~'RUBY')
      Metanorma::Compile::RactorSeal.seal!
      xml = '<contributor><role type="author"/><person><name><completename>Foo</completename></name></person></contributor>'
      probe = Ractor.new(xml) do |x|
        begin
          Relaton::Bib::Contributor.from_xml(x).person.name.completename.content
        rescue Exception => e
          [e.class.name, e.message]
        end
      end
      got = Timeout.timeout(60) do
        defined?(Ractor::Port) ? probe.value : probe.take
      end
      raise got.inspect unless got == "Foo"
      puts "LUTAML_OK"
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("LUTAML_OK")
  end
end
