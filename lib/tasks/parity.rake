# frozen_string_literal: true

# bundle exec rake -f lib/tasks/parity.rake 'parity:html[standoc,samples]'
namespace :parity do
  desc "Compare isodoc and document HTML for a presentation XML file or folder"
  task :html, %i[flavor path] do |_task, args|
    require "diff/lcs"
    require_relative "../metanorma/parity/html_content"

    path = args[:path]
    abort "Usage: parity:html[flavor,path]" unless args[:flavor] && path
    abort "No such file or directory: #{path}" unless File.exist?(path)

    files = Dir.exist?(path) ? Dir["#{path}/**/*.presentation.xml"] : [path]
    abort "No *.presentation.xml files in #{path}" if files.empty?

    comparer = Metanorma::Parity::HtmlContent.new(args[:flavor].to_sym)
    different = false
    files.each do |file|
      diff = comparer.compare(file)
      status = diff.empty? ? "parity" : "differences (-isodoc +document)"
      puts "#{file}: #{status}"
      different = true unless diff.empty?
      diff.each do |category, (reference, candidate)|
        puts "  #{category}:"
        Diff::LCS.diff(reference, candidate).flatten(1).each do |change|
          puts "    #{change.action}#{change.position + 1} #{change.element}"
        end
      end
    end
    exit 1 if different
  end
end
