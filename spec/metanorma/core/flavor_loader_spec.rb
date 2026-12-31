require_relative "../../spec_helper"
require "tmpdir"

RSpec.describe Metanorma::Core::FlavorLoader do
  describe ".stdtype2flavor_gem" do
    it "prepends metanorma- to the stdtype" do
      expect(described_class.stdtype2flavor_gem(:iso)).to eq "metanorma-iso"
      expect(described_class.stdtype2flavor_gem(:generic)).to eq "metanorma-generic"
    end
  end

  describe ".taste2flavor" do
    let(:taste_register) { Metanorma::TasteRegister.instance }

    before do
      allow(taste_register).to receive(:aliases).and_return({})
    end

    it "returns the input symbol when no alias matches" do
      expect(described_class.taste2flavor("iso")).to eq :iso
      expect(described_class.taste2flavor(:iso)).to eq :iso
    end

    it "resolves a taste alias to its canonical flavor" do
      allow(taste_register).to receive(:aliases)
        .and_return({ icc: :iso })
      expect(described_class.taste2flavor(:icc)).to eq :iso
    end

    it "accepts string input" do
      allow(taste_register).to receive(:aliases)
        .and_return({ icc: :iso })
      expect(described_class.taste2flavor("icc")).to eq :iso
    end

    it "prefers an installed direct flavor gem over a legacy taste alias" do
      allow(taste_register).to receive(:aliases)
        .and_return({ iala: :iho })
      allow(described_class).to receive(:gem_installed?)
        .with("metanorma-iala").and_return(true)
      expect(described_class.taste2flavor(:iala)).to eq :iala
    end

    it "keeps resolving a taste alias when no direct flavor gem is installed" do
      allow(taste_register).to receive(:aliases)
        .and_return({ iala: :iho })
      allow(described_class).to receive(:gem_installed?)
        .with("metanorma-iala").and_return(false)
      expect(described_class.taste2flavor(:iala)).to eq :iho
    end
  end

  describe ".load_flavor" do
    let(:registry) { Metanorma::Registry.instance }
    let(:taste_register) { Metanorma::TasteRegister.instance }

    before do
      allow(taste_register).to receive(:aliases).and_return({})
    end

    it "returns canonical when backend is already registered" do
      allow(registry).to receive(:supported_backends).and_return([:iso])
      expect(described_class).not_to receive(:require)
      expect(described_class.load_flavor(:iso)).to eq :iso
    end

    it "requires the flavor gem when backend is not yet registered" do
      allow(described_class).to receive(:gem_installed?).and_return(true)
      call_count = 0
      allow(registry).to receive(:supported_backends) do
        call_count += 1
        call_count == 1 ? [] : [:fakeflavor]
      end
      expect(described_class).to receive(:require).with("metanorma-fakeflavor")
      expect(described_class.load_flavor(:fakeflavor)).to eq :fakeflavor
    end

    context "when the flavor gem cannot be loaded" do
      before do
        allow(registry).to receive(:supported_backends).and_return([])
        allow(described_class).to receive(:gem_installed?).and_return(true)
        allow(described_class).to receive(:require)
          .and_raise(LoadError.new("no such gem"))
      end

      let(:log) { Metanorma::Utils::Log.new }
      let(:parse_failure) do
        { rule_id: "METANORMA_FLAVOR_LOAD", stage: "parse", severity: 0,
          policy: "error",
          message: a_string_including("metanorma-missing", "no such gem") }
      end

      # The files left in an empty working directory once the load
      # aborts; the load's return value when it does not abort.
      def files_after_abort
        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            yield
          rescue SystemExit
            Dir.children(dir)
          end
        end
      end

      it "aborts and writes no error file" do
        expect(files_after_abort { described_class.load_flavor(:missing) })
          .to eq []
      end

      it "aborts and writes no error file when given a log" do
        expect(files_after_abort do
          described_class.load_flavor(:missing, log: log)
        end).to eq []
      end

      it "emits a :parse Diagnostic for the failed load to the log" do
        files_after_abort { described_class.load_flavor(:missing, log: log) }
        expect(log.diagnostics.last).to have_attributes(parse_failure)
      end

      it "emits to the Compile log through Compile#load_flavor" do
        compile = Metanorma::Compile.new
        files_after_abort { compile.load_flavor(:missing) }
        expect(compile.instance_variable_get(:@log).diagnostics.map(&:stage))
          .to eq ["parse"]
      end

      # Compiles a document whose flavor gem fails to load; returns the
      # diagnostics.json report the aborted run leaves behind.
      def report_after_compile_abort
        Dir.mktmpdir do |dir|
          src = File.join(dir, "doc.adoc")
          File.write(src, "= Title\n:mn-output-extensions: xml\n\nText.\n")
          begin
            Metanorma::Compile.new.compile(src, type: "missing")
          rescue SystemExit
            nil
          end
          Metanorma::Diagnostic::Report
            .from_json(File.read(File.join(dir, "doc.diagnostics.json")))
        end
      end

      it "writes the Diagnostic and its backtrace to diagnostics.json " \
         "when Compile#compile aborts on the load" do
        expect(report_after_compile_abort.diagnostics.last).to have_attributes(
          parse_failure.merge(context: a_string_including(__FILE__)),
        )
      end
    end

    context "when the gem loads but does not register the backend" do
      before do
        allow(registry).to receive(:supported_backends).and_return([])
        allow(described_class).to receive(:require).and_return(true)
      end

      it "aborts with a fatal log message" do
        expect { described_class.load_flavor(:mystery) }
          .to raise_error(SystemExit)
      end
    end
  end
end

RSpec.describe Metanorma::Core::FlavorLoader do
  describe ".load_flavor with an unknown standard type" do
    let(:registry) { Metanorma::Registry.instance }

    it "degrades to the fatal unknown-type warning without a require" do
      allow(registry).to receive(:supported_backends).and_return([])
      logs = []
      allow(Metanorma::Util).to receive(:log) { |msg, lvl| logs << [msg, lvl] }

      expect { described_class.load_flavor(:bogus_format) }
        .not_to raise_error

      fatal = logs.select { |_, lvl| lvl == :fatal }.map(&:first).join
      expect(fatal).to include("is unknown to Metanorma")
      expect(fatal).to include("metanorma-bogus_format")
      expect(fatal).not_to include("error.log")
      expect(fatal).not_to include("cannot load such file")
    end

    it "still requires an installed but unregistered flavor gem" do
      allow(registry).to receive(:supported_backends).and_return([])
      allow(described_class).to receive(:gem_installed?)
        .and_return(true)
      allow(described_class).to receive(:require)
        .and_return(true)
      allow(registry).to receive(:supported_backends).and_return([:iso])

      expect(described_class.load_flavor(:iso)).to eq :iso
    end
  end
end
