require "bundler/gem_tasks"
require "rspec/core/rake_task"
require "isodoc/gem_tasks"

IsoDoc::GemTasks.install
RSpec::Core::RakeTask.new(:spec)

task default: :spec

namespace :spec do
  desc "Run one shard of the RSpec suite (SPEC_SHARD/SPEC_SHARD_TOTAL, " \
       "SPEC_JSON_OUT, SPEC_BUDGET_MINUTES; metanorma#2105)"
  task :shard do
    require_relative "script/spec_shard"
    exit Metanorma::SpecShard.run_from_env
  end
end
