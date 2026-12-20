# frozen_string_literal: true

require "json"

module Metanorma
  module Document
    # Single source of truth for the node, section, block, inline, mark,
    # slot and attribute contract shared by the Ruby renderers and the
    # SPA mirror renderer. The contract is a typed Lutaml model; the
    # TypeScript bindings and JSON Schema are deterministic projections
    # of this model.
    class RenderingContract < Lutaml::Model::Serializable
      autoload :AttrSpec, "metanorma/document/rendering_contract/attr_spec"
      autoload :BlockSpec, "metanorma/document/rendering_contract/block_spec"
      autoload :Canonical, "metanorma/document/rendering_contract/canonical"
      autoload :Conformance,
               "metanorma/document/rendering_contract/conformance"
      autoload :InlineSpec,
               "metanorma/document/rendering_contract/inline_spec"
      autoload :MarkSpec, "metanorma/document/rendering_contract/mark_spec"
      autoload :SectionSpec,
               "metanorma/document/rendering_contract/section_spec"
      autoload :SlotSpec, "metanorma/document/rendering_contract/slot_spec"
      autoload :TypeScriptGenerator,
               "metanorma/document/rendering_contract/type_script_generator"
      autoload :Artifacts,
               "metanorma/document/rendering_contract/artifacts"

      attribute :schema_version, :string
      attribute :contract_version, :string
      attribute :sections, SectionSpec, collection: true, default: -> { [] }
      attribute :blocks, BlockSpec, collection: true, default: -> { [] }
      attribute :inline, InlineSpec, collection: true, default: -> { [] }
      attribute :marks, MarkSpec, collection: true, default: -> { [] }
      attribute :slots, SlotSpec, collection: true, default: -> { [] }
      attribute :attrs, AttrSpec, collection: true, default: -> { [] }
      attribute :structural, :string, collection: true, default: -> { [] }

      key_value do
        map "schema_version", to: :schema_version
        map "contract_version", to: :contract_version
        map "sections", to: :sections
        map "blocks", to: :blocks
        map "inline", to: :inline
        map "marks", to: :marks
        map "slots", to: :slots
        map "attrs", to: :attrs
        map "structural", to: :structural
      end

      class << self
        def canonical
          Canonical.build
        end

        def to_typescript(contract = canonical)
          TypeScriptGenerator.call(contract)
        end

        def json_schema
          JsonSchema.build(
            self,
            schema_id: "https://metanorma.org/schemas/rendering-contract.schema.json",
            title: "RenderingContract",
            description: "Rendering contract shared by the Ruby renderers " \
                         "and the SPA mirror renderer.",
          )
        end

        def to_json_schema
          "#{JSON.pretty_generate(json_schema)}\n"
        end
      end

      def section_types = sections.map(&:node_type)
      def block_types = blocks.map(&:node_type)
      def inline_types = inline.map(&:node_type)
      def mark_types = marks.map(&:node_type)
      def slot_types = slots.map(&:name)
      def attr_names = attrs.map(&:name)

      def all_node_types
        section_types + block_types + inline_types + structural
      end

      def conformance_report
        Conformance.check(self)
      end
    end
  end
end
