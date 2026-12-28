# frozen_string_literal: true

require "spec_helper"
require "moxml"

# Semantic-shape harness for the noko seam.
#
# The seam moved from Nokogiri::XML::DocumentFragment + Builder.with to
# moxml's fragment builder (lutaml/moxml#584, shipped in 0.6.20). The
# contract is DOM equivalence, not byte parity: <br></br> and <br/> parse
# to the same tree, and every consumer of the seam's output parses trees.
# Each payload asserts that the moxml seam's output has the reviewed
# canonical tree.
RSpec.describe "Metanorma::Utils#noko seam" do
  # Each payload is the seam block. The reviewed canonical tree is the
  # shape the seam has always emitted (nokogiri's serialization is not
  # golden; the tree is).
  let(:payloads) do
    {
      nested: ->(xml) {
        xml.table do
          xml.thead do
            xml.tr do
              xml.th "Clause", align: "center"
              xml.th "Requirement"
            end
          end
          xml.tbody do
            xml.tr do
              xml.td "1"
              xml.td "A & B < C > D"
            end
          end
        end
      },
      siblings: ->(xml) {
        xml.p "first"
        xml.p "second"
        xml.br
      },
      text_underscore_escape: ->(xml) {
        xml.type_ "structured"
        xml.class_ "note"
      },
      entities: ->(xml) {
        xml.title "Doppelt &amp; verboten"
      },
      namespaced: ->(xml) {
        xml.math("xmlns:mml" => "http://www.w3.org/1998/Math/MathML") do
          xml["mml"].mi "x"
        end
      },
    }
  end

  let(:golden) do
    {
      nested: '<table []>|<thead []>|<tr []>|<th [["align", "center"]]>|Clause|</th>|<th []>|Requirement|</th>|</tr>|</thead>|<tbody []>|<tr []>|<td []>|1|</td>|<td []>|A & B < C > D|</td>|</tr>|</tbody>|</table>',
      siblings: "<p []>|first|</p>|<p []>|second|</p>|<br []>|</br>",
      text_underscore_escape: "<type []>|structured|</type>|<class []>|note|</class>",
      entities: "<title []>|Doppelt &amp; verboten|</title>",
      namespaced: "<math []>|<mi []>|x|</mi>|</math>",
    }
  end

  it "exercises every representative payload" do
    expect(payloads.keys).to match_array(golden.keys)
    payloads.each_value { |payload| expect(moxml_seam(payload)).to be_a(String) }
  end

  it "renders each payload to its reviewed canonical tree" do
    payloads.each do |name, payload|
      expect(canonical_tree(moxml_seam(payload))).to eq(golden.fetch(name)),
        "#{name} diverged from its reviewed tree"
    end
  end

  it "emits well-formed XML for every payload" do
    payloads.each_value do |payload|
      # Fragment output is multi-root by contract; wrap to parse.
      expect { Moxml.parse("<w>#{moxml_seam(payload)}</w>") }
        .not_to raise_error
    end
  end

  # The moxml fragment seam (shipped API: Moxml.fragment per
  # lutaml/moxml#584 in 0.6.20), with the numeric-entity window.
  def moxml_seam(payload)
    builder = Moxml.fragment(:leptris)
    builder.build(&payload)
    builder.to_xml
      .gsub("&#150;", "").gsub("&#151;", "")
      .gsub("&#x96;", "").gsub("&#x97;", "")
  end

  # Canonical form for DOM equivalence: parsed, each element's attributes
  # sorted and children in document order — engine serialization choices
  # (empty-element style, quoting, indentation) are irrelevant by design.
  def canonical_tree(xml)
    # Seam output is a FRAGMENT (multiple roots by contract): wrap in a
    # synthetic root so the parse sees one document, then compare the
    # wrapped children.
    doc = Moxml.parse("<canonical-wrap>#{xml}</canonical-wrap>".delete("\u0000"))
    out = []
    walk = lambda do |node|
      case node.node_type
      when :element
        attrs = node.attributes.map { |a| [a.name, a.value] }.sort
        out << "<#{node.name} #{attrs.inspect}>"
        node.children.each { |c| walk.call(c) }
        out << "</#{node.name}>"
      when :text, :cdata
        out << node.content
      end
    end
    doc.root.children.each { |c| walk.call(c) }
    out.join("|")
  end
end
