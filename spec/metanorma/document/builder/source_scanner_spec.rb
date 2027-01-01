# frozen_string_literal: true

require_relative "../../../spec_helper"

# The AsciiDoc source adapter's text scanners run over every source and every
# included file: they must be exact on multibyte UTF-8 and linear in the
# source length (a character-index loop rescans a multibyte string per index,
# which is quadratic: the PDF Reference's included files took minutes).
RSpec.describe "Metanorma::Document::Builder::Source::AsciiDoc scanners" do
  let(:asciidoc) { Metanorma::Document::Builder::Source::AsciiDoc }
  let(:core) { Ceradoc::CoreModel }

  def nodes_of(node, klass, out = [])
    case node
    when Array
      node.each { |child| nodes_of(child, klass, out) }
    when klass
      out << node
    else
      if node.is_a?(Lutaml::Model::Serializable)
        node.class.attributes.each_key do |name|
          value = node.public_send(name)
          if value.is_a?(Array) ||
              value.is_a?(Lutaml::Model::Serializable)
            nodes_of(value, klass, out)
          end
        end
      end
    end
    out
  end

  describe ".protect_footnote_role_spans" do
    it "marks the role brackets inside footnote spans only" do
      out = asciidoc.protect_footnote_role_spans(
        "footnote:[see [role]#text# and [a b]#two#] [outside]#kept#",
      )
      expect(out).to eq(
        "footnote:[see \uE000role\uE001#text# and \uE000a b\uE001#two#] " \
        "[outside]#kept#",
      )
    end

    it "handles nested brackets and an unclosed footnote span" do
      expect(
        asciidoc.protect_footnote_role_spans(
          "footnote:[a [b [c]# d]# e]# tail",
        ),
      ).to eq("footnote:[a [b \uE000c\uE001# d]# e]# tail")
      expect(
        asciidoc.protect_footnote_role_spans("footnote:[open [r]#x# still"),
      ).to eq("footnote:[open \uE000r\uE001#x# still")
    end

    it "protects quoted monospace spans with the quote marker" do
      expect(asciidoc.protect_footnote_role_spans('a "`x" b'))
        .to eq("a \"\uE002x\" b")
      expect(asciidoc.protect_footnote_role_spans("a \\\"`x\" b"))
        .to eq("a \\\"`x\" b")
      expect(asciidoc.protect_footnote_role_spans('a "`x`" b'))
        .to eq('a "`x`" b')
    end

    it "applies both passes together on a multibyte run" do
      expect(
        asciidoc.protect_footnote_role_spans(
          '— "`x" footnote:[[r]#y#] é',
        ),
      ).to eq("— \"\uE002x\" footnote:[\uE000r\uE001#y#] é")
    end

    it "scans a large multibyte source in linear time" do
      text = ("a" * 80_000) + "—" + ('"`x" ' * 8000)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      out = asciidoc.protect_footnote_role_spans(text)
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      expect(elapsed).to be < 5.0
      expect(out).to include("\uE002x\"")
    end
  end

  describe "bare e-mail splitting" do
    it "splits a bare address out of a multibyte paragraph" do
      document = asciidoc.parse("= Example\n\nÉcrivez à a@b.com. Merci — fin.\n")
      links = nodes_of(document, core::LinkElement)
      expect(links.map(&:target)).to include("mailto:a@b.com")
      texts = nodes_of(document, core::TextContent).map { |t| t.text.to_s }
      expect(texts.join).to include(". Merci — fin.")
      expect(texts.join).to include("Écrivez à ")
    end
  end
end
