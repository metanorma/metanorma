# frozen_string_literal: true

require "relaton"

module Metanorma
  class Collection
    module Config
      # Collection bibdata ingestion through relaton's library surface
      # (relaton/relaton#593): Relaton.parse_bibdata and
      # Relaton.parse_bibdata_from_yaml carry the flavor dispatch — the
      # processor named by the first docidentifier, the namespace-free copy
      # of the tree, the plain-item fallbacks — so the collection config
      # need not mirror it.
      module BibdataParser
        class << self
          # @param xml [String] serialized bibdata or bibitem XML
          # @return [Relaton::Bib::ItemData, nil] nil when the source is not
          #   parseable XML
          def from_xml(xml)
            Relaton.parse_bibdata xml
          end

          # @param content [Hash] bibdata in YAML form
          # @return [Relaton::Bib::ItemData]
          def from_yaml(content)
            Relaton.parse_bibdata_from_yaml content
          end
        end
      end
    end
  end
end
