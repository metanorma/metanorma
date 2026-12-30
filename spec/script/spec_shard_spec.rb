# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "json"
require_relative "../../script/spec_shard"

RSpec.describe Metanorma::SpecShard do
  def write_spec(root, rel, body)
    path = File.join(root, rel)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, body)
    rel
  end

  around do |example|
    Dir.mktmpdir("spec-shard") do |dir|
      @root = dir
      example.run
    end
  end

  attr_reader :root

  describe ".spec_files" do
    it "lists every *_spec.rb under spec/ sorted, ignoring helpers" do
      a = write_spec(root, "spec/alpha_spec.rb", "it 'a' do end")
      b = write_spec(root, "spec/nested/beta_spec.rb", "it 'b' do end")
      write_spec(root, "spec/support/helper.rb", "def x; end")

      expect(described_class.spec_files(root)).to eq [a, b]
    end
  end

  describe ".estimate_cost" do
    it "counts example definitions as the base cost" do
      write_spec(root, "spec/a_spec.rb", <<~RUBY)
        RSpec.describe "x" do
          it "one" do end
          specify "two" do end
          it "three" do end
        end
      RUBY

      expect(described_class.estimate_cost(root, "spec/a_spec.rb")).to eq 3
    end

    it "adds a surcharge for subprocess-spawning specs" do
      write_spec(root, "spec/a_spec.rb",
                 "require 'open3'\nOpen3.capture2e('ruby')\nit 'x' do end\n")

      expect(described_class.estimate_cost(root, "spec/a_spec.rb")).to eq 13
    end

    it "never returns less than one" do
      write_spec(root, "spec/a_spec.rb", "# no examples\n")

      expect(described_class.estimate_cost(root, "spec/a_spec.rb")).to eq 1
    end
  end

  describe ".costs" do
    it "prefers recorded timings over the estimate" do
      write_spec(root, "spec/a_spec.rb", "it 'one' do end\n")
      write_spec(root, "spec/b_spec.rb", "it 'one' do end\nit 'two' do end\n")
      FileUtils.mkdir_p(File.join(root, ".ci"))
      File.write(File.join(root, ".ci/spec_timings.json"),
                 JSON.generate({ "spec/a_spec.rb" => 12.5 }))

      expect(described_class.costs(root)).to eq(
        "spec/a_spec.rb" => 12.5, "spec/b_spec.rb" => 2.0,
      )
    end

    it "falls back to the estimate when no timing map exists" do
      write_spec(root, "spec/a_spec.rb", "it 'one' do end\n")

      expect(described_class.costs(root)).to eq("spec/a_spec.rb" => 1.0)
    end
  end

  describe ".partition" do
    it "covers every file exactly once and balances the load" do
      files = %w[spec/a_spec.rb spec/b_spec.rb spec/c_spec.rb spec/d_spec.rb]
      costs = { files[0] => 10.0, files[1] => 4.0, files[2] => 4.0, files[3] => 4.0 }

      buckets = described_class.partition(files, costs, 2)

      expect(buckets.flatten.sort).to eq files.sort
      expect(buckets.map(&:size)).to eq [1, 3]
      expect(buckets[0]).to eq ["spec/a_spec.rb"]
    end

    it "is deterministic" do
      files = %w[spec/a_spec.rb spec/b_spec.rb spec/c_spec.rb spec/d_spec.rb]
      costs = files.to_h { |f| [f, 1.0] }

      first = described_class.partition(files, costs, 3)
      expect(described_class.partition(files, costs, 3)).to eq first
    end

    it "rejects a non-positive total" do
      expect { described_class.partition(%w[spec/a_spec.rb], { "spec/a_spec.rb" => 1.0 }, 0) }
        .to raise_error(ArgumentError)
    end
  end

  describe ".shard_files" do
    it "returns the files of the requested 1-based shard" do
      write_spec(root, "spec/a_spec.rb", "it 'one' do end\n")
      write_spec(root, "spec/b_spec.rb", "it 'one' do end\nit 'two' do end\n")

      expect(described_class.shard_files(1, 2, root)).to eq ["spec/b_spec.rb"]
      expect(described_class.shard_files(2, 2, root)).to eq ["spec/a_spec.rb"]
    end

    it "raises for an out-of-range index" do
      expect { described_class.shard_files(3, 2, root) }.to raise_error(ArgumentError)
    end
  end

  describe ".record" do
    it "merges rspec JSON example times into the timing map" do
      json = File.join(root, "rspec-shard-1.json")
      File.write(json, JSON.generate({
        "examples" => [
          { "file_path" => "./spec/a_spec.rb", "run_time" => 1.5 },
          { "file_path" => "./spec/a_spec.rb", "run_time" => 2.0 },
          { "file_path" => "./spec/b_spec.rb", "duration" => 0.5 },
        ],
      }))
      out = File.join(root, ".ci/spec_timings.json")
      FileUtils.mkdir_p(File.dirname(out))
      File.write(out, JSON.generate({ "spec/c_spec.rb" => 9.0 }))

      count, seconds = described_class.record([json], out: out, root: root)

      expect(count).to eq 3
      expect(seconds).to eq 4.0
      expect(JSON.parse(File.read(out))).to eq(
        "spec/a_spec.rb" => 3.5, "spec/b_spec.rb" => 0.5,
        "spec/c_spec.rb" => 9.0,
      )
    end
  end

  describe ".summarise" do
    it "reports the slowest files and the budget status" do
      json = File.join(root, "rspec-shard-1.json")
      File.write(json, JSON.generate({
        "examples" => [
          { "file_path" => "./spec/a_spec.rb", "status" => "passed",
            "run_time" => 12.0 },
          { "file_path" => "./spec/b_spec.rb", "status" => "failed",
            "run_time" => 3.0 },
        ],
      }))

      summary = described_class.summarise(json, 1, 4,
                                          %w[spec/a_spec.rb spec/b_spec.rb],
                                          300.0, 20)

      expect(summary[:examples]).to eq 2
      expect(summary[:failures]).to eq 1
      expect(summary[:over_budget]).to be false
      expect(summary[:markdown]).to include("RSpec shard 1/4")
      expect(summary[:markdown]).to include("`spec/a_spec.rb` | 1 | 12.0s")
    end

    it "flags an exceeded budget" do
      json = File.join(root, "rspec-shard-1.json")
      File.write(json, JSON.generate({ "examples" => [] }))

      summary = described_class.summarise(json, 1, 4, [], 1500.0, 20)

      expect(summary[:over_budget]).to be true
      expect(summary[:markdown]).to include("EXCEEDED")
    end
  end
end
