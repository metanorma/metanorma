# frozen_string_literal: true

# Files git tracks at the repository root that specs also use as scratch
# output: many specs write and FileUtils.rm_f test.xml. Snapshot them when
# the suite starts and put them back when it ends, so a spec run leaves no
# change (in particular no deletion) for a commit to pick up.
class TrackedRunFiles
  FILES = %w(test.xml).freeze

  def initialize(dir, files = FILES)
    @dir = dir
    @saved = files.each_with_object({}) do |f, saved|
      path = File.join(dir, f)
      File.file?(path) and saved[f] = File.binread(path)
    end
  end

  def restore
    @saved.each { |f, bytes| File.binwrite(File.join(@dir, f), bytes) }
  end
end
