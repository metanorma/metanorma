# frozen_string_literal: true

module Metanorma
  module Ceradoc
    # Resolves a bibliography entry into the document model's bibliographic
    # item the way the Asciidoctor front end's reference queue does: the
    # flavor's reference parser reads the entry's citation, the flavor's
    # bibliography database fetches the record, and the flavor's reference
    # renderer emits the bibitem XML, which is parsed into the model.
    class BibitemResolver
      def initialize(converter, node)
        @converter = converter
        @node = node
      end

      def resolve(entry)
        source = reference_source(entry)
        ref = reference(source)
        doc = fetch(ref)
        xml = @converter.noko do |builder|
          @converter.reference1out({ ref: ref, doc: doc }, builder)
        end
        ::Metanorma::Document::Components::BibData::BibliographicItem
          .from_xml(xml)
      end

      private

      # The entry as the Asciidoctor front end rendered it: the
      # bibliography anchor with its display identifier, then the
      # formatted reference in italics.
      def reference_source(entry)
        document_id = entry.document_id.to_s.strip
        return entry.ref_text.to_s if document_id.empty?

        anchor = entry.anchor_name.to_s
        return "<em>#{entry.ref_text}</em>" if anchor.empty?

        %(<ref id="#{anchor}">[#{document_id}]</ref>, <em>#{entry.ref_text}</em>)
      end

      def reference(source)
        ref = @converter.reference1code(source, nil)
        ref[:code] &&= @converter.supply_ref_prefix(ref[:code])
        ref[:ord] = 0
        if (cutoff = @converter.biblio_cutoff(@node))
          ref[:publication_date_before] = cutoff
        end
        ref
      end

      def fetch(ref)
        @converter.unfetchable_ref_code?(ref) and return nil
        @converter.fetch_ref1(ref[:code], ref[:year], ref)
      rescue Relaton::RequestError
        @converter.log.add("STANDOC_40", nil, params: [ref[:code]])
        nil
      end
    end
  end
end
