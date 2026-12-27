require_relative "../../isodoc"
require_relative "utils"

module IsoDoc
  module Generic
    class Metadata < IsoDoc::Metadata
      class << self
        attr_accessor :_file
      end

      def self.inherited(klass) # rubocop:disable Lint/MissingSuper
        klass._file = caller_locations(1..1).first.absolute_path
      end

      def images(_isoxml, _out)
        default_logo_path =
          File.expand_path(File.join(File.dirname(__FILE__), "html",
                                     "logo.jpg"))
        set(:logo, baselocation(configuration.logo_path) || default_logo_path)
        unless configuration.logo_paths.nil?
          set(:logo_paths,
              Array(configuration.logo_paths).map { |p| baselocation(p) })
        end
      end

      def author(isoxml, _out)
        super
        tc = isoxml.at(ns("//bibdata/contributor[role/description = 'committee']/" \
                          "organization/subdivision[@type = 'Committee']/name"))
        tc or return
        committee = configuration.committee(tc.text)
        set(:tc, committee ? committee.display_name : tc.text)
        committee and set(:tc_committee, committee)
      end

      def stage_abbr(status)
        configuration.stage_abbreviations or return super
        Hash(configuration.stage_abbreviations).dig(status)
      end

      def doctype(isoxml, _out)
        super
        b = isoxml&.at(ns("//bibdata/ext/doctype#{currlang}")) ||
          isoxml&.at(ns("//bibdata/ext/doctype#{NOLANG}")) || return
        a = b["abbreviation"] and set(:doctype_abbr, a)
      end

      NODE_KINDS = { element: "element", attribute: "attribute",
                     text: "text", cdata: "cdata", comment: "comment" }.freeze

      # The metadata-extension hash shape of a node: kind/name/text, the
      # attributes of an element, and (unless the element holds a single
      # text node) its children.
      def node_hash(node)
        { kind: NODE_KINDS[node.node_type], name: node.name }.tap do |h|
          h[:text] = node.text&.strip
          if node.element?
            a = node.attribute_nodes.map do |v|
              { kind: "attribute", name: v.name, text: v.value&.strip }
            end
            h[:attr] = a.inject({}) do |m, v|
              m[v[:name]] = v[:text]
              m
            end unless a.empty?
          end
          c = node.children.map { |n| node_hash(n) }
          if node.element? && !(c.size == 1 && c[0][:kind] == "text")
            h[:kids] = c.delete_if do |n|
              n[:kind] == "text" && n[:text].empty?
            end
          end
        end
      end

      def xmlhash2hash(hash)
        ret = {}
        hash.nil? || hash[:kind] != "element" and return ret
        hash[:attr]&.each { |k, v| ret["#{hash[:name]}_#{k}"] = v }
        ret[hash[:name]] = hash[:kids] ? xmlhash2hash_kids(hash) : hash[:text]
        ret
      end

      def xmlhash2hash_kids(hash)
        c = {}
        hash[:kids].each do |n|
          xmlhash2hash(n).each do |k1, v1|
            c[k1] = if c[k1].nil? then v1
                    elsif c[k1].is_a?(Array) then c[k1] << v1
                    else [c[k1], v1]
                    end
          end
        end
        c
      end

      # Templates should prefer {{ bibdata.ext.<field> }} (see
      # IsoDoc::Metadata#bibdata); :metadata_extensions is kept for
      # existing flavour templates.
      def ext(isoxml, _out)
        b = isoxml&.at(ns("//bibdata/ext")) or return
        set(:metadata_extensions, xmlhash2hash(node_hash(b))["ext"])
      end

      include Utils
    end
  end
end
