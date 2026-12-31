# frozen_string_literal: true

require "moxml"

module Metanorma
  # The semantic document's <bibdata>, handed between compile stages.
  #
  # The converter holds the semantic XML as a DOM while it serialises
  # it to the string the compile consumes. Handing the bibdata node
  # back then (re-rooted into its own tiny document) spares the
  # compile parsing the whole semantic XML in semantic_bibdata only to
  # locate it. Re-rooting keeps the returned node from pinning the
  # full-document DOM for the rest of the compile (#748).
  module SemanticBibdata
    # Compile option (and Asciidoctor convert option) carrying the
    # per-compile sink the converter writes the re-rooted node into.
    SINK_OPTION = :semantic_bibdata_sink

    # Sink key holding the re-rooted bibdata node.
    SINK_KEY = :bibdata

    module_function

    # @param xml [Moxml::Node] a parsed document or element
    # @return [Moxml::Element, nil] the bibdata node, re-rooted into a
    #   document of its own
    def from_document(xml)
      xml.is_a?(Moxml::Node) or return nil

      reroot(at(xml))
    end

    # @param xml [Moxml::Node] a parsed document or element
    # @return [Moxml::Element, nil] the bibdata element in +xml+
    def at(xml)
      xml.at("//bibdata") || xml.at("//xmlns:bibdata")
    end

    # Re-root +bibdata+ into a document of its own. The returned node
    # answers the same metadata reads downstream (filename templates,
    # relaton export), but no longer pins the full-document DOM it
    # was parsed from — for large documents that DOM is the bulk of
    # the compile's retained memory through the output phase.
    #
    # @param bibdata [Moxml::Element, nil] the bibliographic data element
    # @return [Moxml::Element, nil] the re-rooted node; a non-Moxml
    #   node (e.g. a caller-supplied one) passes through unchanged
    def reroot(bibdata)
      bibdata.is_a?(Moxml::Node) or return bibdata

      doc = Moxml.parse(bibdata.to_xml)
      at(doc) || doc.root || bibdata
    end
  end
end
