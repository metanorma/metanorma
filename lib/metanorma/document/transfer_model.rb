# frozen_string_literal: true

module Metanorma
  module Document
    # The experimental LML transfer model for the model-native document path
    # (metanorma#2204). It is projected from the executable Metanorma document
    # model classes (`Metanorma::Generic::Document::Root`, the Standoc section
    # classes and the Relaton bibliographic classes) into one canonical LML
    # schema that Selagraph can import with `use ... from "<path>.lml"`.
    #
    # The transfer model is deliberately smaller than the full executable
    # model: it carries the document attributes, section tree and paragraph
    # text that the model-native backend materializes directly through the
    # model's own XML mappings. The projection names, XML wire names, scalar
    # types and cardinalities are read from the source classes, so a renamed
    # attribute or XML element in the executable model changes the generated
    # transfer model and fails the generator check until it is reconciled.
    #
    # The CoreModel/Builder front end remains the compatibility path until
    # the direct backend reaches parity on the agreed pilot fixtures.
    module TransferModel
      MODEL_NAME = "MetanormaTransfer"
      MODEL_VERSION = "1.0.0"
      NAMESPACE_NAME = "MetanormaNs"
      NAMESPACE_PREFIX = "standoc"
      NAMESPACE_URI = "https://www.metanorma.org/ns/standoc"
      DEFAULT_PATH = File.expand_path("../../../data/lml/metanorma_document.lml", __dir__)

      # Each entry names a transfer class, the executable class it projects
      # and the members kept by the transfer. `source` is the executable
      # attribute name; `name` is the transfer attribute name (defaults to
      # source). `content: true` projects mixed text content through
      # `map_content`; `scalar: true` collapses a collection source (the
      # executable model's mixed-content text list) into one scalar.
      SPECS = [
        {
          name: "Document",
          source: "Metanorma::Generic::Document::Root",
          element: "metanorma",
          attributes: [
            { name: "type", source: "type" },
            { name: "version", source: "version" },
            { name: "schema_version", source: "schema_version" },
            { name: "flavor", source: "flavor" },
            { name: "autonum", source: "autonum" },
            { name: "fmt_xref_label", source: "fmt_xref_label" },
          ],
          elements: [
            { name: "bibdata", source: "bibdata", target: "Bibdata" },
            { name: "sections", source: "sections", target: "Sections" },
          ],
        },
        {
          name: "Bibdata",
          source: "Relaton::Bib::Bibdata",
          element: "bibdata",
          attributes: [
            { name: "type", source: "type" },
            { name: "schema_version", source: "schema_version" },
            { name: "docnumber", source: "docnumber" },
            { name: "language", source: "language" },
            { name: "script", source: "script" },
          ],
          elements: [
            { name: "title", source: "title", target: "Title" },
            { name: "docidentifier", source: "docidentifier", target: "Docidentifier" },
            { name: "edition", source: "edition", target: "Edition" },
          ],
        },
        {
          name: "Title",
          source: "Relaton::Bib::Title",
          element: "title",
          attributes: [
            { name: "language", source: "language" },
            { name: "locale", source: "locale" },
            { name: "script", source: "script" },
            { name: "type", source: "type" },
            { name: "format", source: "format" },
          ],
          contents: [
            { name: "content", source: "content" },
          ],
          elements: [],
        },
        {
          name: "Docidentifier",
          source: "Relaton::Bib::Docidentifier",
          element: "docidentifier",
          attributes: [
            { name: "language", source: "language" },
            { name: "locale", source: "locale" },
            { name: "script", source: "script" },
            { name: "type", source: "type" },
            { name: "scope", source: "scope" },
            { name: "primary", source: "primary" },
          ],
          contents: [
            { name: "content", source: "content" },
          ],
          elements: [],
        },
        {
          name: "Edition",
          source: "Relaton::Bib::Edition",
          element: "edition",
          attributes: [
            { name: "number", source: "number" },
          ],
          contents: [
            { name: "content", source: "content" },
          ],
          elements: [],
        },
        {
          name: "Sections",
          source: "Metanorma::Standoc::Document::Sections::Sections",
          element: "sections",
          attributes: [],
          elements: [
            { name: "clause", source: "clause", target: "Clause" },
            { name: "p", source: "p", target: "Paragraph" },
          ],
        },
        {
          name: "Clause",
          source: "Metanorma::Standoc::Document::Sections::ContentSection",
          element: "clause",
          attributes: [
            { name: "id", source: "id" },
            { name: "anchor", source: "anchor" },
            { name: "type", source: "type" },
            { name: "number", source: "number" },
            { name: "obligation", source: "obligation" },
            { name: "inline_header", source: "inline_header" },
            { name: "unnumbered", source: "unnumbered" },
            { name: "toc", source: "toc" },
            { name: "class_attr", source: "class_attr" },
          ],
          elements: [
            { name: "title", source: "title", target: "Title" },
            { name: "p", source: "paragraphs", target: "Paragraph" },
            { name: "note", source: "notes", target: "Note" },
            { name: "clause", source: "subsection", target: "Clause" },
          ],
        },
        {
          name: "Note",
          source: "Metanorma::Document::Components::Blocks::NoteBlock",
          element: "note",
          attributes: [
            { name: "id", source: "id" },
            { name: "type_attr", source: "type_attr" },
            { name: "anchor", source: "anchor" },
            { name: "autonum", source: "autonum" },
            { name: "number", source: "number" },
          ],
          elements: [
            { name: "p", source: "content", target: "Paragraph" },
          ],
        },
        {
          name: "Paragraph",
          source: "Metanorma::Document::Components::Paragraphs::ParagraphBlock",
          element: "p",
          attributes: [
            { name: "id", source: "id" },
            { name: "anchor", source: "anchor" },
            { name: "alignment", source: "alignment" },
            { name: "class_attr", source: "class_attr" },
            { name: "type_attr", source: "type_attr" },
          ],
          contents: [
            { name: "text", source: "text", scalar: true },
          ],
          elements: [],
        },
      ].freeze

      class << self
        # The generated LML transfer schema text.
        def lml
          Generator.new.lml
        end

        def write(path = DEFAULT_PATH)
          File.write(path, lml)
          path
        end

        def check(path = DEFAULT_PATH)
          return [path] unless File.file?(path)

          File.read(path) == lml ? [] : [path]
        end

        def classes
          SPECS.map { |spec| spec[:name] }
        end

        # The executable class a transfer class projects.
        def source_class(name)
          spec = SPECS.find { |entry| entry[:name] == name } or
            raise ArgumentError, "unknown transfer class #{name.inspect}"
          constantize(spec[:source])
        end

        def constantize(name)
          require "metanorma/generic" unless defined?(Metanorma::Generic::Document::Root)
          name.split("::").reject(&:empty?).reduce(Object) do |scope, part|
            scope.const_get(part)
          end
        end
      end

      # The deterministic generator behind {TransferModel.lml}.
      class Generator
        def initialize
          @lines = []
        end

        def lml
          @lines = []
          header
          classes_section
          mappings_section
          "#{@lines.join("\n")}\n"
        end

        private

        def header
          @lines << 'lml "1.0"'
          @lines << ""
          @lines << "// Metanorma document transfer model."
          @lines << "// Generated from the executable Metanorma document model classes by"
          @lines << "// Metanorma::Document::TransferModel; do not edit by hand."
          @lines << "// Experimental: the direct materialization path is gated against the"
          @lines << "// CoreModel/Builder front end before becoming the default."
          @lines << ""
          @lines << "models #{MODEL_NAME} version \"#{MODEL_VERSION}\" {"
          @lines << "  namespace #{NAMESPACE_NAME} {"
          @lines << "    uri \"#{NAMESPACE_URI}\""
          @lines << "    prefix \"#{NAMESPACE_PREFIX}\""
          @lines << "  }"
          @lines << ""
        end

        def classes_section
          SPECS.each do |spec|
            klass = TransferModel.constantize(spec[:source])
            @lines << "  class #{spec[:name]} {"
            members(spec, klass).each { |line| @lines << line }
            @lines << "  }"
            @lines << ""
          end
          @lines.pop while @lines.last == ""
          @lines << "}"
        end

        def members(spec, klass)
          lines = []
          Array(spec[:attributes]).each do |entry|
            attr = klass.attributes.fetch(entry[:source].to_sym) do
              raise ArgumentError, "#{klass.name} has no attribute #{entry[:source]}"
            end
            type = lml_scalar_type(attr)
            lines << attribute_line(entry[:name], type, attr)
          end
          Array(spec[:contents]).each do |entry|
            attr = klass.attributes.fetch(entry[:source].to_sym) do
              raise ArgumentError, "#{klass.name} has no attribute #{entry[:source]}"
            end
            lines << attribute_line(entry[:name], lml_scalar_type(attr), attr, scalar: true)
          end
          Array(spec[:elements]).each do |entry|
            attr = klass.attributes.fetch(entry[:source].to_sym) do
              raise ArgumentError, "#{klass.name} has no attribute #{entry[:source]}"
            end
            lines << attribute_line(entry[:name], entry[:target], attr)
          end
          lines
        end

        def attribute_line(name, type, attr, scalar: false)
          if !scalar && attr.collection?
            cardinality = collection_cardinality(attr)
            [
              "    attribute #{name} {",
              "      type #{type}",
              "      cardinality #{cardinality}",
              "    }",
            ].join("\n")
          else
            "    attribute #{name}, #{type}"
          end
        end

        def collection_cardinality(attr)
          min = attr.options[:collection].is_a?(Hash) ? attr.options[:collection][:min] : nil
          max = attr.options[:collection].is_a?(Hash) ? attr.options[:collection][:max] : nil
          return "0..n" unless min.is_a?(Integer) && (max.is_a?(Integer) || max.nil?)

          max_token = max.nil? ? "n" : max.to_s
          "#{min}..#{max_token}"
        end

        def lml_scalar_type(attr)
          type = attr.type
          type = type.first if type.is_a?(Array)
          if type == Lutaml::Model::Type::String || type == :string
            "String"
          elsif type == Lutaml::Model::Type::Integer || type == :integer
            "Integer"
          elsif type == Lutaml::Model::Type::Boolean || type == :boolean
            "Boolean"
          elsif type == Lutaml::Model::Type::Float || type == :float
            "Float"
          else
            "String"
          end
        rescue StandardError
          "String"
        end

        def mappings_section
          SPECS.each do |spec|
            klass = TransferModel.constantize(spec[:source])
            mapping = klass.mappings_for(:xml) or
              raise ArgumentError, "#{klass.name} declares no XML mapping"
            root = spec[:element] || mapping.root_element or
              raise ArgumentError, "#{klass.name} declares no XML root element"
            rules = mapping.mappings
            rules = rules.values.flatten if rules.is_a?(Hash)
            attribute_entries = []
            element_entries = []
            Array(spec[:attributes]).each do |entry|
              index, rule = rule_at(rules, entry[:source], klass)
              if rule.attribute?
                attribute_entries << [index, entry, rule]
              else
                element_entries << [index, entry, rule]
              end
            end
            Array(spec[:elements]).each do |entry|
              index, rule = rule_at(rules, entry[:source], klass)
              element_entries << [index, entry, rule]
            end
            @lines << ""
            @lines << "mapping xml #{spec[:name]} {"
            @lines << "  element \"#{root}\""
            @lines << "  namespace #{NAMESPACE_NAME}"
            attribute_entries.sort_by(&:first).each do |_, entry, rule|
              append_rule(rule, entry[:name], attribute: true)
            end
            Array(spec[:contents]).each do |entry|
              @lines << "  map_content #{entry[:name]}"
            end
            element_entries.sort_by(&:first).each do |_, entry, rule|
              append_rule(rule, entry[:name], attribute: false)
            end
            @lines << "}"
          end
        end

        def rule_at(rules, source, klass)
          index = rules.index { |rule| rule.to.to_s == source.to_s }
          raise ArgumentError, "#{klass.name} has no XML rule for #{source}" if index.nil?

          [index, rules[index]]
        end

        def append_rule(rule, name, attribute:)
          wire = rule.name
          if attribute && rule.attribute?
            @lines << "  map_attribute \"#{wire}\" #{name}"
          elsif wire.nil? || wire.to_s.empty?
            @lines << "  map_content #{name}"
          else
            @lines << "  map_element \"#{wire}\" #{name}"
          end
        end
      end
    end
  end
end
