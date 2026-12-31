# frozen_string_literal: true

require "moxml"

module Metanorma
  module Docx
    # The <bibdata> element of a presentation document, detached from it
    # and stripped of namespaces so PageFields and CoverRenderer read it
    # with plain XPath. The adapter derives it once from the prepared
    # document and hands the same element to both.
    module Bibdata
      BIBDATA = "./*[local-name()='bibdata']"

      # +source+ is a Moxml document, a prepared root element, an
      # already-extracted <bibdata> element, or an XML string; returns
      # its namespace-free <bibdata>, or nil when it has none.
      def self.extract(source)
        root = source_root(source) or return
        bib = bibdata_of(root) or return

        stripped?(bib, root) ? bib : strip(bib)
      end

      def self.source_root(source)
        case source
        when Moxml::Document then source.root
        when Moxml::Element then source
        when String then Moxml.parse(source).root
        end
      end

      def self.bibdata_of(root)
        return root if root.name == "bibdata"

        root.at_xpath(BIBDATA)
      end

      # A detached <bibdata> is namespace-free already; a copy of one
      # still in its document is stripped for plain XPath reads.
      def self.stripped?(bib, root)
        root.equal?(bib) && bib.namespace.nil?
      end

      def self.strip(bib)
        copy = bib.dup
        copy.remove_namespaces!
        copy
      end
    end
  end
end
