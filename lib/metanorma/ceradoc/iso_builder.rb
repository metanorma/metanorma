# frozen_string_literal: true

module Metanorma
  module Ceradoc
    # ISO has its own Serializable root and bibliographic vocabulary. Construct
    # those types directly; it is not a Standoc root subclass or an XML cast.
    class IsoBuilder < Builder
      ISO = defined?(::Metanorma::Iso::Document) ? ::Metanorma::Iso::Document : nil

      def build(document)
        root = super
        root.flavor = flavor_name if @root_class.attributes.key?(:flavor)
        root
      end

      private

      def flavor_name
        @root_class.name.to_s[/\AMetanorma::(\w+)::Document::Root\z/,
                              1]&.downcase || "iso"
      end

      def native_root_class?
        self.class.native_root?(@root_class)
      end

      def sections_class
        ISO::Sections::IsoSections
      end

      def clause_class
        ISO::Sections::IsoClauseSection
      end

      def section_model(node, at, parent)
        section = super
        section.type = "scope" if parent.nil? && node.title.to_s.strip.casecmp("Scope").zero?
        section
      end

      def metadata_keys
        super + %w[mn-document-class doctype]
      end

      def bibliography_data(document)
        xml = Metanorma::Ceradoc::Bibdata.build(
          document,
          converter_class: ::Metanorma::Iso::Converter,
          backend: :iso,
        )
        ISO::Metadata::IsoBibliographicItem.from_xml(xml.to_xml)
      end
    end
  end
end
