# frozen_string_literal: true

require "fileutils"

namespace :site_runtime do
  desc "Build the Vue site runtime and refresh data/site_runtime assets"
  task :build do
    root = File.expand_path("..", __dir__)
    frontend = File.join(root, "frontend")
    system("cd #{frontend} && npm run build:site") ||
      raise("Site runtime build failed")
    $LOAD_PATH.unshift(File.join(root, "lib"))
    require_relative "../lib/metanorma/document"
    runtime = Metanorma::Document::SiteModel::SiteRuntime
    source = File.join(frontend, "dist-site")
    target = runtime.directory
    FileUtils.mkdir_p(target)
    %w[app.iife.js app.css].each do |name|
      from = File.join(source, name)
      raise "Missing built site runtime asset #{from}" unless File.file?(from)

      File.binwrite(File.join(target, name), File.binread(from))
    end
    manifest = runtime.build_manifest(target)
    File.write(runtime.manifest_path(target), "#{manifest.to_json}\n")
    puts "Wrote site runtime assets to #{target}"
  end

  desc "Verify data/site_runtime assets match the manifest"
  task :check do
    root = File.expand_path("..", __dir__)
    $LOAD_PATH.unshift(File.join(root, "lib"))
    require_relative "../lib/metanorma/document"
    runtime = Metanorma::Document::SiteModel::SiteRuntime
    manifest = runtime.manifest
    abort "Site runtime manifest missing or incompatible" if manifest.nil?

    paths = manifest.assets.map(&:path)
    %w[app.iife.js app.css].each do |name|
      abort "Site runtime manifest missing #{name}" unless paths.include?(name)
    end
    manifest.assets.each do |asset|
      path = File.join(runtime.directory, asset.path)
      checksum = Metanorma::Document::SiteModel::RenderHelpers.checksum(
        File.binread(path),
      )
      next if File.size(path) == asset.size && checksum == asset.checksum

      abort "Site runtime asset out of sync: #{asset.path}"
    end
    puts "Site runtime assets up to date."
  end
end
