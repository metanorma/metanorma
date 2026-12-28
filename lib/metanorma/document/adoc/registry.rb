# frozen_string_literal: true

module Metanorma
  module Document
    module Adoc
      # Class-name-keyed handler lookup.
      #
      # A handler is registered against a Metanorma model class name; the
      # lookup walks the model class's ancestors so one registration covers
      # its subclasses (e.g. ClauseHierarchicalSection falls under
      # ClauseSection, ParagraphWithFootnote under ParagraphBlock).
      class Registry
        def initialize
          @handlers = {}
        end

        def register(class_name, handler)
          @handlers[class_name.to_s] = handler
          self
        end

        def merge(handlers)
          handlers.each { |class_name, handler| register(class_name, handler) }
          self
        end

        def lookup(klass)
          klass.ancestors.each do |ancestor|
            break if ancestor == Object

            handler = @handlers[ancestor.name]
            return handler if handler
          end
          nil
        end
      end
    end
  end
end
