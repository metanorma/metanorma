module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    # Call after @xrefs has been parsed for docxml. Labels retain the xref
    # markup, so flavours can render them like other clause labels. Text is
    # plain text; absent kinds and enclosing clauses are represented by nil.
    # This reads the supplied XML without changing it or reparsing the xrefs.
    def modified_passages(docxml)
      # Formatting can copy a passage into a different part of the document.
      xpath = "//span[contains(concat(' ', normalize-space(@class), ' '), " \
              "' modified ')]" \
              "[not(ancestor::*[starts-with(local-name(), 'fmt-')])]"
      docxml.xpath(ns(xpath)).map do |span|
        clause_id = get_clause_id(span)
        kind = span["class"].split.find { |c| c.start_with?("modified-") }
        { clause_id: clause_id,
          clause_label: @xrefs.anchor(clause_id, :label, false),
          kind: kind&.delete_prefix("modified-"), text: span.text }
      end
    end
  end
end
end
