# frozen_string_literal: true

# One-shot migration: the three logo hashes (logos_light / logos_dark /
# header_logos) become the logo records collection + slot declarations.
# Run from the repo root: ruby script/migrate-logo-records.rb

require "yaml"

root = "data/themes"

Dir.children(root).sort.each do |e|
  path = File.join(root, e)
  yaml_path = if File.directory?(path)
                File.join(path, "theme.yaml")
              elsif e.end_with?(".yaml")
                path
              end
  next unless yaml_path && File.file?(yaml_path)

  text = File.read(yaml_path)
  cfg = YAML.safe_load_file(yaml_path, aliases: false)

  records = []
  (cfg["logos_light"] || {}).each do |p, f|
    records << { "publisher" => p, "use" => "cover", "style" => "color-light", "file" => f }
  end
  (cfg["logos_dark"] || {}).each do |p, f|
    records << { "publisher" => p, "use" => "cover", "style" => "color-dark", "file" => f }
  end
  (cfg["header_logos"] || {}).each do |p, f|
    records << { "publisher" => p, "use" => "header", "style" => "color-light", "file" => f }
  end

  slots = []
  records.select { |r| r["use"] == "cover" }.map { |r| r["style"] }.uniq.each do |s|
    slots << { "slot" => "cover", "use" => "cover", "style" => s }
  end
  records.select { |r| r["use"] == "header" }.map { |r| r["style"] }.uniq.each do |s|
    slots << { "slot" => "header", "use" => "header", "style" => s }
  end

  had_keys = %w[logos_light logos_dark header_logos].any? do |k|
    text.match?(/^#{k}:/)
  end

  block = String.new
  if records.empty?
    if cfg["extends"] && had_keys
      # Explicit child cut: the extending theme replaces the parent's
      # records with its own empty set, as the empty hash maps did.
      block << "logos: []\n"
    end
  else
    block << "logos:\n"
    records.each do |r|
      block << "- publisher: #{r['publisher']}\n"
      block << "  use: #{r['use']}\n"
      block << "  style: #{r['style']}\n"
      block << "  lang: #{r['lang']}\n" if r["lang"]
      block << "  file: #{r['file']}\n"
    end
    block << "logo_slots:\n"
    slots.each do |s|
      block << "- slot: #{s['slot']}\n"
      block << "  use: #{s['use']}\n"
      block << "  style: #{s['style']}\n"
    end
  end

  next if !had_keys && block.empty?

  %w[logos_light logos_dark header_logos].each do |k|
    text = text.sub(/^#{k}: \{\}\n/, "")
    text = text.sub(/^#{k}:\n(?:[ \t]+.*\n)*/, "")
  end

  if block.empty?
    File.write(yaml_path, text)
    puts "stripped: #{yaml_path}"
  else
    new_text =
      if text.match?(/^publisher_name:.*\n/)
        text.sub(/^(publisher_name:.*\n)/) { Regexp.last_match(1) + block }
      elsif text.match?(/^publishers:\n(?:[ \t-]+.*\n)*/)
        text.sub(/^(publishers:\n(?:[ \t-]+.*\n)*)/) { Regexp.last_match(1) + block }
      else
        raise "no publisher anchor in #{yaml_path}"
      end
    File.write(yaml_path, new_text)
    puts "migrated: #{yaml_path}"
  end
end
