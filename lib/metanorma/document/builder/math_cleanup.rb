# frozen_string_literal: true

require "csv"
require "htmlentities"
require_relative "lutaml_complement_prefix_cache"

module Metanorma
  module Document
    class Builder
      # The semantic math cleanup the legacy front end runs over each stem:
      # the mathvariant normalization and italicisation, the number-format
      # hint stamped on every <mn>, and the extraction of the UnitsML
      # elements from the MathML into the document's <UnitsML> extension.
      module MathCleanup
        UNITSML = ::Metanorma::Standoc::Document::Metadata::Unitsml

        MATHVARIANT_OVERRIDE = {
          bold: { normal: "bold", italic: "bold-italic",
                  fraktur: "bold-fraktur", script: "bold-script",
                  "sans-serif": "bold-sans-serif",
                  "sans-serif-italic": "sans-serif-bold-italic" },
          italic: { normal: "italic", bod: "bold-italic",
                    "sans-serif": "sans-serif-italic",
                    "bold-sans-serif": "sans-serif-bold-italic" },
          "bold-italic": { normal: "bold-italic", bold: "bold-italic",
                           italic: "bold-italic",
                           "sans-serif": "sans-serif-bold-italic",
                           "bold-sans-serif": "sans-serif-bold-italic",
                           "sans-serif-italic": "sans-serif-bold-italic" },
          fraktur: { normal: "fraktur", bold: "bold-fraktur" },
          "bold-fraktur": { normal: "bold-fraktur",
                            fraktur: "bold-fraktur" },
          script: { normal: "script", bold: "bold-script" },
          "bold-script": { normal: "script", script: "bold-script" },
          "sans-serif": { normal: "sans-serif", bold: "bold-sans-serif",
                          italic: "sans-serif-italic",
                          "bold-italic": "sans-serif-bold-italic" },
          "bold-sans-serif": { normal: "bold-sans-serif",
                               bold: "bold-sans-serif",
                               "sans-serif": "bold-sans-serif",
                               italic: "sans-serif-bold-italic",
                               "bold-italic": "sans-serif-bold-italic",
                               "sans-serif-italic": "sans-serif-bold-italic" },
          "sans-serif-italic": { normal: "sans-serif-italic",
                                 italic: "sans-serif-italic",
                                 "sans-serif": "sans-serif-italic",
                                 bold: "sans-serif-bold-italic",
                                 "bold-italic": "sans-serif-bold-italic",
                                 "sans-serif-bold": "sans-serif-bold-italic" },
          "sans-serif-bold-italic": {
            normal: "sans-serif-bold-italic",
            italic: "sans-serif-bold-italic",
            "sans-serif": "sans-serif-bold-italic",
            "sans-serif-italic": "sans-serif-bold-italic",
            bold: "sans-serif-bold-italic",
            "bold-italic": "sans-serif-bold-italic",
            "sans-serif-bold": "sans-serif-bold-italic",
          },
        }.freeze

        # The mml gem's element models drop the attributes Metanorma needs
        # to see: mathvariant on <mrow> (which Plurimath emits), the UnitsML
        # extension elements carried inside a UnitsML <mrow>, and the
        # Metanorma number-format hint on <mn>. Declared as lutaml
        # attributes and mappings so they stay typed model content.
        module Mappings
          module_function

          def apply!
            require "mml"
            require "mml/v3"
            return if Mml::V3::Mrow.attributes.key?(:unitsml_units)

            patch_mrow
            patch_mn
          end

          def patch_mrow
            Mml::V3::Mrow.class_eval do
              attribute :mathvariant, :string
              attribute :unitsml_units,
                        "Metanorma::Standoc::Document::Metadata::Unitsml::Unit",
                        collection: true
              attribute :unitsml_dimensions,
                        "Metanorma::Standoc::Document::Metadata::Unitsml::Dimension",
                        collection: true
              attribute :unitsml_quantities,
                        "Metanorma::Standoc::Document::Metadata::Unitsml::Quantity",
                        collection: true
              attribute :unitsml_prefixes,
                        "Metanorma::Standoc::Document::Metadata::Unitsml::Prefix",
                        collection: true
              xml do
                map_attribute "mathvariant", to: :mathvariant
                map_element "Unit", to: :unitsml_units
                map_element "Dimension", to: :unitsml_dimensions
                map_element "Quantity", to: :unitsml_quantities
                map_element "Prefix", to: :unitsml_prefixes
              end
            end
          end

          def patch_mn
            Mml::V3::Mn.class_eval do
              attribute :data_metanorma_numberformat, :string
              xml do
                map_attribute "data-metanorma-numberformat",
                              to: :data_metanorma_numberformat
              end
            end
          end
        end

        private

        # Load the MathML model and apply the mapping extensions only when a
        # document actually carries math: mml/v3's model tree is ~2s of cold
        # load that a document without stems never needs.
        def ensure_math_cleanup_ready!
          Mappings.apply!
        end

        def cleanup_math_model(model, number_format: nil)
          ensure_math_cleanup_ready!
          return model unless model.is_a?(Mml::V3::Math)

          variants = []
          unitsml = false
          each_model_descendant(model) do |node|
            preserve_space_mtext(node) if node.is_a?(Mml::V3::Mtext)
            variants << node if mathvariant?(node)
            unitsml ||= unitsml_nodes_present?(node)
          end
          mathml_mathvariant_apply(variants) if variants.any?
          unless mathml_mi_italics.values.all?
            italicise_mi(model, false)
          end
          mathml_number_format(model, number_format)
          mathml_unitsml(model) if unitsml
          model
        end

        # Leading and trailing whitespace in <mtext> becomes non-breaking,
        # as the legacy math cleanup preserves it.
        def mathml_preserve_space(math)
          each_model_descendant(math) do |node|
            preserve_space_mtext(node) if node.is_a?(Mml::V3::Mtext)
          end
        end

        def preserve_space_mtext(node)
          values = Array(node.value)
          return if values.empty?

          values = values.map(&:to_s)
          values[0] = values[0].gsub(/^\s/, "\u00a0")
          values[-1] = values[-1].gsub(/\s$/, "\u00a0")
          node.value = values
        end

        def unitsml_nodes_present?(node)
          return false unless node.is_a?(Mml::V3::Mrow)

          [node.unitsml_units, node.unitsml_dimensions,
           node.unitsml_quantities, node.unitsml_prefixes].any? do |value|
            value && !Array(value).empty?
          end
        end

        def mathml_mi_italics
          { uppergreek: true, upperroman: true,
            lowergreek: true, lowerroman: true }
        end

        # An outer mathvariant rewrites the mathvariants of its descendants
        # (the legacy override table), then every <mi> without an ancestor
        # carrying a mathvariant is either set upright ("normal") or left
        # to the MathML default italic.
        def mathml_mathvariant(math)
          variants = []
          each_model_descendant(math) do |node|
            variants << node if mathvariant?(node)
          end
          mathml_mathvariant_apply(variants)
          unless mathml_mi_italics.values.all?
            italicise_mi(math, false)
          end
        end

        def mathml_mathvariant_apply(variants)
          variants.each do |outer|
            outer_variant = outer.mathvariant
            each_model_descendant(outer) do |inner|
              next unless mathvariant?(inner)

              inner.mathvariant = mathvariant_override(inner.mathvariant,
                                                       outer_variant)
            end
          end
        end

        def mathvariant?(node)
          node.class.attributes.key?(:mathvariant) && !node.mathvariant.nil?
        end

        def mathvariant_override(inner, outer)
          overrides = MATHVARIANT_OVERRIDE[outer.to_sym]
          return inner unless overrides

          overrides[inner.to_sym] || inner
        end

        def italicise_mi(node, ancestor_variant)
          if node.is_a?(Mml::V3::Mi) && !ancestor_variant
            char = Array(node.value).join
            node.mathvariant = "normal" if mi_italicise?(char)
          end
          with_variant = ancestor_variant || mathvariant?(node)
          each_model_child(node) { |child| italicise_mi(child, with_variant) }
        end

        def mi_italicise?(char)
          return false if char.length > 1

          case char
          when /\p{Greek}/
            (/\p{Lower}/.match?(char) && !mathml_mi_italics[:lowergreek]) ||
              (/\p{Upper}/.match?(char) && !mathml_mi_italics[:uppergreek])
          when /\p{Latin}/
            (/\p{Lower}/.match?(char) && !mathml_mi_italics[:lowerroman]) ||
              (/\p{Upper}/.match?(char) && !mathml_mi_italics[:upperroman])
          else false
          end
        end

        def mathml_number_format(math, number_format = nil)
          value = mathml_number_format_value(number_format)
          return if value.nil?

          each_model_descendant(math) do |node|
            next unless node.is_a?(Mml::V3::Mn)

            node.data_metanorma_numberformat = value
          end
        end

        def mathml_number_format_value(stem_number_format = nil)
          value = stem_number_format
          value = numberfmt_formula if value.nil?
          return nil if value.nil? || value == "nil"

          value = numberfmt_default_value if value == "default"
          format_number_attributes(value)
        end

        def numberfmt_default_value
          defaults = numberfmt_default
          return "notation='basic'" if defaults.empty?

          defaults.map { |key, value| "#{key}='#{value}'" }.join(",")
        end

        def numberfmt_default
          unless defined?(@numberfmt_default)
            @numberfmt_default =
              parse_number_options(@node&.attr("number-presentation"))
          end
          @numberfmt_default
        end

        def numberfmt_formula
          return @numberfmt_formula if defined?(@numberfmt_formula)

          @numberfmt_formula = compute_numberfmt_formula
        end

        def compute_numberfmt_formula
          value = @node&.attr("number-presentation-formula")
          if value.nil? || value == "number-presentation"
            value = @node&.attr("number-presentation")
          end
          value = nil if value == "nil"
          value = "notation='basic'" if value == "default"
          decode_html(value)
        end

        def format_number_attributes(value)
          split_quoted_csv(value, ",").map do |item|
            match = /\A(.+?)=(.+)?\z/.match(item)
            next unless match

            "#{match[1]}='#{decode_html(match[2])}'"
          end.join(",")
        end

        def parse_number_options(text)
          return {} if text.nil?

          split_quoted_csv(text).each_with_object({}) do |entry, out|
            key, value = entry.split("=", 2)
            out[key] = decode_html(value)
          end
        end

        # The legacy quoted-CSV split: `key='va,lue'` is one entry, the
        # value's quotes stripped and re-encoded for XML.
        def split_quoted_csv(text, delimiter = ",")
          return [] if text.nil?

          normalized = decode_html(text).gsub(/([a-zA-Z_]+)=(["'])(.*?)\2/) do
            key = Regexp.last_match(1)
            value = Regexp.last_match(3).gsub(" ", "&#x20;")
            "\"#{key}=#{value}\""
          end
          csv_split(normalized, delimiter).map do |item|
            encode_html(item.sub(/\A(["'])(.*?)\1/, "\\2"))
          end
        end

        def csv_split(text, delimiter)
          return [] if text.nil? || text.empty?

          ::CSV.parse_line(text.gsub(/#{delimiter} "(?!")/, "#{delimiter}\""),
                           liberal_parsing: true,
                           col_sep: delimiter)&.compact&.map(&:strip)
        end

        def decode_html(text)
          return nil if text.nil?

          @html_entities ||= ::HTMLEntities.new
          @html_entities.decode(text.to_s)
        end

        def encode_html(text)
          @html_entities ||= ::HTMLEntities.new
          @html_entities.encode(text, :basic, :hexadecimal)
        end

        # Move the UnitsML elements out of the MathML into the document's
        # <UnitsML> extension. Elements are keyed by id: a repeated id keeps
        # its first position and the latest definition.
        def mathml_unitsml(node)
          if node.is_a?(Mml::V3::Mrow)
            node.each_mixed_content.to_a.each do |item|
              record_unitsml_item(item)
            end
            node.unitsml_units = []
            node.unitsml_dimensions = []
            node.unitsml_quantities = []
            node.unitsml_prefixes = []
          else
            each_model_child(node) { |child| mathml_unitsml(child) }
          end
        end

        def record_unitsml_item(item)
          case item
          when String then nil
          when UNITSML::Unit then record_unitsml(:unit, item)
          when UNITSML::Dimension then record_unitsml(:dimension, item)
          when UNITSML::Quantity then record_unitsml(:quantity, item)
          when UNITSML::Prefix then record_unitsml(:prefix, item)
          else
            mathml_unitsml(item) if item.is_a?(Lutaml::Model::Serializable)
          end
        end

        def record_unitsml(kind, item)
          (@unitsml_collection ||= {})[kind] ||= {}
          (@unitsml_collection[kind])[item.id] = item
        end

        def unitsml_extension
          collected = @unitsml_collection
          return nil if collected.nil? || collected.values.all?(&:empty?)

          root = UNITSML::UnitsmlRoot.new
          units = collected[:unit]&.values
          root.unit_set = UNITSML::UnitSet.new(unit: units) if units&.any?
          quantities = collected[:quantity]&.values
          if quantities&.any?
            root.quantity_set = UNITSML::QuantitySet.new(quantity: quantities)
          end
          dimensions = collected[:dimension]&.values
          if dimensions&.any?
            root.dimension_set = UNITSML::DimensionSet.new(dimension: dimensions)
          end
          prefixes = collected[:prefix]&.values
          root.prefix_set = UNITSML::PrefixSet.new(prefix: prefixes) if prefixes&.any?
          root
        end

        def model_descendants(node)
          result = []
          each_model_descendant(node) { |child| result << child }
          result
        end

        def each_model_descendant(node, &block)
          each_model_child(node) do |child|
            yield child
            each_model_descendant(child, &block)
          end
        end

        CHILD_PLANS_KEY = :__metanorma_math_cleanup_child_plans__

        # The per-class traversal plan for a MathML model: whether its XML
        # mapping is ordered/mixed, the element-name → attribute-name map
        # each_mixed_content rebuilds on every call, and the attribute names
        # of the unordered fallback. The math cleanup walks every node of
        # every formula several times (1,600 formulas in the PDF Reference),
        # where the generic walk re-resolved the mapping and rebuilt the
        # element map per node. Mappings are class declarations; the plan is
        # cached on the Ractor like the library's own registries.
        def model_child_plan(klass)
          plans = Ractor.current[CHILD_PLANS_KEY] ||= {}
          plans[klass] ||= begin
            mapping = klass.mappings_for(:xml)
            ordered = mapping && (mapping.ordered? || mapping.mixed_content?)
            elements = {}
            if ordered
              mapping.mapping_elements_hash.each_value do |rule_or_array|
                Array(rule_or_array).each do |rule|
                  elements[rule.name] = rule.to
                  if rule.name.is_a?(Symbol)
                    elements[rule.name.to_s] = rule.to
                  end
                end
              end
            end
            { ordered: ordered, elements: elements,
              attributes: klass.attributes.keys }.freeze
          end
        end

        def each_model_child(node)
          return enum_for(:each_model_child, node) unless block_given?

          plan = model_child_plan(node.class)
          order = node.element_order
          if plan[:ordered] && order && !order.empty?
            each_ordered_model_child(node, order, plan[:elements]) do |item|
              yield item if item.is_a?(Lutaml::Model::Serializable)
            end
          else
            plan[:attributes].each do |name|
              Array(node.public_send(name)).each do |item|
                yield item if item.is_a?(Lutaml::Model::Serializable)
              end
            end
          end
        end

        # The Serializable children of a model in element_order sequence:
        # each_mixed_content's element branch without rebuilding its lookup
        # table per node.
        def each_ordered_model_child(node, order, elements)
          indices = Hash.new(0)
          order.each do |el|
            next unless el.element?

            attr_name = elements[el.name]
            next unless attr_name

            value = node.public_send(attr_name)
            obj = if value.is_a?(Array)
                    index = indices[attr_name]
                    indices[attr_name] += 1
                    value[index]
                  elsif value.is_a?(Lutaml::Model::Serializable)
                    indices[attr_name] += 1
                    indices[attr_name] == 1 ? value : nil
                  else
                    indices[attr_name] += 1
                    value
                  end
            yield obj unless obj.nil? ||
              (obj.is_a?(String) && obj.empty?)
          end
        end
      end
    end
  end
end
