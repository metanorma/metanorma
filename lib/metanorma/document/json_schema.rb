# frozen_string_literal: true

require "json"
require "lutaml/model"

module Metanorma
  module Document
    module JsonSchema
      DRAFT = "https://json-schema.org/draft/2020-12/schema"

      SCALAR_TYPES = {
        Lutaml::Model::Type::String => "string",
        Lutaml::Model::Type::Integer => "integer",
        Lutaml::Model::Type::Float => "number",
        Lutaml::Model::Type::Boolean => "boolean",
        Lutaml::Model::Type::Hash => "object",
      }.freeze

      module_function

      def build(klass, schema_id:, title:, description: nil)
        generator = Generator.new
        schema = {
          "$schema" => DRAFT,
          "$id" => schema_id,
          "title" => title,
        }
        schema["description"] = description if description
        schema["type"] = "object"
        schema["properties"] = generator.properties_for(klass)
        definitions = generator.definitions
        schema["$defs"] = definitions.sort.to_h unless definitions.empty?
        schema["additionalProperties"] = false
        schema
      end

      def encode(klass, **)
        "#{JSON.pretty_generate(build(klass, **))}\n"
      end

      # Turns a Lutaml model class into a JSON Schema object tree from the
      # declared attributes, mapping nested Serializable attributes into
      # $defs references.
      class Generator
        attr_reader :definitions

        def initialize
          @definitions = {}
        end

        def properties_for(klass)
          klass.attributes.to_h do |name, attribute|
            [name.to_s, attribute_schema(attribute)]
          end
        end

        private

        def attribute_schema(attribute)
          schema = type_schema(attribute.type)
          if attribute.collection?
            { "type" => "array", "items" => schema }
          else
            schema
          end
        end

        def type_schema(type)
          scalar = SCALAR_TYPES[type]
          return { "type" => scalar } if scalar

          if type.is_a?(Class) && type <= Lutaml::Model::Serializable
            name = definition_name(type)
            register_definition(name, type)
            return { "$ref" => "#/$defs/#{name}" }
          end

          {}
        end

        def register_definition(name, klass)
          return if @definitions.key?(name)

          @definitions[name] = {}
          @definitions[name] = {
            "type" => "object",
            "properties" => properties_for(klass),
            "additionalProperties" => false,
          }
        end

        def definition_name(klass)
          klass.name.split("::").last
        end
      end
    end
  end
end
