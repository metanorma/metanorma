# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
    # The attribute surface the flavor converter reads in place of an
    # Asciidoctor document: the source header attributes as Ceradoc parsed
    # them, plus the compile-context attributes the Asciidoctor input
    # path used to set (docfile, docdir, docname, output_dir, ...). The
    # converter's init and metadata front end read attributes only, never
    # blocks.
    class Attributes
      attr_reader :attributes

      # +context+ carries the compile-level attributes: +:filename+ (the
      # source path), +:backend+, +:output_dir+, +:novalid+, +:nodoc+,
      # +:log+ (the compile's diagnostic log).
      def self.from_document(document, context = {})
        attributes = header_attributes(document)
        (context[:extra_attributes] || {}).each do |name, value|
          attributes[name.to_s] = value.to_s
        end
        filename = context[:filename]
        if filename
          attributes["docfile"] = File.expand_path(filename)
          attributes["docdir"] = File.dirname(attributes["docfile"])
          attributes["docname"] = File.basename(filename, ".*")
        end
        %i[backend output_dir].each do |name|
          value = context[name]
          attributes[name.to_s] = value.to_s unless value.nil?
        end
        # Boolean compile switches are bare attributes in the legacy
        # input; a false switch is absent, not the string "false".
        %i[nodoc novalid].each do |name|
          attributes[name.to_s] = "true" if context[name]
        end
        new(attributes, context)
      end

      # The document header: CoreModel document attributes and front
      # matter blocks, as AsciiDoc declared them.
      def self.header_attributes(document)
        attrs = {}
        Array(document.attributes&.entries).each do |entry|
          attrs[entry.key.to_s] = entry.value.to_s
        end
        Array(document.children).grep(::Ceradoc::CoreModel::FrontmatterBlock).each do |frontmatter|
          ::Ceradoc::CoreModel::FrontmatterBlock::Codec.to_hash(frontmatter)
            .each { |key, value| attrs[key.to_s] = value.to_s }
        end
        attrs
      end

      def initialize(attributes, context = {})
        @attributes = attributes.to_h { |key, value| [key.to_s, value.to_s] }
        @attributes["doctype"] ||= "article"
        @log = context[:log]
      end

      def attr(name, default = nil)
        key = name.to_s
        @attributes.key?(key) ? @attributes[key] : default
      end

      def attr?(name)
        @attributes.key?(name.to_s)
      end

      def set_attr(name, value)
        @attributes[name.to_s] = value.to_s
      end

      def delete_attribute(name)
        @attributes.delete(name.to_s)
      end

      def options
        { log: @log }
      end

      def document?
        true
      end

      def blocks?
        false
      end

      def attr_named(name)
        attr(name)
      end
    end
    end
  end
end
