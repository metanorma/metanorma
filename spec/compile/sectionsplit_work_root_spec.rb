# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

RSpec.describe Metanorma::Compile do
  it "keeps the sectionsplit scratch under the compile work root" do
    Dir.mktmpdir do |dir|
      input = File.join(dir, "doc.presentation.xml")
      File.write(input, <<~XML)
        <metanorma xmlns="https://www.metanorma.org/ns/standoc">
          <bibdata><title>Title</title></bibdata><sections/>
        </metanorma>
      XML
      work_root = File.join(dir, "work")
      compile = described_class.new
      compile.init_work_root(File.read(input), { work_dir: work_root })
      split_opts = nil
      allow(Metanorma::Collection::Sectionsplit).to receive(:new) do |**opts|
        split_opts = opts
        instance_double(Metanorma::Collection::Sectionsplit,
                        build_collection: nil)
      end

      compile.sectionsplit_convert(input, nil, File.join(dir, "doc.html"))

      expect(split_opts[:dir]).to start_with(work_root)
    end
  end
end
