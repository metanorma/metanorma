module Metanorma
  class Collection
    class Renderer
      # @param entry [Collection::Manifest]
      # @return [String]
      def indexfile_title(entry)
        titles = entry.bibdata && Array(entry.bibdata.title)
        if titles && !titles.empty? &&
            (x = titles.detect { |t| t.type == "main" } || titles.first)
          x.content
        else
          entry.title
        end
      end

      # uses the identifier to label documents; other attributes (title) can be
      # looked up in @files[id][:bibdata]
      #
      # @param mnf [Collection::Manifest]
      # @param parent [Moxml::Node]
      def indexfile_docref(mnf, parent)
        Array(mnf.entry).detect(&:index) or return ""
        ul = HtmlTree.append_element(parent, "ul")
        docrefs(mnf, ul)
        ul
      end

      # A document entry can carry nested entries of its own (publication >
      # part > section, metanorma-cli#496); the block, if given, renders
      # them inside the document's list item.
      def docrefs(mnf, parent)
        ident = docref_ident(mnf)
        li = HtmlTree.append_element(parent, "li")
        a = HtmlTree.append_element(li, "a",
                                    href: index_link(mnf, ident))
        HtmlTree.append_fragment(a, ident.split(/([<>&])/).map do |x|
          /[<>&]/.match?(x) ? x : @c.encode(x, :hexadecimal)
        end.join)
        yield li if block_given?
        li
      end

      def docref_ident(docref)
        ident = docref.identifier.dup
        @c.decode(@isodoc.docid_prefix(nil, ident))
      end

      # nested entries of a document entry, as a sublist of its list item;
      # all: list them regardless of their index flag
      def nested_docrefs(mnf, parent, all: true)
        kids = Array(mnf.entry)
        all or kids = kids.select { |e| index?(e) }
        kids.empty? and return
        ul = HtmlTree.append_element(parent, "ul")
        kids.each { |e| append_indexfile1(ul, e, all:) }
      end

      # Check if file has a recognized MIME type (other than XML)
      # If so, don't append .html (e.g., .svg, .png, .jpg, etc.)
      def index_link(docref, ident)
        if docref.file then member_link(ident)
        else "#{docref.id}.html"
        end
      end

      # The output of a file member that the collection index links to,
      # relative to the output folder.
      def member_link(ident)
        out_path = @files.get(ident, :out_path)
        # Ensure the path ends with .html for documents, but not for recognized file types
        if Util::mime_file_recognised?(out_path) && !out_path.end_with?(".xml")
          # File has a recognized extension (like .svg, .png), keep it as is
          out_path
        elsif out_path.end_with?(".xml")
          out_path.sub(/\.xml$/, ".html")
        elsif out_path.end_with?(".html")
          out_path
        else
          "#{out_path}.html"
        end
      end

      # single level navigation list, with hierarchical nesting
      def indexfile(mnf)
        mnfs = Array(mnf)
        mnfs.empty? and return ""
        mnfs.map { |m| "<ul>#{indexfile1(m)}</ul>" }.join("\n")
      end

      def index?(mnf)
        mnf.index and return true
        mnf.entry&.detect { |e| index?(e) }
      end

      # all: list the entry regardless of its index flag
      def indexfile1(mnf, all: false)
        all || index?(mnf) or return ""
        cleanup_indexfile1(build_indexfile1(mnf, all:))
      end

      def build_indexfile1(mnf, all: false)
        document = HtmlTree.document
        append_indexfile1(document, mnf, all:)
        document
      end

      def append_indexfile1(parent, mnf, all: false)
        if mnf.file
          docrefs(mnf, parent) do |li|
            nested_docrefs(mnf, li, all:)
          end
        else
          li = HtmlTree.append_element(parent, "li")
          HtmlTree.append_fragment(li, indexfile_title(mnf).to_s)
          ul = HtmlTree.append_element(li, "ul")
          Array(mnf.entry).each do |e|
            next unless all || index?(e)

            append_indexfile1(ul, e, all:)
          end
        end
      end

      def cleanup_indexfile1(ret)
        root = ret.root
        root.xpath("/ul").each do |u|
          if u.at("./li/ul") && !u.at("./li[text()]")
            nodes = u.xpath("./li/ul")
            nodes.each { |n| u.add_previous_sibling(n) }
            u.remove
          end
        end
        HtmlTree.serialize(root)
      end

      # object to construct navigation out of in Liquid
      def index_object(mnf)
        mnf = Array(mnf).first
        ret = { title: indexfile_title(mnf), level: mnf.type,
                docrefs: index_object_docrefs(mnf),
                children: index_object_children(mnf) }.compact
        ret.keys == [:children] and ret = ret[:children]
        ret
      end

      def index_object_children(mnf)
        nonfiles = Array(mnf.entry).reject(&:file)
        c = nonfiles.each_with_object([]) do |d, b|
          b << index_object(d)
        end.flatten
        c.empty? and c = nil
        c
      end

      def index_object_docrefs(mnf)
        files = Array(mnf.entry).select(&:file)
        files.empty? and return nil
        document = HtmlTree.document
        ul = HtmlTree.append_element(document, "ul")
        append_object_docrefs(ul, files)
        HtmlTree.serialize(ul).tr("\n", " ")
      end

      # Liquid exposes this list as a single line. Keep the spaces around
      # multiple items independent of the XML serializer's indentation.
      def append_object_docrefs(list, files)
        multiple = files.size > 1
        list.add_child(list.document.create_text(" ")) if multiple
        files.each do |file|
          docrefs(file, list) { |li| nested_docrefs(file, li) }
          list.add_child(list.document.create_text(" ")) if multiple
        end
      end

      def liquid_docrefs(mnfs)
        Array(mnfs).select(&:index).each_with_object([]) do |d, m|
          if d.file
            ident = @c.decode(@isodoc.docid_prefix(nil, d.identifier.dup))
            m << { "identifier" => ident, "file" => index_link(d, ident),
                   "title" => indexfile_title(d), "level" => d.type }
          end
          # entries nested under a document follow it (metanorma-cli#496)
          liquid_docrefs(d.entry).each { |m1| m << m1 }
        end
      end
    end
  end
end
