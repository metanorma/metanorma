# frozen_string_literal: true

require_relative "../../spec_helper"
require "open3"

# The Context-scoped Registry and the flavor table snapshot are exercised
# in a child process: sealing is process-global, and a Ractor spawned in
# the spec process would leak into later examples.
RSpec.describe "worker Registry and flavor table" do
  it "rebuilds both from the main Ractor's published state" do
    script = <<~'RUBY'
      require "timeout"
      require "metanorma"
      require "metanorma/generic"

      Metanorma::Compile::RactorSeal.seal!
      backends = Metanorma::Registry.instance.supported_backends
      flavors = Metanorma::Core::Flavors.table.map(&:name)

      probe = Ractor.new(backends, flavors) do |main_backends, main_flavors|
        registry = Metanorma::Registry.instance
        table = Metanorma::Core::Flavors.table
        [
          registry.supported_backends.sort,
          table.map(&:name).sort,
          !registry.find_processor(:generic).nil?,
          Metanorma::Core::Flavors.find(:generic)&.name,
        ]
      end

      got = Timeout.timeout(120) do
        defined?(Ractor::Port) ? probe.value : probe.take
      end
      raise got.inspect unless got[0] == backends.sort
      raise got.inspect unless got[1] == flavors.sort
      raise "no generic processor in worker" unless got[2]
      raise "no generic flavor in worker" unless got[3] == :generic
      puts "WORKER_REGISTRY_FLAVORS_OK"
    RUBY

    out, status = Open3.capture2e(RbConfig.ruby, "-e", script)
    expect(status.success?).to be(true), out
    expect(out).to include("WORKER_REGISTRY_FLAVORS_OK")
  end
end
