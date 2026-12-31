# frozen_string_literal: true

require "spec_helper"

# Metanorma/mxg #66: the Asciidoctor runtime is gone. Core code must not
# reference it outside comments, and the only specs allowed to name it are
# the guards that assert its absence.
RSpec.describe "removed Asciidoctor dependency" do
  let(:root) { File.expand_path("../..", __dir__) }
  let(:guard_files) do
    %w[
      spec/metanorma/document/builder/asciidoctor_free_spec.rb
      spec/metanorma/input/document_spec.rb
      spec/metanorma/asciidoctor_removed_spec.rb
    ]
  end

  def code_hits(pattern)
    Dir.glob(File.join(root, pattern)).flat_map do |file|
      File.readlines(file, encoding: "UTF-8").each_with_index.filter_map do |line, i|
        next if line.strip.start_with?("#")

        "#{file.sub("#{root}/", "")}:#{i + 1}" if line.match?(/\bAsciidoctor\b/)
      end
    end
  end

  it "has no Asciidoctor reference in core lib code" do
    expect(code_hits("lib/**/*.rb")).to be_empty
  end

  it "names Asciidoctor only in the absence guards in specs" do
    hits = code_hits("spec/**/*.rb").map { |h| h.split(":").first }
    expect(hits.uniq - guard_files).to be_empty
  end

  it "does not define the Asciidoctor constant" do
    expect(defined?(Asciidoctor)).to be_nil
  end
end
