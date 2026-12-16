require "relaton"
require "relaton/bib"
require "moxml"
require_relative "../config/bibdata_parser"

module Metanorma
  class Collection
    class Document
      # @return [Strin]
      attr_reader :file, :attachment, :bibitem, :index

      # @param bibitem [RelatonBib::BibliographicItem]
      def initialize(bibitem, file, options = {})
        @bibitem = bibitem
        @file = file
        @attachment = options[:attachment]
        @index = options[:index]
        @index = true if @index.nil?
        @raw = options[:raw]
      end

      class << self
        # @param file [String] file path
        # @param attachment [Bool] is an attachment
        # @param identifier [String] is the identifier assigned the file
        # in the collection file
        # @param index [Bool] is indication on whether to index this file in coverpage
        # @return [Metanorma::Document]
        def parse_file(file, attachment, identifier = nil, index = true)
          new(bibitem(file, attachment, identifier), file,
              { attachment: attachment, index: index })
        end

        # #param xml [Nokogiri::XML::Document, Nokogiri::XML::Element]
        # @return [Metanorma::Document]
        def parse_xml(xml)
          new from_xml(xml)
        end

        # raw XML file, can be used to put in entire file instead of just bibitem
        def raw_file(filename)
          doc = Moxml.parse(File.read(filename, encoding: "UTF-8"),
                            adapter: :nokogiri, strict: false).native
          new(doc, filename, raw: true)
        end

        def attachment_bibitem(identifier)
          Moxml.parse <<~DOCUMENT, adapter: :nokogiri, strict: false
            <bibdata><docidentifier>#{identifier}</docidentifier></bibdata>
          DOCUMENT
        end

        private

        # Select the appropriate Relaton parser class for the given flavor tag.
        # Uses the flavor's Item class (not Bibdata) because in Relaton 2.x,
        # Bibdata.from_xml produces a generic Relaton::Bib::ItemData instance
        # (due to BibdataShared resolving `model ItemData` in the definer's scope),
        # while Item.from_xml correctly produces a flavor-specific ItemData instance.
        # @param tag [String, nil] flavor tag (e.g. "iso", "ietf")
        # @return [Class] Relaton Item parser class
        def mn2relaton_parser(tag)
          case tag
          when "bipm"
            require "relaton/bipm" unless defined?(::Relaton::Bipm::Item)
            ::Relaton::Bipm::Item
          when "bsi"
            require "relaton/bsi" unless defined?(::Relaton::Bsi::Item)
            ::Relaton::Bsi::Item
          when "ietf"
            require "relaton/ietf" unless defined?(::Relaton::Ietf::Item)
            ::Relaton::Ietf::Item
          when "iho"
            require "relaton/iho" unless defined?(::Relaton::Iho::Item)
            ::Relaton::Iho::Item
          when "itu"
            require "relaton/itu" unless defined?(::Relaton::Itu::Item)
            ::Relaton::Itu::Item
          when "iec"
            require "relaton/iec" unless defined?(::Relaton::Iec::Item)
            ::Relaton::Iec::Item
          when "iso"
            require "relaton/iso" unless defined?(::Relaton::Iso::Item)
            ::Relaton::Iso::Item
          when "nist"
            require "relaton/nist" unless defined?(::Relaton::Nist::Item)
            ::Relaton::Nist::Item
          when "ogc"
            require "relaton/ogc" unless defined?(::Relaton::Ogc::Item)
            ::Relaton::Ogc::Item
          else
            ::Relaton::Bib::Item
          end
        rescue LoadError => e
          warn "Warning: Failed to load relaton gem for '#{tag}': #{e.message}. Falling back to Relaton::Bib::Item"
          ::Relaton::Bib::Item
        end

        # #param xml [Nokogiri::XML::Document, Nokogiri::XML::Element]
        # @return [RelatonBib::BibliographicItem,RelatonIso::IsoBibliographicItem]
        def from_xml(xml)
          b = xml.at("//xmlns:bibitem|//xmlns:bibdata")
          # <bibitem> elements are always flavor-independent: use the base
          # Relaton::Bib::Bibitem regardless of collection flavor.
          # <bibdata> elements carry flavor-specific metadata (<ext> etc.) and
          # must be parsed with the appropriate flavor Bibdata class.
          r = if b.name == "bibitem"
                ::Relaton::Bib::Bibitem
              else
                mn2relaton_parser(xml.root["flavor"])
              end
          # Relaton doesn't understand Pres XML tags
          b.xpath("//xmlns:fmt-identifier").each(&:remove)
          # Relaton models a single <edition>; flavors emit a language-neutral
          # edition plus localized variants (<edition language="en">first
          # edition</edition>). Keep the language-neutral one for bibdata.
          # Filtered in Ruby: XPath 1.0's @language != '' is false for a
          # missing attribute, a semantics not every adapter shares.
          b.xpath("//xmlns:edition").each do |e|
            !e["language"].to_s.empty? and e.remove
          end
          r.from_xml(b.to_xml)
        end

        # @param file [String]
        # @return [Symbol] file type
        def format(file)
          case file
          when /\.xml$/ then :xml
          when /.ya?ml$/ then :yaml
          end
        end

        # @param file [String]
        # @return [RelatonBib::BibliographicItem,
        #   RelatonIso::IsoBibliographicItem]
        def bibitem(file, attachment, identifier)
          if attachment then attachment_bibitem(identifier)
          else
            case format(file)
            when :xml
              from_xml(Moxml.parse(File.read(file, encoding: "UTF-8")))
            when :yaml
              Config::BibdataParser.from_yaml(
                YAML.safe_load_file(file, permitted_classes: [Date, Symbol]),
              )
            end
          end
        end
      end

      # @param parent [Moxml::Node, nil] parent node to append the XML to
      # @return [Moxml::Node, String]
      def to_xml(parent = nil)
        if parent
          render_xml parent
        else
          context = Moxml.new(:nokogiri)
          document = if @raw
                       context.parse(@bibitem.root.to_xml)
                     else
                       context.build(&:metanorma)
                     end
          root = document.root
          root.add_child(@bibitem.to_xml(bibdata: true)) unless @raw
          root["xmlns"] = "http://metanorma.org" unless root.namespace
          document.to_xml(declaration: true)
        end
      end

      # @return [String]
      def type
        first = @bibitem.docidentifier&.first
        @type ||= (first&.type&.downcase ||
                   first&.content&.match(/^[^\s]+/)&.to_s)&.downcase ||
          "standoc"
      end

      private

      def render_xml(parent)
        document = parent.document
        if @raw
          parent.add_child(@bibitem.root.to_xml).first
        else
          el = document.create_element("metanorma")
          parent.add_child(el)
          el.add_child(@bibitem.to_xml(bibdata: true))
          el
        end
      end
    end
  end
end
