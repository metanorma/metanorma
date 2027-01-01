# frozen_string_literal: true

require_relative "../../spec_helper"
require "tmpdir"

RSpec.describe Metanorma::Compile do
  it "parses the presentation XML once across html and mko outputs" do
    Dir.mktmpdir("mn-model-cache") do |dir|
      src = File.join(dir, "doc.adoc")
      File.write(src, <<~ADOC)
        = Cache probe
        :docnumber: 1
        :novalid:
        :no-isobib:

        == Scope

        Cache probe body.
      ADOC
      cache = Metanorma::Core::PresentationModelCache.new
      compile = described_class.new
      compile.compile(src, type: "generic", extension_keys: %i[html xml mko],
                           output_dir: dir, agree_to_terms: true,
                           no_install_fonts: true,
                           presentation_model_cache: cache)

      expect(compile.errors).to be_empty
      expect(cache.stats).to eq(entries: 1, hits: 1, misses: 1)
      expect(Metanorma::Core::PresentationModelCache.current).to be_nil
      expect(File.read(File.join(dir, "doc.html")))
        .to include("Cache probe body.")
      expect(Dir[File.join(dir, "*.mko")]).not_to be_empty
    end
  end
end
