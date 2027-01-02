# frozen_string_literal: true

require "digest"
require "moxml"
require_relative "../document/xml_document"

module Metanorma
  class Compile
    # The semantic stage's in-memory result: the flavor's Metanorma
    # document model and the converter that built it. The semantic XML
    # string and the native XML DOM are only materialised when an output
    # or feature asks for them; the presentation pass consumes the DOM
    # directly instead of re-parsing serialized XML.
    class SemanticDocument
      attr_reader :source_file, :model, :converter

      def initialize(source_file, model, converter)
        @source_file = source_file
        @model = model
        @converter = converter
      end

      # The native Leptris document built straight from the model through
      # the compiled plan lane (no XML text generated or parsed). Falls
      # back to serializing and parsing when the plan lane cannot emit
      # this model.
      def native_document
        @native_document ||= build_native_document
      end

      # Moxml wrapper over the native document, for the DOM-based
      # presentation transforms. The semantic XML this model replaces was
      # always serialized with an XML declaration, and the presentation
      # converter preserves that declaration on its output.
      def document
        @document ||= begin
          doc = Metanorma::Document::XMLDocument.wrap(native_document)
          adapter = doc.context.config.adapter
          unless doc.has_xml_declaration ||
              adapter.has_declaration?(doc.native, doc)
            doc.add_child(doc.create_declaration("1.0", "UTF-8"))
          end
          doc
        end
      end

      # The semantic XML text, materialised on first request only.
      def to_xml
        @to_xml ||= Metanorma::Input::Document.new.serialize(model!)
        @xml_consumer_pending = false
        @to_xml
      end

      def to_xml_materialized?
        !@to_xml.nil?
      end

      # Mark that an asynchronous output leg will read the semantic XML;
      # the model must stay alive until that leg has materialised it.
      def mark_xml_consumer!
        @xml_consumer_pending = true
      end

      def xml_consumer_pending?
        @xml_consumer_pending == true
      end

      # Whether the direct model->DOM plan lane is available for this
      # process; on the fallback lane semantic XML feeds the DOM, so
      # consumers that need XML must run before presentation.
      def direct_dom_lane?
        plan_serializer_available?
      end

      # Drop the semantic model and DOM references once the presentation
      # pass has consumed the DOM and no later output needs the semantic
      # model. The handed-over DOM stays alive through its handoff entry
      # until the HTML leg hydrates its presentation model.
      def release_model!
        @model = nil
        @converter = nil
        @native_document = nil
        @document = nil
      end

      # Stable identity for the compile work root without looking at the
      # semantic XML: the preprocessed source text uniquely identifies
      # the document the way the semantic XML did.
      def digest
        @digest ||= Digest::SHA256.hexdigest(source_file.to_s)
      end

      private

      def model!
        @model || raise("semantic model was released before XML materialisation")
      end

      def build_native_document
        # The source CoreModel and builder are dropped once the model is
        # built; on the direct DOM lane nothing allocates enough Ruby
        # heap to trigger the collection that reclaims them, so do it
        # before the DOM is allocated.
        GC.start if Ractor.current == Ractor.main
        doc = plan_document
        return doc if doc

        Moxml.new(:leptris).parse(to_xml, strict: false).native
      end

      def plan_document
        return nil unless plan_serializer_available?

        register = Lutaml::Model::Config.default_register
        plan = Lutaml::Xml::Leptris::PlanCompiler.compile(
          model!.class, register
        )
        return nil unless plan

        Lutaml::Xml::Leptris::PlanSerializer.call_document(
          model!, plan, register, options: { escape_entities: true }
        )
      end

      def plan_serializer_available?
        defined?(::Leptris::XML::Document) &&
          defined?(Lutaml::Xml::Leptris::PlanCompiler) &&
          defined?(Lutaml::Xml::Leptris::PlanSerializer) &&
          Lutaml::Xml::Leptris::PlanSerializer.respond_to?(:call_document)
      end
    end
  end
end
