# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        # The generic source format adapter: Ceradoc parses any format
        # it has registered (latex, cham, html, docx, odt, oscal, ...) to
        # the CoreModel, and includes resolve through Ceradoc's resolver.
        # A format whose source rules need handling of its own subclasses
        # this adapter and declares the format names it serves.
        class Format
          class << self
            # Declares the Ceradoc format names this adapter serves and
            # registers it in Source's adapter table.
            def format_names(*names)
              return @format_names if names.empty?

              @format_names = names
              adapters = ::Metanorma::Document::Builder::Source::ADAPTERS
              names.each { |name| adapters[name.to_s.downcase] = self }
              names
            end

            def parse(source, format: nil, base_dir: nil,
                      resolve_includes: false, docfile: nil,
                      literal_note_recovery: true)
              name = ::Ceradoc.normalize_format(format || ceradoc_format)
              document = ::Ceradoc.parse(source, format: name)
              if resolve_includes && base_dir
                document = resolve(document, base_dir)
              end
              document
            end

            # The format name looked up in the Ceradoc registry: the
            # adapter's first declared name unless the caller named one.
            def ceradoc_format
              format_names.first
            end

            private

            # AsciiDoc's :safe mode permits an include to leave the
            # including file's directory (e.g. a section including a
            # sibling directory through ".."); Ceradoc's default resolver
            # jails nested includes to their including file's directory.
            def resolve(document, base_dir, resolver: nil, parse_cache: nil)
              options = {
                base_dir: File.expand_path(base_dir),
                allow_unsafe: true,
                resolver: resolver,
              }
              options[:parse_cache] = parse_cache if parse_cache
              ::Ceradoc.resolve_includes(document, **options)
            end
          end
        end
      end
    end
  end
end
