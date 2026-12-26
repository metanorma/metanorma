# frozen_string_literal: true

module Metanorma
  module Document
    # Attribute-keyed access to typed model objects — the one shared
    # vocabulary for walking both model trees. Flavor classes may omit
    # attributes the base trees carry (or rename them), so every read
    # is keyed on the class's lutaml declarations, never on
    # respond_to?. Included by the model-layer decomposition
    # (NativeModels) and the MKO projection alike.
    module ModelAccess
      # The attribute's value, or nil when the object does not declare
      # the attribute (or is not a typed model object at all). Relaton's
      # data items (ItemData) are plain Ruby readers checked on the
      # class, not lutaml models.
      def val(obj, name)
        return nil if obj.nil?
        unless serializable?(obj)
          return obj.class.method_defined?(name) ? obj.public_send(name) : nil
        end
        return nil unless obj.class.attributes.key?(name)

        obj.public_send(name)
      end

      # Collection form: always an Array.
      def vals(obj, name)
        Array(val(obj, name))
      end

      def serializable?(obj)
        obj.is_a?(Lutaml::Model::Serializable)
      end

      # A bibdata's document identifiers; flavor trees rename the
      # attribute (:docidentifier vs :doc_identifier).
      def docids(bib)
        out = vals(bib, :docidentifier)
        out = vals(bib, :doc_identifier) if out.empty?
        out.compact
      end

      # The identifier's text: the base tree maps content to :id; iso
      # declares :value.
      def docid_text(docid)
        val(docid, :id) || val(docid, :value) || val(docid, :content)
      end
    end
  end
end
