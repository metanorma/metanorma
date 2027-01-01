# frozen_string_literal: true

require "open3"
require "pathname"
require "set"
require_relative "input_closure"

module Metanorma
  class Collection
    # The files of a collection's git repository that changed since a git
    # ref, for change-aware collection builds (metanorma-cli#495): a
    # member whose sources did not change keeps its existing output
    # instead of being compiled again.
    #
    # The comparison is between REF and the working tree, so committed,
    # staged and unstaged edits all count, as do untracked files. What
    # counts as a member's sources is the complete {InputClosure}
    # (metanorma#2140): the member's file, the AsciiDoc file it is compiled
    # from (for an XML member with an .adoc sibling), every literal or glob
    # `include::` and `embed::` target transitively, the update registers
    # they name (`update-records=` on a block, or the `:update-records:`
    # document attribute), the local assets the sources reference, and the
    # repository's Gemfile.lock (a toolchain change affects every member).
    # Include/embed/asset targets and register paths built from attributes
    # the sources define are resolved; ones built from attributes no source
    # defines cannot be followed and are reported by {#unresolved}.
    class ChangeSet
      attr_reader :ref

      # A ChangeSet passes through; a git ref builds one; nil means a
      # normal build, which renders every member.
      def self.for(value, dir, **)
        case value
        when nil, false, "" then nil
        when ChangeSet then value
        else new(value.to_s, dir, **)
        end
      end

      def initialize(ref, dir, compile_options: {}, toolchain: nil,
                     lockfile: nil)
        @ref = ref
        @dir = File.expand_path(dir)
        # The top level as a path relative to dir, resolved by Ruby like the
        # member paths, so both sides compare equal (Windows short names,
        # symlinked checkouts).
        cdup, ok = git("rev-parse", "--show-cdup")
        ok or raise ArgumentError, "#{@dir} is not inside a git repository"
        @root = norm(File.expand_path(cdup.strip, @dir))
        git("rev-parse", "--verify", "--quiet", "#{ref}^{commit}").last or
          raise ArgumentError, "unknown git ref #{ref} in #{@root}"
        @changed = changed_paths
        @closure_options = {
          compile_options: compile_options,
          toolchain: toolchain,
          lockfile: lockfile || repo_lockfile,
        }
        @memo = {}
        @closures = {}
        @mutex = Mutex.new
      end

      # Absolute paths of the files that changed since the ref.
      def paths
        @changed.dup
      end

      # Did the member stored at file change since the ref?
      def changed?(file)
        abs = expand(file)
        @mutex.synchronize do
          @memo.fetch(abs) do
            @memo[abs] = closure_for(abs).watched_files.any? do |source|
              @changed.include?(source)
            end
          end
        end
      end

      # Absolute paths of the member's complete input closure (see
      # {InputClosure}), as a Set.
      def sources(file)
        Set.new(closure(file).files)
      end

      # The member's {InputClosure}.
      def closure(file)
        abs = expand(file)
        @mutex.synchronize { closure_for(abs) }
      end

      # The member's complete input-closure digest, covering compile options
      # and toolchain versions as well as the source files.
      def digest(file)
        closure(file).digest
      end

      # References in the member's closure that could not be resolved
      # statically (see {InputClosure#unresolved}).
      def unresolved(file)
        closure(file).unresolved
      end

      def unresolved?(file)
        !unresolved(file).empty?
      end

      private

      def expand(file)
        norm(File.expand_path(file, @dir))
      end

      # The repository's own Gemfile.lock, when it has one: a lockfile
      # change in git is a toolchain change for every member.
      def repo_lockfile
        path = File.join(@root, "Gemfile.lock")
        File.file?(path) ? path : nil
      end

      def closure_for(abs)
        @closures[abs] ||= InputClosure.new(
          abs, root: @dir, **@closure_options
        )
      end

      def changed_paths
        diff, ok = git("diff", "--name-only", "-z", @ref, "--")
        ok or raise ArgumentError, "git diff against #{@ref} failed"
        untracked, = git("ls-files", "--others", "--exclude-standard", "-z")
        (diff.split("\0") + untracked.split("\0")).to_set do |p|
          File.join(@root, p)
        end
      end

      # Resolve symlinks the same way for the top level and member paths.
      def norm(path)
        File.exist?(path) ? File.realpath(path) : path
      end

      def git(*args)
        out, status = Open3.capture2("git", "-C", @dir, *args,
                                     err: File::NULL)
        [out, status.success?]
      end
    end
  end
end
