require "bundler/gem_tasks"
require "rspec/core/rake_task"

RSpec::Core::RakeTask.new(:spec)

Dir.glob(File.join(__dir__, "lib/tasks/*.rake")).each { |file| load file }

task default: :spec

namespace :bench do
  desc "Compile synthetic ISO tables with timings (450 subsections, 362 rows)"
  task :tables, %i[subsections rows] do |_task, args|
    require_relative "spec/support/bench/table_heavy_doc"
    require_relative "lib/metanorma"
    require "tmpdir"

    args.with_defaults(subsections: 450, rows: 362)
    document = Metanorma::Bench::TableHeavyDoc.new(
      subsections: Integer(args[:subsections]), rows: Integer(args[:rows]),
    )
    saved_profile = ENV.fetch("METANORMA_PROFILE", nil)
    begin
      ENV["METANORMA_PROFILE"] = "1"
      Dir.mktmpdir("metanorma-bench-tables-") do |dir|
        input = File.join(dir, "tables.adoc")
        document.write(input)
        compiler = Metanorma::Compile.new
        compiler.compile(input, type: "iso", output_dir: dir,
                                install_fonts: false,
                                extension_keys: %i[xml presentation html doc])
        abort compiler.errors.join("\n") unless compiler.errors.empty?
      end
    ensure
      ENV["METANORMA_PROFILE"] = saved_profile
    end
  end
end
