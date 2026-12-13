# frozen_string_literal: true

require "rake"
require "bundler"

RSpec.describe "release:order" do # rubocop:disable RSpec/DescribeClass
  let(:fixture) do
    File.expand_path("../fixtures/release/Gemfile.lock", __dir__)
  end

  let(:application) { Rake::Application.new }
  let(:task) { application["release:order"] }

  let(:expected_order) do
    <<~OUTPUT
      lutaml-model 0.7.0
      isodoc 3.0.0
      metanorma-core 0.3.0
      relaton-bib 2.0.0
      relaton 3.0.0
      sts-model 0.1.0
      sts 1.0.0
      metanorma 2.0.0
    OUTPUT
  end

  before do
    Rake.with_application(application) do
      load File.expand_path("../../lib/tasks/release.rake", __dir__)
    end
  end

  it "prints locked versions in dependency order" do
    expect { task.invoke(fixture) }.to output(expected_order).to_stdout
  end

  it "uses the resolved bundle when no path is given" do
    lock = Bundler::LockfileParser.new(File.read(fixture))
    allow(Bundler).to receive(:locked_gems).and_return(lock)

    expect { task.invoke }.to output(expected_order).to_stdout
  end

  it "reads the newly written lockfile when Bundler cached no lock data" do
    allow(Bundler).to receive_messages(locked_gems: nil,
                                       default_lockfile: Pathname.new(fixture))

    expect { task.invoke }.to output(expected_order).to_stdout
  end

  context "with a dependency cycle" do
    let(:cycle_lock) do
      File.read(fixture).sub(/^    lutaml-model \([^)]+\)$/) do |line|
        "#{line}\n      metanorma"
      end
    end

    before do
      lock = Bundler::LockfileParser.new(cycle_lock)
      allow(Bundler).to receive(:locked_gems).and_return(lock)
    end

    it "reports the cycle" do
      message = /Cycle in release dependencies:.*metanorma/
      expect { task.invoke }.to raise_error(ArgumentError, message)
    end

    it "adds a dependency from lutaml-model back to metanorma" do
      lock = Bundler::LockfileParser.new(cycle_lock)
      lutaml = lock.specs.find { |spec| spec.name == "lutaml-model" }

      expect(lutaml.dependencies.map(&:name)).to include("metanorma")
    end

    it "prints no partial list" do
      expect do
        task.invoke
      rescue ArgumentError
        # The error is asserted separately.
      end.not_to output.to_stdout
    end
  end
end
