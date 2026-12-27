# frozen_string_literal: true

require "zip"
require "nokogiri"

# Reads what a DOCX shows: its body text, and the header and footer lines of
# each page slot. Tabs show as "|" and a PAGE field as "{PAGE}".
module DocxReader
  def docx_parts(path)
    Zip::File.open(path) do |zip|
      zip.entries.to_h { |e| [e.name, e.get_input_stream(&:read)] }
    end
  end

  def docx_xml(parts, name)
    Nokogiri::XML(parts.fetch(name)).tap(&:remove_namespaces!)
  end

  def docx_body_text(path)
    docx_xml(docx_parts(path), "word/document.xml").xpath("//t").map(&:text)
      .join(" ")
  end

  # { "default header" => [lines], "even footer" => [lines], ... } of the
  # +index+th section
  def docx_furniture(path, index = 0)
    parts = docx_parts(path)
    targets = docx_xml(parts, "word/_rels/document.xml.rels")
      .xpath("//Relationship").to_h { |r| [r["Id"], "word/#{r['Target']}"] }
    section = docx_xml(parts, "word/document.xml").xpath("//sectPr")[index]
    section.xpath("headerReference | footerReference").to_h do |ref|
      name = "#{ref['type']} #{ref.name.delete_suffix('Reference')}"
      [name, docx_lines(docx_xml(parts, targets.fetch(ref["id"])))]
    end
  end

  def docx_lines(part)
    part.xpath("//p").map { |p| docx_line(p) }.reject(&:empty?)
  end

  def docx_line(paragraph)
    paragraph.xpath("./r").map do |run|
      next "|" if run.at_xpath("ptab")

      field = run.at_xpath("instrText")
      next "{#{field.text.strip}}" if field

      run.xpath("t").map(&:text).join
    end.join
  end

  def docx_images(path)
    docx_parts(path).keys.grep(%r{\Aword/media/})
  end
end
