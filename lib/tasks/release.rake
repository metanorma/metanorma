# frozen_string_literal: true

require "bundler"
require "tsort"

namespace :release do
  desc "Print family gems in dependency-first order (optional lockfile path)"
  task :order, [:lockfile] do |_task, args|
    lock = Bundler.locked_gems unless args[:lockfile]
    # bundle exec can write the lockfile after caching its absence.
    path = args[:lockfile] || Bundler.default_lockfile unless lock
    if path && (args[:lockfile] || File.file?(path))
      lock = Bundler::LockfileParser.new(File.read(path))
    end
    raise ArgumentError, "No resolved bundle lockfile found" unless lock

    specs = lock.specs.select do |spec|
      spec.name.match?(/\A(?:metanorma|relaton|isodoc|sts|lutaml)(?:-|\z)/)
    end.group_by(&:name)
    children = lambda do |name, &block|
      dependencies = specs.fetch(name).flat_map(&:dependencies)
      dependencies.map(&:name).uniq.sort.each do |dep|
        block.call(dep) if specs.key?(dep)
      end
    end
    begin
      order = TSort.tsort(specs.keys.sort.method(:each), children)
    rescue TSort::Cyclic => e
      raise ArgumentError, "Cycle in release dependencies: #{e.message}"
    end
    order.each { |name| puts "#{name} #{specs.fetch(name).first.version}" }
  end
end
