# frozen_string_literal: true

require "moxml"

# Output XML/HTML trees read in specs go through Moxml under the leptris
# adapter — the engine the model pipeline itself uses. Nokogiri is not a
# dependency of this gem.
module MoxmlTrees
  module_function

  # Parse an XML string into a Moxml tree. +strict+ refuses malformed XML
  # (the default recovers, as the specs' fixtures expect).
  def parse_tree(xml, strict: false)
    Moxml.new(:leptris).parse(xml.to_s, strict: strict)
  end

  # Parse an HTML string into a Moxml tree.
  def parse_html_tree(html)
    Moxml.new(:leptris).parse_html(html.to_s)
  end
end

# Top-level shortcuts available in examples and spec helpers.
def moxml_tree(xml, strict: false)
  MoxmlTrees.parse_tree(xml, strict: strict)
end

def moxml_html(html)
  MoxmlTrees.parse_html_tree(html)
end
