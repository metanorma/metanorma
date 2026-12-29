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

  it "activates a registered extension group and numbers unnamed groups in a worker" do
    out, status = run_script(<<~'RUBY')
      class SealTreeProcessor < Asciidoctor::Extensions::TreeProcessor
        option :contexts, [:open]

        def process(doc)
          doc
        end
      end

      class SealExtensionGroup
        def activate(registry)
          registry.tree_processor(SealTreeProcessor)
          registry.inline_macro do
            named :seal
            process { |parent, target| parent.create_inline(parent, :quoted, target) }
          end
        end
      end
      Asciidoctor::Extensions.register(:seal_extension_group, SealExtensionGroup)

      Metanorma::Compile::RactorSeal.seal!

      main_first = Asciidoctor::Extensions.next_auto_id
      main_second = Asciidoctor::Extensions.next_auto_id
      raise "main auto id did not increment" unless main_second == main_first + 1

      probe = proc do
        out = {}
        begin
          doc = Asciidoctor::Document.new([])
          registry = Asciidoctor::Extensions::Registry.new.activate(doc)
          out[:processors] =
            registry.tree_processors.map { |ext| ext.instance.class.name }
          out[:contexts] = registry.tree_processors.first.instance.config[:contexts]
          out[:macros] = registry.inline_macros.map { |ext| ext.instance.name }
          out[:auto_ids] = [Asciidoctor::Extensions.next_auto_id,
                            Asciidoctor::Extensions.next_auto_id,
                            Asciidoctor::Extensions.generate_name]
          created = Asciidoctor::Extensions.create do |registry|
            registry.tree_processor(SealTreeProcessor)
          end
          out[:created_groups] = created.groups.keys
          out[:created_processors] =
            created.activate(doc).tree_processors.map(&:instance).map(&:class)
              .map(&:name)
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
      raise "processors #{got[:processors].inspect}" unless got[:processors] == ["SealTreeProcessor"]
      raise "contexts #{got[:contexts].inspect}" unless got[:contexts] == [:open]
      raise "macros #{got[:macros].inspect}" unless got[:macros].include?(:seal)
      raise "auto ids #{got[:auto_ids].inspect}" unless got[:auto_ids] == [0, 1, "extgrp2"]
      raise "created groups #{got[:created_groups].inspect}" unless got[:created_groups] == ["extgrp3"]
      raise "created processors #{got[:created_processors].inspect}" unless got[:created_processors].include?("SealTreeProcessor")

      after = Asciidoctor::Extensions.next_auto_id
      raise "worker disturbed the main counter" unless after == main_second + 1
      puts "EXTENSIONS_OK"
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("EXTENSIONS_OK")
  end

  it "gives a worker the config of a processor class sealed after loading" do
    out, status = run_script(<<~'RUBY')
      Metanorma::Compile::RactorSeal.seal!

      # Neither class was loaded when sealing ran, so neither has a config
      # the main Ractor froze for workers.
      class LatePlainProcessor < Asciidoctor::Extensions::TreeProcessor
        def process(doc)
          doc
        end
      end

      class LateOptionProcessor < Asciidoctor::Extensions::TreeProcessor
        option :contexts, [:paragraph]

        def process(doc)
          doc
        end
      end

      probe = proc do
        out = {}
        begin
          out[:plain] = [LatePlainProcessor.config, LatePlainProcessor.new.config]
          out[:optioned] = [LateOptionProcessor.config,
                            LateOptionProcessor.new.config]
          in_worker = Class.new(Asciidoctor::Extensions::TreeProcessor) do
            def process(doc)
              doc
            end
          end
          out[:in_worker] = [in_worker.config, in_worker.new.config]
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
      raise "plain #{got[:plain].inspect}" unless got[:plain] == [{}, {}]
      raise "optioned #{got[:optioned].inspect}" unless got[:optioned] == [{}, {}]
      raise "in worker #{got[:in_worker].inspect}" unless got[:in_worker] == [{}, {}]

      main_config = LateOptionProcessor.config
      raise "main config #{main_config.inspect}" unless main_config == { contexts: [:paragraph] }
      raise "main processor" unless LateOptionProcessor.new.config[:contexts] == [:paragraph]
      puts "PROCESSOR_CONFIG_OK"
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("PROCESSOR_CONFIG_OK")
  end

  it "renders Liquid templates in a worker with drops loaded there" do
    out, status = run_script(<<~'RUBY')
      require "tmpdir"
      require "fileutils"

      class SealedDrop < Liquid::Drop
        def name
          "sealed"
        end
      end

      Metanorma::Compile::RactorSeal.seal!

      # Defined after sealing: its whitelist was never primed for workers.
      class LateDrop < Liquid::Drop
        def name
          "late"
        end
      end

      dir = Dir.mktmpdir("mn-liquid-drop")
      worker_drop = File.join(dir, "worker_drop.rb")
      File.write(worker_drop, <<~DROP)
        class WorkerLoadedDrop < Liquid::Drop
          def name
            "worker-loaded"
          end
        end
      DROP

      probe = Ractor.new(worker_drop) do |path|
        out = {}
        begin
          out[:environment] = Liquid::Environment.default.class.name
          out[:parse_context] = Liquid::ParseContext.new.class.name
          out[:sealed] = Liquid::Template.parse("{{ d.name }}")
            .render!("d" => SealedDrop.new)
          out[:late] = Liquid::Template.parse("{{ d.name }}")
            .render!("d" => LateDrop.new)
          require path
          out[:worker_loaded] = Liquid::Template.parse("{{ d.name }}")
            .render!("d" => WorkerLoadedDrop.new)
          out[:filters] = Liquid::Template.parse("{{ x | upcase }}")
            .render!("x" => "abc")
        rescue Exception => e
          out[:error] = [e.class.name, e.message]
        end
        out
      end
      got = Timeout.timeout(60) do
        defined?(Ractor::Port) ? probe.value : probe.take
      end
      FileUtils.remove_entry(dir)
      raise got.inspect unless got[:error].nil?
      raise "environment #{got[:environment].inspect}" unless got[:environment] == "Liquid::Environment"
      raise "parse context" unless got[:parse_context] == "Liquid::ParseContext"
      raise "sealed drop #{got[:sealed].inspect}" unless got[:sealed] == "sealed"
      raise "late drop #{got[:late].inspect}" unless got[:late] == "late"
      raise "worker-loaded drop #{got[:worker_loaded].inspect}" unless got[:worker_loaded] == "worker-loaded"
      raise "filters #{got[:filters].inspect}" unless got[:filters] == "ABC"
      puts "LIQUID_DROPS_OK"
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("LIQUID_DROPS_OK")
  end

  it "loads plugin autoloads in main so extension processor configs seal" do
    out, status = run_script(<<~'RUBY')
      require "tmpdir"

      Dir.mktmpdir do |dir|
        path = File.join(dir, "late_processor.rb")
        File.write(path, <<~'CLASS')
          module Metanorma
            module Plugin
              module Probe
                class LateProcessor < Asciidoctor::Extensions::BlockProcessor
                  use_dsl
                  named :probe

                  def process(parent, reader, attrs)
                    parent
                  end
                end
              end
            end
          end
        CLASS

        module Metanorma
          module Plugin
            module Probe; end
          end
        end
        Metanorma::Plugin::Probe.autoload(:LateProcessor, path)

        Metanorma::Compile::RactorSeal.seal!
        raise "autoload still pending" if Metanorma::Plugin::Probe.autoload?(:LateProcessor)

        main_config = Metanorma::Plugin::Probe::LateProcessor.config
        raise "main config #{main_config.inspect}" unless main_config[:name] == :probe
        raise "config not shareable" unless Ractor.shareable?(main_config)

        probe = proc do
          out = {}
          begin
            klass = Metanorma::Plugin::Probe::LateProcessor
            out[:config] = klass.config[:name]
            out[:instance] = klass.new(nil, {}).config[:name]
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
        raise "worker config #{got.inspect}" unless
          got[:config] == :probe && got[:instance] == :probe
        puts "PLUGIN_AUTOLOAD_CONFIG_OK"
      end
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("PLUGIN_AUTOLOAD_CONFIG_OK")
  end

  it "lets a non-main Ractor tokenize with the sealed Tokenizer tables" do
    out, status = run_script(<<~'RUBY')
      require "tokenizer"
      Metanorma::Compile::RactorSeal.seal!

      probe = proc do
        Tokenizer::WhitespaceTokenizer.new.tokenize("Hello, world!")
      rescue Exception => e
        [e.class.name, e.message]
      end
      ractor = Ractor.new(&probe)
      got = Timeout.timeout(60) do
        defined?(Ractor::Port) ? ractor.value : ractor.take
      end
      raise "worker tokenize #{got.inspect}" unless
        got == ["Hello", ",", "world", "!"]
      puts "TOKENIZER_OK"
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("TOKENIZER_OK")
  end

  it "seals loaded flavor namespace constants for workers" do
    out, status = run_script(<<~'RUBY')
      Metanorma::Generic.const_set(:WORKER_PROBE, +"mutable")
      Metanorma::Compile::RactorSeal.seal!

      probe = proc { Metanorma::Generic::WORKER_PROBE.frozen? && Metanorma::Generic::WORKER_PROBE == "mutable" }
      ractor = Ractor.new(&probe)
      got = Timeout.timeout(60) do
        defined?(Ractor::Port) ? ractor.value : ractor.take
      end
      raise "worker probe #{got.inspect}" unless got == true
      puts "FLAVOR_NAMESPACE_OK"
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("FLAVOR_NAMESPACE_OK")
  end

  it "does not resolve autoloads of flavor namespaces not compiled" do
    out, status = run_script(<<~RUBY)
      require "tmpdir"
      require "isodoc"

      Dir.mktmpdir("mn-unused-flavor") do |dir|
        trap_path = File.join(dir, "trap.rb")
        File.write(trap_path, 'raise "unrelated flavor autoload was resolved"')

        module Metanorma
          module UnusedFlavor; end
        end
        Metanorma::UnusedFlavor.autoload(:Document, trap_path)
        module IsoDoc
          module UnusedFlavor; end
        end
        IsoDoc::UnusedFlavor.autoload(:Trap, trap_path)

        Metanorma::Core::Flavors.register(Metanorma::Core::Flavor.new(
          name: :unused_flavor,
          gem: "metanorma-unused-flavor",
          model_root: "Metanorma::UnusedFlavor::Document::Root",
        ))

        Metanorma::Compile::RactorSeal.seal!
        raise "metanorma flavor autoload resolved" unless
          Metanorma::UnusedFlavor.autoload?(:Document)
        raise "isodoc flavor autoload resolved" unless
          IsoDoc::UnusedFlavor.autoload?(:Trap)
        puts "UNUSED_FLAVOR_AUTOLOAD_UNTOUCHED"
      end
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("UNUSED_FLAVOR_AUTOLOAD_UNTOUCHED")
  end

  it "resolves and seals only the flavor requested for the worker pool" do
    out, status = run_script(<<~'RUBY')
      require "tmpdir"

      Dir.mktmpdir("mn-active-flavor") do |dir|
        active_path = File.join(dir, "active.rb")
        inactive_path = File.join(dir, "inactive.rb")
        File.write(active_path, <<~'ACTIVE')
          module Metanorma
            module ActiveFlavor
              module Payload
                VALUE = +"active"
              end
            end
          end
        ACTIVE
        File.write(inactive_path,
                   'raise "inactive flavor autoload was resolved"')

        module Metanorma
          module ActiveFlavor; end
          module InactiveFlavor; end
        end
        Metanorma::ActiveFlavor.autoload(:Payload, active_path)
        Metanorma::InactiveFlavor.autoload(:Payload, inactive_path)

        Metanorma::Core::Flavors.register(Metanorma::Core::Flavor.new(
          name: :active_flavor, gem: "metanorma-active-flavor",
          model_root: "Metanorma::ActiveFlavor::Document::Root"))
        Metanorma::Core::Flavors.register(Metanorma::Core::Flavor.new(
          name: :inactive_flavor, gem: "metanorma-inactive-flavor",
          model_root: "Metanorma::InactiveFlavor::Document::Root"))

        Metanorma::Compile::RactorSeal.seal!
        raise "active autoload resolved before request" unless
          Metanorma::ActiveFlavor.autoload?(:Payload)

        Metanorma::Compile::RactorSeal.seal_flavors!(:active_flavor)
        raise "active autoload not resolved" if
          Metanorma::ActiveFlavor.autoload?(:Payload)
        raise "inactive autoload resolved" unless
          Metanorma::InactiveFlavor.autoload?(:Payload)

        probe = Ractor.new do
          value = Metanorma::ActiveFlavor::Payload::VALUE
          value.frozen? && value == "active"
        end
        got = Timeout.timeout(60) do
          defined?(Ractor::Port) ? probe.value : probe.take
        end
        raise "worker probe #{got.inspect}" unless got == true
        puts "ACTIVE_FLAVOR_ONLY_OK"
      end
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("ACTIVE_FLAVOR_ONLY_OK")
  end

  it "renders an IsoDoc I18n Liquid template in a worker as in main" do
    out, status = run_script(<<~'RUBY')
      require "isodoc/i18n"

      labels = IsoDoc::I18n.new("en", "Latn")
      Metanorma::Compile::RactorSeal.seal!
      expected = labels.populate(["edition_ordinal"], { "var1" => "3" })
      expected_part = labels.populate(%w(title_prefixes part), { "var1" => "7" })

      probe = proc do
        out = {}
        begin
          i18n = IsoDoc::I18n.new("en", "Latn")
          out[:edition] = i18n.populate(["edition_ordinal"], { "var1" => "3" })
          out[:part] = i18n.populate(%w(title_prefixes part), { "var1" => "7" })
          out[:i18n_filters] = Liquid::Template
            .parse("{{ '3' | ordinal_word: '', '' }}").render!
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
      raise "edition #{got[:edition].inspect}" unless got[:edition] == expected
      raise "edition empty" unless got[:edition].include?("edition")
      raise "part #{got[:part].inspect}" unless got[:part] == expected_part
      raise "part empty" unless got[:part].include?("7")
      raise "filters #{got[:i18n_filters].inspect}" unless got[:i18n_filters] == "third"
      puts "LIQUID_I18N_OK"
    RUBY
    expect(status.success?).to be(true), out
    expect(out).to include("LIQUID_I18N_OK")
  end
end
