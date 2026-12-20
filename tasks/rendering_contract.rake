# frozen_string_literal: true

namespace :rendering_contract do
  desc "Regenerate the rendering contract TypeScript and JSON Schema files"
  task :generate do
    require_relative "../lib/metanorma/document"
    written = Metanorma::Document::RenderingContract::Artifacts.write!
    puts "Wrote #{written.join(', ')}"
  end

  desc "Fail when generated rendering contract files are out of date"
  task :check do
    require_relative "../lib/metanorma/document"
    stale = Metanorma::Document::RenderingContract::Artifacts.stale
    unless stale.empty?
      abort "Rendering contract files are stale: #{stale.join(', ')}. " \
            "Run `rake rendering_contract:generate`."
    end

    puts "Rendering contract files are up to date."
  end
end
