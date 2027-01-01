# frozen_string_literal: true

module Metanorma
  # Eagerly resolves RubyGems' ambiguous ("unresolved") dependencies.
  #
  # When a gem is activated with plain RubyGems (`gem "metanorma"`) and a
  # runtime dependency matches more than one installed version, RubyGems
  # does not choose a version: it records the dependency in
  # Gem::Specification.unresolved_deps and leaves the choice until the
  # dependency's file is first required. While that hash is non-empty, every
  # `require` whose file is not already in an active gem falls back to
  # Gem::Specification.find_in_unresolved_tree, which walks every installed
  # version of every transitive dependency of every unresolved gem. With
  # several installed versions of each gem (the normal state of a development
  # or CI machine) that walk takes minutes per require. Gems activated later
  # (default gems such as psych, pulled in by `require "yaml"`) repeat the
  # problem whenever they too have more than one installed version of a
  # runtime dependency.
  #
  # {.install!} clears the pending dependencies and hooks
  # Gem::Specification#activate so that any activation which defers a choice
  # settles it immediately: each pending dependency is activated at the same
  # version RubyGems' own lazy resolution picks when the dependency's file is
  # first required — the highest matching version without conflicts.
  # A pending dependency with no activatable version (a conflict with
  # already-activated gems, or a missing dependency) is dropped from the
  # pending set: RubyGems raises Gem::LoadError for it when its file is first
  # required, but leaving it pending would make every unrelated require walk
  # its whole dependency tree. unresolved_deps then stays empty and requires
  # take RubyGems' fast path. Bundler activates the full lockfile set itself
  # and leaves nothing unresolved, so {.install!} does nothing there.
  #
  # Requires that happen before any metanorma code loads (including the
  # `gem "metanorma"` call itself) cannot be intercepted; a plain-RubyGems
  # script that requires other gems before metanorma can load the hook first:
  #
  #   gem "metanorma"
  #   require "metanorma/activation"
  #   require "logger" # fast
  module Activation
    # Prepended to Gem::Specification so that completing an activation
    # settles the dependencies that activation deferred.
    module ActivateHook
      def activate
        return super unless Activation.applies?

        Activation.enter_activate
        begin
          super
        ensure
          Activation.leave_activate(resolve: $!.nil?)
        end
      end
    end

    class << self
      # Resolves pending dependencies and hooks further activations.
      # Requiring "metanorma/activation" runs this automatically; requiring
      # "metanorma" loads this file first.
      def install!
        return unless applies?

        resolve_pending!
        return if ::Gem::Specification < ActivateHook

        ::Gem::Specification.prepend(ActivateHook)
      end

      # Clears Gem::Specification.unresolved_deps by activating the
      # dependency set RubyGems deferred.
      def resolve_pending!
        return unless applies?

        MUTEX.synchronize { guarded_resolve }
      end

      def applies?
        return false unless defined?(::Gem::Specification)
        return false unless defined?(::Gem.loaded_specs)
        return false if defined?(::Bundler)
        return false if defined?(::Ractor) && ::Ractor.current != ::Ractor.main

        true
      end

      def enter_activate
        Thread.current[:metanorma_activation_depth] = activation_depth + 1
      end

      def leave_activate(resolve:)
        depth = activation_depth - 1
        Thread.current[:metanorma_activation_depth] = depth
        resolve_pending! if resolve && depth.zero?
      end

      private

      MUTEX = defined?(Monitor) ? Monitor.new : Mutex.new
      private_constant :MUTEX

      def guarded_resolve
        return if resolving

        begin
          self.resolving = true
          resolve_loop
        ensure
          self.resolving = false
        end
      end

      def resolve_loop
        while resolve_pass
          break if ::Gem::Specification.unresolved_deps.empty?
        end
      end

      # Snapshots the pending pairs: activation adds new entries, and a bare
      # `unresolved[name]` lookup would insert one through the hash's default
      # proc. Resolves one entry per pass; true when the pending set shrank.
      # No activatable version: the lazy resolver would raise Gem::LoadError
      # when the dependency's file is required; dropping the entry keeps
      # that failure without poisoning every require.
      def resolve_pass
        unresolved = ::Gem::Specification.unresolved_deps
        unresolved.to_a.any? do |name, dep|
          next false unless unresolved.key?(name)

          activate_matching(dep)
          unresolved.delete(name)
          true
        end
      end

      # Activates the best matching, non-conflicting version of +dep+, the
      # same choice RubyGems' require path makes for an ambiguous dependency.
      def activate_matching(dep)
        dep.to_specs.each do |spec|
          next if spec.has_conflicts?

          return true if activate_candidate(spec)
        end
        false
      rescue ::Gem::LoadError
        false
      end

      # Activates +spec+ (reporting success once it is loaded), skipping
      # versions whose activation raises Gem::LoadError over a conflict or a
      # missing dependency.
      def activate_candidate(spec)
        spec.activate
        true
      rescue ::Gem::LoadError
        false
      end

      def activation_depth
        Thread.current[:metanorma_activation_depth] || 0
      end

      def resolving
        @resolving
      end

      def resolving=(value)
        @resolving = value
      end
    end
  end
end

Metanorma::Activation.install!
