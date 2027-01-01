# frozen_string_literal: true

require "moxml"

module Metanorma
  module Utils
    # Moxml's Node#path builds each ancestor segment from parent.children:
    # every child node (interleaved text runs included) is wrapped and
    # filtered in Ruby per ancestor per hashed node. `elements` filters at
    # the engine level (element children only) and memoises on the
    # context's children generation, so an element's path reads only its
    # element siblings. The segment text is unchanged: for an element node
    # the same-kind siblings are the element children with the same name.
    module MoxmlPathElements
      def path_segment_for(node)
        return super unless node.element?

        name = node.name
        parent = node.parent
        return name unless parent
        # Only an element parent has the element-only child face; a
        # document parent (the root element) keeps the generic walk.
        return super unless parent.is_a?(::Moxml::Element)

        same_kind = parent.elements.select { |child| child.name == name }
        return name if same_kind.size == 1

        "#{name}[#{same_kind.find_index(node) + 1}]"
      end
    end
  end
end

begin
  require "moxml"
  ::Moxml::Node # resolve the autoload so NodeBehavior is defined
  ::Moxml::NodeBehavior.prepend(Metanorma::Utils::MoxmlPathElements)
rescue LoadError, NameError
  # moxml absent: nothing to patch
end
