# frozen_string_literal: true

# Label parity between kaleidl and isodoc (the kaleidl numbering plan,
# step K1).
#
# isodoc writes every number it assigns into the presentation XML: each
# numbered element carries a cross-reference label (<fmt-xref-label>)
# whose own number sits in <semx element="autonum" source="ID">. The
# HTML engine swaps exactly that number for kaleidl's, so this script
# compares, per numbered element, isodoc's own number with the number
# kaleidl assigns through the flavor's LADL profile:
#
#   match      kaleidl gives the same number
#   differ     kaleidl gives another number
#   unlabeled  kaleidl gives no number
#
# It also counts how many full cross-reference texts ("Clause 3") equal
# kaleidl's global or local label (text_match).
#
# The document is read through the model only (no XML parsing here).
#
# Usage:
#   bundle exec ruby script/label_parity.rb FLAVOR PROFILE XML [--samples N]

require "metanorma/document"
require "metanorma/html"

module LabelParity
  AUTONUM = "autonum"

  module_function

  def parse(flavor, xml_path)
    step = Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
    step.flavor_class(flavor).from_xml(File.read(xml_path))
  end

  # Every model element isodoc numbered, in document order: the elements
  # whose own cross-reference label carries an autonum marker for them.
  # Returns [{element:, id:, number:, text:}].
  def numbered_elements(root)
    found = []
    walk(root, {}.compare_by_identity) do |element|
      entry = numbered_entry(element)
      found << entry if entry
    end
    found
  end

  def numbered_entry(element)
    return nil unless element.class.attributes.key?(:fmt_xref_label)

    label = Array(element.fmt_xref_label).find do |l|
      l.respond_to?(:container) && l.container.to_s.empty?
    end
    return nil unless label

    keys = [attr(element, :id), attr(element, :anchor)].compact
    number = own_autonum(label, keys)
    return nil if number.nil?

    { element: element, id: keys.first, number: number,
      text: squash(plain_text(label)) }
  end

  def attr(element, name)
    return nil unless element.class.attributes.key?(name)

    value = element.public_send(name)
    value.nil? || value.to_s.empty? ? nil : value.to_s
  end

  # The text of the autonum marker whose source is the element itself.
  def own_autonum(node, keys)
    each_child(node) do |child|
      next if child.is_a?(String)

      if child.is_a?(Metanorma::Document::Components::Inline::SemxElement) &&
          child.element_attr == AUTONUM && keys.include?(child.source.to_s)
        return squash(plain_text(child))
      end

      found = own_autonum(child, keys)
      return found if found
    end
    nil
  end

  def each_child(node, &)
    return unless node.is_a?(Lutaml::Model::Serializable)

    children = node.each_mixed_content.to_a
    if children.empty? && node.class.attributes.key?(:text)
      children = Array(node.text)
    end
    children.each(&)
  end

  def plain_text(node)
    return node.to_s unless node.is_a?(Lutaml::Model::Serializable)

    parts = []
    each_child(node) { |c| parts << plain_text(c) }
    parts.join
  end

  def squash(text)
    text.to_s.tr(" ", " ").gsub(/\s+/, " ").strip
  end

  def walk(node, seen, &block)
    return unless node.is_a?(Lutaml::Model::Serializable)
    return if seen[node]

    seen[node] = true
    yield node
    node.class.attributes.each_key do |name|
      Array(node.public_send(name)).each { |child| walk(child, seen, &block) }
    end
  end

  # Compares isodoc's numbers with the labeller's.
  def compare(entries, labeller, samples: 12)
    counts = { "targets" => entries.size, "match" => 0, "differ" => 0,
               "unlabeled" => 0, "text_match" => 0 }
    notes = []
    entries.each do |entry|
      label = labeller.label_for(entry[:element])
      outcome = classify(entry, label)
      counts[outcome] += 1
      text_ok = label && text_match?(entry, label)
      counts["text_match"] += 1 if text_ok
      kind = outcome == "match" && !text_ok ? "text" : outcome
      notes << sample(kind, entry, label) if kind != "match" &&
        notes.size < samples
    end
    counts.merge("samples" => notes)
  end

  # isodoc writes the sequence segment ("1") in the autonum marker for an
  # ordinary element, but the whole branch number ("A 1.1") when the source
  # sets an explicit branch-number. kaleidl's rendered local label and
  # reference cover both contracts.
  def classify(entry, label)
    return "unlabeled" if label.nil?

    numbers = [label.sequence_value, label.value, label_reference(label)]
      .map { |v| squash(v.to_s) }
    numbers.include?(entry[:number]) ? "match" : "differ"
  end

  def text_match?(entry, label)
    [label_reference(label), label.value].map { |v| squash(v) }
      .include?(entry[:text])
  end

  def sample(outcome, entry, label)
    got = label ? "#{label.sequence_value.inspect} (#{label_reference(label).inspect})" : "-"
    "#{outcome} #{entry[:id]} #{entry[:element].class.name.split('::').last}: " \
      "isodoc=#{entry[:number].inspect} (#{entry[:text].inspect}) kaleidl=#{got}"
  end

  # kaleidl 0.1.22 replaced the native hash-profile Label's +reference+
  # with the Runtime API Label's +global_value+. Both satisfy the
  # gemspec's ~> 0.1.
  def label_reference(label)
    Kaleidl.const_defined?(:Runtime, false) ? label.global_value : label.reference
  end

  def run(flavor, profile, xml_path, samples: 12)
    root = parse(flavor, xml_path)
    labeller = Metanorma::Html::Labeller.new(
      profile, root: root,
               sourcecode_figures: Metanorma::Html::LabelProfile.sourcecode_figures?(flavor),
               figures_in_blocks: Metanorma::Html::LabelProfile.figures_in_blocks?(flavor),
               units_notes: Metanorma::Html::LabelProfile.units_notes?(flavor),
               running_paragraphs: Metanorma::Html::LabelProfile.running_paragraphs?(flavor),
               boxes: Metanorma::Html::LabelProfile.boxes?(flavor)
    )
    compare(numbered_elements(root), labeller, samples: samples)
  end

  def format(name, result)
    line = "#{name}: targets=#{result['targets']} match=#{result['match']} " \
           "differ=#{result['differ']} unlabeled=#{result['unlabeled']} " \
           "text_match=#{result['text_match']}"
    ([line] + result["samples"].map { |s| "  #{s}" }).join("\n")
  end

  def main(argv)
    samples = 12
    if (i = argv.index("--samples"))
      samples = argv[i + 1].to_i
      argv = argv[0...i] + argv[(i + 2)..]
    end
    flavor, profile, xml_path = argv
    unless xml_path
      warn "usage: label_parity.rb FLAVOR PROFILE XML [--samples N]"
      exit 2
    end
    result = run(flavor, profile, xml_path, samples: samples)
    puts format("#{flavor} #{xml_path}", result)
  end
end

LabelParity.main(ARGV) if $PROGRAM_NAME == __FILE__
