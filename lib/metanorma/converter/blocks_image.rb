module Metanorma
  module Standoc
    module Blocks
      def svgmap_attrs(node)
        attr_code(id_unnum_attrs(node).merge(keep_attrs(node)))
      end

      def svgmap_example(node)
        noko do |xml|
          xml.svgmap **attr_code(svgmap_attrs(node).merge(
                                   src: node.attr("src"), alt: node.attr("alt"),
                                 )) do |ex|
            block_title(node, ex)
            ex << node.content
          end
        end
      end

      def figure_example(node)
        noko do |xml|
          xml.figure **figure_attrs(node) do |ex|
            block_title(node, ex)
            wrap_in_para(node, ex)
            block_units_note(node, ex)
          end
        end
      end

      def figure_attrs(node)
        attr_code(id_unnum_attrs(node).merge(keep_attrs(node))
          .merge(class: node.attr("class"),
                 height: node.attr("height"),
                 width: node.attr("width")))
      end

      def image(node)
        noko do |xml|
          xml.figure **figure_attrs(node) do |f|
            block_title(node, f)
            f.image **image_attributes(node).tap { |h| h.delete(:anchor) }
            block_units_note(node, f)
          end
        end
      end

      def altmedia_block(node)
        noko do |xml|
          xml.figure **figure_attrs(node) do |f|
            block_title(node, f)
            f.image **image_attributes(node, src: false, altmedia: true) do |i|
              i << node.content
            end
            block_units_note(node, f)
          end
        end
      end

      private

      def block_units_note(node, xml)
        units = node.attr("units") or return
        return if units.strip.empty?

        xml.note **attr_code(id_attr.merge(type: "units",
                                           "units-attribute": "true")) do |note|
          note.p units, **attr_code(id_attr)
        end
      end
    end
  end
end
