# frozen_string_literal: true

# Whitespace diff between two structurally identical Metanorma semantic XML
# documents: reports every place where the whitespace-only text nodes
# between child nodes differ.
#
#   bundle exec ruby script/whitespace_diff.rb EXPECTED.xml ACTUAL.xml [LIMIT]

require "nokogiri"

expected_path, actual_path = ARGV[0], ARGV[1]
$limit = (ARGV[2] || 60).to_i

def load(path)
  doc = Nokogiri::XML(File.read(path))
  doc.remove_namespaces!
  doc.root
end

$diffs = 0
def report(path, message)
  $diffs += 1
  puts "#{path}: #{message}" if $diffs <= $limit
end

# The children of an element as text runs and element markers: both
# documents have identical elements and content text, so any difference is
# whitespace.
def gaps(node)
  node.children.filter_map do |c|
    if c.text?
      c.content.strip.empty? ? c.content.inspect : "<text:#{c.content[0, 30].inspect}...>"
    elsif c.element?
      "<#{c.name}>"
    end
  end
end

def compare(e, a, path)
  eg = gaps(e)
  ag = gaps(a)
  report(path, "whitespace: expected #{eg.inspect}, got #{ag.inspect}") if eg != ag
  e.element_children.zip(a.element_children).each_with_index do |(ec, ac), i|
    compare(ec, ac, "#{path}/#{ec.name}[#{i + 1}]")
  end
end

compare(load(expected_path), load(actual_path), "/")
puts "total whitespace differences: #{$diffs}"
