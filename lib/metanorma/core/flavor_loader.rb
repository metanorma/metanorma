# frozen_string_literal: true

require "date"

module Metanorma
  module Core
    # Locate and load the right flavor gem (e.g. +metanorma-iso+,
    # +metanorma-itu+) for a given standard type, registering its
    # processor with {Metanorma::Registry} as a side effect.
    #
    # Standard types may be specified as a "taste" name
    # (e.g. +:bipm+, +:icc+) which is mapped to its canonical flavor
    # via {Metanorma::TasteRegister}. Flavor gems follow the
    # +metanorma-<flavor>+ naming convention.
    #
    # The +load_flavor+ entry point both resolves and loads, and is
    # idempotent: if the flavor's processor is already registered,
    # no gem load is attempted.
    module FlavorLoader
      module_function

      # Resolve a standard type or taste name to its canonical flavor
      # symbol via the TasteRegister.
      #
      # @param stdtype [Symbol, String] standard type or taste name.
      # @return [Symbol] canonical flavor symbol (the input if no
      #   taste alias matched).
      def taste2flavor(stdtype)
        stdtype = stdtype.to_sym
        entry = Flavors.find(stdtype)
        return entry.name if entry && !entry.taste?

        # A direct flavor gem of the same name takes precedence over a
        # legacy taste alias (e.g. metanorma-iala registers the direct
        # :iala flavor while metanorma-taste still aliases :iala to
        # :iho). The direct gem registers its own flavor-table entry and
        # processor when loaded.
        return stdtype if gem_installed?(stdtype2flavor_gem(stdtype))
        return Flavors.table.canonical_name(stdtype) if entry&.taste?

        # Transitional: taste entries land in the table with
        # metanorma-taste's restructure PR; until then fall back to
        # TasteRegister.aliases. Removed in this branch's final commit.
        tastes = Metanorma::TasteRegister.instance.aliases
        tastes[stdtype] and stdtype = tastes[stdtype].to_sym
        stdtype
      end

      # Map a canonical flavor symbol to its gem name.
      #
      # @param stdtype [Symbol, String] canonical flavor symbol.
      # @return [String] gem name (e.g. +"metanorma-iso"+).
      def stdtype2flavor_gem(stdtype)
        "metanorma-#{stdtype}"
      end

      # The converter backend a flavor's documents convert through: the
      # backend its registered processor declares, else the flavor name
      # itself. A direct flavor may share another flavor's converter
      # (OIML converts through the ISO converter).
      #
      # @param stdtype [Symbol, String] flavor or taste name.
      # @return [Symbol] the converter backend name.
      def converter_backend(stdtype)
        canonical = taste2flavor(stdtype)
        processor = Metanorma::Registry.instance.find_processor(canonical)
        processor&.converter_backend || canonical
      end

      # The error a library caller receives from {.load_flavor} with
      # +on_failure: :raise+ instead of a process abort. +diagnostic+ is
      # the typed :parse error Diagnostic describing the failure.
      class FlavorLoadError < StandardError
        attr_reader :diagnostic

        def initialize(message, diagnostic: nil)
          super(message)
          @diagnostic = diagnostic
        end
      end

      # Load the flavor gem for +stdtype+ if its processor is not yet
      # registered, and return the canonical flavor symbol.
      #
      # By default a fatal LoadError emits a :parse Diagnostic to +log+
      # (when given) and calls +abort+ via {Metanorma::Util#log}
      # (severity +:fatal+); no error file is written. If the gem loads
      # but does not register a processor under the expected canonical
      # name, the same fatal-abort path runs. A library caller (e.g.
      # Metanorma::Compile::Contract) passes +on_failure: :raise+ to
      # receive {FlavorLoadError} carrying the Diagnostic instead, with no
      # process exit or console output.
      #
      # @param stdtype [Symbol, String] standard type or taste name.
      # @param log [Metanorma::Utils::Log, nil] log a load failure goes to.
      # @param on_failure [Symbol, nil] nil aborts the process as before;
      #   :raise raises {FlavorLoadError}.
      # @return [Symbol] canonical flavor symbol.
      def load_flavor(stdtype, log: nil, on_failure: nil)
        canonical = taste2flavor(stdtype)
        registered?(canonical) and return canonical
        gem_name = stdtype2flavor_gem(canonical)
        gem_installed?(gem_name) or
          return flavor_unknown(
            gem_name, stdtype, log: log, on_failure: on_failure
          )
        require_flavor_gem(gem_name, stdtype, log, on_failure: on_failure)
        canonical = load_taste_base(stdtype, canonical, gem_name, log,
                                    on_failure: on_failure) or return
        registered?(canonical) or
          flavor_unsupported(gem_name, stdtype, log: log,
                                               on_failure: on_failure)
        canonical
      end

      # A flavor gem that owns a taste configuration (e.g.
      # metanorma-pdfa) registers the taste at load; the taste then
      # resolves to its base flavor, whose gem supplies the processor.
      # Returns the resolved flavor, or nil when its gem is unknown.
      def load_taste_base(stdtype, canonical, gem_name, log,
                          on_failure: nil)
        resolved = taste2flavor(stdtype)
        resolved == canonical || registered?(resolved) and return resolved
        base_gem = stdtype2flavor_gem(resolved)
        gem_installed?(base_gem) or
          return flavor_unknown(
            base_gem, stdtype, log: log, on_failure: on_failure
          )
        base_gem == gem_name or
          require_flavor_gem(base_gem, stdtype, log,
                             on_failure: on_failure)
        resolved
      end

      def registered?(flavor)
        Metanorma::Registry.instance.supported_backends.include?(flavor)
      end

      FLAVOR_UNKNOWN_RULE = "METANORMA_FLAVOR_UNKNOWN"
      FLAVOR_UNSUPPORTED_RULE = "METANORMA_FLAVOR_UNSUPPORTED"

      # An unknown standard type resolves to a gem name nothing installed
      # provides; requiring it would surface a raw LoadError named after
      # arbitrary user input. Degrade to the fatal warning instead — the
      # error-log/report ceremony is for gems that exist but fail to load.
      def flavor_unknown(gem_name, stdtype, log: nil, on_failure: nil)
        msg = <<~MSG
          Error: the standard type `#{stdtype}` is unknown to Metanorma:
          no `#{gem_name}` gem is installed.

          Check the requested standard type, or install the gem that
          provides it.
        MSG
        diagnostic = flavor_unknown_diagnostic(gem_name, stdtype, msg)
        fail_flavor(msg, log: log, on_failure: on_failure,
                         diagnostic: diagnostic)
      end

      def flavor_unknown_diagnostic(gem_name, stdtype, message)
        Metanorma::Diagnostic.new(
          rule_id: FLAVOR_UNKNOWN_RULE, stage: "parse", severity: 0,
          policy: "error", message_ref: FLAVOR_UNKNOWN_RULE,
          message: message.strip,
          context: "standard type `#{stdtype}` resolves to missing gem " \
                   "`#{gem_name}`"
        )
      end

      def gem_installed?(gem_name)
        # Folded-in flavors (metanorma-generic, metanorma-standoc) ship inside
        # the consolidated metanorma gem on $LOAD_PATH (lib/metanorma/<name>.rb)
        # without their own gemspec.
        folded = gem_name.delete_prefix("metanorma-")
        return true if $LOAD_PATH.any? do |d|
          File.file?(File.join(d, "#{gem_name}.rb")) ||
            File.file?(File.join(d, "metanorma", "#{folded}.rb"))
        end

        Gem::Specification.find_by_name(gem_name)
      rescue Gem::LoadError
        false
      end

      # Require the flavor gem and log success / failure. On +LoadError+,
      # delegates to {.flavor_load_failure} which records a :parse
      # Diagnostic and produces a fatal abort. Used internally by
      # {.load_flavor}.
      #
      # @param gem_name [String] gem name (e.g. +"metanorma-iso"+).
      # @param stdtype [Symbol, String] standard type for the user-facing
      #   info log line.
      # @param log [Metanorma::Utils::Log, nil] log the failure goes to.
      def require_flavor_gem(gem_name, stdtype, log = nil, on_failure: nil)
        Metanorma::Util.log("[metanorma] Info: Loading `#{gem_name}` gem " \
                            "for standard type `#{stdtype}`.", :info)
        require flavor_require_path(gem_name, stdtype)
        Metanorma::Util.log("[metanorma] Info: gem `#{gem_name}` loaded.",
                            :info)
      rescue LoadError => e
        flavor_load_failure(e, gem_name, log, on_failure: on_failure)
      end

      FLAVOR_LOAD_RULE = "METANORMA_FLAVOR_LOAD"

      # The require path of a flavor: the flavor gem's own entry file
      # (+metanorma-iso+), or for a folded-in flavor (metanorma-generic,
      # metanorma-standoc) that ships inside the consolidated gem, its
      # root under metanorma/.
      def flavor_require_path(gem_name, stdtype)
        return gem_name if $LOAD_PATH.any? do |d|
          File.file?(File.join(d, "#{gem_name}.rb"))
        end
        return "metanorma/#{stdtype}" if $LOAD_PATH.any? do |d|
          File.file?(File.join(d, "metanorma", "#{stdtype}.rb"))
        end

        gem_name
      end

      # The Diagnostic for a flavor gem that failed to load: stage
      # :parse (nothing of the document can be read without its
      # flavor), severity 0 (abort). The backtrace goes in context, in
      # place of the dated error file the loader used to write.
      #
      # @param err [Exception] the LoadError raised by +require+.
      # @param gem_name [String] gem name that failed to load.
      # @return [Metanorma::Diagnostic]
      def flavor_load_diagnostic(err, gem_name)
        Metanorma::Diagnostic.new(
          rule_id: FLAVOR_LOAD_RULE, stage: "parse", severity: 0,
          policy: "error", message_ref: FLAVOR_LOAD_RULE,
          message: "the `#{gem_name}` gem failed to load: #{err.message}",
          context: Array(err.backtrace).join("\n")
        )
      end

      # Record a failed gem load as a :parse Diagnostic in +log+ (when
      # one is given) and abort with a user-facing fatal message that
      # points the user at the metanorma issue tracker. No file is
      # written here: Compile#compile writes the log, this Diagnostic
      # included, to <basename>.diagnostics.json as it unwinds.
      #
      # @param err [Exception] the LoadError raised by +require+.
      # @param gem_name [String] gem name that failed to load.
      # @param log [Metanorma::Utils::Log, nil] log the diagnostic goes to.
      # @return [void] (calls +abort+ via {Metanorma::Util#log}).
      def flavor_load_failure(err, gem_name, log = nil, on_failure: nil)
        diagnostic = flavor_load_diagnostic(err, gem_name)
        log&.emit(diagnostic)
        msg = <<~MSG
          Error: #{err.message}
          Metanorma has encountered an exception.

          If this problem persists, please report this issue at the following link:

          * https://github.com/metanorma/metanorma/issues/new

          Your valuable feedback is very much appreciated!

          - The Metanorma team
        MSG
        fail_flavor(msg, log: log, on_failure: on_failure,
                         diagnostic: diagnostic, emit: false)
      end

      # Fatal-abort path for the case where the flavor gem loaded but
      # did not register a processor for the requested standard type.
      #
      # @param gem_name [String] gem name that loaded.
      # @param stdtype [Symbol, String] standard type that the gem did
      #   not register a processor for.
      # @return [void] (calls +abort+ via {Metanorma::Util#log}).
      def flavor_unsupported(gem_name, stdtype, log: nil, on_failure: nil)
        msg = "[metanorma] Error: The `#{gem_name}` gem does " \
              "not support the standard type #{stdtype}. Exiting."
        diagnostic = Metanorma::Diagnostic.new(
          rule_id: FLAVOR_UNSUPPORTED_RULE, stage: "parse", severity: 0,
          policy: "error", message_ref: FLAVOR_UNSUPPORTED_RULE,
          message: msg,
          context: "gem `#{gem_name}` loaded without a processor for " \
                   "`#{stdtype}`"
        )
        fail_flavor(msg, log: log, on_failure: on_failure,
                         diagnostic: diagnostic)
      end

      # Report a flavor resolution failure either as the historical fatal
      # abort or, for library callers with +on_failure: :raise+, as a
      # {FlavorLoadError} carrying the typed Diagnostic.
      def fail_flavor(message, on_failure:, diagnostic: nil, log: nil,
                      emit: true)
        if on_failure == :raise
          log&.emit(diagnostic) if diagnostic && emit
          raise FlavorLoadError.new(message.to_s.strip,
                                    diagnostic: diagnostic)
        end
        Metanorma::Util.log(message, :fatal)
      end
    end
  end
end
