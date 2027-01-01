# frozen_string_literal: true

require "json"

module Metanorma
  module Document
    # The experimental model-native document backend (metanorma#2204).
    #
    # A Selagraph document is parsed to its syntax model, lifted into an
    # instance of the generated LML transfer model ({TransferModel}), filled
    # and materialized to semantic XML through the model's own XML mappings.
    # Nothing in this module assembles XML text: `Ceradoc::Native.lml_fill`
    # validates and fills the transfer model, and `lml_materialize` writes the
    # instance through the mapping compiled from the executable Metanorma
    # document model.
    #
    # The CoreModel/Builder front end remains the compatibility default; this
    # backend is opt-in and gated by the parity spec until it covers the
    # whole builder surface.
    module Direct
      class Error < StandardError; end

      Result = Struct.new(:xml, :instance, :diagnostics, keyword_init: true)

      class << self
        def available?
          return @available unless @available.nil?

          @available = begin
            require "ceradoc"
            Ceradoc::Native.available? &&
              Ceradoc::Native.respond_to?(:lml_import) &&
              Ceradoc::Native.respond_to?(:lml_materialize)
          rescue LoadError
            false
          end
        end

        # Fill the transfer model from the Selagraph source and materialize
        # its semantic XML instance.
        def materialize(source, base_dir: nil)
          raise Error, "direct materialization requires the ceradoc native extension" unless available?

          require "ceradoc/selagraph"
          table = Ceradoc::Native.lml_import(TransferModel.lml)
          extract = Extract.new(source, base_dir: base_dir)
          data = extract.to_h
          json = JSON.generate(data)
          problems = JSON.parse(Ceradoc::Native.lml_validate(table, "Document", json))
          unless problems.empty?
            messages = problems.map { |problem| problem["message"] || problem.inspect }
            raise Error, "transfer model validation failed: #{messages.join('; ')}"
          end

          filled = JSON.parse(Ceradoc::Native.lml_fill(table, "Document", json))
          xml = Ceradoc::Native.lml_materialize(table, "Document", json, "xml")
          Result.new(xml: xml, instance: filled,
                     diagnostics: extract.diagnostics)
        end

        def to_xml(source, base_dir: nil)
          materialize(source, base_dir: base_dir).xml
        end
      end

      # Reads a parsed Selagraph model into the transfer model's document
      # instance. This is the source-syntax boundary only: every XML element
      # and attribute name comes from the transfer schema, and the instance is
      # validated and serialized by the engine's LML runtime.
      class Extract
        def initialize(source, base_dir: nil)
          @source = source
          @base_dir = base_dir
          result = Ceradoc::Selagraph.evaluate(
            source, options: { base_dir: base_dir || Dir.pwd }
          )
          @document = result.document
          @diagnostics = result.diagnostics
        end

        attr_reader :diagnostics

        def to_h
          metadata = collect_metadata
          bibdata_entries = metadata["bibdata"] || {}
          document_entries = metadata["document"] || {}
          data = { "type" => "semantic" }
          data["version"] = document_entries["version"] if document_entries["version"]
          data["flavor"] = document_entries["flavor"] if document_entries["flavor"]
          bibdata = build_bibdata(metadata, bibdata_entries)
          data["bibdata"] = bibdata unless bibdata.empty?
          sections = extract_sections(section_blocks)
          data["sections"] = { "clause" => sections } unless sections.empty?
          compact(data)
        end

        private

        def collect_metadata
          result = {}
          Array(@document.blocks).each do |block|
            case block
            when Ceradoc::Selagraph::Model::MetadataBlock
              next unless block.namespace.nil?

              result.merge!(flatten_entries(block.entries))
            when Ceradoc::Selagraph::Model::ModuleConfig
              name = block.module_name.to_s
              next unless %w[bibdata document].include?(name)

              result[name] = flatten_entries(block.entries)
            end
          end
          result
        end

        def flatten_entries(entries)
          Array(entries).each_with_object({}) do |entry, out|
            key = entry.key.to_s
            out[key] = if Array(entry.entries).any?
                         flatten_entries(entry.entries)
                       else
                         unquote(entry.value)
                       end
          end
        end

        def unquote(value)
          text = value.to_s.strip
          if text.length >= 2 && ((text.start_with?('"') && text.end_with?('"')) ||
             (text.start_with?("'") && text.end_with?("'")))
            text[1...-1]
          else
            text
          end
        end

        def build_bibdata(metadata, bib)
          data = {}
          bibdata_class = TransferModel.source_class("Bibdata")
          default = bibdata_class.new
          type = bib["type"] || default.type || "standard"
          data["type"] = type unless type.to_s.empty?
          schema_version = default.schema_version
          data["schema_version"] = schema_version unless schema_version.to_s.empty?

          title = document_title
          data["title"] = [{ "type" => "main", "content" => title }] unless title.to_s.empty?

          docnumber = bib["docnumber"] || nested(bib, "identifier", "docnumber") ||
            metadata["docnumber"]
          data["docnumber"] = docnumber.to_s unless docnumber.to_s.empty?

          identifiers = build_docidentifiers(metadata, bib, docnumber)
          data["docidentifier"] = identifiers unless identifiers.empty?

          edition = bib["edition"] || nested(bib, "identifier", "edition") ||
            metadata["edition"]
          data["edition"] = { "number" => edition.to_s, "content" => edition.to_s } unless edition.to_s.empty?

          language = bib["language"] || metadata["language"] || metadata["locale"]
          data["language"] = [language.to_s] unless language.to_s.empty?

          script = bib["script"] || metadata["script"]
          data["script"] = [script.to_s] unless script.to_s.empty?

          data
        end

        def build_docidentifiers(metadata, bib, docnumber)
          type = metadata["doctype"] || nested(bib, "ext", "doctype")
          return [] if type.to_s.empty? || docnumber.to_s.empty?

          [{ "type" => type.to_s, "content" => docnumber.to_s }]
        end

        def nested(hash, *keys)
          keys.reduce(hash) do |current, key|
            return nil unless current.is_a?(Hash)

            current[key]
          end
        end

        def document_title
          title_section = Array(@document.blocks).find do |block|
            block.is_a?(Ceradoc::Selagraph::Model::Section) && block.level.to_i.zero?
          end
          title_section&.title
        end

        def section_blocks
          title_section = Array(@document.blocks).find do |block|
            block.is_a?(Ceradoc::Selagraph::Model::Section) && block.level.to_i.zero?
          end
          if title_section
            Array(title_section.blocks)
          else
            Array(@document.blocks).select do |block|
              block.is_a?(Ceradoc::Selagraph::Model::Section)
            end
          end
        end

        def extract_sections(blocks)
          Array(blocks).filter_map do |block|
            next unless block.is_a?(Ceradoc::Selagraph::Model::Section)

            extract_clause(block)
          end
        end

        def extract_clause(section)
          clause = {}
          id = section_id(section)
          clause["id"] = id unless id.to_s.empty?
          type = section_type(section)
          clause["type"] = type unless type.to_s.empty?
          title = section.title || section.declared_title
          clause["title"] = { "content" => title.to_s } unless title.to_s.empty?
          paragraphs = []
          notes = []
          nested = []
          Array(section.blocks).each do |block|
            case block
            when Ceradoc::Selagraph::Model::Paragraph
              text = paragraph_text(block)
              paragraphs << { "text" => text } unless text.empty?
            when Ceradoc::Selagraph::Model::Admonition
              note = extract_note(block)
              notes << note if note
            when Ceradoc::Selagraph::Model::Section
              child = extract_clause(block)
              nested << child unless child.empty?
            end
          end
          clause["p"] = paragraphs unless paragraphs.empty?
          clause["note"] = notes unless notes.empty?
          clause["clause"] = nested unless nested.empty?
          clause
        end

        def extract_note(admonition)
          return nil unless admonition.admonition_type.to_s.downcase == "note"

          text = admonition.text.to_s
          return nil if text.empty?

          { "p" => [{ "text" => text }] }
        end

        def section_id(section)
          return section.id if section.respond_to?(:id) && section.id
          return Array(section.anchors).first if section.respond_to?(:anchors)

          nil
        end

        def section_type(section)
          attributes = Array(section.attributes)
          declaration = attributes.find { |attribute| attribute.key.to_s == "type" }
          value = declaration&.value.to_s
          return nil if value.empty?

          value.split(".").last
        end

        def paragraph_text(paragraph)
          if paragraph.respond_to?(:lines) && paragraph.lines && !paragraph.lines.empty?
            Array(paragraph.lines).join("\n").strip
          elsif paragraph.respond_to?(:text)
            paragraph.text.to_s.strip
          else
            ""
          end
        end

        def compact(value)
          case value
          when Hash
            value.each_with_object({}) do |(key, item), out|
              compacted = compact(item)
              next if compacted.nil? || compacted == {} || compacted == []

              out[key] = compacted
            end
          when Array
            value.filter_map do |item|
              compacted = compact(item)
              next if compacted.nil? || compacted == {} || compacted == []

              compacted
            end
          else
            value
          end
        end
      end
    end
  end
end
