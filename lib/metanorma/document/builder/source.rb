# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      # The source front end: source text in any Ceradoc input format to
      # the CoreModel document the builder consumes. A format with source
      # rules of its own is a Format adapter (a subclass declaring the
      # Ceradoc format names it serves); every other Ceradoc format parses
      # through the generic adapter.
      class Source
        # Adapter classes by Ceradoc format name, filled as adapters
        # declare their format names (Format.format_names).
        ADAPTERS = {} # rubocop:disable Style/MutableConstant

        class << self
          # +format+ is a Ceradoc input format name (:asciidoc, :markdown,
          # :latex, ...); includes resolve against +base_dir+ when asked.
          def parse(source, format: :asciidoc, base_dir: nil,
                    resolve_includes: false)
            adapter_for(format).parse(
              source, format: format, base_dir: base_dir,
                      resolve_includes: resolve_includes
            )
          end

          # The adapter serving +format+: the one that declared the name,
          # else the generic Ceradoc parse.
          def adapter_for(format)
            load_adapters
            ADAPTERS.fetch(format.to_s.downcase, Format)
          end

          # Every adapter autoloads; loading registers its format names.
          private

          def load_adapters
            constants(false).each do |name|
              const_get(name) if autoload?(name)
            end
          end
        end

        autoload :AsciiDoc, "#{__dir__}/source/ascii_doc"
        autoload :Format, "#{__dir__}/source/format"
        autoload :Markdown, "#{__dir__}/source/markdown"
      end
    end
  end
end
