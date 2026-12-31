require "bundler/gem_tasks"
require "rspec/core/rake_task"
require "metanorma/gem_tasks"

Metanorma::GemTasks.install
RSpec::Core::RakeTask.new(:spec)

task default: :spec
