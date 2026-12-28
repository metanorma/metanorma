require_relative "../spec_helper"

RSpec.describe Metanorma::Context do
  def with_context(context)
    saved = described_class.current
    described_class.current = context
    yield
  ensure
    described_class.current = saved
  end

  describe "#fetch and #reset!" do
    let(:context) { described_class.new }

    it "builds a memo once per Context" do
      calls = []
      context.fetch(:memo) { calls << :built }
      context.fetch(:memo) { calls << :again }

      expect(calls).to eq([:built])
    end

    it "drops the memo on reset!" do
      context.fetch(:memo) { "first" }
      context.reset!(:memo)

      expect(context.fetch(:memo) { "rebuilt" }).to eq("rebuilt")
    end
  end

  describe "#configuration" do
    it "defaults to a Metanorma::Configuration" do
      expect(described_class.new.configuration)
        .to be_a(Metanorma::Configuration)
    end
  end

  describe "#next_counter" do
    let(:context) { described_class.new }

    it "counts from zero, once per key" do
      expect(context.next_counter(:auto_id)).to eq(0)
      expect(context.next_counter(:auto_id)).to eq(1)
      expect(context.next_counter(:auto_id)).to eq(2)
      expect(context.next_counter(:other)).to eq(0)
    end

    it "keeps one sequence per Context" do
      context.next_counter(:auto_id)

      expect(described_class.new.next_counter(:auto_id)).to eq(0)
    end

    it "does not share a counter between Ractors" do
      skip "Ractor::Port requires Ruby 4.0" unless defined?(Ractor::Port)

      context.next_counter(:auto_id)
      worker = Ractor.new do
        Metanorma::Context.current.next_counter(:auto_id)
      end

      expect(worker.value).to eq(0)
      expect(context.next_counter(:auto_id)).to eq(1)
    end
  end

  describe "Metanorma.configuration" do
    let(:configuration) { Metanorma::Configuration.new }

    it "is the current Context's configuration" do
      context = described_class.new(configuration: configuration)
      with_context(context) do
        expect(Metanorma.configuration).to equal(configuration)
      end
    end

    it "is what Metanorma.configure mutates" do
      context = described_class.new(configuration: configuration)
      with_context(context) do
        Metanorma.configure { |c| c.logs = %i[fatal] }
      end

      expect(configuration.logs).to eq(%i[fatal])
    end
  end

  describe "Metanorma::Generic.configuration" do
    let(:config) { Metanorma::Generic::Configuration.new }

    it "is stored on the current Context" do
      with_context(described_class.new) do
        Metanorma::Generic.configuration = config
        expect(described_class.current.generic_configuration).to equal(config)
      end
    end

    it "answers from the current Context" do
      with_context(described_class.new) do
        Metanorma::Generic.configuration = config
        expect(Metanorma::Generic.configuration).to equal(config)
      end
    end
  end

  describe Metanorma::Context::PortLogger do
    let(:port) do
      Struct.new(:records) do
        def send(message)
          records << message
        end
      end.new([])
    end

    it "forwards records as [:log, severity, message]" do
      logger = described_class.new(port)
      logger.warn("careful")
      logger.info { "lazy message" }

      expect(port.records).to eq([[:log, "WARN", "careful"],
                                  [:log, "INFO", "lazy message"]])
    end

    it "drops records below its level" do
      logger = described_class.new(port)
      logger.debug("below the default level")

      expect(port.records).to be_empty
    end
  end

  describe "per-Ractor context handover" do
    before do
      skip "Ractor::Port requires Ruby 4.0" unless defined?(Ractor::Port)
    end

    # The worker block is isolated and cannot call described_class; the
    # Context constant is named directly.
    # rubocop:disable-next RSpec/DescribedClass
    def run_worker(port, configuration)
      Ractor.new(port, configuration) do |p, config|
        Metanorma::Context.current = Metanorma::Context.new(
          configuration: config,
          logger: Metanorma::Context::PortLogger.new(p),
        )
        Metanorma::Util.log("worker warning", :warning)
        Metanorma::Util.log("worker info", :info)
        memo = Metanorma::Context.current.fetch(:worker_memo) do
          config.logs.join(",")
        end
        p.send([:done, memo, Metanorma.configuration.logs])
      end
    end

    # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
    it "runs a worker with its own configuration, memo, and log sink" do
      port = Ractor::Port.new
      configuration = Metanorma::Configuration.new.tap do |c|
        c.logs = %i[warning]
      end

      run_worker(port, configuration)

      logs = []
      result = nil
      until result
        msg = port.receive
        msg.first == :log ? logs << msg : result = msg
      end

      expect(result).to eq([:done, "warning", [:warning]])
      expect(logs).to eq([[:log, "WARN", "worker warning"]])
      expect(described_class.current.fetch(:worker_memo) { "main" })
        .to eq("main")
    end
  end
end
