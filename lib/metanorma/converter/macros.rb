require_relative "../../utils/html_entities"
require "yaml"
require "csv"
require_relative "macros_inline"
require_relative "macros_terms"
require_relative "macros_form"
require_relative "macros_note"
require_relative "macros_embed"
require_relative "macros_link"
require_relative "macros_nosub"
require_relative "macros_number"
# Diagram and terminology macros come from plugins the consumer
# declares (the distribution names them; a bare library install carries
# none). Each plugin registers its macros through the Asciidoctor
# extension registry when it loads, so requiring the gem is all the
# wiring a consumer needs.
%w(metanorma-plugin-glossarist metanorma-plugin-lutaml
   metanorma-plugin-plantuml).each do |plugin|
  begin
    require plugin
  rescue LoadError
    # absent: the macros it provides are simply not registered
  end
end

module Metanorma
  module Standoc
    class PseudocodeBlockMacro < Asciidoctor::Extensions::BlockProcessor
      use_dsl
      named :pseudocode
      on_context :example, :sourcecode

      def init_indent(line)
        /^(?<prefix>[ \t]*)(?![ \t])(?<suffix>.*)$/ =~ line
        prefix = prefix.gsub("\t", "\u00a0\u00a0\u00a0\u00a0")
          .tr(" ", "\u00a0")
        prefix + suffix
      end

      def supply_br(lines)
        ignore = false
        lines.each_with_index do |l, i|
          /^(--+|====+|\|===|\.\.\.\.+|\*\*\*\*+|\+\+\+\++|````+|____\+)$/
            .match(l) and (ignore = !ignore)
          next if l.empty? || l.match(/ \+$/) || /^\[.*\]$/.match?(l) ||
            ignore || i == lines.size - 1 ||
            (i < lines.size - 1 && lines[i + 1].empty?)

          lines[i] += " +"
        end
        lines
      end

      def process(parent, reader, attrs)
        attrs["role"] = "pseudocode"
        lines = reader.lines.map { |m| init_indent(m) }
        create_block(parent, :example, supply_br(lines),
                     attrs, content_model: :compound)
      end
    end

    class NamedEscapePreprocessor < Asciidoctor::Extensions::Preprocessor
      def process(document, reader)
        c = Metanorma::HtmlEntities.new
        p = Metanorma::Utils::LineStatus.new
        lines = reader.lines.map do |l|
          p.process(l)
          p.pass ? l : convert(l, c)
        end
        log(document, lines)
        ::Asciidoctor::PreprocessorReader.new document, lines
      end

      # Only recognise HTML named entity references, whose name is
      # `[A-Za-z][A-Za-z0-9]*`. The character class must exclude whitespace and
      # `<`, otherwise a stray unspaced `&X` swallows text up to the next `;` on
      # the line -- e.g. the `;` connective separator inside an `and!`/`to!`
      # crossreference range -- corrupting the `<<...>>` and dropping the xref.
      # metanorma/isodoc#839
      def convert(line, esc)
        line.split(/(&[A-Za-z][A-Za-z0-9]*;)/).map do |s|
          /^&[A-Za-z]/.match?(s) ? esc.encode(esc.decode(s), :hexadecimal) : s
        end.join
      end

      # debugging output of results of all preprocessing, including include
      # files concatenation and Lutaml/Liquid processing.
      #
      # Skipped for docfile-less (string/stdin) input: the target would
      # degenerate to a single CWD-relative "./metanorma.asciidoc.log.txt" that
      # the thousands of collection sub-compiles all truncate-rewrite (so it
      # carries no useful diagnostics anyway). And a diagnostic write must never
      # abort the build, so a write failure degrades to a warning rather than
      # propagating out of the preprocessor. metanorma/metanorma-standoc#1209
      def log(doc, text)
        source = doc.attr("docfile") or return
        dirname  = File.dirname(source)
        basename = File.basename(source, ".*")
        fname = File.join(dirname, "#{basename}.asciidoc.log.txt")
        File.open(fname, "w:UTF-8") { |f| f.write(text.join("\n")) }
      rescue SystemCallError => e
        warn "metanorma: could not write preprocessing log #{fname}: #{e.message}"
      end
    end

    class ColumnBreakBlockMacro < Asciidoctor::Extensions::BlockMacroProcessor
      use_dsl
      named :columnbreak

      def process(parent, _reader, _attrs)
        create_pass_block parent, "<columnbreak/>", {}, subs: nil
      end
    end
  end
end
