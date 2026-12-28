# frozen_string_literal: true

require "lutaml/model"

module Metanorma
  module Standoc::Document
    # Declaration order is the expected order in cleaned semantic XML.
    # Selectors are disjoint XPath expressions relative to the document
    # element. A role may have several positions in the cleaned XML.
    class Composition < Lutaml::Model::Serializable
      class Clause < Lutaml::Model::Serializable
        attribute :role, :string
        attribute :selector, :string
        attribute :required, :boolean, default: -> { false }
        attribute :required_attributes, :string, collection: true

        yaml do
          map "role", to: :role
          map "selector", to: :selector
          map "required", to: :required
          map "required_attributes", to: :required_attributes
        end
      end

      class Violation < Lutaml::Model::Serializable
        attribute :rule_id, :string
        attribute :role, :string
        attribute :attribute_name, :string
        attribute :line, :integer
        attribute :node_id, :string
        attribute :node_anchor, :string

        # Keep the live XML location for the logger's line and anchor lookup.
        attr_reader :node

        def node=(node)
          @node = node
          self.line = node.line_number if node.respond_to?(:line_number)
          self.node_id = node["id"]
          self.node_anchor = node["anchor"]
        end
      end

      attribute :clauses, Clause, collection: true

      yaml do
        map "clauses", to: :clauses
      end

      def self.standoc
        from_yaml(File.read(File.join(__dir__, "composition.yml")))
      end
    end
  end
end
