# frozen_string_literal: true

require_relative "../../spec_helper"

# The Ractor compile gate: a document compiles inside a non-main Ractor
# (fractor worker) with the sealed globals and a per-Ractor Context.
# Runs in a child Ruby process: sealing is process-global, and a Ractor
# spawned in the spec process would leak into later examples.
RSpec.describe "Ractor compile gate" do
  it "compiles a document inside a non-main Ractor" do
    if RUBY_VERSION < "3.4"
      skip "Ruby #{RUBY_VERSION} cannot require from a non-main Ractor"
    end

    script = <<~'RUBY'
      require "tmpdir"
      require "metanorma"
      require "metanorma/standoc"
      require "metanorma/generic"

      # Production ships precompiled CSS and has no sassc-embedded.
      module IsoDoc
        class Convert
          def sassc_available?
            false
          end
        end
      end

      Metanorma::Compile::RactorSeal.seal!

      workdir = Dir.mktmpdir("mn-ractor")
      src = File.join(workdir, "document.adoc")
      File.write(src, <<~ADOC)
        = Test document
        A
        :docfile: test.adoc
        :novalid:
        :no-isobib:

        == Clause 1

        Text *bold*.
      ADOC

      use_port = defined?(Ractor::Port)
      port = use_port ? Ractor::Port.new : nil
      worker = Ractor.new(port, src, workdir) do |p, source, outdir|
        Metanorma::Context.current = Metanorma::Context.new(
          logger: p ? Metanorma::Context::PortLogger.new(p) : nil,
        )
        c = Metanorma::Compile.new
        c.compile(source, type: "generic", agree_to_terms: true,
                            output_dir: outdir, extension_keys: [:html])
        [:ok, c.errors]
      rescue Exception => e
        [:err, e.class.name, e.message[0, 500]]
      end

      result = use_port ? worker.value : worker.take
      raise result.inspect unless result[0] == :ok && result[1] == []
      raise "no html" unless File.exist?(File.join(workdir, "document.html"))
      puts "RACTOR_COMPILE_OK"
    RUBY

    # On Ruby 3.4 the worker stops for ever in about one run in five, with no
    # Ruby code running.
    out, status = run_child_ruby(script, timeout: 90, attempts: 3)
    expect(status.success?).to be(true), out
    expect(out).to include("RACTOR_COMPILE_OK")
  end
end
