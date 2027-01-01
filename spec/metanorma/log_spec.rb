# frozen_string_literal: true

require_relative "../spec_helper"
require "stringio"

# A real sink recording the Precono::LogEvent values it receives.
class LogSpecRecordingSink
  attr_reader :events

  def initialize
    @events = []
  end

  def call(event)
    @events << event
    nil
  end
end

RSpec.describe Metanorma::Log do
  around do |example|
    described_class.reset!
    example.run
  ensure
    described_class.reset!
  end

  let(:sink) { LogSpecRecordingSink.new }

  describe "provider profile" do
    let(:profile) { Metanorma.precono_profile }

    it "is exposed through the Metanorma provider API" do
      expect(Metanorma.precono_channels).to eq profile["channels"]
      expect(described_class.precono_profile).to equal(profile)
    end

    it "is a valid Precono profile fragment" do
      expect(Precono.validate_profile(profile)).to be_empty
    end

    it "contributes a JSON-LD context for its extension terms" do
      expect(profile["profile_version"]).to eq "0.2.0"
      expect(profile["context"].keys).to match_array(profile["extensions"].keys)
      expect(profile["context"].values)
        .to all(start_with("https://www.metanorma.org/ns/"))
    end

    it "declares the metanorma compile and validate channels" do
      expect(Metanorma.precono_channels.map { |c| c["name"] })
        .to contain_exactly("metanorma.compile", "metanorma.validate")
      expect(Metanorma.precono_channels.map { |c| c["source"] }.uniq)
        .to eq ["metanorma"]
      expect(Metanorma.precono_channels.map { |c| c["level"] }.uniq)
        .to eq ["info"]
    end

    it "declares only valid Precono channels" do
      channels = Metanorma.precono_channels.map { |c| Precono::Channel.from_hash(c) }
      expect(channels.map(&:name))
        .to contain_exactly("metanorma.compile", "metanorma.validate")
    end

    it "is frozen and Ractor-shareable" do
      expect(profile).to be_frozen
      expect(Ractor.shareable?(profile)).to be(true)
    end

    it "is a source in the Precono registry" do
      registry = Precono::Registry.new([profile])
      expect(registry.sources).to eq ["metanorma"]
      expect(registry.channels.map { |c| c["name"] })
        .to include("metanorma.compile", "metanorma.validate")
    end
  end

  describe ".channels" do
    it "returns Precono::Channel values for the aggregated providers" do
      channels = described_class.channels
      expect(channels).to all(be_a(Precono::Channel))
      names = channels.map(&:name)
      expect(names).to include("metanorma.compile", "metanorma.validate")
    end

    it "finds a declared channel by name" do
      channel = described_class.channel("metanorma.compile")
      expect(channel).to have_attributes(name: "metanorma.compile",
                                         source: "metanorma", level: "info")
      expect(described_class.channel("metanorma.missing")).to be_nil
    end

    it "aggregates the provider profile fragments" do
      expect(described_class.providers).to include(Metanorma.precono_profile)
      expect(described_class.registry).to be_a(Precono::Registry)
    end
  end

  describe ".configure" do
    it "sets a per-channel level override" do
      described_class.configure do |c|
        c.channel("metanorma.compile").level = :warn
      end
      expect(described_class.configuration.level_for("metanorma.compile"))
        .to eq "warn"
      expect(described_class.configuration.level_for("metanorma.validate"))
        .to be_nil
    end

    it "accepts a wildcard channel pattern for provider channels" do
      described_class.configure do |c|
        c.channel("relaton.*").level = :warn
      end
      expect(described_class.configuration.level_for("relaton.parse"))
        .to eq "warn"
      expect(described_class.configuration.level_for("metanorma.compile"))
        .to be_nil
    end

    it "prefers an exact channel setting over a wildcard" do
      described_class.configure do |c|
        c.channel("relaton.*").level = :warn
        c.channel("relaton.parse").level = :debug
      end
      config = described_class.configuration
      expect(config.level_for("relaton.parse")).to eq "debug"
      expect(config.level_for("relaton.fetch")).to eq "warn"
    end

    it "normalises level names to Precono levels" do
      described_class.configure do |c|
        c.channel("metanorma.compile").level = :warning
      end
      expect(described_class.configuration.level_for("metanorma.compile"))
        .to eq "warn"
    end

    it "rejects an unknown level" do
      expect do
        described_class.configure do |c|
          c.channel("metanorma.compile").level = :loud
        end
      end.to raise_error(ArgumentError)
    end

    it "accepts a global sink" do
      described_class.configure { |c| c.sink = sink }
      config = described_class.configuration
      expect(config.sinks).to eq [sink]
      expect(config.sinks_for("metanorma.compile")).to eq [sink]
    end

    it "accepts additional sinks" do
      second = LogSpecRecordingSink.new
      described_class.configure do |c|
        c.add_sink(sink)
        c.sinks << second
      end
      expect(described_class.configuration.sinks).to eq [sink, second]
    end

    it "accepts a channel-specific sink" do
      described_class.configure do |c|
        c.channel("metanorma.compile").sink = sink
      end
      config = described_class.configuration
      expect(config.sinks_for("metanorma.compile")).to eq [sink]
      expect(config.sinks_for("metanorma.validate"))
        .to eq [described_class::NullHandler.instance]
    end

    it "defaults to a NullHandler sink" do
      config = described_class.configuration
      expect(config.sinks).to be_empty
      expect(config.sinks_for("metanorma.compile"))
        .to eq [described_class::NullHandler.instance]
    end

    it "builds a frozen configuration snapshot" do
      config = described_class.configure do |c|
        c.channel("metanorma.compile").level = :info
      end
      expect(config).to be_frozen
      expect(config.channel_levels).to be_frozen
      expect(config.channels).to be_frozen
      expect(config.channel("metanorma.validate").name)
        .to eq "metanorma.validate"
    end
  end

  describe ".logger" do
    it "returns the same per-Ractor logger for a channel" do
      first = described_class.logger("metanorma.compile")
      second = described_class.logger("metanorma.compile")
      expect(first).to be_a(described_class::ChannelLogger)
      expect(first).to equal(second)
      expect(first.name).to eq "metanorma.compile"
      expect(first.level).to eq "info"
    end

    it "rejects an unknown channel" do
      expect { described_class.logger("metanorma.nope") }
        .to raise_error(ArgumentError, /metanorma\.nope/)
    end

    it "rebuilds loggers after reconfiguration" do
      first = described_class.logger("metanorma.compile")
      described_class.configure do |c|
        c.channel("metanorma.compile").level = :warn
      end
      second = described_class.logger("metanorma.compile")
      expect(second).not_to equal(first)
      expect(second.level).to eq "warn"
    end

    it "is silent with the default NullHandler" do
      logger = described_class.logger("metanorma.compile")
      expect { logger.info("hidden") }.not_to output.to_stdout
    end

    it "emits a frozen, shareable Precono::LogEvent to the sink" do
      described_class.configure { |c| c.sink = sink }
      logger = described_class.logger("metanorma.compile")
      expect(logger.info("Compiling",
                         attributes: { "metanorma.phase" => "semantic" },
                         duration: 1.5)).to be true
      event = sink.events.first
      expect(event).to be_a(Precono::LogEvent)
      expect(event.channel).to eq "metanorma.compile"
      expect(event.level).to eq "info"
      expect(event.message).to eq "Compiling"
      expect(event.attributes).to eq("metanorma.phase" => "semantic",
                                     "duration" => 1.5)
      expect(event.timestamp).to match(/\A\d{4}-\d{2}-\d{2}T/)
      expect(event).to be_frozen
      expect(Ractor.shareable?(event)).to be(true)
    end

    it "supports the block message form" do
      described_class.configure { |c| c.sink = sink }
      described_class.logger("metanorma.validate").info { "lazy message" }
      expect(sink.events.first.message).to eq "lazy message"
    end

    it "normalises the add level" do
      described_class.configure { |c| c.sink = sink }
      described_class.logger("metanorma.compile").add(:warning, "careful")
      expect(sink.events.first.level).to eq "warn"
    end

    it "filters events below the channel level" do
      described_class.configure do |c|
        c.channel("metanorma.compile").level = :warn
        c.sink = sink
      end
      logger = described_class.logger("metanorma.compile")
      expect(logger.info("dropped")).to be false
      expect(logger.info?).to be false
      expect(logger.warn?).to be true
      expect(logger.warn("kept")).to be true
      expect(sink.events.map(&:message)).to eq ["kept"]
    end

    it "writes plain messages through the IOHandler" do
      io = StringIO.new
      described_class.configure do |c|
        c.sink = described_class::IOHandler.new(io)
      end
      described_class.logger("metanorma.compile").info("hello")
      expect(io.string).to eq "hello\n"
    end

    it "delivers through a channel-specific sink only" do
      compile_sink = LogSpecRecordingSink.new
      validate_sink = LogSpecRecordingSink.new
      described_class.configure do |c|
        c.channel("metanorma.compile").sink = compile_sink
        c.channel("metanorma.validate").sink = validate_sink
      end
      described_class.logger("metanorma.compile").info("compile")
      expect(compile_sink.events.length).to eq 1
      expect(validate_sink.events).to be_empty
    end

    it "materialises a separate logger per Ractor" do
      main_logger = described_class.logger("metanorma.compile")
      worker = Ractor.new do
        Metanorma::Log.logger("metanorma.compile")
      end
      worker_logger = defined?(Ractor::Port) ? worker.value : worker.take
      expect(worker_logger).to be_a(described_class::ChannelLogger)
      expect(worker_logger).not_to equal(main_logger)
    end
  end

  describe ".reset!" do
    it "restores the default NullHandler configuration" do
      described_class.configure do |c|
        c.channel("metanorma.compile").level = :error
        c.sink = sink
      end
      described_class.reset!
      expect(described_class.configuration.sinks).to be_empty
      expect(described_class.configuration.level_for("metanorma.compile"))
        .to be_nil
    end
  end
end
