# frozen_string_literal: true

require_relative "../../spec_helper"

RSpec.describe ChildRuby do
  it "kills a child that outlives its limit and reports its output" do
    failure = nil
    begin
      run_child_ruby("$stdout.sync = true; puts Process.pid; sleep",
                     timeout: 5)
    rescue RuntimeError => e
      failure = e.message
    end

    expect(failure).to start_with("child Ruby killed after 5s:")
    expect { Process.kill(0, Integer(failure.lines[1])) }
      .to raise_error(Errno::ESRCH)
  end

  it "tries a hung child again, but not a failed one" do
    Dir.mktmpdir do |dir|
      script = <<~RUBY
        runs = Dir.children(#{dir.inspect}).size
        File.write(File.join(#{dir.inspect}, runs.to_s), "")
        runs.zero? ? sleep : exit(runs)
      RUBY
      _, status = run_child_ruby(script, timeout: 5, attempts: 3)

      expect([status.exitstatus, Dir.children(dir).size]).to eq([1, 2])
    end
  end
end
