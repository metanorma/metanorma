require "bundler/gem_tasks"
require "rspec/core/rake_task"

RSpec::Core::RakeTask.new(:spec)

Dir.glob(File.join(__dir__, "lib/tasks/*.rake")).each { |file| load file }

task default: :spec
