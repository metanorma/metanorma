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
      # Moxml's #path walks every ancestor in Ruby, asking each parent for
      # its element children (which materialises and wraps every child node
      # of the parent, text runs included) just to count same-name
      # siblings. The leptris native engine answers the identical XPath
      # string in one C call; ask it first for element nodes and keep the
      # Ruby walk as the fallback for other engines and unwrapped nodes.
      def path
        return super unless element?
        return super unless native_xpath_path?

        ::Leptris::XML::Native.fast_path(address) || super
      rescue StandardError
        super
      end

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

      private

      def native_xpath_path?
        defined?(::Leptris::XML::Native) &&
          defined?(::Leptris::XML::NativeNode) &&
          is_a?(::Leptris::XML::NativeNode) &&
          ::Leptris::XML::Native.respond_to?(:fast_path)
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
