require "spec_helper"
require "tmpdir"

RSpec.describe Metanorma::Compile::PhaseTimer do
  around do |example|
    saved = Metanorma.configuration.logs.dup
    example.run
  ensure
    Metanorma.configuration.logs = saved
  end

  let(:timing_lines) do
    /Timing: semantic: \d+\.\d{3}s\n.*Timing: total: \d+\.\d{3}s\n/m
  end

  let(:stage_lines) do
    Regexp.new(
      "\\[metanorma\\] Info: Stage semantic: \\d+\\.\\ds\\n" \
      ".*\\[metanorma\\] Info: Compile total: \\d+\\.\\ds\\n",
      Regexp::MULTILINE,
    )
  end

  describe ".mode" do
    around do |example|
      saved = ENV.fetch("METANORMA_PROFILE", nil)
      example.run
    ensure
      ENV["METANORMA_PROFILE"] = saved
    end

    it "is :stages by default" do
      ENV.delete("METANORMA_PROFILE")
      expect(described_class.mode({})).to eq :stages
    end

    it "is :profile with METANORMA_PROFILE set" do
      ENV["METANORMA_PROFILE"] = "1"
      expect(described_class.mode({})).to eq :profile
    end

    it "is :off with METANORMA_PROFILE set to an off value" do
      %w[0 false no off].each do |v|
        ENV["METANORMA_PROFILE"] = v
        expect(described_class.mode({})).to eq :off
      end
    end

    it "treats an empty METANORMA_PROFILE as unset" do
      ENV["METANORMA_PROFILE"] = ""
      expect(described_class.mode({})).to eq :stages
    end

    it "lets the :profile option turn off all timing lines" do
      ENV["METANORMA_PROFILE"] = "1"
      expect(described_class.mode(profile: false)).to eq :off
    end

    it "lets the :profile option turn on profiling" do
      ENV.delete("METANORMA_PROFILE")
      expect(described_class.mode(profile: true)).to eq :profile
    end
  end

  it "rejects an unknown mode" do
    expect { described_class.new(:loud) }.to raise_error(ArgumentError)
  end

  it "prints nothing when off", :aggregate_failures do
    timer = described_class.new(:off)
    expect do
      expect(timer.time("x") { 42 }).to eq 42
      timer.report
    end.not_to output.to_stdout
  end

  it "prints one stage line per phase and a total in :stages mode" do
    timer = described_class.new(:stages)
    expect do
      timer.time("semantic") { :ok }
      timer.report
    end.to output(stage_lines).to_stdout
  end

  it "prints one timing line per phase and a total in :profile mode" do
    timer = described_class.new(:profile)
    expect do
      timer.time("semantic") { :ok }
      timer.report
    end.to output(timing_lines).to_stdout
  end

  %i[stages profile].each do |mode|
    it "returns the timed block's result in :#{mode} mode" do
      timer = described_class.new(mode)
      allow(Metanorma::Util).to receive(:log)
      expect(timer.time("semantic") { :ok }).to eq :ok
    end

    it "logs the phase when the block raises in :#{mode} mode",
       :aggregate_failures do
      allow(Metanorma::Util).to receive(:log)
      expect { described_class.new(mode).time("semantic") { raise "boom" } }
        .to raise_error("boom")
      expect(Metanorma::Util).to have_received(:log).with(/semantic/, anything)
    end
  end

  describe "stage lines" do
    before { allow(Metanorma::Util).to receive(:log) }

    it "name the source file when the timer has one" do
      timer = described_class.new(:stages, "doc.adoc")
      timer.time("html") { :ok }
      expect(Metanorma::Util).to have_received(:log)
        .with(/Info: Stage html \(doc\.adoc\): \d+\.\ds\z/, :warning)
    end

    it "name the source file in the total" do
      described_class.new(:stages, "doc.adoc").report
      expect(Metanorma::Util).to have_received(:log)
        .with(/Info: Compile total \(doc\.adoc\): /, :warning)
    end

    it "say failed when the block raises", :aggregate_failures do
      timer = described_class.new(:stages)
      expect { timer.time("pdf") { raise "boom" } }.to raise_error("boom")
      expect(Metanorma::Util).to have_received(:log)
        .with(/Info: Stage pdf: failed after \d+\.\ds\z/, :warning)
    end
  end

  describe "log routing" do
    context "with profiling on" do
      let(:timer) { described_class.new(:profile) }

      before { allow(Metanorma::Util).to receive(:log) }

      %w[semantic total].each do |phase|
        it "sends the #{phase} timing through Util.log at :info" do
          timer.time("semantic") { :ok }
          timer.report
          expect(Metanorma::Util).to have_received(:log)
            .with(/Timing: #{phase}: /, :info)
        end
      end
    end

    context "with stage lines (the default)" do
      let(:timer) { described_class.new(:stages) }

      before { allow(Metanorma::Util).to receive(:log) }

      it "sends the stage line through Util.log at :warning" do
        timer.time("html") { :ok }
        expect(Metanorma::Util).to have_received(:log)
          .with(/Stage html: /, :warning)
      end

      it "sends the total through Util.log at :warning" do
        timer.report
        expect(Metanorma::Util).to have_received(:log)
          .with(/Compile total: /, :warning)
      end
    end

    it "prints profiling under the default log configuration" do
      Metanorma.configuration.logs = %i[warning error fatal]
      timer = described_class.new(:profile)
      expect { timer.time("semantic") { :ok } }
        .to output(/Timing: semantic: /).to_stdout
    end

    it "prints stage lines under the default log configuration" do
      Metanorma.configuration.logs = %i[warning error fatal]
      timer = described_class.new(:stages)
      expect { timer.time("semantic") { :ok } }
        .to output(/Stage semantic: /).to_stdout
    end

    it "silences stage lines when the logs exclude :warning" do
      Metanorma.configuration.logs = %i[error fatal]
      timer = described_class.new(:stages)
      expect { timer.time("semantic") { :ok } && timer.report }
        .not_to output.to_stdout
    end

    %i[off stages].each do |mode|
      it "does not add :info to the log configuration in :#{mode} mode" do
        Metanorma.configuration.logs = %i[warning error fatal]
        described_class.new(mode)
        expect(Metanorma.configuration.logs).not_to include(:info)
      end
    end
  end

  describe "stage reporter" do
    around do |example|
      context = Metanorma::Context.current
      saved = context.stage_reporter
      example.run
    ensure
      context.stage_reporter = saved
    end

    it "reports stage start and completion with the elapsed time",
       :aggregate_failures do
      calls = []
      Metanorma::Context.current.stage_reporter = ->(*args) { calls << args }
      timer = described_class.new(:off)
      expect(timer.time("semantic") { :ok }).to eq :ok
      expect(calls.map(&:first)).to eq %w[semantic semantic]
      expect(calls[0][1..]).to eq [:start]
      expect(calls[1][1]).to eq :done
      expect(calls[1][2]).to be_a(Numeric)
      expect(calls[1][3]).to be(true)
    end

    it "reports the stage as not completed when the block raises",
       :aggregate_failures do
      calls = []
      Metanorma::Context.current.stage_reporter = ->(*args) { calls << args }
      timer = described_class.new(:off)
      expect { timer.time("pdf") { raise "boom" } }.to raise_error("boom")
      expect(calls.last[1]).to eq :done
      expect(calls.last[3]).to be(false)
    end

    it "does nothing without a reporter" do
      Metanorma::Context.current.stage_reporter = nil
      expect { described_class.new(:off).time("semantic") { :ok } }
        .not_to raise_error
    end
  end

  describe "Compile with a minimal document" do
    let(:dir) { Dir.mktmpdir }
    let(:input) do
      File.join(dir, "doc.adoc").tap do |f|
        File.write(f, <<~ADOC)
          = Document title
          Author
          :docfile: doc.adoc
          :nodoc:
          :no-isobib:

          == Scope

          Text.
        ADOC
      end
    end

    around do |example|
      saved = ENV.fetch("METANORMA_PROFILE", nil)
      ENV.delete("METANORMA_PROFILE")
      example.run
    ensure
      ENV["METANORMA_PROFILE"] = saved
    end

    after { FileUtils.remove_entry(dir) }

    def compile_output(options)
      out = StringIO.new
      saved = $stdout
      $stdout = out
      begin
        Metanorma::Compile.new.compile(
          input,
          { type: "standoc", output_dir: dir, install_fonts: false,
            extension_keys: %i[xml presentation html doc] }.merge(options),
        )
      ensure
        $stdout = saved
      end
      out.string.lines
    end

    it "logs semantic, presentation, each format and total when on" do
      lines = compile_output(profile: true).grep(/Timing:/)
      %w[semantic relaton/extract presentation html doc total].each do |phase|
        expect(lines).to include(a_string_matching(/Timing: #{phase}: /))
      end
    end

    it "logs a stage line for each phase and the total by default" do
      lines = compile_output({})
      ["Stage semantic", "Stage presentation", "Stage html", "Stage doc",
       "Compile total"].each do |stage|
        expect(lines).to include(a_string_matching(/#{stage} \(doc\.adoc\): /))
      end
    end

    it "logs no profiling lines by default" do
      expect(compile_output({}).grep(/Timing:/)).to be_empty
    end

    it "logs no timing or stage lines when off" do
      lines = compile_output(profile: false)
      expect(lines.grep(/Timing:|Info: Stage |Compile total:/)).to be_empty
    end
  end
end
