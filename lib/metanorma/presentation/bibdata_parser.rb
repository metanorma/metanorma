# frozen_string_literal: true

require "relaton"

module Metanorma
  module Presentation
  # Bibdata ingestion through relaton's library surface (relaton/relaton#593):
  # Relaton.parse_bibdata carries the flavor dispatch, the namespace-free
  # copy of the tree, and the plain-item fallback — no need to mirror it
  # here.
  module BibdataParser
    class << self
      # @param xml [String, nil] serialized bibdata or bibitem XML
      # @return [Relaton::Bib::ItemData, nil] nil when the source is not
      #   parseable XML
      def from_xml(xml)
        Relaton.parse_bibdata xml
      end
    end
  end
end
end
