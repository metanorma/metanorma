# frozen_string_literal: true

require "spec_helper"
require "rake"

RSpec.describe Rake::Task do
  let(:failed_exit) do
    an_instance_of(SystemExit).and(have_attributes(status: 1))
  end

  around do |example|
    Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
  end

  def run_parity(path)
    Rake.with_application do
      load File.expand_path("../../lib/tasks/parity.rake", __dir__)
      described_class["parity:html"].invoke("standoc", path)
    end
  end

  it "aborts parity:html with a short message for a missing path" do
    expect { run_parity("missing") }
      .to output("No such file or directory: missing\n").to_stderr
      .and raise_error(failed_exit)
  end
end
