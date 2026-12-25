# frozen_string_literal: true

# Semantic diff between two Metanorma semantic XML documents: compares
# element structure, attribute values and text content, ignoring
# whitespace-only text nodes and attribute order.
#
#   bundle exec ruby script/xml_semantic_diff.rb EXPECTED.xml ACTUAL.xml [LIMIT]

require "nokogiri"

expected_path, actual_path = ARGV[0], ARGV[1]
$limit = (ARGV[2] || 40).to_i
abort "usage: xml_semantic_diff.rb EXPECTED.xml ACTUAL.xml [LIMIT]" unless expected_path && actual_path

def load(path)
  doc = Nokogiri::XML(File.read(path))
  doc.remove_namespaces!
  doc.root
end

def text_children(node)
  node.children.select { |c| c.text? && !c.content.strip.empty? }
      .map(&:content).join
end

def attrs(node)
  node.attributes.transform_values(&:value)
end

$diffs = 0
def report(path, message)
  $diffs += 1
  puts "#{path}: #{message}" if $diffs <= $limit
end

def compare_nodes(expected, actual, path)
  if expected.name != actual.name
    report(path, "expected <#{expected.name}>, got <#{actual.name}>")
    return
  end

  e_attrs = attrs(expected)
  a_attrs = attrs(actual)
  (e_attrs.keys | a_attrs.keys).sort.each do |key|
    next if ENV["IGNORE_IDS"] && key == "id"
    next if e_attrs[key] == a_attrs[key]

    report(path, "attr #{key}: expected #{e_attrs[key].inspect}, got #{a_attrs[key].inspect}")
  end

  e_text = text_children(expected)
  a_text = text_children(actual)
  report(path, "text: expected #{e_text[0, 80].inspect}, got #{a_text[0, 80].inspect}") if e_text != a_text

  e_children = expected.element_children
  a_children = actual.element_children.to_a
  used = {}
  e_children.each_with_index do |e, i|
    j = a_children.each_index.find do |k|
      !used[k] && a_children[k].name == e.name
    end
    child_path = "#{path}/#{e.name}[#{i + 1}]"
    if j
      used[j] = true
      compare_nodes(e, a_children[j], child_path)
    else
      report(child_path, "missing element: #{e.to_xml[0, 120]}")
    end
  end
  a_children.each_with_index do |a, k|
    next if used[k]

    report("#{path}/#{a.name}[#{k + 1}]", "extra element: #{a.to_xml[0, 120]}")
  end
end

compare_nodes(load(expected_path), load(actual_path), "/")
puts "total differences: #{$diffs}"
