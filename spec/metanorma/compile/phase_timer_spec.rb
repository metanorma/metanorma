require "spec_helper"
require "tmpdir"

# A real sink that records the Precono::LogEvent values it receives.
class PhaseTimerRecordingSink
  attr_reader :events

  def initialize
    @events = []
  end

  def call(event)
    @events << event
    nil
  end
end

RSpec.describe Metanorma::Compile::PhaseTimer do
  around do |example|
    Metanorma::Log.reset!
    example.run
  ensure
    Metanorma::Log.reset!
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

  let(:sink) { PhaseTimerRecordingSink.new }

  def capture_events
    Metanorma::Log.configure { |c| c.sink = sink }
    yield
    sink.events
  end

  def capture_stdout
    Metanorma::Log.configure do |c|
      c.sink = Metanorma::Log::IOHandler.new
    end
    yield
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

  it "is silent by default (NullHandler)", :aggregate_failures do
    timer = described_class.new(:stages)
    expect do
      expect(timer.time("x") { 42 }).to eq 42
      timer.report
    end.not_to output.to_stdout
  end

  it "prints nothing when off" do
    timer = described_class.new(:off)
    Metanorma::Log.configure { |c| c.sink = Metanorma::Log::IOHandler.new }
    expect do
      expect(timer.time("x") { 42 }).to eq 42
      timer.report
    end.not_to output.to_stdout
  end

  it "prints one stage line per phase and a total in :stages mode" do
    timer = described_class.new(:stages)
    expect do
      capture_stdout do
        timer.time("semantic") { :ok }
        timer.report
      end
    end.to output(stage_lines).to_stdout
  end

  it "prints one timing line per phase and a total in :profile mode" do
    timer = described_class.new(:profile)
    expect do
      capture_stdout do
        timer.time("semantic") { :ok }
        timer.report
      end
    end.to output(timing_lines).to_stdout
  end

  %i[stages profile].each do |mode|
    it "returns the timed block's result in :#{mode} mode" do
      timer = described_class.new(mode)
      expect(timer.time("semantic") { :ok }).to eq :ok
    end

    it "emits the phase when the block raises in :#{mode} mode",
       :aggregate_failures do
      timer = described_class.new(mode)
      Metanorma::Log.configure { |c| c.sink = sink }
      expect { timer.time("semantic") { raise "boom" } }
        .to raise_error("boom")
      expect(sink.events.length).to eq 1
      expect(sink.events.first.message).to match(/semantic/)
      expect(sink.events.first.attributes["metanorma.completed"]).to be(false)
    end
  end

  describe "stage lines" do
    it "name the source file when the timer has one" do
      timer = described_class.new(:stages, "doc.adoc")
      event = capture_events { timer.time("html") { :ok } }.first
      expect(event.message).to match(/Info: Stage html \(doc\.adoc\): \d+\.\ds\z/)
      expect(event.level).to eq "warn"
      expect(event.attributes["metanorma.phase"]).to eq "html"
      expect(event.attributes["metanorma.source"]).to eq "doc.adoc"
    end

    it "name the source file in the total" do
      event = capture_events do
        described_class.new(:stages, "doc.adoc").report
      end.first
      expect(event.message).to match(/Info: Compile total \(doc\.adoc\): /)
      expect(event.attributes["metanorma.phase"]).to eq "total"
    end

    it "say failed when the block raises", :aggregate_failures do
      timer = described_class.new(:stages)
      Metanorma::Log.configure { |c| c.sink = sink }
      expect { timer.time("pdf") { raise "boom" } }.to raise_error("boom")
      expect(sink.events.first.message).to match(/Info: Stage pdf: failed after \d+\.\ds\z/)
      expect(sink.events.first.attributes["metanorma.completed"]).to be(false)
    end
  end

  describe "channel routing" do
    context "with profiling on" do
      let(:timer) { described_class.new(:profile) }

      %w[semantic total].each do |phase|
        it "sends the #{phase} timing through metanorma.compile at info" do
          events = capture_events do
            timer.time("semantic") { :ok }
            timer.report
          end
          event = events.find { |e| e.attributes["metanorma.phase"] == phase }
          expect(event.channel).to eq "metanorma.compile"
          expect(event.level).to eq "info"
          expect(event.message).to match(/Timing: #{phase}: /)
        end
      end
    end

    context "with stage lines (the default)" do
      let(:timer) { described_class.new(:stages) }

      it "sends the stage line through metanorma.compile at warn" do
        event = capture_events { timer.time("html") { :ok } }.first
        expect(event.channel).to eq "metanorma.compile"
        expect(event.level).to eq "warn"
        expect(event.message).to match(/Stage html: /)
      end

      it "sends the total through metanorma.compile at warn" do
        event = capture_events { timer.report }.first
        expect(event.channel).to eq "metanorma.compile"
        expect(event.level).to eq "warn"
        expect(event.message).to match(/Compile total: /)
      end
    end

    it "filters events below the configured channel level" do
      Metanorma::Log.configure do |c|
        c.channel("metanorma.compile").level = :error
        c.sink = sink
      end
      timer = described_class.new(:stages)
      timer.time("semantic") { :ok }
      timer.report
      expect(sink.events).to be_empty
    end

    it "emits runtime events as shareable LogEvent values" do
      events = capture_events { described_class.new(:profile).time("semantic") { :ok } }
      event = events.first
      expect(event).to be_a(Precono::LogEvent)
      expect(event).to be_frozen
      expect(Ractor.shareable?(event)).to be(true)
      expect(event.attributes["metanorma.duration_ms"]).to be_a(Numeric)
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

    before do
      Metanorma::Log.configure do |c|
        c.sink = Metanorma::Log::IOHandler.new
      end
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
