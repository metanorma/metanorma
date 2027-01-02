# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class Selagraph < Format
          # Resolves a delegated section title from the model's localized
          # title regions (Core I, *Title delegation to a region*).
          #
          # Regions come from the Metanorma i18n label packs (the executable
          # localized titles) and from any Selagraph profile model a document
          # imports with `use <module> from "<path>.selm"`. A `.selm` region
          # overrides the built-in label for the same localized key; the
          # document locale selects the title, falling back to the base
          # language and then English.
          class Regions
            LABEL_KEYS = {
              "foreword" => "foreword",
              "introduction" => "introduction",
              "scope" => "scope",
              "normref" => "normref",
              "normative-references" => "normref",
              "terms" => "termsdef",
              "termsdef" => "termsdef",
              "annex" => "annex",
              "bibliography" => "bibliography",
              "abstract" => "abstract",
              "acknowledgements" => "acknowledgements",
              "executivesummary" => "executivesummary",
              "table-of-contents" => "table_of_contents",
            }.freeze

            def initialize(imports = [], base_dir: nil, docfile: nil)
              @regions = {}
              @fallbacks = {}
              @base_dir = base_dir
              @docfile = docfile
              Array(imports).each { |import| load_selm(import) }
            end

            # Resolve a region name (`iso-standard.foreword`,
            # `iso-standard.normref.title`, `foreword`) in the document
            # locale.
            def resolve(name, locale)
              path = name.to_s.strip.sub(/\.title\z/, "")
              return nil if path.empty?

              titles = @regions[path] || @fallbacks[key_of(path)]
              if titles
                title = pick(titles, locale)
                return title if title
              end
              builtin_label(path, locale)
            end

            private

            def key_of(path)
              path.split(".").last
            end

            def builtin_label(path, locale)
              key = key_of(path)
              label_key = LABEL_KEYS[key] || (LABEL_KEYS.key?(path) ? LABEL_KEYS[path] : nil)
              return nil if label_key.nil?

              label = Metanorma::Document::Builder::Labels.default
                .label(label_key, language: locale)
              label.to_s.empty? ? nil : label
            rescue StandardError
              nil
            end

            def load_selm(import)
              path = import[:path].to_s
              return if path.empty?

              full = resolve_path(path)
              return unless full && File.file?(full)

              parse_regions(File.read(full)).each do |name, titles|
                @regions[name] = titles
                key = key_of(name.sub(/\.title\z/, ""))
                @fallbacks[key] ||= titles
              end
            rescue StandardError
              nil
            end

            def resolve_path(path)
              base = if @docfile
                       File.dirname(File.expand_path(@docfile))
                     elsif @base_dir
                       File.expand_path(@base_dir)
                     end
              base ? File.expand_path(path, base) : File.expand_path(path)
            end

            def parse_regions(text)
              lines = text.to_s.lines
              regions = {}
              index = 0
              while index < lines.length
                match = lines[index].match(/\A\s*region\s+([A-Za-z0-9_.-]+)\s*\{\s*\z/)
                unless match
                  index += 1
                  next
                end
                name = match[1]
                body, index = block_lines(lines, index)
                titles = parse_titles(body)
                regions[name] = titles unless titles.empty?
              end
              regions
            end

            def block_lines(lines, start)
              depth = lines[start].count("{") - lines[start].count("}")
              body = []
              index = start + 1
              while index < lines.length && depth.positive?
                line = lines[index]
                depth += line.count("{") - line.count("}")
                if depth.zero?
                  index += 1
                  break
                end
                body << line
                index += 1
              end
              [body, index]
            end

            def parse_titles(lines)
              titles = {}
              in_title = false
              depth = 0
              lines.each do |line|
                stripped = line.strip
                next if stripped.empty? || stripped.start_with?("//")

                if !in_title
                  if stripped.match?(/\Atitle\s*:\s*\{/)
                    in_title = true
                    depth = stripped.count("{") - stripped.count("}")
                  elsif (match = stripped.match(/\Atitle\s*:\s*"([^"]*)"\s*\z/))
                    titles["en"] ||= match[1]
                  end
                else
                  depth += stripped.count("{") - stripped.count("}")
                  if depth <= 0
                    in_title = false
                  elsif (match = stripped.match(/\A["']?([A-Za-z0-9_-]+)["']?\s*:\s*"([^"]*)"\s*,?\s*\z/))
                    titles[match[1]] = match[2]
                  end
                end
              end
              titles
            end

            def pick(titles, locale)
              tag = locale.to_s.strip
              return titles["en"] if tag.empty?

              titles[tag] || titles[tag.split("-").first] || titles["en"] ||
                titles.values.first
            end
          end
        end
      end
    end
  end
end
