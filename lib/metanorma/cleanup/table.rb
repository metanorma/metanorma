module Metanorma
  module Standoc
    module Table
      def dl1_table_cleanup(xmldoc)
        q = "//table/following-sibling::*[1][self::key]"
        xmldoc.xpath(q).each do |s|
          s.previous_element << s.remove
        end
      end

      # move Key dl after table footer
      def dl2_table_cleanup(xmldoc)
        text_key_extract(xmldoc, "table", "key")
      end

      def insert_thead(table)
        thead = table.at("./thead")
        thead.nil? or return thead
        if tname = table.at("./name")
          thead = tname.add_next_sibling("<thead/>").first
          return thead
        end
        table.children.first.add_previous_sibling("<thead/>").first
      end

      def header_rows_cleanup(xmldoc)
        xmldoc.xpath("//table[@headerrows]").each do |s|
          thead = insert_thead(s)
          (thead.xpath("./tr").size...s["headerrows"].to_i).each do
            s.at("./tbody/tr").parent = thead
          end
          thead.xpath(".//td").each { |n| n.name = "th" }
          s.delete("headerrows")
        end
      end

      def table_cleanup(xmldoc)
        dl1_table_cleanup(xmldoc)
        dl2_table_cleanup(xmldoc)
        sources_table_cleanup(xmldoc)
        notes_table_cleanup(xmldoc)
        header_rows_cleanup(xmldoc)
        tr_style_cleanup(xmldoc)
        td_style_cleanup(xmldoc)
      end

      def sources_table_cleanup(xmldoc)
        xmldoc.xpath("//table/following-sibling::*[1]" \
                     "[self::source]").each do |source|
          table = source.previous_element
          while (n = table.next_element)&.name == "source"
            n.namespace.nil? or break
            table << n.remove
          end
        end
      end

      # move notes into table
      def notes_table_cleanup(xmldoc)
        query = "//table/following-sibling::*[1]" \
                "[self::note[not(@keep-separate = 'true')]]"
        xmldoc.xpath(query).each do |note|
          table = note.previous_element
          while (n = table.next_element)&.name == "note" &&
              n.namespace.nil? && n["keep-separate"] != "true" &&
              !n["units-attribute"]
            n.delete("keep-separate")
            table << n.remove
          end
        end
      end

      def tr_style_cleanup(xmldoc)
        table_style_cleanup(xmldoc, "tr-style", "ancestor::tr")
      end

      def td_style_cleanup(xmldoc)
        table_style_cleanup(xmldoc, "td-style", "ancestor::td | ancestor::th")
      end

      def table_style_cleanup(xmldoc, marker, ancestors)
        styles = xmldoc.xpath(".//#{marker}")
        table_style_containers(styles, ancestors).each do |container, values|
          container["style"] = values.join(";")
        end
        styles.each(&:remove)
      end

      def table_style_containers(styles, ancestors)
        styles.each_with_object({}) do |style, containers|
          text = style.text
          # Nested tables contribute to every containing row/cell, as before.
          style.xpath(ancestors).each do |container|
            (containers[container] ||= []) << text
          end
        end
      end

      private :table_style_cleanup, :table_style_containers
    end
  end
end
