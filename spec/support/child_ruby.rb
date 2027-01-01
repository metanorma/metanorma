# frozen_string_literal: true

require "rbconfig"
require "tempfile"

# Runs a script in a child Ruby process under a limit the parent enforces:
# deadlocked Ractors never let a Timeout inside the child fire. Output goes
# to a file, so nothing the child leaves behind can block the read.
module ChildRuby
  class Hung < RuntimeError; end

  # +attempts+ is for a script that hangs now and then: only a hang is tried
  # again, never a failure.
  def run_child_ruby(script, timeout: 120, attempts: 1)
    run_child_ruby_once(script, timeout)
  rescue Hung
    (attempts -= 1).positive? ? retry : raise
  end

  def run_child_ruby_once(script, timeout)
    Tempfile.create("child-ruby") do |log|
      pid = Process.spawn(RbConfig.ruby, "-e", script, out: log, err: log)
      waiter = Process.detach(pid)
      finished = waiter.join(timeout)
      unless finished
        Process.kill("KILL", pid)
        waiter.join
      end
      out = File.read(log.path)
      raise Hung, "child Ruby killed after #{timeout}s:\n#{out}" unless finished

      [out, waiter.value]
    end
  end
end

RSpec.configure { |config| config.include ChildRuby }
