# frozen_string_literal: true

module Metanorma
  module Document
    class RenderingContract
      # Validates the rendering contract against the Ruby rendering
      # registries: every mark's Ruby element class must be registered
      # with the mirror format and every declared handler must exist.
      module Conformance
        Report = Struct.new(:missing_mark_registrations, :missing_handlers,
                            keyword_init: true) do
          def conforming?
            missing_mark_registrations.empty? && missing_handlers.empty?
          end
        end

        HANDLER_MODULES = {
          "paragraph" => :Paragraph,
          "section" => :Section,
          "structural" => :Structural,
          "quote" => :Quote,
          "review" => :Review,
          "sourcecode" => :Sourcecode,
          "admonition" => :Admonition,
          "note" => :Note,
          "example" => :Example,
          "figure" => :Figure,
          "table" => :Table,
          "list" => :List,
          "formula" => :Formula,
        }.freeze

        module_function

        def check(contract = RenderingContract.canonical)
          Report.new(
            missing_mark_registrations: missing_marks(contract),
            missing_handlers: missing_handlers(contract),
          )
        end

        def missing_marks(contract)
          contract.marks.filter_map do |spec|
            next unless spec.ruby_element

            klass = resolve(spec.ruby_element)
            spec.node_type unless klass && registered_mark?(klass)
          end
        end

        def missing_handlers(contract)
          specs = contract.sections.map(&:ruby_handler) +
            contract.blocks.map(&:ruby_handler)
          specs.compact.uniq.reject { |handler| handler_registered?(handler) }
        end

        def registered_mark?(klass)
          mirror.mark_builders.registered?(klass) ||
            mirror.simple_inline_elements.registered?(klass) ||
            mirror.rich_html_renderers.registered?(klass)
        end

        def handler_registered?(handler)
          prefix, method_name = handler.split(".", 2)
          constant = HANDLER_MODULES[prefix]
          return false unless constant && method_name

          mod = mirror.const_get(:Handlers).const_get(constant)
          mod.respond_to?(method_name)
        end

        def resolve(constant_name)
          constant_name.split("::").reduce(Object) do |namespace, name|
            return nil unless namespace.const_defined?(name, false)

            namespace.const_get(name, false)
          end
        rescue NameError
          nil
        end

        def mirror
          ::Metanorma::Mirror
        end
      end
    end
  end
end
