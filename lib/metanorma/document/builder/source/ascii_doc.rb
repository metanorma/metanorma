# frozen_string_literal: true

require_relative "ascii_doc/native_list_fix"
require_relative "../../walkable_attributes"

module Metanorma
  module Document
    class Builder
      class Source
        # The AsciiDoc source adapter: Ceradoc's AsciiDoc parser to the
        # CoreModel, plus the AsciiDoc source rules the CoreModel leaves to
        # the front end — the authored section ids, the display text of
        # bare cross references, the stem notation a document attribute
        # selects and the typographic substitutions on text runs. Source
        # and CoreModel shapes can diverge after include resolution; the
        # pairing-based rules are then skipped rather than rejecting the
        # document.
        class AsciiDoc < Format
          format_names :asciidoc, :adoc, :ascii_doc

          # Captures the raw text of each included file while Ceradoc
          # resolves includes, so source rules Ceradoc's AsciiDoc parser
          # drops — the block attribute list on an image block — can be
          # recovered from the source. It also renders includes the legacy
          # safe-mode Asciidoctor build cannot resolve (missing targets and
          # targets escaping the include trust root) as its
          # "Unresolved directive" paragraph.
          class IncludeTextRecorder
            attr_reader :texts
            attr_reader :protect_markers

            def initialize(base_dir, docfile: nil)
              @root = File.expand_path(base_dir)
              @docfile = docfile && File.expand_path(docfile)
              @resolver = ::Ceradoc::IncludeResolver::Filesystem.new(
                base_dir: @root, allow_unsafe: true,
              )
              @texts = []
              @protect_markers = false
            end

            TITLED_INCLUDE = /^[.][^\n]+\n(?:[ \t]*\n)*include::([^\[]+)\[[^\]]*\]/
            INCLUDE_LINE = /^([ \t]*)(include::([^\[]+)\[[^\]]*\])[ \t]*$/

            def call(target:, base_dir:, options:, context:)
              full = File.expand_path(target, base_dir)
              unless inside_root?(full) && File.file?(full)
                raise ::Ceradoc::IncludeNotFoundError, target
              end

              # The included file's own directory is the source context
              # for preprocessing its text: the pre-parse hook runs on the
              # content this returns, and relative paths inside the file
              # (including in plugin block bodies) resolve against it.
              source_context = ::Metanorma::Document::Builder::Source.document_context
              source_context&.current_dir = File.dirname(full)

              content = ensure_newline(
                @resolver.call(target: target, base_dir: base_dir,
                               options: options, context: context)
              )
              content = AsciiDoc.rewrite_unresolved_includes(
                content, full, @root
              )
              content = inline_titled_includes(content, File.dirname(full))
              content = prepend_pending_anchors(content)
              content = take_trailing_anchors(content)
              @texts << content
              normalized = AsciiDoc.normalize_source_text(content)
              protected_text =
                AsciiDoc.protect_footnote_role_spans(normalized)
              @protect_markers = true if protected_text != normalized
              protected_text
            end

            ANCHOR_ONLY = /\A\[\[[^\[\]]+\]\](?:\[\[[^\[\]]+\]\])*\z/.freeze
            private_constant :ANCHOR_ONLY

            # The source text an include's CoreModel and parse model were
            # parsed from when a pre-parse preprocessor expanded it; nil
            # for a plain include, whose own text is parsed
            # ({IncludeParseResolver} tracks the expanded texts).
            def source_text(_included)
              nil
            end

            # A trailing block anchor at the end of an included file
            # attaches to the first block of the next included file, as it
            # does when AsciiDoc includes the files into one document.
            def take_trailing_anchors(content)
              lines = content.to_s.lines
              index = lines.length - 1
              index -= 1 while index >= 0 && lines[index].strip.empty?
              return content if index.negative? ||
                !ANCHOR_ONLY.match?(lines[index].strip)

              (@pending_anchors ||= []) << lines.delete_at(index)
              lines.join
            end

            def prepend_pending_anchors(content)
              pending = @pending_anchors
              return content if pending.nil? || pending.empty?

              @pending_anchors = []
              "#{pending.join}#{content}"
            end

            def ensure_newline(content)
              text = content.to_s
              text.empty? || text.end_with?("\n") ? text : "#{text}\n"
            end

            def inside_root?(path)
              full = File.expand_path(path)
              prefix = @root.end_with?(File::SEPARATOR) ? @root : "#{@root}#{File::SEPARATOR}"
              full == @root || full.start_with?(prefix)
            end

            # The Ceradoc AsciiDoc parser folds a block title immediately
            # followed by an include directive into a titled paragraph
            # holding the directive as text. Inline the included body here
            # so the title attaches to the first block the include supplies,
            # as the legacy front end resolves it.
            def inline_titled_includes(content, base_dir)
              content.gsub(TITLED_INCLUDE) do
                directive = Regexp.last_match(0)
                target = Regexp.last_match(1).strip
                included = ensure_newline(
                  @resolver.call(target: target, base_dir: base_dir,
                                 options: nil, context: {})
                )
                @texts << included
                prefix = directive[/\A.*?\n/].to_s
                "#{prefix}\n#{included}"
              end
            end
          end

          # The AsciiDoc admonition types a block attribute list names.
          NOTE_TYPES = %w(NOTE TIP WARNING CAUTION IMPORTANT).freeze

          # A block attribute list on a nested structured-text directive
          # (`yaml2text`, `json2text`, `data2text`) left behind by a
          # preprocessor. Ceradoc parses an empty `--` open block and stops
          # at it, dropping the content that follows, so the source
          # normalizer removes these empty directive blocks after the
          # plugin before_parse hooks have run.
          EMPTY_DIRECTIVE_ATTRLIST =
            /\A\s*\[(?:yaml2text|json2text|data2text)\b/m.freeze

          # The typographic substitutions AsciiDoc applies to text runs.
          autoload :Replacements, "#{__dir__}/ascii_doc/replacements"
          # The Metanorma `span:role[text]` inline macro expansion.
          autoload :Spans, "#{__dir__}/ascii_doc/spans"
          # Constrained underscore emphasis the CoreModel leaves literal.
          autoload :Italics, "#{__dir__}/ascii_doc/italics"
          # Constrained asterisk emphasis the CoreModel leaves literal.
          autoload :Bold, "#{__dir__}/ascii_doc/bold"
          autoload :EmphasisSpans, "#{__dir__}/ascii_doc/emphasis_spans"
          # Bare URLs the CoreModel leaves as literal text runs.
          autoload :BareLinks, "#{__dir__}/ascii_doc/bare_links"
          # The `identifier:[...]` inline macro.
          autoload :IdentifierMacros, "#{__dir__}/ascii_doc/identifier_macros"
          # The Metanorma `{{term}}` concept inline macro.
          autoload :TermMacros, "#{__dir__}/ascii_doc/term_macros"
          # Role-quoted inline spans the CoreModel leaves as literal text.
          autoload :RoleSpans, "#{__dir__}/ascii_doc/role_spans"
          # Inline code spans the CoreModel leaves as literal backticks.
          autoload :CodeSpans, "#{__dir__}/ascii_doc/code_spans"
          # The bibliography entry lists the CoreModel leaves as text.
          autoload :Bibliographies, "#{__dir__}/ascii_doc/bibliographies"
          # The table header cells and header rows the CoreModel drops.
          autoload :Tables, "#{__dir__}/ascii_doc/tables"
          # The list item anchors the CoreModel leaves as literal text.
          autoload :ListItems, "#{__dir__}/ascii_doc/list_items"
          # The index macros Ceradoc drops from definition items.
          autoload :DefinitionLists, "#{__dir__}/ascii_doc/definition_lists"
          # The extra anchors on a multi-anchor source line.
          autoload :AnchorRuns, "#{__dir__}/ascii_doc/anchor_runs"
          # The legacy quote move around index elements.
          autoload :QuoteIndexes, "#{__dir__}/ascii_doc/quote_indexes"
          # The named footnote reuse `footnote:name[]`.
          autoload :Footnotes, "#{__dir__}/ascii_doc/footnotes"
          # Bare autolink trailing punctuation.
          autoload :Autolinks, "#{__dir__}/ascii_doc/autolinks"
          # Pairs AsciiDoc parse-model nodes with CoreModel nodes.
          autoload :Pairing, "#{__dir__}/ascii_doc/pairing"
          # The table row/cell style macros.
          autoload :TableStyles, "#{__dir__}/ascii_doc/table_styles"
          # Bare and explicit link macros.
          autoload :Links, "#{__dir__}/ascii_doc/links"
          # Resilient include resolution for the paired AsciiDoc parse model.
          autoload :ParsedIncludes, "#{__dir__}/ascii_doc/parsed_includes"
          # The include resolver that parses an included file to both
          # layers for the paired parse caches.
          autoload :IncludeParseResolver,
                   "#{__dir__}/ascii_doc/include_parse_resolver"

          # The legacy Asciidoctor build compiles in safe mode rooted at
          # the document base directory: an include that is missed or
          # resolves outside that root is emitted as an "Unresolved
          # directive" paragraph instead of being read.
          class << self
            # An AsciiDoc literal/listing/pass/comment delimiter: four or
            # more of the delimiter character (a listing block opens with
            # `----` and may open with `------`).
            LITERAL_FENCE = /\A(?:-{4,}|\.{4,}|\+{4,}|\/{4,})\z/.freeze
            private_constant :LITERAL_FENCE

            def rewrite_unresolved_includes(content, source_path, root)
              source_dir = File.dirname(File.expand_path(source_path))
              relative = relative_source_path(source_path, root)
              fence = nil
              content.each_line.map do |line|
                stripped = line.strip
                if fence
                  fence = nil if stripped == fence
                  next line
                end
                if LITERAL_FENCE.match?(stripped)
                  fence = stripped
                  next line
                end

                match = IncludeTextRecorder::INCLUDE_LINE.match(line.chomp)
                next line unless match

                target = match[3].strip
                full = File.expand_path(target, source_dir)
                next line if File.file?(full) && inside_root?(full, root)

                "#{match[1]}Unresolved directive in #{relative}\u2009—\u2009" \
                  "#{match[2].strip}\n"
              end.join
            end

            def relative_source_path(path, root)
              full = File.expand_path(path)
              base = File.expand_path(root)
              prefix = base.end_with?(File::SEPARATOR) ? base : "#{base}#{File::SEPARATOR}"
              full.start_with?(prefix) ? full.delete_prefix(prefix) : full
            end

            def inside_root?(path, root)
              full = File.expand_path(path)
              base = File.expand_path(root)
              prefix = base.end_with?(File::SEPARATOR) ? base : "#{base}#{File::SEPARATOR}"
              full == base || full.start_with?(prefix)
            end

            # The include trust root. base_dir is normally the document's
            # own directory, from which a document reaches project-shared
            # includes (../../templates/...) that are still inside its
            # project checkout. When base_dir lies inside a project root,
            # that root is trusted so those includes read; anything outside
            # the project root stays unresolved. An explicit base_dir wider
            # than the document's project root (a collection directory
            # spanning member projects) remains the trust root.
            def include_trust_root(base_dir, source_path)
              root = File.expand_path(base_dir)
              project = project_root_for(File.dirname(File.expand_path(source_path)))
              project && inside_root?(root, project) ? project : root
            end

            # The nearest ancestor of +dir+ holding a .git marker (the
            # checkout root of a worktree or repository), or nil.
            def project_root_for(dir)
              current = File.expand_path(dir)
              loop do
                return current if File.exist?(File.join(current, ".git"))

                parent = File.dirname(current)
                return nil if parent == current

                current = parent
              end
            end
            private :include_trust_root, :project_root_for

            # A wrapped paragraph line that starts with `= ` (e.g. an inline
            # expression continued at the start of the next line) is not a
            # section heading: AsciiDoc requires a blank line before a
            # heading, but Ceradoc's native parser treats it as a level-1
            # heading and truncates the rest of the document. Indent the
            # continuation line so it stays plain paragraph text.
            # Remove empty `--` open blocks left by nested structured-text
            # directives after preprocessing. The Ceradoc parser treats an
            # empty open block as an unterminated block and drops every
            # following section; an empty block carries no document content,
            # so deleting it lets the preprocessor-rendered sections parse.
            def strip_empty_directive_open_blocks(text)
              source = text.to_s
              lines = source.lines
              return source unless
                lines.any? { |line| EMPTY_DIRECTIVE_ATTRLIST.match?(line) }

              out = []
              index = 0
              while index < lines.length
                if EMPTY_DIRECTIVE_ATTRLIST.match?(lines[index]) &&
                    lines[index + 1]&.strip == "--"
                  cursor = index + 2
                  cursor += 1 while cursor < lines.length &&
                    lines[cursor].strip.empty?
                  if cursor < lines.length && lines[cursor].strip == "--"
                    index = cursor + 1
                    next
                  end
                end
                out << lines[index]
                index += 1
              end
              out.join
            end

            # Ceradoc's parser reads a `[%landscape]` / `[%portrait]`
            # block attribute line before `<<<` as an attribute list that
            # corrupts the enclosing table and drops the rest of the
            # document. Leaving the role text as a plain paragraph
            # (`%landscape]`) keeps the page break recoverable:
            # recover_page_break_roles reads it as the break's orientation.
            def strip_page_break_role_brackets(lines)
              lines.each_with_index.map do |line, index|
                next line unless line.strip.match?(/\A\[%[A-Za-z0-9_%.-]+\]\z/)

                following = lines[(index + 1)..].find { |l| !l.strip.empty? }
                next line unless following&.strip&.start_with?("<<<")

                line.sub(/\A([ \t]*)\[/, '\1').sub(/\](\s*\r?\n?\z)/, '\1')
              end
            end

            def normalize_source_text(text)
              lines = reattach_standalone_anchors(
                join_block_footnotes(text.to_s),
              ).lines
              lines = strip_page_break_role_brackets(lines)
              lines = normalize_stacked_table_headers(lines)
              out = []
              fence = nil
              table = nil
              in_list = false
              lines.each do |line|
                stripped = line.strip
                if fence
                  if stripped == fence
                    fence = nil
                  elsif verbatim_fence?(fence) &&
                      LISTING_DELIMITER_LINE.match?(stripped)
                    line = protect_listing_delimiter(line)
                  end
                  out << line
                  next
                end
                if LITERAL_FENCE.match?(stripped)
                  fence = stripped
                  out << line
                  next
                end
                if table
                  table = nil if stripped.match?(/\A#{Regexp.escape(table)}={3,}\z/)
                elsif (match = /\A([|!,:])={3,}\z/.match(stripped))
                  table = match[1]
                end
                if stripped.empty?
                  line = line[/\r?\n\z/].to_s
                  out << line
                  in_list = false
                  next
                end
                # A standalone bracketed ellipsis `[…]` would be read as a
                # block attribute list; escape its bracket so it stays a
                # paragraph.
                if stripped == "[…]"
                  line = line.sub("[", "\\[")
                end
                # AsciiDoc ignores trailing whitespace on a block delimiter
                # line (`====== ` closes an example block); the parser does
                # not, so strip it from delimiter lines outside verbatim
                # fences.
                trimmed = line.sub(/[ \t]+(\r?\n)?\z/, '\1')
                if trimmed != line &&
                    trimmed.chomp.match?(/\A(?:\|={3,}|([-=.*+_\/])\1{3,})\z/)
                  line = trimmed
                end
                previous = out.last.to_s.strip
                # AsciiDoc comment lines carry no document content; the
                # parser keeps a comment inside a block as text (e.g. Z.100
                # `//*Integrity constraints:*`), and a comment line between
                # an element anchor and what follows makes Ceradoc's native
                # parser drop the rest of the document, so drop them here.
                next if line.lstrip.start_with?("//")
                # AsciiDoc ends a paragraph at a block attribute list line
                # even without a blank line between them (e.g. `&nbsp;`
                # followed by `[align=center]`); the CoreModel parser would
                # otherwise fold the attribute into the paragraph text.
                if table.nil? && block_attribute_line?(line) &&
                    paragraph_line?(out.last)
                  out << "\n"
                end
                if line.lstrip.start_with?("[")
                  line = line.sub(/,([ \t]*\][ \t]*\r?\n?)\z/, '\1')
                  line = normalize_block_attribute_styles(line)
                end
                line = protect_stem_escaped_brackets(line)
                # AsciiDoc's quoted monospace `"` + backtick span + `"`
                # leaves the quotes literal around a monospace span in
                # Asciidoctor; Ceradoc's parser reads it as a smart quote
                # span and drops the monospace markup. Escape the quotes so
                # the native parser produces the literal quotes and the
                # monospace span the legacy renderer sees.
                line = line.gsub(/"\x60([^\x60\n]+)\x60"/) do
                  body = Regexp.last_match(1)
                  '\"' + "`" + body + "`" + '\"'
                end
                # A definition-list line whose definition is a lone `+`
                # (`Structure:: +`: a hard line break): Ceradoc's parser
                # reads the `+` as a block continuation and folds the next
                # definition term into this item. Escape it so the `+` is
                # the definition text, as Asciidoctor reads it.
                line = line.sub(/\A([^\s:][^:]*::[ \t]*)\+([ \t]*\r?\n?)\z/) do
                  "#{Regexp.last_match(1)}\\+#{Regexp.last_match(2)}"
                end
                folded = false
                if line.match?(/\A=+[ \t]+\S/) && !previous.empty? &&
                    !previous.start_with?("[", ":", "//", "|") &&
                    !previous.match?(/\A[-=.*+_]{4,}\z/) &&
                    !previous.match?(/\A=+[ \t]+\S/)
                  out << " #{line}"
                elsif list_continuation_line?(line) &&
                    !in_list && !block_macro_line?(out.last) &&
                    paragraph_line?(out.last)
                  # A line starting with a list marker inside a wrapped
                  # paragraph is a continuation line (AsciiDoc requires a
                  # blank line before a list); indenting keeps it in the
                  # paragraph instead of Ceradoc opening a list block. An
                  # open list item (a list marker and its wrapped lines), or
                  # a block macro line such as `image::`, is not a wrapped
                  # paragraph: a new list marker there starts the next item.
                  out << " #{line}"
                  folded = true
                else
                  out << line
                end
                next if folded

                if list_continuation_line?(line)
                  in_list = true
                elsif line.match?(/\A=+[ \t]+\S/)
                  in_list = false
                end
              end
              out.join
            end

            BLOCK_ATTRIBUTE_LINE = /\A\[[A-Za-z][^\[\]]*\]\z/.freeze
            private_constant :BLOCK_ATTRIBUTE_LINE

            LIST_CONTINUATION_LINE =
              /\A(?:[-*+][ \t]|\.+[ \t]|\d+[.)][ \t])/.freeze
            private_constant :LIST_CONTINUATION_LINE

            def list_continuation_line?(line)
              LIST_CONTINUATION_LINE.match?(line.to_s)
            end

            def block_attribute_line?(line)
              BLOCK_ATTRIBUTE_LINE.match?(line.to_s.strip)
            end

            def paragraph_line?(line)
              text = line.to_s.strip
              return false if text.empty?
              return false if text.match?(/\A[\[|:\/=<.]/) ||
                text.start_with?("-", "+")
              return false if text.match?(/\A(?:[-*+]\s|\d+[.)]\s|[a-zA-Z][.)]\s)/)
              return false if text.end_with?(" +")

              true
            end

            BLOCK_MACRO_LINE =
              /\A[A-Za-z][\w-]*::(?:[^\s]|\z)/.freeze
            private_constant :BLOCK_MACRO_LINE

            # A block macro line (`image::path[]`, `include::file[]`) is a
            # block of its own, not a wrapped paragraph line.
            def block_macro_line?(line)
              BLOCK_MACRO_LINE.match?(line.to_s.lstrip)
            end

            TABLE_DELIMITER_LINE = /\A\|={3,}[ \t]*\r?\n?\z/.freeze
            TABLE_HEADER_ANCHOR =
              /\A\[\[[^\[\]]+\]\](?:\[\[[^\[\]]+\]\])*\z/.freeze
            TABLE_HEADER_ATTRIBUTE = /\A\[[^\[\]]*\]\z/.freeze
            TABLE_HEADER_COLS = /\A\[[^\[\]]*\bcols\s*=/.freeze
            TABLE_HEADER_TITLE = /\A\.[^.\s]/.freeze
            private_constant :TABLE_DELIMITER_LINE, :TABLE_HEADER_ANCHOR,
                             :TABLE_HEADER_ATTRIBUTE, :TABLE_HEADER_COLS,
                             :TABLE_HEADER_TITLE

            # A table block header carrying two `[cols]` attribute lists (with
            # a title line between them) is read as paragraphs by the AsciiDoc
            # front end: the anchor becomes `[id]]` text and the title line
            # becomes part of a paragraph. Keep the last `cols` list (the one
            # the legacy front end applies) ahead of the title so the header
            # stays one block header.
            def normalize_stacked_table_headers(lines)
              return lines unless lines.any? do |line|
                TABLE_DELIMITER_LINE.match?(line)
              end

              out = []
              fence = nil
              lines.each do |line|
                stripped = line.strip
                if fence
                  fence = nil if stripped == fence
                  out << line
                  next
                end
                if %w[---- .... ++++ ////].include?(stripped)
                  fence = stripped
                  out << line
                  next
                end
                if TABLE_DELIMITER_LINE.match?(line)
                  start = out.length
                  start -= 1 while start.positive? &&
                    table_header_metadata_line?(out[start - 1].strip)
                  header = out[start..] || []
                  out[start..] = normalize_table_header_metadata(header)
                end
                out << line
              end
              out
            end

            def table_header_metadata_line?(text)
              TABLE_HEADER_ANCHOR.match?(text) ||
                TABLE_HEADER_ATTRIBUTE.match?(text) ||
                TABLE_HEADER_TITLE.match?(text)
            end

            def normalize_table_header_metadata(header)
              cols = header.select do |line|
                TABLE_HEADER_COLS.match?(line.strip)
              end
              return header if cols.size < 2

              anchors = []
              titles = []
              others = []
              header.each do |line|
                text = line.strip
                if TABLE_HEADER_ANCHOR.match?(text)
                  anchors << line
                elsif TABLE_HEADER_TITLE.match?(text)
                  titles << line
                elsif !TABLE_HEADER_COLS.match?(text)
                  others << line
                end
              end
              anchors + others + [cols.last] + titles
            end

            # An inline stem macro carrying an escaped closing bracket
            # (`stem:[... \] ...]`): the AsciiDoc front end reads the escaped
            # bracket as the end of the macro and drops the rest into text.
            # Stand the bracket in with a marker until the macro's real end.
            STEM_BRACKET_MARKER = "\uE010"
            private_constant :STEM_BRACKET_MARKER

            def protect_stem_escaped_brackets(line)
              return line unless line.include?("stem:[") && line.include?("\\]")

              result = +""
              index = 0
              while (start = line.index("stem:[", index))
                result << line[index...start]
                cursor = start + "stem:[".length
                closing = nil
                while cursor < line.length
                  if line[cursor] == "\\" && line[cursor + 1] == "]"
                    cursor += 2
                  elsif line[cursor] == "]"
                    closing = cursor
                    break
                  else
                    cursor += 1
                  end
                end
                unless closing
                  result << line[start..]
                  return result
                end
                content = line[(start + "stem:[".length)...closing]
                result << "stem:[" <<
                  content.gsub("\\]", STEM_BRACKET_MARKER) << "]"
                index = closing + 1
              end
              result << line[index..].to_s
              result
            end

            def restore_stem_bracket_markers(core)
              collect_nodes(core, [::Ceradoc::CoreModel::StemElement,
                                   ::Ceradoc::CoreModel::TextContent]).each do |node|
                if node.is_a?(::Ceradoc::CoreModel::StemElement)
                  next unless node.content.to_s.include?(STEM_BRACKET_MARKER)

                  node.content = node.content.to_s.gsub(STEM_BRACKET_MARKER, "]")
                else
                  next unless node.text.to_s.include?(STEM_BRACKET_MARKER)

                  node.text = node.text.to_s.gsub(STEM_BRACKET_MARKER, "]")
                end
              end
            end

            # The Ceradoc native parser closes a listing/literal block on any
            # line of four or more delimiter characters, whatever the opening
            # fence length (an AsciiDoc listing whose source carries a
            # separator line like `----------` — the geometric_model_schema
            # remark in ISO 10303-42 — ends at that line instead of the
            # closing fence, dropping the rest of the listing). Protect such
            # inner delimiter lines with a plain-text marker while parsing
            # and restore the original characters in the parsed verbatim
            # blocks.
            LISTING_DELIMITER_LINE = /\A([-.*+_\/=])\1{3,}\z/.freeze
            LISTING_DELIMITER_MARKER = "MXGLISTINGDELIMITER"
            LISTING_DELIMITER_PATTERN =
              /MXGLISTINGDELIMITER(\d+)N(\d+)END/.freeze
            private_constant :LISTING_DELIMITER_LINE, :LISTING_DELIMITER_MARKER,
                             :LISTING_DELIMITER_PATTERN

            def verbatim_fence?(fence)
              fence.start_with?("-", ".")
            end

            def protect_listing_delimiter(line)
              newline = line[/\r?\n\z/].to_s
              indent = line[/\A[ \t]*/].to_s
              stripped = line.strip
              "#{indent}#{LISTING_DELIMITER_MARKER}#{stripped[0].ord}N" \
                "#{stripped.length}END#{newline}"
            end

            def restore_listing_delimiter_markers(core)
              collect_nodes(core, [::Ceradoc::CoreModel::SourceBlock,
                                   ::Ceradoc::CoreModel::ListingBlock,
                                   ::Ceradoc::CoreModel::LiteralBlock])
                .each do |block|
                content = block.content
                next unless content.is_a?(String) &&
                  content.include?(LISTING_DELIMITER_MARKER)

                block.content = content.gsub(LISTING_DELIMITER_PATTERN) do
                  Regexp.last_match(1).to_i.chr(Encoding::UTF_8) *
                    Regexp.last_match(2).to_i
                end
              end
            end

            ANCHOR_ONLY_LINE =
              /\A\[\[[^\[\]]+\]\](?:\[\[[^\[\]]+\]\])*\z/.freeze
            private_constant :ANCHOR_ONLY_LINE

            # A standalone block anchor separated from its block by blank
            # lines attaches to the next block in AsciiDoc (and is dropped at
            # the end of the file); Ceradoc reads it as a literal `[id]]`
            # paragraph. Attach the anchor to the next non-blank line.
            def reattach_standalone_anchors(text)
              out = []
              pending = []
              fence = nil
              text.to_s.each_line do |line|
                stripped = line.strip
                if fence
                  fence = nil if stripped == fence
                  out.concat(pending)
                  pending = []
                  out << line
                  next
                end
                if %w[---- .... ++++ ////].include?(stripped)
                  fence = stripped
                  out.concat(pending)
                  pending = []
                  out << line
                  next
                end
                if ANCHOR_ONLY_LINE.match?(stripped)
                  pending << line
                elsif stripped.empty?
                  out << line if pending.empty?
                else
                  out.concat(pending)
                  pending = []
                  out << line
                end
              end
              out.join
            end

            # A footnote macro wrapping a block marker line (a list item, a
            # block attribute, a delimiter): AsciiDoc reads the whole macro as
            # one inline run, while Ceradoc's parser ends the paragraph at the
            # block. Join the wrapped lines back into the footnote line.
            BLOCK_FOOTNOTE_LINE = /\A\s*(?:[*.-]+\s+|\[[^\]]*\]|={4,}|-{3,}|
              \.{4,}|_{4,}|\+{4,}|\/{4,}|\|===)/x.freeze

            def join_block_footnotes(text)
              lines = text.to_s.lines
              out = []
              index = 0
              while index < lines.size
                line = lines[index]
                opener = line.match(/footnote:[A-Za-z0-9_-]*\[/)
                if opener
                  joined, cursor =
                    block_footnote_span(lines, index, opener.end(0))
                  if joined
                    out << joined
                    index = cursor
                    next
                  end
                end
                out << line
                index += 1
              end
              out.join
            end

            def block_footnote_span(lines, index, after)
              rest = lines[index][after..].to_s
              balance = 1 + rest.count("[") - rest.count("]")
              return [nil, nil] unless balance.positive?

              span = [lines[index]]
              cursor = index + 1
              blocky = false
              while cursor < lines.size && balance.positive?
                nxt = lines[cursor]
                blocky ||= nxt.match?(BLOCK_FOOTNOTE_LINE)
                balance += nxt.count("[") - nxt.count("]")
                span << nxt
                cursor += 1
              end
              return [nil, nil] unless balance.zero? && blocky

              joined = ([span.first.chomp] + span[1..].map do |line|
                stripped = line.strip
                stripped = escape_footnote_block_marker(stripped)
                stripped
              end).join(" ")
              ["#{joined}\n", cursor]
            end

            # The block markers a wrapped footnote line carries are literal
            # text inside the footnote: escape them so the joined line does
            # not read them as the markup they start outside a footnote.
            def escape_footnote_block_marker(line)
              line.sub(/\A([*.-]+\s|\[[^\]]*\]|={4,}|-{3,}|\.{4,}|_{4,}|
                         \+{4,}|\/{4,}|\|===)/x) do
                "\\#{Regexp.last_match(1)}"
              end
            end

            # A `%`-style shorthand after named attributes
            # (`[cols="2",options="header",%unnumbered]`) makes the parser
            # lose the whole attribute list. AsciiDoc ignores such a
            # trailing positional entry, so drop it and keep the named
            # attributes; a leading style entry stays.
            def normalize_block_attribute_styles(line)
              match = /\A([ \t]*)\[(.*)\]([ \t]*\r?\n?)\z/m.match(line)
              return line unless match

              indent, body, tail = match[1], match[2], match[3]
              tokens = split_attribute_tokens(body)
              styles = tokens.select { |token| token.strip.start_with?("%") }
              return line if styles.empty?
              return line if tokens.index(styles.first).zero?

              rest = tokens.reject { |token| token.strip.start_with?("%") }
              return line if rest.empty?

              "#{indent}[#{rest.join(",")}]#{tail}"
            end

            FOOTNOTE_ROLE_OPEN = "\uE000"
            FOOTNOTE_ROLE_CLOSE = "\uE001"
            FOOTNOTE_QUOTE = "\uE002"
            BACKTICK_BYTE = "`".ord
            BACKSLASH_BYTE = "\\".ord
            OPEN_BRACKET_BYTE = "[".ord
            CLOSE_BRACKET_BYTE = "]".ord
            FOOTNOTE_INNER_OPEN = "\uE003"
            FOOTNOTE_INNER_CLOSE = "\uE004"
            FOOTNOTE_ESCAPE = "\uE005"
            FOOTNOTE_MARKERS = [
              FOOTNOTE_ROLE_OPEN, FOOTNOTE_ROLE_CLOSE, FOOTNOTE_QUOTE,
              FOOTNOTE_INNER_OPEN, FOOTNOTE_INNER_CLOSE, FOOTNOTE_ESCAPE
            ].freeze
            FOOTNOTE_MARKER_MAP = {
              FOOTNOTE_ROLE_OPEN => "[",
              FOOTNOTE_ROLE_CLOSE => "]",
              FOOTNOTE_QUOTE => "`",
              FOOTNOTE_INNER_OPEN => "[",
              FOOTNOTE_INNER_CLOSE => "]",
              FOOTNOTE_ESCAPE => "",
            }.freeze
            private_constant :FOOTNOTE_ROLE_OPEN, :FOOTNOTE_ROLE_CLOSE,
                             :FOOTNOTE_QUOTE, :BACKTICK_BYTE,
                             :BACKSLASH_BYTE, :OPEN_BRACKET_BYTE,
                             :CLOSE_BRACKET_BYTE, :FOOTNOTE_INNER_OPEN,
                             :FOOTNOTE_INNER_CLOSE, :FOOTNOTE_ESCAPE,
                             :FOOTNOTE_MARKERS, :FOOTNOTE_MARKER_MAP
            ROLE_OPEN_AT = /\G\[[A-Za-z0-9_. -]+\]#/.freeze
            private_constant :ROLE_OPEN_AT

            # Both protect passes scan source bytes, never character offsets:
            # Ruby's String#[]/#length on a multibyte string rescan from the
            # start per index, so a character loop over a UTF-8 section is
            # quadratic. The PDF Reference's 13 multibyte sections cost ~30
            # CPU seconds across the two include-resolution passes (and ~20
            # minutes when the whole resolved document is one source string,
            # as a serialized-source compile hands it). Every token these
            # passes match is ASCII, and UTF-8 continuation bytes are never
            # ASCII, so byte scanning is exact.
            def protect_footnote_role_spans(text)
              mutated = rewrite_footnote_roles(text.to_s)
              protect_quote_backticks(mutated)
            end

            # Restore the protection markers in a source text: a
            # pre-parse hook runs on the protected included text, so an
            # expanded include's source carries the markers until restored
            # to the bytes the source spelled.
            def restore_source_markers(text)
              restore_model_marker_string(text.to_s)
            end

            def rewrite_footnote_roles(source)
              bytes = source.b
              replacements = []
              offset = 0
              while (start = bytes.index("footnote:[", offset))
                content_start = start + "footnote:[".bytesize
                index = content_start
                depth = 1
                closed = false
                has_escape = false
                role_offsets = []
                while index < bytes.bytesize && depth.positive?
                  if (role = ROLE_OPEN_AT.match(bytes, index))
                    span = role[0]
                    replacements << [index, FOOTNOTE_ROLE_OPEN]
                    replacements << [index + span.bytesize - 2,
                                    FOOTNOTE_ROLE_CLOSE]
                    role_offsets << index
                    role_offsets << index + span.bytesize - 2
                    index += span.bytesize
                    next
                  end
                  byte = bytes.getbyte(index)
                  next_byte = bytes.getbyte(index + 1)
                  if byte == BACKSLASH_BYTE &&
                      (next_byte == OPEN_BRACKET_BYTE ||
                       next_byte == CLOSE_BRACKET_BYTE)
                    has_escape = true
                    depth -= 1 if next_byte == CLOSE_BRACKET_BYTE &&
                      depth > 1
                    index += 2
                    next
                  elsif byte == BACKSLASH_BYTE && next_byte == BACKSLASH_BYTE
                    index += 2
                    next
                  end
                  if byte == OPEN_BRACKET_BYTE
                    depth += 1
                  elsif byte == CLOSE_BRACKET_BYTE
                    depth -= 1
                    closed = true if depth.zero?
                  end
                  index += 1
                end
                if has_escape && closed
                  protect_footnote_brackets(bytes, content_start,
                                            index - 1, role_offsets,
                                            replacements)
                end
                offset = closed ? index : bytes.bytesize
              end
              return source.dup if replacements.empty?

              replacements.sort_by! { |byte_offset, _| byte_offset }
              replace_bytes(source, replacements)
            end

            # Ceradoc closes a footnote at an escaped `]` and drops the
            # rest of the body; shield the inner brackets from the parser
            # and restore them afterwards.
            def protect_footnote_brackets(bytes, from, to, role_offsets,
                                          replacements)
              skipped = {}
              Array(role_offsets).each { |offset| skipped[offset] = true }
              index = from
              while index < to
                if skipped[index]
                  index += 1
                  next
                end
                byte = bytes.getbyte(index)
                next_byte = bytes.getbyte(index + 1)
                if byte == BACKSLASH_BYTE && index + 1 < to &&
                    (next_byte == OPEN_BRACKET_BYTE ||
                     next_byte == CLOSE_BRACKET_BYTE) &&
                    !skipped[index + 1]
                  replacements << [index, FOOTNOTE_ESCAPE]
                  replacements << [index + 1,
                                   next_byte == OPEN_BRACKET_BYTE ?
                                     FOOTNOTE_INNER_OPEN :
                                     FOOTNOTE_INNER_CLOSE]
                  index += 2
                elsif byte == OPEN_BRACKET_BYTE
                  replacements << [index, FOOTNOTE_INNER_OPEN]
                  index += 1
                elsif byte == CLOSE_BRACKET_BYTE
                  replacements << [index, FOOTNOTE_INNER_CLOSE]
                  index += 1
                else
                  index += 1
                end
              end
            end

            def protect_quote_backticks(text)
              source = text.to_s
              replacements = []
              scan = 0
              while (quote = source.byteindex('"', scan))
                scan = quote + 1
                next unless source.getbyte(quote + 1) == BACKTICK_BYTE
                next unless quote.zero? ||
                  source.getbyte(quote - 1) != BACKSLASH_BYTE

                closing = source.byteindex('"', quote + 2)
                next unless closing
                next if source.getbyte(closing - 1) == BACKTICK_BYTE

                replacements << [quote + 1, FOOTNOTE_QUOTE]
              end
              return source.dup if replacements.empty?

              replace_bytes(source, replacements)
            end

            # Replace one ASCII byte at each sorted byte offset with its
            # marker, in one pass over the source bytes.
            def replace_bytes(source, replacements)
              out = String.new(
                capacity: source.bytesize + (replacements.length * 2),
                encoding: source.encoding,
              )
              cursor = 0
              replacements.each do |byte_offset, replacement|
                out << source.byteslice(cursor, byte_offset - cursor)
                out << replacement
                cursor = byte_offset + 1
              end
              out << source.byteslice(cursor, source.bytesize - cursor)
              out
            end

            def parse(source, format: nil, base_dir: nil,
                      resolve_includes: false, docfile: nil,
                      literal_note_recovery: true)
              text = source.to_s
              text = "#{text}\n" unless text.empty? || text.end_with?("\n")
              if resolve_includes && base_dir
                root = File.expand_path(base_dir)
                source_path = docfile ? File.expand_path(docfile) :
                  File.join(root, "document.adoc")
                # The document's own directory anchors its relative
                # includes; the include trust root is its project root when
                # base_dir sits inside one, else base_dir itself (the
                # compile's include jail).
                source_dir = File.dirname(source_path)
                jail = include_trust_root(root, source_path)
                text = rewrite_unresolved_includes(text, source_path, jail)
              end
              parse_text = normalize_source_text(text)
              protected_text = protect_footnote_role_spans(parse_text)
              protect_markers = protected_text != parse_text
              parsed, core = parse_layers(parse_text, protected_text,
                                          protect_markers)
              texts = [text]
              if resolve_includes && base_dir
                if include_parse_cache?
                  parse_cache = {}
                  model_cache = {}
                  recorder = IncludeParseResolver.new(
                    IncludeTextRecorder.new(jail, docfile: docfile),
                    parse_cache: parse_cache, model_cache: model_cache,
                  )
                  core = resolve(core, source_dir,
                                 resolver: recorder,
                                 parse_cache: parse_cache)
                  if parsed
                    parsed = resolve_parsed(parsed, source_dir, root: jail,
                                            model_cache: model_cache)
                  end
                else
                  parsed = resolve_parsed(parsed, source_dir, root: jail) if parsed
                  recorder = IncludeTextRecorder.new(jail, docfile: docfile)
                  core = resolve(core, source_dir, resolver: recorder)
                end
                reflow_section_levels(core)
                texts.concat(recorder.texts)
                protect_markers ||= recorder.protect_markers
              end
              recover_header_attributes(core, texts.first)
              source_texts = [parse_text] + texts.drop(1).map do |included|
                recorder&.source_text(included) ||
                  normalize_source_text(included)
              end
              normalize(parsed, core, texts,
                        source_texts: source_texts,
                        literal_note_recovery: literal_note_recovery,
                        restore_markers: protect_markers)
              AnchorRuns.apply(core, texts)
              AnchorRuns.restore_leading_inline_anchors(core, texts)
              apply_image_block_attributes(core, image_block_attributes(texts))
              apply_image_macro_attributes(core, texts)
              check_frontmatter(parsed, core) if parsed
              core
            end

            # A single inline run (table cell text or a document title
            # with no block structure): the CoreModel parse plus the
            # normalization passes, without the paired AsciiDoc parse
            # model the block attribute recovery passes need.
            def parse_inline(source)
              text = source.to_s
              text = "#{text}\n" unless text.empty? || text.end_with?("\n")
              multiline = text.include?("\n") && text.chomp.include?("\n")
              parse_text = normalize_source_text(text)
              features = inline_markup_features([parse_text])
              protected_text = protect_footnote_role_spans(parse_text)
              protect_markers = protected_text != parse_text
              core = ::Ceradoc::AsciiDoc.parse_to_core(protected_text)
              stem_notation(nil, core)
              apply_bare_cross_references_from_source(core, text)
              if multiline
                normalize(nil, core, [text], source_texts: [parse_text],
                          restore_markers: protect_markers)
              else
                normalize_inline(core, parse_text,
                                 restore_markers: protect_markers,
                                 features: features)
              end
              AnchorRuns.apply(core, [text])
              apply_image_block_attributes(core, image_block_attributes([text]))
              apply_image_macro_attributes(core, [text])
              core
            end

            # The normalize passes that can act on a single inline
            # paragraph: the block-structure passes (lists, tables,
            # sections, source blocks) are skipped.
            def normalize_inline(core, text, restore_markers: true,
                                 features: nil)
              restore_protected_markers(core) if restore_markers
              f = features || inline_markup_features([text])
              anchor_reftext_ids(core) if f[:anchors]
              QuoteIndexes.apply(core) if f[:index]
              literal_notes(core) if f[:literal_note]
              xref_display_children(core) if f[:xref]
              Footnotes.apply(core) if f[:footnotes]
              RoleSpans.apply(core) if f[:roles]
              IdentifierMacros.apply(core) if f[:identifier]
              TermMacros.apply(core) if f[:term]
              CodeSpans.apply(core) if f[:code]
              BareLinks.apply(core) if f[:links]
              demote_bare_scheme_links(core) if f[:links]
              Autolinks.apply(core) if f[:links]
              Bibliographies.apply(core) if f[:bibliographies]
              Links.repair_split_links(core) if f[:links]
              Spans.apply(core) if f[:spans]
              repair_space_italics(core)
              Italics.apply(core) if f[:italics]
              Bold.apply(core) if f[:bold]
              EmphasisSpans.apply(core) if f[:italics] || f[:bold]
              bare_link_labels(core) if f[:links] && f[:bare_link_label]
              repair_stem_continuations(core)
              unescape_stem_content(core) if f[:escaped_plus]
              escaped_backtick_links(core, [text])
              typography(core, [text])
              quote_adjacent_monospace(core)
              Links.apply(nil, core) if f[:links]
              BareLinks.apply(core) if f[:links]
              Italics.wrap_links(core) if f[:links]
              truncate_malformed_role_spans(core)
              restore_novalid_markers(core, [text]) if f[:novalid]
              recover_structured_bibitems(core, [text]) if f[:bibitems]
              recover_appendix_bibliographies(core, [text]) if f[:appendix_bib]
            end

            # Ceradoc's include resolver expands an include into the section
            # that contains the include directive, even when the included
            # file starts a section at the same or a higher level: in
            # AsciiDoc such a heading closes the containing section and the
            # included section is its sibling. Move same-level included
            # sections up to where their heading places them.
            def reflow_section_levels(core)
              return unless core.is_a?(::Ceradoc::CoreModel::DocumentElement)

              children, = reflow_section_children(Array(core.children), 0)
              core.children = children
              core
            end

            def reflow_section_children(children, parent_level)
              kept = []
              promoted = []
              children.each do |child|
                if child.is_a?(::Ceradoc::CoreModel::SectionElement)
                  child_level = child.level.to_i
                  inner, lifted = reflow_section_children(
                    Array(child.children), child_level,
                  )
                  child.children = inner if child.children.is_a?(Array)
                  if child_level <= parent_level
                    promoted << child
                    promoted.concat(lifted)
                  else
                    kept << child
                    lifted.each do |section|
                      if section.level.to_i <= parent_level
                        promoted << section
                      else
                        kept << section
                      end
                    end
                  end
                else
                  kept << child
                end
              end
              [kept, promoted]
            end

            # The AsciiDoc parse model can fail to materialize a list with
            # continuation paragraphs; the CoreModel still parses the
            # source, and the source rules that need the paired parse
            # model are skipped for that run.
            def parse_model(text)
              ::Ceradoc::AsciiDoc.parse(text)
            rescue ::Lutaml::Model::InvalidFormatError
              nil
            end

            # The parse model and the CoreModel of the source text.
            # Ceradoc's combined parse produces both from one native parse;
            # the protection markers (footnote roles, quoted backticks)
            # only rewrite inline bytes and never change block structure,
            # so the protected text is parsed once and the parse model's
            # text is restored to the source bytes afterwards (see
            # {#restore_model_protected_markers}). Only a Ceradoc without
            # the combined parse falls back to parsing each layer alone.
            def parse_layers(parse_text, protected_text, protect_markers)
              if ::Ceradoc::AsciiDoc.respond_to?(:parse_with_core)
                if protect_markers
                  model, core = model_and_core(protected_text)
                  return [model && restore_model_protected_markers(model), core]
                end
                return model_and_core(parse_text)
              end
              [parse_model(parse_text),
               ::Ceradoc::AsciiDoc.parse_to_core(protected_text)]
            end

            def model_and_core(text)
              ::Ceradoc::AsciiDoc.parse_with_core(text)
            rescue ::Lutaml::Model::InvalidFormatError
              [nil, ::Ceradoc::AsciiDoc.parse_to_core(text)]
            end

            # Ceradoc's combined include parse fills both the include
            # resolver's parse cache and the paired include resolver's
            # model cache from one native parse per included file; older
            # Ceradoc parses each layer separately.
            def include_parse_cache?
              ::Ceradoc::AsciiDoc.respond_to?(:parse_included_with_core)
            end

            # The AsciiDoc substitution could not parse this header's
            # comment lines: the CoreModel keeps only attribute entries
            # after a header comment, so recover the earlier entries from
            # the source header text.
            HEADER_ATTRIBUTE_LINE = /\A:([^:]+):[ \t]*(.*)\z/.freeze
            private_constant :HEADER_ATTRIBUTE_LINE

            def recover_header_attributes(core, text)
              entries = []
              started = false
              text.to_s.each_line do |line|
                stripped = line.chomp
                if stripped.empty?
                  next unless started

                  break
                end
                started = true
                next if stripped.start_with?("//")

                match = HEADER_ATTRIBUTE_LINE.match(stripped)
                entries << [match[1], match[2]] if match
              end
              return if entries.empty?

              core.attributes ||= ::Ceradoc::CoreModel::Metadata.new
              entries.each do |name, value|
                core.attributes[name] = value unless core.attributes.key?(name)
              end
            end

            # The AsciiDoc typographic substitutions over a text run.
            def replacements(text)
              Replacements.apply(text)
            end

            private

            def truncate_malformed_role_spans(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? do |child|
                  malformed_italic_span?(child)
                end

                updated = []
                changed = false
                index = 0
                while index < children.length
                  child = children[index]
                  updated << child
                  if malformed_italic_span?(child)
                    following = children[(index + 1)..]
                      .take_while do |node|
                        node.is_a?(::Ceradoc::CoreModel::TextContent)
                      end
                    following_text = following.map do |node|
                      node.text.to_s
                    end.join
                    if following_text.match?(/\A\s*\w+_/)
                      prefix = following_text.split("_", 2).first.to_s
                      unless prefix.empty?
                        node = ::Ceradoc::CoreModel::TextContent.new(
                          text: prefix,
                        )
                        source = following.first
                        node.source_line = source.source_line if
                          source && source.source_line
                        updated << node
                      end
                      changed = true
                      break
                    end
                  end
                  index += 1
                end
                parent.public_send(:"#{attribute}=", updated) if changed
              end
            end

            def malformed_italic_span?(node)
              return false unless node.is_a?(
                ::Ceradoc::CoreModel::UnderlineElement,
              ) || node.is_a?(::Ceradoc::CoreModel::SpanElement)

              Array(node.children).any? do |child|
                child.is_a?(::Ceradoc::CoreModel::ItalicElement)
              end || (node.content.to_s.start_with?("_") &&
                !node.content.to_s.end_with?("_"))
            end

            def restore_novalid_markers(core, texts)
              paragraphs = collect_nodes(
                core, ::Ceradoc::CoreModel::ParagraphBlock,
              )
              return if paragraphs.any? do |node|
                node.content.to_s.include?(":novalid:")
              end

              texts = Array(texts)
              texts.each_with_index do |text, text_index|
                text = text.to_s
                next unless text.include?(":novalid:")

                lines = text.lines.map(&:chomp)
                lines.each_with_index do |line, index|
                  next unless line.strip == ":novalid:"

                  previous = nil
                  ((index - 1).downto(0)).each do |position|
                    candidate = lines[position].strip
                    next if candidate.empty?

                    previous = candidate
                    break
                  end
                  next unless previous

                  candidates = []
                  if previous.start_with?("include::")
                    include_count = lines[0..index].count do |entry|
                      entry.strip.start_with?("include::")
                    end
                    included = texts[text_index + include_count]
                    if included
                      last = included.to_s.lines.map(&:strip)
                        .reverse.find { |entry| !entry.empty? }
                      candidates << last if last
                    end
                  else
                    candidates << previous
                  end

                  candidates.each do |candidate|
                    next if candidate.start_with?("=", "[", ".", "//", ":",
                                                 "|", "-", "*", "+", "_", "<")

                    paragraph = paragraphs.find do |node|
                      content = node.content.to_s
                      content.include?(candidate) &&
                        !content.include?(":novalid:")
                    end
                    next unless paragraph

                    marker_paragraph(paragraph)
                    break
                  end
                end
              end
            end

            RESTORE_SKIP_ATTRIBUTES = %i[element_order metadata_entries
                                         element_attributes edges].freeze
            PROTECTED_MARKER = /[\uE000-\uE005]/.freeze
            RESTORE_NAMES_KEY = :__metanorma_restore_marker_names__
            private_constant :RESTORE_SKIP_ATTRIBUTES, :PROTECTED_MARKER,
                             :RESTORE_NAMES_KEY

            def restore_marker_names(klass)
              cache = Ractor.current[RESTORE_NAMES_KEY] ||= {}
              cache[klass] ||=
                klass.attributes.filter_map do |name, definition|
                  next if RESTORE_SKIP_ATTRIBUTES.include?(name)

                  type = begin
                    definition.unresolved_type
                  rescue StandardError
                    nil
                  end
                  next if type.is_a?(Symbol) &&
                    !%i[string symbol].include?(type)

                  name
                end.freeze
            end

            def restore_protected_markers(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each do |child|
                  next unless child.is_a?(Array) ||
                    child.is_a?(Lutaml::Model::Serializable)

                  restore_protected_markers(child, seen)
                end
              elsif node.is_a?(Lutaml::Model::Serializable)
                if node.is_a?(::Ceradoc::CoreModel::TextContent)
                  text = node.text
                  if text.is_a?(String) && !text.ascii_only? &&
                      text.match?(PROTECTED_MARKER)
                    node.text = text.gsub(PROTECTED_MARKER) do |marker|
                      FOOTNOTE_MARKER_MAP[marker].to_s
                    end
                  end
                  return
                end

                restore_marker_names(node.class).each do |name|
                  value = node.public_send(name)
                  if value.is_a?(String)
                    next if value.ascii_only? ||
                      !value.match?(PROTECTED_MARKER)

                    sourcecode = node.is_a?(
                      ::Ceradoc::CoreModel::SourceBlock,
                    ) || node.is_a?(
                      ::Ceradoc::CoreModel::ListingBlock,
                    )
                    node.public_send(
                      :"#{name}=",
                      value.gsub(PROTECTED_MARKER) do |marker|
                        if marker == FOOTNOTE_ESCAPE
                          sourcecode ? "\\" : ""
                        else
                          FOOTNOTE_MARKER_MAP[marker].to_s
                        end
                      end,
                    )
                  elsif value.is_a?(Array) ||
                      value.is_a?(Lutaml::Model::Serializable)
                    restore_protected_markers(value, seen)
                  end
                end
              end
            end

            # The source byte each protection marker replaced. The parse
            # model is paired against the source, so its text is restored
            # to the source bytes (where the CoreModel renders an escaped
            # bracket as literal text, the source spelled a backslash).
            MODEL_MARKER_SOURCE = {
              FOOTNOTE_ROLE_OPEN => "[",
              FOOTNOTE_ROLE_CLOSE => "]",
              FOOTNOTE_QUOTE => "`",
              FOOTNOTE_INNER_OPEN => "[",
              FOOTNOTE_INNER_CLOSE => "]",
              FOOTNOTE_ESCAPE => "\\",
            }.freeze
            private_constant :MODEL_MARKER_SOURCE

            # Restore the protection markers in the paired AsciiDoc parse
            # model: when the model is parsed from the protected text
            # (one native parse for both layers), every text value maps
            # back to the bytes the source spelled.
            def restore_model_protected_markers(node,
                                                seen = {}.compare_by_identity)
              case node
              when nil then return node
              when String then return restore_model_marker_string(node)
              end
              seen[node] and return node

              seen[node] = true
              case node
              when Array
                changed = false
                restored = node.map do |child|
                  updated = restore_model_protected_markers(child, seen)
                  changed ||= !updated.equal?(child)
                  updated
                end
                changed ? restored : node
              when ::Lutaml::Model::Serializable
                restore_marker_names(node.class).each do |name|
                  value = node.public_send(name)
                  updated = restore_model_protected_markers(value, seen)
                  unless updated.equal?(value)
                    node.public_send(:"#{name}=", updated)
                  end
                end
                node
              else
                node
              end
            end

            def restore_model_marker_string(value)
              return value if value.ascii_only? ||
                !value.match?(PROTECTED_MARKER)

              value.gsub(PROTECTED_MARKER) do |marker|
                MODEL_MARKER_SOURCE.fetch(marker, marker)
              end
            end

            # Ceradoc's definition item inline parser keeps the escape
            # backslash of a superscript or subscript closing caret inside
            # the element content (`28^th^` becomes superscript "th\\").
            def definition_inline_escapes(core)
              collect_nodes(core, ::Ceradoc::CoreModel::DefinitionItem)
                .each do |item|
                  nodes = collect_nodes(
                    Array(item.definition_children) +
                      Array(item.term_children),
                    ::Ceradoc::CoreModel::InlineElement,
                  )
                  nodes.each do |node|
                    next unless %w[superscript
                                   subscript].include?(
                                     node.resolve_format_type,
                                   )

                    content = node.content.to_s
                    node.content = content[0...-1] if content.end_with?("\\")
                  end
                end
            end

            # Ceradoc drops the `[%bibitem]` subsections of a
            # `[bibliography]` section; recover them from the source and
            # attach them to the bibliography node so the builder resolves
            # their structured AsciiBib fields.
            def recover_structured_bibitems(core, source_texts)
              texts = Array(source_texts)
              sections = texts.flat_map do |text|
                structured_bibitem_sections(text)
              end
              return if sections.empty?

              bibliography = collect_nodes(
                core, ::Ceradoc::CoreModel::Bibliography,
              ).first
              return unless bibliography

              existing = collect_nodes(
                core, ::Ceradoc::CoreModel::SectionElement,
              ).select do |section|
                Array(section.attributes&.entries).any? do |entry|
                  entry.key.to_s == "style" &&
                    entry.value.to_s == "%bibitem"
                end
              end.map(&:title).map(&:to_s)
              recovered = sections.reject do |section|
                existing.include?(section.title.to_s)
              end
              return if recovered.empty?

              bibliography.children =
                Array(bibliography.children) + recovered
            end

            def structured_bibitem_sections(text)
              text = text.to_s
              return [] unless text.include?("[%bibitem]")

              lines = text.lines.map(&:chomp)
              sections = []
              index = 0
              while index < lines.length
                if lines[index].strip == "[%bibitem]"
                  heading_index = index + 1
                  while heading_index < lines.length &&
                      lines[heading_index].strip.empty?
                    heading_index += 1
                  end
                  heading = /\A(=+)[ \t]+(.+?)\s*\z/
                    .match(lines[heading_index].to_s)
                  if heading
                    level = heading[1].length
                    cursor = heading_index + 1
                    body = []
                    while cursor < lines.length
                      line = lines[cursor]
                      if line.match?(/\A=+[ \t]+\S/) &&
                          line[/\A=+/].to_s.length <= level
                        break
                      end

                      body << line
                      cursor += 1
                    end
                    list = structured_bibitem_list(body)
                    if list
                      metadata = ::Ceradoc::CoreModel::Metadata.new(
                        entries: [::Ceradoc::CoreModel::MetadataEntry.new(
                          key: "style", value: "%bibitem",
                        )],
                      )
                      sections << ::Ceradoc::CoreModel::SectionElement.new(
                        title: heading[2].strip, level: level,
                        attributes: metadata, children: [list],
                      )
                    end
                    index = if cursor.positive? &&
                        lines[cursor - 1].strip == "[%bibitem]"
                              cursor - 1
                            else
                              cursor
                            end
                    next
                  end
                end
                index += 1
              end
              sections
            end

            def structured_bibitem_list(lines)
              top = nil
              last = {}
              lines.each do |line|
                next if line.strip.empty? || line.lstrip.start_with?("//")

                match = /\A([A-Za-z0-9_.-]+)(:{2,})[ \t]*(.*?)\s*\z/
                  .match(line)
                next unless match

                term = match[1]
                depth = match[2].length - 1
                value = match[3].to_s
                if depth <= 1
                  depth = 1
                  top ||= ::Ceradoc::CoreModel::DefinitionList.new(items: [])
                  list = top
                else
                  parent = last[depth - 1]
                  next unless parent

                  parent.nested ||=
                    ::Ceradoc::CoreModel::DefinitionList.new(items: [])
                  list = parent.nested
                end
                item = ::Ceradoc::CoreModel::DefinitionItem.new(
                  term: term, terms: [term],
                  definitions: value.empty? ? [] : [value],
                )
                list.items = Array(list.items) + [item]
                last[depth] = item
                last.delete_if { |key, _| key > depth }
              end
              top
            end

            def recover_appendix_bibliographies(core, source_texts)
              titles = Array(source_texts).flat_map do |text|
                appendix_bibliography_titles(text)
              end
              return if titles.empty?

              wrappers = []
              each_child_list(core) do |parent, attribute, children|
                matched = children.select do |child|
                  child.is_a?(::Ceradoc::CoreModel::Bibliography) &&
                    titles.include?(child.title.to_s.strip)
                end
                next if matched.empty?

                updated = children - matched
                parent.public_send("#{attribute}=", updated)
                matched.each do |node|
                  wrappers << appendix_bibliography_wrapper(node)
                end
              end
              return if wrappers.empty?

              root = if core.is_a?(::Ceradoc::CoreModel::DocumentElement)
                       core
                     else
                       collect_nodes(
                         core, ::Ceradoc::CoreModel::DocumentElement,
                       ).first
                     end
              return unless root

              root.children = Array(root.children) + wrappers
            end

            def appendix_bibliography_titles(text)
              text = text.to_s
              return [] unless text.include?("[appendix]")

              lines = text.lines.map(&:chomp)
              titles = []
              index = 0
              while index < lines.length
                if lines[index].strip == "[appendix]"
                  heading_index = index + 1
                  while heading_index < lines.length &&
                      lines[heading_index].strip.empty?
                    heading_index += 1
                  end
                  match = /\A=+[ \t]+(.+?)\s*\z/
                    .match(lines[heading_index].to_s)
                  titles << match[1].strip if match
                end
                index += 1
              end
              titles
            end

            def appendix_bibliography_wrapper(node)
              metadata = ::Ceradoc::CoreModel::Metadata.new(
                entries: [::Ceradoc::CoreModel::MetadataEntry.new(
                  key: "style", value: "appendix",
                )],
              )
              ::Ceradoc::CoreModel::SectionElement.new(
                title: nil, level: 1, attributes: metadata, children: [node],
              )
            end

            def recover_unnumbered_blocks(core, texts)
              texts = Array(texts)
              return unless texts.any? { |text| text.to_s.include?("unnumbered") }

              nodes = collect_nodes(core, [
                ::Ceradoc::CoreModel::SourceBlock,
                ::Ceradoc::CoreModel::ListingBlock,
                ::Ceradoc::CoreModel::LiteralBlock,
              ])
              return if nodes.empty?

              first_lines = unnumbered_source_first_lines(texts)
              return if first_lines.empty?

              nodes.each do |node|
                text = (node.content || Array(node.lines).join("\n")).to_s
                first = text.lines.first.to_s.strip
                next if first.empty?
                next unless first_lines[first]

                node.set_attr("unnumbered", "true")
              end
            end

            # The opening content line of every source block whose block
            # attribute list carries `unnumbered`: read in one pass over the
            # source texts instead of scanning every text for every block.
            def unnumbered_source_first_lines(texts)
              first_lines = {}
              texts.each do |text|
                text = text.to_s
                next unless text.include?("unnumbered")

                lines = text.lines.map(&:chomp)
                index = 0
                while index < lines.length
                  unless lines[index].strip.start_with?("[")
                    index += 1
                    next
                  end
                  cursor = index
                  unnumbered = false
                  while cursor < lines.length &&
                      lines[cursor].strip.start_with?("[")
                    unnumbered ||= lines[cursor].match?(/\bunnumbered\b/)
                    cursor += 1
                  end
                  if unnumbered && cursor < lines.length &&
                      lines[cursor].strip.match?(/\A[-.=]{4,}\z/)
                    first = lines[cursor + 1]
                    if first && !first.strip.empty?
                      first_lines[first.strip] = true
                    end
                  end
                  index = cursor
                end
              end
              first_lines
            end

            REVIEWER_MARKUP = /^[ \t]*\[[^\]\n]*\breviewer\b/.freeze
            PAGE_BREAK_MARKUP = /<<<|\[[^\]\n]*\bpage[-_]?break\b/i.freeze
            STEM_ESCAPED_BRACKET_MARKUP = /stem:\[[^\n]*\\\]/.freeze
            DROP_COMMENT_MARKUP = /(?:\A|\n)[ \t]*\/\/ |:novalid:/.freeze
            COMMENT_LINE_MARKUP = /(?:\A|\n)[ \t]*\/\/(?!\/)/.freeze
            # Plugin source hooks expand directives into AsciiDoc markup the
            # raw source does not show; when any directive is present the
            # source-text feature scan cannot speak for the parsed tree, so
            # every pass runs (the plantuml hook only emits image blocks,
            # which no feature-gated pass inspects).
            HOOK_EXPANDED_MARKUP = %r{
              glossarist::|\[glossarist,|lutaml_[a-z_]+::|\[lutaml_|:lutaml-
              |\{%|load_file
              |\[(?:yaml2text|json2text|data2text|express2text|xsd2text
                |jsonschema2text|ea_xmi|ea_uml|xmi_uml)[,\]]
            }x.freeze
            private_constant :REVIEWER_MARKUP, :PAGE_BREAK_MARKUP,
                             :STEM_ESCAPED_BRACKET_MARKUP,
                             :DROP_COMMENT_MARKUP, :COMMENT_LINE_MARKUP,
                             :HOOK_EXPANDED_MARKUP

            def hook_expanded_source?(texts)
              Array(texts).any? do |text|
                HOOK_EXPANDED_MARKUP.match?(text.to_s)
              end
            end

            def source_feature?(texts, pattern)
              texts = Array(texts)
              return true if texts.empty?
              return true if hook_expanded_source?(texts)

              texts.any? { |text| pattern.match?(text.to_s) }
            end

            INLINE_FEATURE_MARKERS = {
              links: %w[:// mailto: link: @ www. http:].freeze,
              urls: ["://"].freeze,
              footnotes: ["footnote"].freeze,
              identifier: ["identifier:"].freeze,
              term: ["{{"].freeze,
              code: ["`"].freeze,
              spans: ["span:"].freeze,
              roles: ["]#"].freeze,
              bibliographies: ["[[[", "[bibliography", "span:"].freeze,
              xref: ["<<", "xref:"].freeze,
              xref_literal: ["<<"].freeze,
              anchors: ["[["].freeze,
              index: ["((", "indexterm"].freeze,
              italics: ["_"].freeze,
              bold: ["*"].freeze,
              novalid: [":novalid:"].freeze,
              link_macro: ["link:"].freeze,
              table_styles: ["tr-style:", "td-style:"].freeze,
              bibitems: ["[%bibitem]"].freeze,
              appendix_bib: ["[appendix]"].freeze,
              pseudocode: ["pseudocode"].freeze,
              definition_escape: ["\\^", "\\~"].freeze,
              bare_link_label: ["[]"].freeze,
              literal_note: ["NOTE:"].freeze,
              image_block: ["image::"].freeze,
              callouts: [/(?:\A|[ \t\r\n])<[1-9]\d*>(?=[ \t\r\n]|\z)/].freeze,
              escaped_plus: ["\\+"].freeze,
            }.freeze
            ALL_INLINE_FEATURES = INLINE_FEATURE_MARKERS.keys
              .to_h { |key| [key, true] }.freeze
            private_constant :INLINE_FEATURE_MARKERS,
                             :ALL_INLINE_FEATURES

            # Which source syntax families occur in +texts+: the inline
            # repair passes walk the whole model tree and only act on the
            # nodes of one family, so a family absent from the source lets
            # its pass be skipped (most table cells carry one or two).
            def inline_markup_features(texts)
              texts = Array(texts)
              return ALL_INLINE_FEATURES if texts.empty?

              strings = texts.map(&:to_s).reject(&:empty?)
              return ALL_INLINE_FEATURES if strings.any? do |string|
                HOOK_EXPANDED_MARKUP.match?(string)
              end

              INLINE_FEATURE_MARKERS.transform_values do |needles|
                strings.any? do |string|
                  needles.any? do |needle|
                    needle.is_a?(Regexp) ? needle.match?(string) :
                      string.include?(needle)
                  end
                end
              end
            end

            def normalize(parsed, core, texts = [], source_texts: nil,
                          literal_note_recovery: true, restore_markers: true)
              restore_protected_markers(core) if restore_markers
              reviewer = source_feature?(texts, REVIEWER_MARKUP)
              page_break = source_feature?(texts, PAGE_BREAK_MARKUP)
              f = inline_markup_features(texts)
              comments = source_feature?(texts, COMMENT_LINE_MARKUP)
              model_nodes = collect_nodes(core, [
                ::Ceradoc::CoreModel::ListBlock,
                ::Ceradoc::CoreModel::DefinitionList,
                ::Ceradoc::CoreModel::StemBlock,
                ::Ceradoc::CoreModel::PassBlock,
                ::Ceradoc::CoreModel::ExampleBlock,
              ])
              lists = model_nodes.any? do |n|
                n.is_a?(::Ceradoc::CoreModel::ListBlock)
              end
              definitions = model_nodes.any? do |n|
                n.is_a?(::Ceradoc::CoreModel::DefinitionList)
              end
              stem_blocks = model_nodes.any? do |n|
                n.is_a?(::Ceradoc::CoreModel::StemBlock) ||
                  n.is_a?(::Ceradoc::CoreModel::PassBlock)
              end
              examples = model_nodes.any? do |n|
                n.is_a?(::Ceradoc::CoreModel::ExampleBlock)
              end
              if parsed
                stem_notation(parsed, core)
                reviewer_annotations(parsed, core) if reviewer
                block_roles(parsed, core) if examples
                block_attributes(parsed, core)
              end
              anchor_reftext_ids(core) if f[:anchors]
              formula_keys(core) if stem_blocks
              source_callouts(core) if f[:callouts]
              if parsed
                paragraph_continuations(parsed, core) if lists
                list_item_breaks(parsed, core) if lists
              end
              year_list_continuations(core) if lists
              table_cell_comments(core) if comments
              nested_lists(core) if lists
              attach_list_continuations(core) if lists
              merge_sibling_lists(core) if lists
              merge_definition_list_continuations(core) if definitions
              flatten_list_continuations(core) if lists
              mixed_marker_lists(core) if lists
              recover_image_blocks(core) if f[:image_block]
              recover_table_attribute_paragraphs(core)
              drop_comment_paragraphs(core) if
                source_feature?(texts, DROP_COMMENT_MARKUP)
              recover_page_break_roles(core) if page_break
              DefinitionLists.apply(parsed, core) if parsed && definitions
              definition_inline_escapes(core) if f[:definition_escape]
              QuoteIndexes.apply(core) if f[:index]
              # After the block attributes are restored: a `[quote]` styled
              # paragraph is a change-clause boundary like a quote block.
              reviewer_bookmarks(core) if reviewer
              literal_notes(core) if literal_note_recovery && f[:literal_note]
              if parsed
                authored_ids(parsed, core)
                bare_cross_references(parsed, core) if f[:xref]
              end
              literal_cross_references(core) if f[:xref_literal]
              xref_display_children(core) if f[:xref]
              Tables.apply(parsed, core, source_texts: source_texts) if parsed
              ListItems.apply(core) if f[:anchors] && lists
              Footnotes.apply(core) if f[:footnotes]
              RoleSpans.apply(core) if f[:roles]
              IdentifierMacros.apply(core) if f[:identifier]
              TermMacros.apply(core) if f[:term]
              CodeSpans.apply(core) if f[:code]
              BareLinks.apply(core) if f[:links]
              demote_bare_scheme_links(core) if f[:links]
              Autolinks.apply(core) if f[:links]
              Bibliographies.apply(core, parsed) if f[:bibliographies]
              Links.repair_split_links(core) if f[:links]
              Spans.apply(core) if f[:spans]
              repair_space_italics(core)
              Italics.apply(core) if f[:italics]
              Bold.apply(core) if f[:bold]
              EmphasisSpans.apply(core) if f[:italics] || f[:bold]
              bare_link_labels(core) if f[:links] && f[:bare_link_label]
              TableStyles.apply(core) if f[:table_styles]
              restore_content_newlines(core, texts)
              repair_stem_continuations(core)
              unescape_stem_content(core) if f[:escaped_plus]
              pseudocode_blocks(core) if f[:pseudocode]
              sourcecode_languages(core)
              escaped_backtick_links(core, texts)
              recover_sourcecode_angles(core, texts)
              restore_listing_delimiter_markers(core)
              collapse_consecutive_line_breaks(core)
              typography(core, texts)
              quote_adjacent_monospace(core)
              Links.apply(parsed, core) if f[:links]
              BareLinks.apply(core) if f[:links]
              Links.restore_bracketless_link_macros(core, texts) if
                f[:link_macro]
              Italics.wrap_links(core) if f[:links]
              truncate_malformed_role_spans(core)
              restore_stem_bracket_markers(core) if
                source_feature?(texts, STEM_ESCAPED_BRACKET_MARKUP)
              restore_novalid_markers(core, texts) if f[:novalid]
              recover_structured_bibitems(core, source_texts || texts) if
                f[:bibitems]
              recover_appendix_bibliographies(core, source_texts || texts) if
                f[:appendix_bib]
              recover_unnumbered_blocks(core, texts)
            end

            # A list following a definition list item, and the definition
            # list that resumes after it, belong to one definition list in
            # AsciiDoc: the list is a child of the preceding item and the
            # next terms continue the same list.
            def merge_definition_list_continuations(core,
                                                    seen = {}.compare_by_identity)
              return if core.nil? || seen[core]

              seen[core] = true
              if core.is_a?(Array)
                core.each do |child|
                  next unless child.is_a?(Array) ||
                    child.is_a?(Lutaml::Model::Serializable)

                  merge_definition_list_continuations(child, seen)
                end
                return
              end
              return unless core.is_a?(Lutaml::Model::Serializable)

              WalkableAttributes.names(core.class).each do |name|
                next if %i[element_order metadata_entries element_attributes
                           edges].include?(name)

                value = core.public_send(name)
                if value.is_a?(Array)
                  if value.any? do |child|
                       definition_list_node?(child)
                     end
                    updated = merge_definition_lists(value)
                    core.public_send("#{name}=", updated) unless updated == value
                    value = updated
                  end
                  merge_definition_list_continuations(value, seen)
                elsif value.is_a?(Lutaml::Model::Serializable)
                  merge_definition_list_continuations(value, seen)
                end
              end
            end

            def definition_list_node?(node)
              node.is_a?(::Ceradoc::CoreModel::DefinitionList)
            end

            def definition_list_continuation?(node)
              node.is_a?(::Ceradoc::CoreModel::ListBlock)
            end

            def merge_definition_lists(children)
              result = []
              index = 0
              while index < children.length
                child = children[index]
                unless definition_list_node?(child)
                  result << child
                  index += 1
                  next
                end
                items = Array(child.items).dup
                changed = false
                next_index = index + 1
                while next_index < children.length
                  following = children[next_index]
                  if definition_list_node?(following)
                    items.concat(Array(following.items))
                    changed = true
                    next_index += 1
                  elsif definition_list_continuation?(following) &&
                      !items.empty?
                    last = items.last
                    attached = Array(last.attached_children)
                    attached << following
                    last.attached_children = attached
                    changed = true
                    next_index += 1
                  else
                    break
                  end
                end
                if changed
                  merged = child.dup
                  merged.items = items
                  result << merged
                else
                  result << child
                end
                index = next_index
              end
              result
            end

            # A constrained underscore emphasis cannot open on whitespace or
            # close on whitespace; the parser wraps runs such as `_ = _`
            # and `_ stem:[!=] _` in an italic element anyway. Restore the
            # literal underscores around the inline content.
            def repair_space_italics(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? do |child|
                  child.is_a?(::Ceradoc::CoreModel::ItalicElement) &&
                    child.content.to_s.match?(/\A\s|\s\z/)
                end

                updated = children.flat_map do |child|
                  if child.is_a?(::Ceradoc::CoreModel::ItalicElement) &&
                      child.content.to_s.match?(/\A\s|\s\z/)
                    demoted_italic_children(child)
                  else
                    [child]
                  end
                end
                parent.public_send("#{attribute}=", updated) unless
                  updated == children
              end
            end

            def demoted_italic_children(italic)
              content = italic.content.to_s
              children = Array(italic.children)
              if children.empty?
                return [::Ceradoc::CoreModel::TextContent.new(
                  text: "_#{content}_",
                )]
              end

              leading = content[/\A\s+/].to_s
              trailing = content[/\s+\z/].to_s
              result = []
              result << ::Ceradoc::CoreModel::TextContent.new(
                text: "_#{leading}",
              )
              result.concat(children)
              result << ::Ceradoc::CoreModel::TextContent.new(
                text: "#{trailing}_",
              )
              result
            end

            # Consecutive same-type list blocks with no intervening content
            # are one list in AsciiDoc; the CoreModel splits them when a
            # nested list precedes the next sibling item.
            def merge_sibling_lists(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? do |child|
                  child.is_a?(::Ceradoc::CoreModel::ListBlock)
                end

                merged = []
                changed = false
                index = 0
                while index < children.length
                  child = children[index]
                  if child.is_a?(::Ceradoc::CoreModel::ListBlock)
                    previous = merged.last
                    if mergeable_lists?(previous, child)
                      previous.items = Array(previous.items) +
                        Array(child.items)
                      changed = true
                      index += 1
                      next
                    end
                  end
                  if merged.last.is_a?(::Ceradoc::CoreModel::ListBlock) &&
                      list_intervening_block?(child)
                    cursor = index
                    between = []
                    while cursor < children.length &&
                        list_intervening_block?(children[cursor])
                      between << children[cursor]
                      cursor += 1
                    end
                    if !between.empty? && cursor < children.length &&
                        mergeable_lists?(merged.last, children[cursor])
                      attach_list_intervening(merged.last, between)
                      merged.last.items = Array(merged.last.items) +
                        Array(children[cursor].items)
                      changed = true
                      index = cursor + 1
                      next
                    end
                  end
                  merged << child
                  index += 1
                end
                parent.public_send("#{attribute}=", merged) if changed
              end
            end

            def list_intervening_block?(node)
              node.is_a?(::Ceradoc::CoreModel::AnnotationBlock) ||
                (node.is_a?(::Ceradoc::CoreModel::ParagraphBlock) &&
                  /\ANOTE:\s+/.match?(node.content.to_s))
            end

            def attach_list_intervening(list, blocks)
              item = Array(list.items).last
              return unless item

              blocks.each do |block_node|
                block_node.set_attr("list-intervening", "true")
                item.children = Array(item.children) + [block_node]
              end
            end

            def mergeable_lists?(previous, child)
              previous.is_a?(::Ceradoc::CoreModel::ListBlock) &&
                child.is_a?(::Ceradoc::CoreModel::ListBlock) &&
                previous.marker_type == child.marker_type &&
                list_depth(previous) == list_depth(child) &&
                Array(previous.element_attributes).empty? &&
                Array(child.element_attributes).empty?
            end

            # A list continuation (`+`) followed by a sibling list item at
            # the same marker level: the CoreModel parser nests the following
            # list inside the previous item, while the legacy parser makes
            # its items siblings of that item.
            def flatten_list_continuations(core)
              collect_nodes(core, ::Ceradoc::CoreModel::ListBlock)
                .each { |list| flatten_list_block(list) }
            end

            def flatten_list_block(list)
              items = []
              Array(list.items).each do |item|
                nested = Array(item.children).select do |child|
                  child.is_a?(::Ceradoc::CoreModel::ListBlock) &&
                    list_depth(child) <= list_depth(list) &&
                    same_list_marker?(list, child)
                end
                unless nested.empty?
                  item.children = Array(item.children) - nested
                end
                items << item
                trim_list_item_text(item)
                nested.each do |child|
                  flatten_list_block(child)
                  items.concat(Array(child.items))
                end
              end
              list.items = items
            end

            def same_list_marker?(parent, child)
              marker_family(Array(parent.items).first&.marker.to_s) ==
                marker_family(Array(child.items).first&.marker.to_s)
            end

            def marker_family(marker)
              text = marker.to_s
              return "arabic" if text == "." ||
                text.match?(/\A\d+[.)]\z/)

              return "alpha" if text.match?(/\A[a-z][.)]\z/)
              return "alpha_upper" if text.match?(/\A[A-Z][.)]\z/)
              return "roman" if text.match?(/\A[ivxlcdm]+[.)]\z/i)

              text
            end

            def trim_list_item_text(item)
              children = Array(item.children)
              inline = children.take_while do |child|
                child.is_a?(::Ceradoc::CoreModel::TextContent) ||
                  child.is_a?(::Ceradoc::CoreModel::InlineElement) ||
                  (child.is_a?(::Ceradoc::CoreModel::Image) && child.inline)
              end
              last = inline.last
              return unless last.is_a?(::Ceradoc::CoreModel::TextContent)

              last.text = last.text.to_s.rstrip
            end

            # AsciiDoc nests a list item carrying a different marker inside
            # the preceding item; the CoreModel keeps the mixed-marker items
            # as siblings in one list. A marker that continues the ordered
            # list's own sequence (a. -> b., 1. -> 2.) stays a sibling item.
            def mixed_marker_lists(core)
              collect_nodes(core, ::Ceradoc::CoreModel::ListBlock)
                .each { |list| nest_mixed_marker_items(list) }
            end

            def nest_mixed_marker_items(list)
              items = Array(list.items)
              return if items.size < 2

              primary = items.first.marker.to_s
              primary_family = marker_family(primary)
              return if items.all? do |item|
                marker_family(item.marker.to_s) == primary_family
              end

              result = []
              nested = nil
              nested_marker = nil
              previous = primary
              items.each do |item|
                marker = item.marker.to_s
                family = marker_family(marker)
                if family == primary_family ||
                    sequential_ordered_marker?(previous, marker)
                  result << item
                  nested = nil
                  nested_marker = nil
                  previous = marker
                  next
                end
                if nested.nil? || nested_marker != family
                  parent = result.last
                  if parent.nil?
                    result << item
                    next
                  end
                  nested = ::Ceradoc::CoreModel::ListBlock.new(
                    marker_type: marker_type_for_list(marker),
                    marker_level: (list.marker_level || 1) + 1,
                  )
                  if parent.nested_list.nil?
                    parent.nested_list = nested
                  elsif parent.nested_list.marker_type.to_s ==
                      nested.marker_type.to_s
                    nested = parent.nested_list
                  else
                    parent.nested_list.items =
                      Array(parent.nested_list.items) + [item]
                    next
                  end
                  nested_marker = family
                end
                nested.items = Array(nested.items) + [item]
              end
              list.items = result
            end

            # The next sibling marker of the same ordered list sequence:
            # lettered (`a.` -> `b.`), numeric (`1.` -> `2.`) or roman
            # (`i.` -> `ii.`) markers, with the same delimiter.
            def sequential_ordered_marker?(previous, marker)
              prev = previous.to_s.strip
              cur = marker.to_s.strip
              return false if prev.empty? || cur.empty?

              if (match = /\A(\d+)([.)])\z/.match(prev))
                return cur == "#{match[1].to_i + 1}#{match[2]}"
              end
              match = /\A([a-zA-Z]+)([.)])\z/.match(prev) or return false
              delimiter = match[2]
              return false unless cur.end_with?(delimiter)

              word = cur[0...-delimiter.length]
              successors = [alpha_successor(match[1])]
              roman = roman_successor(match[1])
              successors << roman if roman
              successors.include?(word)
            end

            def alpha_successor(letters)
              chars = letters.chars
              index = chars.length - 1
              while index >= 0
                if %w[z Z].include?(chars[index])
                  chars[index] = chars[index] == "Z" ? "A" : "a"
                  index -= 1
                else
                  chars[index] = chars[index].next
                  return chars.join
                end
              end
              (letters == letters.upcase ? "A" : "a") + chars.join
            end

            ROMAN_VALUES = {
              "i" => 1, "v" => 5, "x" => 10, "l" => 50, "c" => 100,
              "d" => 500, "m" => 1000,
            }.freeze
            private_constant :ROMAN_VALUES

            def roman_successor(letters)
              return nil unless letters.match?(/\A[ivxlcdm]+\z/i)

              down = letters.downcase
              total = 0
              previous = 0
              down.each_char.to_a.reverse_each do |char|
                value = ROMAN_VALUES[char] or return nil
                if value < previous
                  total -= value
                else
                  total += value
                  previous = value
                end
              end
              return nil unless roman_numeral(total) == down

              following = roman_numeral(total + 1)
              letters == letters.upcase ? following.upcase : following
            end

            def roman_numeral(number)
              pairs = [[1000, "m"], [900, "cm"], [500, "d"], [400, "cd"],
                       [100, "c"], [90, "xc"], [50, "l"], [40, "xl"],
                       [10, "x"], [9, "ix"], [5, "v"], [4, "iv"],
                       [1, "i"]]
              pairs.each_with_object(+"") do |(value, digits), out|
                while number >= value
                  out << digits
                  number -= value
                end
              end
            end

            def marker_type_for_list(marker)
              marker.match?(/\A\.+\z/) ||
                marker.match?(/\A[0-9]+[.)]\z/) ||
                marker.match?(/\A[a-zA-Z]+[.)]\z/) ? "ordered" : "unordered"
            end

            # A list continuation marker (`+`) the CoreModel parser leaves as
            # a paragraph after a list whose continuation block it did not
            # attach (it loses the list context past a table continuation):
            # the marker is not content; the block that follows attaches to
            # the list's last item, as the legacy parser's continuation does.
            def attach_list_continuations(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? do |child|
                  child.is_a?(::Ceradoc::CoreModel::ListBlock)
                end
                next unless children.any? do |child|
                  continuation_marker_paragraph?(child)
                end

                updated, changed = absorb_list_continuations(children)
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            def absorb_list_continuations(children)
              updated = []
              changed = false
              index = 0
              while index < children.size
                child = children[index]
                updated << child
                index += 1
                next unless child.is_a?(::Ceradoc::CoreModel::ListBlock)

                while index < children.size &&
                    continuation_marker_paragraph?(children[index])
                  changed = true
                  index += 1
                  index += 1 while index < children.size &&
                    continuation_marker_paragraph?(children[index])
                  following = children[index]
                  next if following.nil?

                  item = Array(child.items).last
                  if item
                    item.children = Array(item.children) + [following]
                  else
                    updated << following
                  end
                  index += 1
                end
              end
              [updated, changed]
            end

            def continuation_marker_paragraph?(node)
              node.is_a?(::Ceradoc::CoreModel::ParagraphBlock) &&
                node.content.to_s.strip == "+"
            end

            # An image block macro inside a list item continuation reaches
            # the CoreModel as literal paragraph text with its title; parse
            # the macro back into the Image node the legacy parser makes.
            def recover_image_blocks(core)
              each_child_list(core) do |parent, attribute, children|
                updated = nil
                children.each_with_index do |child, index|
                  next unless child.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

                  content = child.content.to_s
                  next unless content.include?("image::")

                  replacement = image_block_paragraph(child)
                  next unless replacement

                  updated ||= children.dup
                  updated[index] = replacement
                end
                parent.public_send("#{attribute}=", updated) if updated
              end
            end

            def image_block_paragraph(node)
              return unless node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

              content = node.content.to_s.strip
              return if content.empty? || content.include?("\n") ||
                !IMAGE_BLOCK_LINE.match?(content)

              parsed = ::Ceradoc::AsciiDoc.parse_to_core("#{content}\n")
              image = collect_nodes(parsed, ::Ceradoc::CoreModel::Image)
                .first
              unless image
                # The attribute list may itself carry brackets (escaped in
                # the source): the macro runs from the first `[` to the
                # line's closing `]`.
                match = /\Aimage::([^\[]+)\[(.*)\]\z/.match(content)
                return unless match

                image = ::Ceradoc::CoreModel::Image.new(
                  src: match[1].to_s.strip,
                  alt: image_macro_alt(match[2].to_s),
                  inline: false,
                )
              end
              image.title = node.title if image.title.to_s.empty? &&
                !node.title.to_s.empty?
              image.id = node.id if image.id.to_s.empty? &&
                !node.id.to_s.empty?
              image.source_line = node.source_line if node.source_line
              image
            end

            def image_macro_alt(attrs)
              attrs = attrs.to_s.strip
              return nil if attrs.empty?

              named = attrs[/\balt=(?:"([^"]*)"|'([^']*)'|([^,\]]+))/]
              return Regexp.last_match(1) || Regexp.last_match(2) ||
                Regexp.last_match(3).to_s.strip if named

              first = attrs.split(",", 2).first.to_s.strip
              first.sub(/\A(["'])(.*)\1\z/, '\2')
            end

            # A table block attribute list Ceradoc's parser left as a
            # paragraph (with the table's anchor/title attached): recover
            # the attributes on the following table and drop the stray
            # paragraph.
            TABLE_ATTR_LINE = /\A\s*\[([^\]\n]*)\]\s*\z/.freeze
            private_constant :TABLE_ATTR_LINE

            def recover_table_attribute_paragraphs(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? do |child|
                  table_attribute_paragraph?(child)
                end

                updated = []
                changed = false
                index = 0
                while index < children.size
                  child = children[index]
                  if table_attribute_paragraph?(child)
                    following = next_table_child(children, index)
                    if following
                      apply_recovered_table_attributes(following[:node], child)
                      updated.concat(
                        children[(index + 1)..following[:index]],
                      )
                      index = following[:index] + 1
                      changed = true
                      next
                    end
                  end
                  updated << child
                  index += 1
                end
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            def table_attribute_paragraph?(node)
              node.is_a?(::Ceradoc::CoreModel::ParagraphBlock) &&
                TABLE_ATTR_LINE.match?(node.content.to_s)
            end

            def next_table_child(children, index)
              cursor = index + 1
              while cursor < children.size
                node = children[cursor]
                if node.is_a?(::Ceradoc::CoreModel::Table)
                  return { node: node, index: cursor }
                end
                return nil unless comment_node?(node)

                cursor += 1
              end
              nil
            end

            def apply_recovered_table_attributes(table, paragraph)
              match = TABLE_ATTR_LINE.match(paragraph.content.to_s)
              if match
                block_attribute_options(match[1]).each do |key, value|
                  if key == "cols" && Array(table.cols).empty?
                    table.cols = value.to_s.split(",").map(&:strip)
                  end
                  table.set_attr(key, value) if table.attr(key).nil?
                end
              end
              if table.title.to_s.empty? && !paragraph.title.to_s.empty?
                table.title = paragraph.title
              end
              if table.id.to_s.empty? && !paragraph.id.to_s.empty?
                table.id = paragraph.id
              end
            end

            # A source comment line (`// ...`) inside a compound block, or
            # an injected `:novalid:` attribute entry after a heading that
            # Ceradoc keeps as a paragraph: the legacy front end drops them
            # before rendering.
            def drop_comment_paragraphs(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? do |child|
                  child.is_a?(::Ceradoc::CoreModel::ParagraphBlock) &&
                    (child.content.to_s.lstrip.start_with?("// ") ||
                     child.content.to_s.strip == ":novalid:")
                end

                updated = []
                changed = false
                children.each do |child|
                  if child.is_a?(::Ceradoc::CoreModel::ParagraphBlock) &&
                      child.content.to_s.lstrip.start_with?("// ")
                    changed = true
                    next
                  end
                  if child.is_a?(::Ceradoc::CoreModel::ParagraphBlock) &&
                      child.content.to_s.strip == ":novalid:"
                    marker_paragraph(updated.last)
                    changed = true
                    next
                  end
                  updated << child
                end
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            def marker_paragraph(previous)
              block = case previous
                      when ::Ceradoc::CoreModel::ParagraphBlock
                        previous
                      when ::Ceradoc::CoreModel::AnnotationBlock
                        Array(previous.children).reverse.find do |child|
                          child.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                        end
                      end
              return unless block
              return if block.content.to_s.include?(":novalid:")

              block.content = "#{block.content} :novalid:"
              last = Array(block.children).last
              if last.is_a?(::Ceradoc::CoreModel::TextContent)
                last.text = "#{last.text} :novalid:"
              else
                block.children = Array(block.children) +
                  [::Ceradoc::CoreModel::TextContent.new(text: " :novalid:")]
              end
            end

            PAGE_BREAK_ROLE = /\A%([A-Za-z0-9_%.-]+)\]\z/.freeze
            private_constant :PAGE_BREAK_ROLE

            # The CoreModel turns a `[%landscape]` / `[%portrait]` block
            # attribute list before `<<<` into a literal paragraph; the
            # legacy front end reads it as the page break's orientation.
            def recover_page_break_roles(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? { |child| page_break_node?(child) }

                updated = []
                changed = false
                children.each do |child|
                  if page_break_node?(child)
                    previous = updated.last
                    if previous.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                      orientation = page_break_orientation(previous.content)
                      if orientation
                        child.set_attr("orientation", orientation)
                        updated.pop
                        changed = true
                      end
                    end
                  end
                  updated << child
                end
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            def page_break_node?(node)
              node.is_a?(::Ceradoc::CoreModel::Block) &&
                node.resolve_semantic_type == :page_break
            end

            def page_break_orientation(content)
              match = PAGE_BREAK_ROLE.match(content.to_s.strip) or return nil
              tokens = match[1].split("%")
              return "portrait" if tokens.include?("portrait")
              return "landscape" if tokens.include?("landscape")

              nil
            end

            # Ceradoc's AsciiDoc parser drops the block attribute list on
            # an image block (only the image macro attributes survive), so
            # read the `[%unnumbered]`/named attributes of an image's
            # block attribute list from the source text. The included
            # files' raw text was captured during include resolution.
            # The block metadata stacks: attribute list(s), an anchor and a
            # block title may all precede the image macro.
            IMAGE_BLOCK_ATTRIBUTE_LINE = /\A\[([^\]]*)\]\s*\z/.freeze
            IMAGE_BLOCK_LINE = /\Aimage::([^\[]+)\[/.freeze
            IMAGE_BLOCK_ANCHOR_LINE = /\A\[\[[^\]]+\]\]\s*\z/.freeze
            IMAGE_BLOCK_TITLE_LINE = /\A\.[^\s.]/.freeze

            # A block image macro's positional attributes (`alt,width,height`)
            # and named attributes: the parser reads the second positional
            # entry as the caption and drops the rest, so read the macro
            # arguments from the source itself.
            IMAGE_MACRO_LINE = /\A[ \t]*image::([^\[]+)\[([^\]]*)\][ \t]*\z/.freeze

            def apply_image_macro_attributes(core, texts)
              records = image_macro_records(texts)
              return if records.empty?

              collect_nodes(core, ::Ceradoc::CoreModel::Image).each do |node|
                next if node.inline

                queue = records[node.src.to_s]
                next if queue.nil? || queue.empty?

                apply_image_macro_record(node, queue.shift)
              end
            end

            def image_macro_records(texts)
              records = Hash.new { |hash, key| hash[key] = [] }
              Array(texts).each do |text|
                text = text.to_s
                next unless text.include?("image::")

                text.each_line do |line|
                  match = IMAGE_MACRO_LINE.match(line.chomp)
                  next unless match

                  src = match[1].to_s.strip
                  records[src] << image_macro_record(match[2].to_s)
                end
              end
              records
            end

            def image_macro_record(attrs)
              positional = []
              named = {}
              split_attribute_tokens(attrs).each do |token|
                token = token.strip
                next if token.empty?

                keyword_match = /\A([A-Za-z][\w-]*)=(.*)\z/m.match(token)
                if keyword_match && !quoted_token?(token)
                  named[keyword_match[1].downcase] =
                    unquoted_macro_value(keyword_match[2])
                else
                  positional << unquoted_macro_value(token)
                end
              end
              {
                alt: positional[0],
                width: positional[1],
                height: positional[2],
                named: named,
                positional_count: positional.length,
              }
            end

            def quoted_token?(token)
              token.start_with?('"', "'")
            end

            def unquoted_macro_value(value)
              text = value.to_s.strip
              if text.length >= 2 &&
                  ((text.start_with?('"') && text.end_with?('"')) ||
                   (text.start_with?("'") && text.end_with?("'")))
                return text[1...-1].gsub(/\\(["'])/, '\1')
              end
              text
            end

            def apply_image_macro_record(node, record)
              named = record[:named]
              width = named["width"] || record[:width]
              height = named["height"] || record[:height]
              alt = named.key?("alt") ? named["alt"] : record[:alt]
              node.width = width.to_s if width && !width.to_s.empty?
              node.height = height.to_s if height && !height.to_s.empty?
              node.alt = alt.to_s unless alt.nil?
              applied_image_macro_named_attributes(node, named)
              if node.caption.to_s != "" &&
                  [record[:width], record[:height]].compact
                    .map(&:to_s).include?(node.caption.to_s)
                node.caption = nil
              end
            end

            # The remaining named macro attributes (e.g. `titleattr`) stay
            # on the node, as Asciidoctor keeps them, so the builder reads
            # them like the block attribute list's attributes.
            def applied_image_macro_named_attributes(node, named)
              named.each do |key, value|
                next if %w(width height alt).include?(key)
                next unless node.attr(key).nil?

                node.set_attr(key, value)
              end
            end

            private_constant :IMAGE_MACRO_LINE

            def image_block_attributes(texts)
              records = Hash.new { |hash, key| hash[key] = [] }
              texts.each do |text|
                lines = text.to_s.lines.map(&:chomp)
                index = 0
                while index < lines.size
                  attr = IMAGE_BLOCK_ATTRIBUTE_LINE.match(lines[index])
                  unless attr
                    index += 1
                    next
                  end

                  options, image, last = image_block_options(attr, lines, index)
                  if image
                    records[image[1].strip] << options
                    index = last + 1
                  else
                    index += 1
                  end
                end
              end
              records
            end

            # The attribute list(s) stacked before an image macro, through
            # any intervening block anchor and block title, apply to the
            # image block. Returns the options, the image match and the last
            # consumed line index.
            def image_block_options(attr, lines, index)
              options = block_attribute_options(attr[1])
              title = false
              cursor = index + 1
              while cursor < lines.size
                line = lines[cursor]
                if (stacked = IMAGE_BLOCK_ATTRIBUTE_LINE.match(line))
                  options = options.merge(block_attribute_options(stacked[1]))
                elsif IMAGE_BLOCK_ANCHOR_LINE.match?(line)
                  nil
                elsif !title && IMAGE_BLOCK_TITLE_LINE.match?(line)
                  title = true
                elsif (image = IMAGE_BLOCK_LINE.match(line))
                  return [options, image, cursor]
                else
                  return [nil, nil, nil]
                end
                cursor += 1
              end
              [nil, nil, nil]
            end

            def block_attribute_options(content)
              options = {}
              split_attribute_tokens(content).each do |token|
                token = token.strip
                next if token.empty?

                if token.include?("%")
                  style, *flags = token.split("%")
                  options["style"] = style unless style.empty?
                  flags.each do |flag|
                    flag.split(".").each do |option|
                      options[option] = "true" unless option.empty?
                    end
                  end
                elsif token.include?("=")
                  key, value = token.split("=", 2)
                  key = key.strip
                  value = value.strip.sub(/\A(["'])(.*)\1\z/m, "\\2")
                  options[key] = value unless key.empty?
                end
              end
              options
            end

            def split_attribute_tokens(content)
              tokens = []
              current = +""
              quote = nil
              content.each_char do |char|
                if quote
                  current << char
                  quote = nil if char == quote
                elsif char == '"' || char == "'"
                  quote = char
                  current << char
                elsif char == ","
                  tokens << current
                  current = +""
                else
                  current << char
                end
              end
              tokens << current unless current.empty?
              tokens
            end

            def apply_image_block_attributes(core, records)
              return if records.empty?

              collect_nodes(core, ::Ceradoc::CoreModel::Image).each do |node|
                queue = records[node.src.to_s]
                next if queue.nil? || queue.empty?

                queue.shift.each do |key, value|
                  next unless node.attr(key).nil?

                  node.set_attr(key, value)
                  assign_image_field(node, key, value)
                end
              end
            end

            def assign_image_field(node, key, value)
              case key
              when "alt"
                node.alt = value if node.alt.to_s.empty?
              when "caption"
                node.caption = value if node.caption.to_s.empty?
              when "role"
                node.role = value if node.role.to_s.empty?
              when "width"
                node.width = value if node.width.to_s.empty?
              when "height"
                node.height = value if node.height.to_s.empty?
              when "link"
                node.link = value if node.link.to_s.empty?
              end
            end

            # AsciiDoc requires a blank line before a list: a list marker
            # line directly after a paragraph line continues that paragraph
            # (Asciidoctor keeps the marker lines as paragraph text). The
            # CoreModel parser splits them into a paragraph and a list;
            # restore the paragraph by appending the items' inline content,
            # with the source markers as text, and dropping the list.
            def paragraph_continuations(parsed, core)
              continuations = parsed_continuations(parsed)
              return if continuations.empty?

              each_child_list(core) do |parent, attribute, children|
                updated, changed = absorb_continuations(children,
                                                        continuations)
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            def absorb_continuations(children, continuations)
              updated = []
              changed = false
              index = 0
              while index < children.size
                child = children[index]
                following = children[index + 1]
                record = if child.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                           continuations[child.source_line.to_i]
                         end
                if record &&
                    record[:text] != "+" &&
                    following.is_a?(::Ceradoc::CoreModel::ListBlock) &&
                    following.source_line.to_i == record[:list_line] &&
                    child.content.to_s.strip == record[:text]
                  merge_continuation(child, following, record[:markers])
                  updated << child
                  index += 2
                  changed = true
                else
                  updated << child
                  index += 1
                end
              end
              [updated, changed]
            end

            # A wrapped paragraph line beginning with a year and a period
            # (`2016. Ambiguities ...`) is parsed as an ordered list by the
            # native parser even though AsciiDoc requires a blank line
            # before a list; restore the paragraph continuation.
            def year_list_continuations(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? do |child|
                  child.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                end
                next unless children.any? do |child|
                  child.is_a?(::Ceradoc::CoreModel::ListBlock)
                end

                updated = []
                changed = false
                children.each do |child|
                  if mergeable_year_list?(updated.last, child)
                    merge_year_list(updated.last, child)
                    changed = true
                  else
                    updated << child
                  end
                end
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            def mergeable_year_list?(previous, list)
              return false unless previous.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
              return false unless list.is_a?(::Ceradoc::CoreModel::ListBlock)
              return false unless list.marker_type.to_s == "ordered"

              items = Array(list.items)
              return false unless items.size == 1

              /\A(?:19|20)\d{2}\.\z/.match?(
                items.first.marker.to_s.strip,
              )
            end

            def merge_year_list(paragraph, list)
              item = Array(list.items).first
              marker = item.marker.to_s.strip
              previous = Array(paragraph.children)
              children = if previous.empty?
                           text = paragraph.content.to_s
                           text.empty? ? [] : [
                             ::Ceradoc::CoreModel::TextContent.new(text: text),
                           ]
                         else
                           previous.dup
                         end
              appended = +" #{marker} "
              children << ::Ceradoc::CoreModel::TextContent.new(
                text: " #{marker} ",
              )
              item_children = Array(item.children)
              if item_children.empty?
                text = item.content.to_s
                children << ::Ceradoc::CoreModel::TextContent.new(text: text)
                appended << text
              else
                item_children.each do |child|
                  children << child
                  appended << child_flat_text(child)
                end
              end
              paragraph.children = children
              paragraph.content = "#{paragraph.content}#{appended}"
            end

            # The parsed paragraphs directly followed by a list with no
            # blank line between: paragraph source line => the paragraph's
            # text, the list's source line and the item markers.
            def parsed_continuations(parsed)
              found = {}
              each_parsed_list(parsed) do |blocks|
                blocks.each_cons(2) do |first, second|
                  next unless first.is_a?(::Ceradoc::AsciiDoc::Model::Paragraph)
                  next unless second.is_a?(::Ceradoc::AsciiDoc::Model::List::Unordered) ||
                    second.is_a?(::Ceradoc::AsciiDoc::Model::List::Ordered)

                  next unless second.source_line.to_i ==
                    parsed_end_line(first) + 1

                  found[first.source_line.to_i] = {
                    text: parsed_flat_text(first).strip,
                    list_line: second.source_line.to_i,
                    markers: parsed_item_markers(second),
                  }
                end
              end
              found
            end

            def each_parsed_list(node, seen = {}.compare_by_identity, &blk)
              return if node.nil? || seen[node]
              if node.is_a?(Array)
                node.each { |child| each_parsed_list(child, seen, &blk) }
                return
              end
              return unless node.is_a?(Lutaml::Model::Serializable)

              seen[node] = true
              WalkableAttributes.names(node.class).each do |name|
                next if name == :parent || CHILD_LIST_SKIP.include?(name)

                value = begin node.public_send(name) rescue nil end
                next unless value.is_a?(Array)

                yield value if value.size > 1 && value.all? do |child|
                  child.is_a?(Lutaml::Model::Serializable)
                end
                each_parsed_list(value, seen, &blk)
              end
            end

            def parsed_end_line(node, seen = {}.compare_by_identity)
              return 0 if node.nil? || seen[node]
              if node.is_a?(Array)
                seen[node] = true
                return node.map { |child| parsed_end_line(child, seen) }.max || 0
              end
              return 0 unless node.is_a?(Lutaml::Model::Serializable)

              seen[node] = true
              lines = [node.respond_to?(:source_line) ? node.source_line.to_i : 0]
              WalkableAttributes.names(node.class).each do |name|
                next if name == :parent || CHILD_LIST_SKIP.include?(name)

                value = begin node.public_send(name) rescue nil end
                next unless value.is_a?(Array) ||
                  value.is_a?(Lutaml::Model::Serializable)

                lines << parsed_end_line(value, seen)
              end
              lines.max
            end

            def parsed_flat_text(node, out = +"")
              if node.is_a?(Array)
                node.each { |child| parsed_flat_text(child, out) }
                return out
              end
              if node.is_a?(String)
                out << node
                return out
              end
              return out unless node.is_a?(Lutaml::Model::Serializable)

              if node.is_a?(::Ceradoc::AsciiDoc::Model::Inline::Macro)
                out << node.text.to_s
                return out
              end
              if node.is_a?(
                ::Ceradoc::AsciiDoc::Model::Inline::CrossReference
              )
                out << Array(node.args).first.to_s
                return out
              end
              value = begin node.content rescue nil end
              case value
              when String then out << value
              when Array then parsed_flat_text(value, out)
              end
              out
            end

            def parsed_item_markers(list)
              Array(list.items).map do |item|
                marker = item.respond_to?(:marker) ? item.marker.to_s : ""
                if marker.empty? && list.respond_to?(:prefix)
                  marker = list.prefix.to_s
                end
                marker.strip
              end
            end

            def merge_continuation(paragraph, list, markers)
              children = Array(paragraph.children).dup
              appended = +""
              Array(list.items).each_with_index do |item, index|
                marker = Array(markers)[index].to_s
                prefix = marker.empty? ? " " : " #{marker} "
                children << ::Ceradoc::CoreModel::TextContent.new(text: prefix)
                appended << prefix
                Array(item.children).each do |child|
                  children << child
                  appended << child_flat_text(child)
                end
              end
              paragraph.children = children
              paragraph.content = "#{paragraph.content}#{appended}"
            end

            def child_flat_text(child)
              case child
              when ::Ceradoc::CoreModel::TextContent
                child.text.to_s
              when ::Ceradoc::CoreModel::CrossReferenceElement
                xref_flat_text(child)
              when ::Ceradoc::CoreModel::InlineElement
                if Array(child.children).empty?
                  child.content.to_s
                else
                  Array(child.children).map do |c|
                    child_flat_text(c)
                  end.join
                end
              else
                child.respond_to?(:flat_text) ? child.flat_text.to_s : ""
              end
            end

            # The text a cross-reference displays, as the builder emits it:
            # an xref whose content is just its target has no display text.
            def xref_flat_text(child)
              children = Array(child.children)
              content = child.content.to_s
              return content if children.empty? && content != child.target.to_s

              children.map { |c| child_flat_text(c) }.join
            end

            # A hard line break (` +` at the end of a line) inside an
            # AsciiDoc list item: the CoreModel normally carries the break
            # elements itself; when it flattens the item into one run, split
            # the run back into lines and insert the line break element.
            def list_item_breaks(parsed, core)
              originals = collect_nodes(
                parsed, ::Ceradoc::AsciiDoc::Model::List::Item,
              )
              originals.empty? and return
              converted = collect_nodes(core,
                                        ::Ceradoc::CoreModel::ListItem)

              Pairing.pair(originals, converted).each do |original, item|
                lines = parsed_item_lines(original)
                breaks = parsed_item_breaks(original)
                next if breaks.empty?
                next if item_break_elements?(item)

                split_item_at_breaks(item, lines, breaks)
              end
            end

            # The CoreModel item already carries its hard line breaks: its
            # children hold the HardLineBreakElement nodes, so the flattened
            # run the split repairs is not there.
            def item_break_elements?(item)
              Array(item.children).any? do |child|
                child.is_a?(::Ceradoc::CoreModel::HardLineBreakElement)
              end
            end

            def parsed_item_lines(item)
              Array(item.content).map do |line|
                parsed_flat_text(line).to_s
              end
            end

            def parsed_item_breaks(item)
              Array(item.content).each_index.select do |index|
                line = item.content[index]
                line.respond_to?(:source_line) && line.source_line.nil?
              end
            end

            def split_item_at_breaks(item, lines, breaks)
              cut_positions = []
              offset = 0
              lines.each_with_index do |text, index|
                offset += text.length
                cut_positions << offset if breaks.include?(index)
                offset += 1
              end

              new_children = []
              position = 0
              cut_index = 0
              skip_space = false
              Array(item.children).each do |child|
                flat = child_flat_text(child)
                length = flat.length
                while cut_index < cut_positions.size &&
                    cut_positions[cut_index] == position
                  new_children << ::Ceradoc::CoreModel::HardLineBreakElement.new
                  cut_index += 1
                  skip_space = true
                end
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  text = child.text.to_s
                  start = 0
                  start += 1 if skip_space && text.start_with?(" ")
                  skip_space = false
                  while cut_index < cut_positions.size &&
                      cut_positions[cut_index] <= position + text.length
                    cut = cut_positions[cut_index] - position
                    segment = text[start...cut]
                    new_children << ::Ceradoc::CoreModel::TextContent.new(text: segment) unless segment.empty?
                    new_children << ::Ceradoc::CoreModel::HardLineBreakElement.new
                    start = cut
                    if start >= text.length
                      skip_space = true
                    elsif text[start] == " "
                      start += 1
                    end
                    cut_index += 1
                  end
                  tail = text[start..].to_s
                  new_children << ::Ceradoc::CoreModel::TextContent.new(text: tail) unless tail.empty?
                else
                  new_children << child
                  if cut_index < cut_positions.size &&
                      cut_positions[cut_index] == position + length
                    new_children << ::Ceradoc::CoreModel::HardLineBreakElement.new
                    cut_index += 1
                    skip_space = true
                  end
                end
                position += length
              end
              if cut_index.positive?
                item.children = new_children
                item.content = lines.join(" ")
              end
            end

            # A nested list (`..` under `*`, `**` under `*`) reaches the
            # CoreModel as a sibling list block: the item marker's run
            # length is its nesting level, so attach each deeper list to
            # the last item of the list before it.
            def nested_lists(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? do |child|
                  child.is_a?(::Ceradoc::CoreModel::ListBlock)
                end

                updated = nest_list_siblings(children)
                parent.public_send("#{attribute}=", updated) if updated
              end
            end

            def nest_list_siblings(children)
              changed = false
              result = []
              stack = []
              children.each do |child|
                if child.is_a?(::Ceradoc::CoreModel::ListBlock)
                  family = list_marker_family(child)
                  type = child.marker_type.to_s
                  depth = list_depth(child)
                  ancestor = stack.rindex do |entry|
                    entry[1] == family && entry[2] == type &&
                      !separate_styled_list?(entry[0], child)
                  end
                  if ancestor
                    outer = stack[ancestor][0]
                    outer.items = Array(outer.items) + Array(child.items)
                    stack = stack[0..ancestor]
                    changed = true
                    next
                  end
                  same_root = result.any? do |entry|
                    entry.is_a?(::Ceradoc::CoreModel::ListBlock) &&
                      entry.marker_type.to_s == type &&
                      list_marker_family(entry) == family
                  end
                  different_type = !stack.empty? && !same_root &&
                    (type != stack.last[2] || family != stack.last[1])
                  if !stack.empty? &&
                      !separate_styled_list?(stack.last[0], child) &&
                      (depth > stack.last[3] || different_type)
                    attach_nested_list(stack.last[0], child)
                    stack << [child, family, type, depth]
                    changed = true
                    next
                  end
                  stack.pop while !stack.empty? &&
                    (depth <= stack.last[3] ||
                     separate_styled_list?(stack.last[0], child))
                  if stack.empty?
                    result << child
                  else
                    attach_nested_list(stack.last[0], child)
                    changed = true
                  end
                  stack << [child, family, type, depth]
                else
                  stack.clear
                  result << child
                end
              end
              changed ? result : nil
            end

            def list_marker_family(list)
              marker_family(Array(list.items).first&.marker.to_s)
            end

            # A deeper-marker list introduced by its own block attribute list
            # after a blank line starts a new sibling list, as Asciidoctor
            # breaks the nesting there; without the blank line (or without an
            # attribute list) the deeper list nests under the last item.
            def separate_styled_list?(previous, child)
              return false if Array(child.element_attributes).empty?

              last_item = Array(previous.items).last
              line = last_item&.source_line
              child_line = child.source_line
              return false unless line && child_line

              child_line.to_i > line.to_i + 1
            end

            def attach_nested_list(list, nested)
              item = Array(list.items).last
              return unless item

              item.children = Array(item.children) + [nested]
            end

            def list_depth(list)
              marker = Array(list.items).first&.marker.to_s
              marker.match?(/\A[*.]+\z/) ? marker.length : 1
            end

            # AsciiDoc comment lines inside a table cell's raw text are
            # dropped by the legacy parser; the CoreModel keeps them.
            COMMENT_LINE = /\A\s*\/\/(?!\/)/.freeze

            def table_cell_comments(core)
              each_child_list(core) do |_parent, _attribute, children|
                children.each do |cell|
                  next unless cell.is_a?(::Ceradoc::CoreModel::TableCell)
                  next if %w[literal source l s].include?(cell.style.to_s)

                  strip_cell_comments(cell)
                end
              end
            end

            def strip_cell_comments(cell)
              original = Array(cell.children)
              return unless original.any? do |child|
                child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  COMMENT_LINE.match?(child.text.to_s)
              end

              updated = original.filter_map do |child|
                next child unless child.is_a?(::Ceradoc::CoreModel::TextContent)

                text = child.text.to_s
                next child unless text.match?(COMMENT_LINE)
                lines = text.lines.reject { |line| line.match?(COMMENT_LINE) }
                next if lines.join.empty?
                child.text = lines.join
                child
              end
              cell.children = updated if updated != original
              return unless updated != original

              cell.content = updated.map do |child|
                child.is_a?(::Ceradoc::CoreModel::TextContent) ? child.text.to_s : ""
              end.join
            end

            # A block role (`[.svgmap]` on an example block, ...): the
            # AsciiDoc parse model keeps the block attribute list, the
            # CoreModel drops the role of an example block; restore it as
            # the block's `role` element attribute.
            def block_roles(parsed, core)
              originals = collect_nodes(
                parsed, ::Ceradoc::AsciiDoc::Model::Block::Example,
              )
              originals.empty? and return
              converted = collect_nodes(core,
                                        ::Ceradoc::CoreModel::ExampleBlock)

              Pairing.pair(originals, converted).each do |original, node|
                role = attribute_role(original.attributes)
                node.set_attr("role", role) if role
                token = Array(original.attributes&.positional).first&.value
                  .to_s.strip
                style = token.split("%", 2).first.to_s.strip
                node.set_attr("style", style) if style == "pseudocode"
                copy_block_options(original.attributes, node)
              end
            end

            # Block options in the positional token (`[example%collapsible]`):
            # restored as boolean block attributes on the paired CoreModel
            # block.
            def copy_block_options(attrs, node)
              token = Array(attrs&.positional).first&.value.to_s.strip
              token.split("%").drop(1).each do |option|
                node.set_attr(option, "true") unless option.empty?
              end
            end

            # The role list of a block attribute list: the `.role`/`#id.role`
            # positional shorthand and a `role=` named attribute.
            def attribute_role(attrs)
              roles = []
              token = Array(attrs&.positional).first&.value.to_s.strip
              if token.start_with?(".", "#")
                before, _, after = token.partition("#")
                roles << (after.empty? ? before.tr(".", " ") : after.partition(".").last.tr(".", " ")).strip
              end
              named = Array(attrs&.named).find { |attr| attr.name.to_s == "role" }
              Array(named&.value).each do |value|
                roles << unquote_attribute(value)
              end
              roles = roles.join(" ").split(/\s+/).reject(&:empty?)
              roles.join(" ") unless roles.empty?
            end

            # Resolve the AsciiDoc parse model's includes too, so the
            # block-level rules pair its nodes with the resolved CoreModel.
            def resolve_parsed(parsed, base_dir, root: base_dir,
                               model_cache: nil)
              ParsedIncludes.resolve(parsed, base_dir, root: root,
                                     model_cache: model_cache)
            rescue StandardError
              parsed
            end

            # The AsciiDoc block attribute lists Ceradoc's AsciiDoc parse
            # model keeps and the CoreModel drops: the paragraph `[align=]`
            # and `.variant-title` roles, the list styles, and the table
            # options/cols. The attributes are restored on the paired
            # CoreModel nodes.
            ATTR_SOURCE_CLASSES = [
              ::Ceradoc::AsciiDoc::Model::Paragraph,
              ::Ceradoc::AsciiDoc::Model::List::Core,
              ::Ceradoc::AsciiDoc::Model::List::Definition,
              ::Ceradoc::AsciiDoc::Model::Table,
              ::Ceradoc::AsciiDoc::Model::Image::BlockImage,
              ::Ceradoc::AsciiDoc::Model::Image::InlineImage,
              ::Ceradoc::AsciiDoc::Model::Block::Example,
              ::Ceradoc::AsciiDoc::Model::Block::SourceCode,
              ::Ceradoc::AsciiDoc::Model::Block::Listing,
              ::Ceradoc::AsciiDoc::Model::Block::Open,
            ].freeze
            ATTR_CORE_CLASSES = [
              ::Ceradoc::CoreModel::ParagraphBlock,
              ::Ceradoc::CoreModel::ListBlock,
              ::Ceradoc::CoreModel::DefinitionList,
              ::Ceradoc::CoreModel::Table,
              ::Ceradoc::CoreModel::Image,
              ::Ceradoc::CoreModel::AnnotationBlock,
              ::Ceradoc::CoreModel::SourceBlock,
              ::Ceradoc::CoreModel::ListingBlock,
            ].freeze
            private_constant :ATTR_SOURCE_CLASSES, :ATTR_CORE_CLASSES

            def block_attributes(parsed, core)
              source = attribute_source_groups(parsed)
              target = attribute_target_groups(core)
              copy_paragraph_attributes(
                source[:paragraph], target[:paragraph],
              )
              copy_paired_attributes(
                source[:list], target[:list],
              )
              copy_paired_attributes(
                source[:definition], target[:definition],
              )
              copy_table_attributes(source[:table], target[:table])
              copy_image_attributes(source[:image], target[:image])
              copy_note_attributes(source[:example], target[:annotation])
              copy_sourcecode_attributes(
                source[:sourcecode], target[:sourcecode],
              )
            end

            # One traversal of the parse model and one of the CoreModel for
            # every block attribute recovery pass: each pass previously
            # walked both trees for its own node classes.
            def attribute_source_groups(parsed)
              nodes = []
              collect_source_blocks(parsed, ATTR_SOURCE_CLASSES, nodes)
              groups = Hash.new { |h, k| h[k] = [] }
              nodes.each do |node|
                groups[:paragraph] << node if node.is_a?(
                  ::Ceradoc::AsciiDoc::Model::Paragraph,
                )
                groups[:list] << node if node.is_a?(
                  ::Ceradoc::AsciiDoc::Model::List::Core,
                )
                groups[:definition] << node if node.is_a?(
                  ::Ceradoc::AsciiDoc::Model::List::Definition,
                )
                groups[:table] << node if node.is_a?(
                  ::Ceradoc::AsciiDoc::Model::Table,
                )
                groups[:image] << node if node.is_a?(
                  ::Ceradoc::AsciiDoc::Model::Image::BlockImage,
                ) || node.is_a?(
                  ::Ceradoc::AsciiDoc::Model::Image::InlineImage,
                )
                groups[:example] << node if node.is_a?(
                  ::Ceradoc::AsciiDoc::Model::Block::Example,
                )
                if node.is_a?(::Ceradoc::AsciiDoc::Model::Block::SourceCode) ||
                    node.is_a?(::Ceradoc::AsciiDoc::Model::Block::Listing) ||
                    node.is_a?(::Ceradoc::AsciiDoc::Model::Block::Open)
                  groups[:sourcecode] << node
                end
              end
              groups
            end

            def attribute_target_groups(core)
              nodes = []
              collect_core_blocks(core, ATTR_CORE_CLASSES, nodes)
              groups = Hash.new { |h, k| h[k] = [] }
              nodes.each do |node|
                groups[:paragraph] << node if node.is_a?(
                  ::Ceradoc::CoreModel::ParagraphBlock,
                )
                groups[:list] << node if node.is_a?(
                  ::Ceradoc::CoreModel::ListBlock,
                )
                groups[:definition] << node if node.is_a?(
                  ::Ceradoc::CoreModel::DefinitionList,
                )
                groups[:table] << node if node.is_a?(
                  ::Ceradoc::CoreModel::Table,
                )
                groups[:image] << node if node.is_a?(
                  ::Ceradoc::CoreModel::Image,
                )
                groups[:annotation] << node if node.is_a?(
                  ::Ceradoc::CoreModel::AnnotationBlock,
                )
                if node.is_a?(::Ceradoc::CoreModel::SourceBlock) ||
                    node.is_a?(::Ceradoc::CoreModel::ListingBlock)
                  groups[:sourcecode] << node
                end
              end
              groups
            end

            def copy_sourcecode_attributes(source, target)
              source = source.select do |original|
                next true unless original.is_a?(
                  ::Ceradoc::AsciiDoc::Model::Block::Open,
                )

                token = Array(parsed_attribute_list(original)&.positional)
                  .first&.value.to_s.strip
                token.split("%").first == "source"
              end
              Pairing.pair(source, target).each do |original, node|
                copy_attribute_list(parsed_attribute_list(original), node)
              end
            end

            # An AsciiDoc block anchor `[[id,reftext]]`: the CoreModel keeps
            # the reftext in the node id, while the rendered anchor is the
            # id alone.
            def anchor_reftext_ids(core)
              seen = {}.compare_by_identity
              stack = [core]
              names_cache = {}
              until stack.empty?
                current = stack.pop
                next if current.nil? || seen[current]

                seen[current] = true
                if current.is_a?(Array)
                  current.reverse_each do |child|
                    stack << child if child.is_a?(Array) ||
                      child.is_a?(Lutaml::Model::Serializable)
                  end
                  next
                end
                next unless current.is_a?(Lutaml::Model::Serializable)

                if current.is_a?(::Ceradoc::CoreModel::Base)
                  id = current.id.to_s
                  if id.include?(",")
                    anchor = id.split(",", 2).first.strip
                    current.id = anchor unless anchor.empty?
                  end
                end
                names = names_cache[current.class] ||=
                  WalkableAttributes.names(current.class)
                names.reverse_each do |name|
                  next if CHILD_LIST_SKIP.include?(name)

                  value = current.public_send(name)
                  if value.is_a?(Array)
                    value.reverse_each do |child|
                      stack << child if child.is_a?(Array) ||
                        child.is_a?(Lutaml::Model::Serializable)
                    end
                  elsif value.is_a?(Lutaml::Model::Serializable)
                    stack << value
                  end
                end
              end
              core
            end

            # The legacy formula cleanup moves a "where" paragraph and the
            # definitions it introduces into the formula as its key. The
            # introducer is a localized document label, so the source hint is
            # matched against the registered i18n packs rather than an
            # English literal; the definitions are either a definition list
            # (`symbol:: is ...`) or an unordered list of definitions.
            def formula_keys(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? { |child| formula_block_node?(child) }

                updated, changed = absorb_formula_keys(children)
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            def absorb_formula_keys(children)
              updated = []
              changed = false
              index = 0
              while index < children.size
                child = children[index]
                unless formula_block_node?(child)
                  updated << child
                  index += 1
                  next
                end
                where = children[index + 1]
                list = children[index + 2]
                if formula_where_paragraph?(where) &&
                    formula_where_list?(list)
                  list.set_attr("key", "true")
                  updated << child << list
                  index += 3
                  changed = true
                else
                  updated << child
                  index += 1
                end
              end
              [updated, changed]
            end

            def formula_where_paragraph?(node)
              return false unless node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

              label = normalize_formula_where_label(node.content)
              !label.empty? && formula_where_labels.include?(label)
            end

            def normalize_formula_where_label(text)
              text.to_s.strip.sub(/[\p{P}\p{S}\s]+\z/u, "").downcase
            end

            def formula_where_labels
              labels = Metanorma::Document::Builder::Labels.default
              (%w[where where_one].flat_map do |key|
                labels.all_values(key)
              end).map { |value| normalize_formula_where_label(value) }
                     .reject(&:empty?).uniq
            end

            def formula_where_list?(list)
              return true if list.is_a?(::Ceradoc::CoreModel::DefinitionList)
              return false unless list.is_a?(::Ceradoc::CoreModel::ListBlock)
              return false unless list.marker_type.to_s == "unordered"

              !Array(list.items).empty?
            end

            def formula_block_node?(node)
              node.is_a?(::Ceradoc::CoreModel::StemBlock) ||
                (node.is_a?(::Ceradoc::CoreModel::PassBlock) &&
                  !node.attr("stem").to_s.empty?)
            end

            # The AsciiDoc parser leaves callout markers as text inside the
            # source block and the `<n> annotation` paragraphs as ordinary
            # paragraphs; restore the Callout records the model builder
            # renders as callout references and annotations.
            CALL_OUT_ANNOTATION = /\A\s*<(\d+)>\s*(.*)\z/m.freeze

            def source_callouts(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? do |child|
                  child.is_a?(::Ceradoc::CoreModel::SourceBlock) &&
                    Array(child.callouts).empty?
                end
                next unless children.any? do |child|
                  child.is_a?(::Ceradoc::CoreModel::ParagraphBlock) &&
                    CALL_OUT_ANNOTATION.match?(child.content.to_s)
                end

                updated, changed = absorb_source_callouts(children)
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            def absorb_source_callouts(children)
              updated = []
              changed = false
              index = 0
              while index < children.size
                child = children[index]
                unless child.is_a?(::Ceradoc::CoreModel::SourceBlock) &&
                    Array(child.callouts).empty?
                  updated << child
                  index += 1
                  next
                end
                callouts, following = source_callouts_after(children, index)
                if callouts.empty?
                  updated << child
                  index += 1
                  next
                end
                child.callouts = callouts
                updated << child
                index = following
                changed = true
              end
              [updated, changed]
            end

            def source_callouts_after(children, index)
              callouts = []
              position = index + 1
              while position < children.size
                node = children[position]
                break unless node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

                match = CALL_OUT_ANNOTATION.match(node.content.to_s)
                break unless match

                callouts << ::Ceradoc::CoreModel::Callout.new(
                  index: match[1].to_i, content: match[2].strip,
                )
                position += 1
              end
              [callouts, position]
            end

            def copy_image_attributes(source, target)
              Pairing.pair(source, target).each do |original, node|
                copy_attribute_list(parsed_attribute_list(original), node)
                # The block anchor the CoreModel drops survives on the
                # parse model's image block.
                node.id = original.id if node.id.to_s.empty? &&
                  !original.id.to_s.empty?
              end
            end

            # The notation of a delimited note (`[NOTE,keep-separate=true]`)
            # lives on the AsciiDoc parse model's attribute list; restore its
            # named attributes on the paired annotation block.
            def copy_note_attributes(originals, converted)
              originals = originals.select do |node|
                list = parsed_attribute_list(node)
                next false unless list

                tokens = Array(list.positional).map { |attr| attr.value.to_s }
                tokens.any? { |token| NOTE_TYPES.include?(token.upcase) } ||
                  Array(list.named).any? do |attr|
                    attr.name.to_s == "keep-separate"
                  end
              end
              return if originals.empty?

              originals.each do |original|
                target = converted.find do |node|
                  note_attribute_target?(original, node)
                end or next
                copy_named_attribute_list(parsed_attribute_list(original),
                                          target)
              end
            end

            def note_attribute_target?(original, node)
              return false unless node.source_line == original.source_line

              signature = note_signature(parsed_note_text(original))
              candidate = note_signature(node.content)
              signature.empty? || candidate.start_with?(signature) ||
                signature.start_with?(candidate)
            end

            def parsed_note_text(node)
              Array(node.lines).map do |line|
                next "" unless line.is_a?(::Ceradoc::AsciiDoc::Model::TextElement)

                content = line.content
                content.is_a?(Array) ? content.map(&:to_s).join : content.to_s
              end.join(" ")
            end

            def note_signature(text)
              text.to_s.gsub(/[^A-Za-z0-9]/, "").downcase[0, 24].to_s
            end

            def copy_named_attribute_list(list, node)
              return if list.nil? || node.nil?

              Array(list.named).each do |attr|
                value = Array(attr.value).map(&:to_s).join(",")
                value = value.sub(/\A(["'])(.*)\1\z/m, "\\2")
                node.set_attr(attr.name.to_s, value) unless value.empty?
              end
            end

            # The Ceradoc CoreModel leaves a single-line `NOTE:` paragraph as
            # literal text in some containers (inside a quote, a list item or
            # next to a block delimiter); restore the annotation block the
            # AsciiDoc source declares.
            def literal_notes(node)
              # Inline content (a footnote body, a link's text) is never a
              # block container: a `NOTE:` line there is literal text.
              return if node.is_a?(::Ceradoc::CoreModel::InlineElement)

              if node.is_a?(::Ceradoc::CoreModel::ListBlock)
                Array(node.items).each { |item| literal_notes(item) }
                return
              end
              return unless node.is_a?(::Ceradoc::CoreModel::HasChildren)

              children = node.children
              return unless children.is_a?(Array)

              children.each_with_index do |child, index|
                if literal_note_paragraph?(child)
                  children[index] = literal_note_block(child)
                else
                  literal_notes(child)
                end
              end
              return unless node.is_a?(::Ceradoc::CoreModel::ListItem)

              literal_notes(node.nested_list) if node.nested_list
            end

            def literal_note_paragraph?(node)
              node.is_a?(::Ceradoc::CoreModel::ParagraphBlock) &&
                /\ANOTE:\s+/.match?(node.content.to_s)
            end

            def literal_note_block(paragraph)
              paragraph.content = paragraph.content.to_s.sub(/\ANOTE:\s+/, "")
              first = Array(paragraph.children).find do |child|
                child.is_a?(::Ceradoc::CoreModel::TextContent)
              end
              if first
                first.text = first.text.to_s.sub(/\ANOTE:\s+/, "")
              end
              ::Ceradoc::CoreModel::AnnotationBlock.new(
                annotation_type: "NOTE",
                source_line: paragraph.source_line,
                content: paragraph.content,
                children: [paragraph],
              )
            end

            # The block attribute lists of paragraphs at any depth: a
            # `[example]` or `[NOTE]` paragraph nested in an open block, a
            # list item, a table cell or an example keeps its style on the
            # AsciiDoc parse model while the CoreModel drops it. Only
            # paragraphs carrying attributes are matched, by their text:
            # source lines collide across included files, and the two
            # parsers' paragraph sequences differ around nested blocks.
            def copy_paragraph_attributes(source, target)
              by_signature = nil
              target_signatures = nil
              used = {}.compare_by_identity
              unmatched = []
              source.each do |original|
                list = parsed_attribute_list(original)
                next if empty_attribute_list?(list)

                # The target paragraph index and its signatures are only
                # needed once a source paragraph actually carries attributes.
                unless by_signature
                  target_signatures = {}.compare_by_identity
                  by_signature = paragraph_signature_index(
                    target, target_signatures,
                  )
                end
                candidates = by_signature[Pairing.source_signature(original)]
                  .reject { |node| used[node] }
                if candidates.empty?
                  unmatched << [original, list]
                  next
                end
                node = paragraph_match(candidates, original)
                used[node] = true
                copy_attribute_list(list, node)
              end
              unmatched.each do |original, list|
                node = closest_paragraph(
                  original, target, used, target_signatures,
                )
                next unless node

                used[node] = true
                copy_attribute_list(list, node)
              end
            end

            def paragraph_signature_index(target,
                                          signatures = {}.compare_by_identity)
              target.each_with_object(Hash.new { |h, k| h[k] = [] }) do |node, index|
                signatures[node] ||= Pairing.target_signature(node)
                index[signatures[node]] << node
              end
            end

            def empty_attribute_list?(list)
              list.nil? ||
                (Array(list.positional).empty? && Array(list.named).empty?)
            end

            def paragraph_match(candidates, original)
              line = original.source_line
              index = line && candidates.index { |node| node.source_line == line }
              candidates.delete_at(index || 0)
            end

            # An attributed paragraph whose inline markup renders differently
            # in the two models (e.g. quoted monospace around a stem macro):
            # match on the common prefix and suffix of their text signatures.
            # +signatures+ memoizes the target signatures across the
            # unmatched paragraphs: each candidate is scored against every
            # unmatched paragraph, so recomputing its signature per scan
            # dominated the pass on large documents.
            def closest_paragraph(original, targets, used = nil,
                                  signatures = nil)
              signature = Pairing.source_signature(original)
              best = nil
              best_score = 0.0
              targets.each do |node|
                used && used[node] and next

                target_signature = if signatures
                                     signatures[node] ||=
                                       Pairing.target_signature(node)
                                   else
                                     Pairing.target_signature(node)
                                   end
                score = signature_similarity(signature, target_signature)
                line_match = original.source_line &&
                  node.source_line == original.source_line
                next if score < (line_match ? 0.08 : 0.5)

                if score > best_score ||
                    (score == best_score && line_match)
                  best = node
                  best_score = score
                end
              end
              best
            end

            def signature_similarity(left, right)
              return 0.0 if left.empty? || right.empty?

              limit = [left.length, right.length].min
              prefix = 0
              prefix += 1 while prefix < limit &&
                left[prefix] == right[prefix]
              suffix = 0
              while suffix < limit - prefix &&
                  left[left.length - 1 - suffix] ==
                    right[right.length - 1 - suffix]
                suffix += 1
              end
              (prefix + suffix).to_f / [left.length, right.length].max
            end

            def copy_table_attributes(source, target)
              copy_paired_attributes(source, target)
            end

            def copy_paired_attributes(source, target)
              Pairing.pair(source, target).each do |original, node|
                copy_attribute_list(parsed_attribute_list(original), node)
              end
            end

            def parsed_attribute_list(node)
              if node.class.attributes.key?(:attributes)
                node.attributes
              elsif node.class.attributes.key?(:attrs)
                node.attrs
              end
            end

            def copy_attribute_list(list, node)
              return if list.nil? || node.nil?

              named = {}
              Array(list.named).each do |attr|
                value = Array(attr.value).map(&:to_s).join(",")
                value = value.sub(/\A(["'])(.*)\1\z/m, "\\2")
                named[attr.name.to_s] = value unless value.empty?
              end
              Array(list.positional).each_with_index do |attr, index|
                value = attr.value.to_s
                next if value.empty?

                if index.zero? && value.include?("%")
                  style, *options = value.split("%")
                  named["style"] = style unless style.empty? ||
                    named.key?("style")
                  options.each do |option|
                    named[option] = "true" unless option.empty?
                  end
                  next
                end
                key = index.zero? ? "style" : "style#{index + 1}"
                named[key] = value unless named.key?(key)
              end
              named.each { |key, value| node.set_attr(key, value) }
            end

            # Pre-order traversal collecting nodes of the requested
            # classes into +out+. An explicit stack and in-place append:
            # the recursive form allocated a result array per subtree and
            # concatenated it, several times per normalize pass.
            def collect_blocks(node, classes, out, seen, skip_strings)
              stack = [node]
              names_cache = {}
              until stack.empty?
                current = stack.pop
                next if current.nil? || seen[current]

                seen[current] = true
                if current.is_a?(Array)
                  current.reverse_each do |child|
                    if child.is_a?(Array) ||
                        child.is_a?(Lutaml::Model::Serializable)
                      stack << child
                    end
                  end
                  next
                end
                next unless current.is_a?(Lutaml::Model::Serializable)

                out << current if classes.any? { |klass| current.is_a?(klass) }
                names = names_cache[current.class] ||=
                  WalkableAttributes.names(current.class)
                names.reverse_each do |name|
                  next if CHILD_LIST_SKIP.include?(name)
                  next if skip_strings &&
                    (name == :attributes || name == :attrs)

                  value = begin
                    current.public_send(name)
                  rescue StandardError
                    nil
                  end
                  if value.is_a?(Array)
                    value.reverse_each do |child|
                      stack << child if child.is_a?(Array) ||
                        child.is_a?(Lutaml::Model::Serializable)
                    end
                  elsif value.is_a?(Lutaml::Model::Serializable)
                    stack << value
                  end
                end
              end
              out
            end

            def collect_source_blocks(node, classes, out,
                                      seen = {}.compare_by_identity)
              collect_blocks(node, classes, out, seen, true)
            end

            def collect_core_blocks(node, classes, out,
                                    seen = {}.compare_by_identity)
              collect_blocks(node, classes, out, seen, false)
            end

            # A reviewer annotation's block attribute list (reviewer, date,
            # from, to): the AsciiDoc parse model keeps it on the reviewer
            # comment block, the CoreModel ReviewerBlock drops it; restore
            # the attributes on the paired nodes.
            def reviewer_annotations(parsed, core)
              originals = collect_nodes(
                parsed, ::Ceradoc::AsciiDoc::Model::Block::ReviewerComment,
              )
              converted = collect_nodes(
                core, ::Ceradoc::CoreModel::ReviewerBlock,
              )

              Pairing.pair(originals, converted).each do |original, node|
                next unless node

                Array(original.attributes&.named).each do |attr|
                  node.set_attr(attr.name.to_s,
                                Array(attr.value).map(&:to_s).join(","))
                end
              end
            end

            # Where a review bookmark goes: the node and attribute holding
            # the children, and the index of the text run it precedes.
            BookmarkLocation = Struct.new(:owner, :attribute, :index)
            private_constant :BookmarkLocation

            # The CoreModel nodes the legacy bookmark destination does not
            # reach into (Standoc::Review::Review#available_bookmark_destination):
            # comments, annotations, verbatim blocks, stems, figures and
            # the document header.
            BOOKMARK_SKIP = [
              ::Ceradoc::CoreModel::ReviewerBlock,
              ::Ceradoc::CoreModel::CommentBlock,
              ::Ceradoc::CoreModel::CommentLine,
              ::Ceradoc::CoreModel::FrontmatterBlock,
              ::Ceradoc::CoreModel::HeaderElement,
              ::Ceradoc::CoreModel::StemBlock,
              ::Ceradoc::CoreModel::StemElement,
              ::Ceradoc::CoreModel::SourceBlock,
              ::Ceradoc::CoreModel::LiteralBlock,
              ::Ceradoc::CoreModel::PassBlock,
              ::Ceradoc::CoreModel::Image,
            ].freeze
            private_constant :BOOKMARK_SKIP

            # The legacy review cleanup anchors every review annotation to a
            # generated bookmark placed before the first text of the sibling
            # block nearest the annotation: the previous sibling, or the
            # following one when there is none. The bookmark's id and
            # anchor are the annotation's from/to (Standoc::Review::Review
            # #review_set_location).
            def reviewer_bookmarks(core)
              term_sections = term_entry_sections(core)
              each_child_list(core) do |parent, attribute, children|
                inserts = []
                children.each_with_index.to_a.each do |child, index|
                  next unless child.is_a?(::Ceradoc::CoreModel::ReviewerBlock)
                  next unless child.attr("from").to_s.empty?

                  id = "_#{Metanorma::Utils.random_uuid}"
                  if preamble_title_bookmark?(parent, attribute, children,
                                               index)
                    set_review_bookmark(child, id)
                  elsif isolated_change_bookmark?(parent, children, index)
                    anchor = review_anchor(id)
                    inserts << [index,
                                ::Ceradoc::CoreModel::ParagraphBlock.new(
                                  children: [anchor],
                                )]
                    set_review_bookmark(child, id)
                  else
                    location = review_bookmark_location(
                      parent, children, index, term_sections
                    )
                    next unless location

                    insert_bookmark(location, review_anchor(id))
                    set_review_bookmark(child, id)
                  end
                end
                apply_review_inserts(parent, attribute, children, inserts)
              end
            end

            # The term entry sections of the document's terms section: a
            # section directly under a section whose heading classifies as
            # the terms clause.
            def term_entry_sections(core)
              found = {}.compare_by_identity
              seen = {}.compare_by_identity
              visit = lambda do |node, parent|
                return if node.nil? || seen[node]

                seen[node] = true
                if node.is_a?(Array)
                  node.each { |child| visit.call(child, parent) }
                  return
                end
                return unless node.is_a?(Lutaml::Model::Serializable)

                if node.is_a?(::Ceradoc::CoreModel::SectionElement) &&
                    parent.is_a?(::Ceradoc::CoreModel::SectionElement) &&
                    terms_section?(parent)
                  found[node] = true
                end
                WalkableAttributes.names(node.class).each do |name|
                  next if %i[element_order metadata_entries
                             element_attributes edges].include?(name)

                  value = node.public_send(name)
                  if value.is_a?(Array) ||
                     value.is_a?(Lutaml::Model::Serializable)
                    visit.call(value, node)
                  end
                end
              end
              visit.call(core, nil)
              found
            end

            def terms_section?(node)
              type = node.attr("type").to_s.strip
              if !type.empty?
                entry = ::Metanorma::Document::ClauseTypes.default
                  .entry_for_type(type)
                return true if entry&.type == "terms"
              end
              ::Metanorma::Document::ClauseTypes.default
                .type_for(node.title.to_s)&.type == "terms"
            rescue StandardError
              false
            end

            def review_anchor(id)
              ::Ceradoc::CoreModel::InlineElement.new(
                id: id, target: id, format_type: "anchor",
              )
            end

            def set_review_bookmark(review, id)
              review.set_attr("from", id)
              review.set_attr("to", id)
            end

            # Synthetic paragraphs inserted at a review annotation's
            # position; inserted after the walk so the collection being
            # iterated does not shift under it.
            def apply_review_inserts(parent, attribute, children, inserts)
              return if inserts.empty?

              updated = children.dup
              inserts.reverse_each do |index, paragraph|
                updated.insert(index, paragraph)
              end
              parent.public_send("#{attribute}=", updated)
            end

            # A review annotation opening the document preamble anchors in
            # the generated foreword title: the legacy preamble wraps the
            # preamble in a foreword whose <title> precedes the annotation
            # (Standoc::Blocks#preamble, Review).
            def preamble_title_bookmark?(parent, attribute, children, index)
              return false unless parent.is_a?(::Ceradoc::CoreModel::DocumentElement)
              return false unless attribute == :children
              return false unless children[0...index].all? do |node|
                comment_node?(node) ||
                  node.is_a?(::Ceradoc::CoreModel::ReviewerBlock) ||
                  document_title_node?(node)
              end

              children.take_while do |node|
                !node.is_a?(::Ceradoc::CoreModel::SectionElement)
              end.any? { |node| preamble_content_node?(node) }
            end

            def comment_node?(node)
              node.is_a?(::Ceradoc::CoreModel::CommentBlock) ||
                node.is_a?(::Ceradoc::CoreModel::CommentLine)
            end

            def document_title_node?(node)
              node.is_a?(::Ceradoc::CoreModel::HeaderElement) &&
                node.document_title?
            end

            def preamble_content_node?(node)
              !comment_node?(node) &&
                !node.is_a?(::Ceradoc::CoreModel::ReviewerBlock) &&
                !document_title_node?(node) &&
                !node.is_a?(::Ceradoc::CoreModel::FrontmatterBlock) &&
                !node.is_a?(::Ceradoc::CoreModel::Bibliography)
            end

            # A review annotation in a change clause (`[change=...]`) that
            # stands alone in its amend description: the legacy amend split
            # leaves it as the only child of the description, and the
            # review cleanup inserts an empty paragraph to anchor its
            # bookmark (Standoc::Review#review_insert_bookmark fallback).
            def isolated_change_bookmark?(parent, children, index)
              return false unless change_clause?(parent)

              group = change_clause_group(children, index)
              return false if group.nil?

              group.none? do |sibling|
                !sibling.equal?(children[index]) &&
                  !BOOKMARK_SKIP.any? { |klass| sibling.is_a?(klass) } &&
                  !bookmark_text_location(sibling).nil?
              end
            end

            # A change clause (`[change=...]`): the attribute lives in the
            # section's metadata attributes.
            def change_clause?(node)
              return false unless node.is_a?(::Ceradoc::CoreModel::SectionElement)

              value = node.attr("change")
              attributes = node.attributes
              if value.nil? && attributes
                entry = Array(attributes.entries).find do |item|
                  item.key.to_s == "change"
                end
                value = entry&.value
              end
              !value.to_s.strip.empty?
            end

            # The blocks of a change clause that land together in one amend
            # section: the description before the first quote or clause,
            # or the trailing description after the last; nil inside the
            # new content.
            def change_clause_group(children, index)
              boundaries = children.each_index.select do |i|
                change_clause_boundary?(children[i])
              end
              return children if boundaries.empty?
              return children[0...boundaries.first] if index < boundaries.first
              if index > boundaries.last
                return children[(boundaries.last + 1)..]
              end

              nil
            end

            # A block the legacy amend split treats as new content: a quote
            # (a quote block or a `[quote]` styled paragraph) or a clause.
            def change_clause_boundary?(child)
              return true if child.is_a?(::Ceradoc::CoreModel::QuoteBlock) ||
                child.is_a?(::Ceradoc::CoreModel::SectionElement)

              child.is_a?(::Ceradoc::CoreModel::ParagraphBlock) &&
                child.attr("style").to_s.strip == "quote"
            end

            # Every model object's child collections, with the owner and
            # the attribute holding each collection.
            # A bare scheme word (`http` in `(http URIs)`) is not a URL: the
            # legacy front end keeps it as text. Ceradoc's AsciiDoc parser
            # turns it into a link whose target and text are the word.
            def demote_bare_scheme_links(core)
              each_child_list(core) do |parent, attribute, children|
                updated = nil
                children.each_with_index do |child, index|
                  next unless child.is_a?(::Ceradoc::CoreModel::InlineElement) &&
                    child.resolve_format_type == "link"
                  next unless bare_scheme_link?(child)

                  updated ||= children.dup
                  node = ::Ceradoc::CoreModel::TextContent.new(
                    text: child.target.to_s,
                  )
                  if node.respond_to?(:source_line=) &&
                      child.respond_to?(:source_line) && child.source_line
                    node.source_line = child.source_line
                  end
                  updated[index] = node
                end
                parent.public_send("#{attribute}=", updated) if updated
              end
            end

            def bare_scheme_link?(node)
              return false unless
                node.is_a?(::Ceradoc::CoreModel::InlineElement) &&
                  node.resolve_format_type == "link"

              target = node.target.to_s
              /\A(?:https?|ftp|file|irc)\z/i.match?(target) &&
                node.content.to_s.strip == target
            end

            CHILD_LIST_SKIP = %i[element_order metadata_entries
                                 element_attributes edges].freeze
            private_constant :CHILD_LIST_SKIP

            def each_child_list(node, seen = {}.compare_by_identity,
                                names_cache = {}, &blk)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each do |child|
                  next unless child.is_a?(Array) ||
                    child.is_a?(Lutaml::Model::Serializable)

                  each_child_list(child, seen, names_cache, &blk)
                end
                return
              end
              return unless node.is_a?(Lutaml::Model::Serializable)

              names = names_cache[node.class] ||=
                WalkableAttributes.names(node.class)
              names.each do |name|
                next if CHILD_LIST_SKIP.include?(name)

                value = node.public_send(name)
                if value.is_a?(Array)
                  yield(node, name, value)
                  value.each do |child|
                    each_child_list(child, seen, names_cache, &blk)
                  end
                elsif value.is_a?(Lutaml::Model::Serializable)
                  each_child_list(value, seen, names_cache, &blk)
                end
              end
            end

            def review_bookmark_location(parent, children, index,
                                         term_sections)
              if term_sections && term_sections[parent]
                location = term_review_bookmark_location(parent, children,
                                                         index)
                return location if location
              end
              previous = (index - 1).downto(0).map { |i| children[i] }
              previous.each_with_index do |sibling, offset|
                source_index = index - 1 - offset
                next if skip_review_sibling?(children, source_index)

                location = bookmark_text_location(sibling)
                return location if location
              end
              if parent.is_a?(::Ceradoc::CoreModel::SectionElement) &&
                  !(term_sections && term_sections[parent]) &&
                  !change_clause?(parent)
                location = section_title_bookmark_location(parent)
                return location if location
              end
              ((index + 1)...children.size).each do |i|
                next if skip_review_sibling?(children, i)

                location = bookmark_text_location(children[i])
                return location if location
              end
              nil
            end

            # In a term entry the legacy term cleanup moves termnote,
            # termexample, source and nested term elements after the review
            # annotations; the review bookmark therefore lands in the
            # definition's first paragraph, or in the preferred name when
            # that paragraph holds only math.
            def term_review_bookmark_location(node, children, index)
              definition = Array(children[0...index]).find do |child|
                term_definition_block?(child)
              end
              if definition
                location = bookmark_text_location(definition)
                return location if location
              end
              section_title_bookmark_location(node)
            end

            def term_definition_block?(child)
              return false unless child.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
              return false if term_macro_paragraph?(child)
              return false if source_paragraph?(child)
              return false if child.attr("style").to_s.strip == "example"

              true
            end

            def term_macro_paragraph?(node)
              children = Array(node.children).reject do |child|
                child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  child.text.to_s.strip.empty?
              end
              return false if children.empty?

              children.all? do |child|
                child.is_a?(::Ceradoc::CoreModel::TermElement) &&
                  term_designation_format?(child.format_type.to_s)
              end
            end

            def term_designation_format?(format)
              %w[preferred alt admitted deprecated domain].include?(format)
            end

            # Siblings the legacy cleanup moves out of the annotation's
            # sibling list before the review bookmark is placed: a table or
            # block note inside its preceding block, a figure's trailing
            # footnote paragraph, a key attached to its block, and a figure
            # example.
            def skip_review_sibling?(children, index)
              sibling = children[index]
              return true if skip_footnote_paragraph?(children, index)

              return true if key_block_node?(sibling) &&
                key_target_before?(children, index)

              return true if absorbed_note?(children, index)

              figure_example?(sibling)
            end

            def skip_footnote_paragraph?(children, index)
              sibling = children[index]
              return false unless sibling.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

              kids = Array(sibling.children)
              return false if kids.empty? || !footnote_element?(kids.first)
              return false if kids.any? do |child|
                child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  child.text.to_s.match?(/[[:alpha:]]/)
              end

              previous_element(children, index).then do |previous|
                previous.is_a?(::Ceradoc::CoreModel::Image) ||
                  figure_example?(previous)
              end
            end

            def footnote_element?(node)
              node.is_a?(::Ceradoc::CoreModel::FootnoteElement)
            end

            def key_block_node?(node)
              node.is_a?(::Ceradoc::CoreModel::DefinitionList) &&
                node.attr("key").to_s == "true"
            end

            def key_target_before?(children, index)
              previous_element(children, index).then do |previous|
                previous.is_a?(::Ceradoc::CoreModel::Image) ||
                  previous.is_a?(::Ceradoc::CoreModel::Table) ||
                  previous.is_a?(::Ceradoc::CoreModel::StemBlock) ||
                  figure_example?(previous) ||
                  (previous.is_a?(::Ceradoc::CoreModel::PassBlock) &&
                    !previous.attr("stem").to_s.empty?)
              end
            end

            def figure_example?(node)
              node.is_a?(::Ceradoc::CoreModel::ExampleBlock) &&
                !Array(node.children).empty? &&
                Array(node.children).all? do |child|
                  child.is_a?(::Ceradoc::CoreModel::Image)
                end
            end

            def absorbed_note?(children, index)
              sibling = children[index]
              return false unless sibling.is_a?(::Ceradoc::CoreModel::AnnotationBlock)
              return false if sibling.attr("keep-separate").to_s == "true"

              previous_element(children, index).then do |previous|
                previous.is_a?(::Ceradoc::CoreModel::Table) ||
                  previous.is_a?(::Ceradoc::CoreModel::Image) ||
                  figure_example?(previous) ||
                  previous.is_a?(::Ceradoc::CoreModel::ParagraphBlock) ||
                  previous.is_a?(::Ceradoc::CoreModel::ListBlock) ||
                  previous.is_a?(::Ceradoc::CoreModel::DefinitionList) ||
                  previous.is_a?(::Ceradoc::CoreModel::StemBlock) ||
                  (previous.is_a?(::Ceradoc::CoreModel::PassBlock) &&
                    !previous.attr("stem").to_s.empty?)
              end
            end

            # The nearest preceding sibling legacy keeps after its cleanup.
            def previous_element(children, index)
              position = index - 1
              while position >= 0
                sibling = children[position]
                unless sibling.is_a?(::Ceradoc::CoreModel::CommentBlock) ||
                    sibling.is_a?(::Ceradoc::CoreModel::CommentLine) ||
                    sibling.is_a?(::Ceradoc::CoreModel::ReviewerBlock) ||
                    sibling.is_a?(::Ceradoc::CoreModel::AnnotationBlock) ||
                    key_block_node?(sibling) ||
                    skip_footnote_paragraph?(children, position)
                  return sibling
                end
                position -= 1
              end
              nil
            end

            # The first non-empty text run of a block, skipping the nodes
            # the legacy destination does not reach. A section anchors in
            # its title; a paragraph or list in its first text.
            def bookmark_text_location(node)
              return nil unless node.is_a?(::Ceradoc::CoreModel::Base)
              return nil if BOOKMARK_SKIP.any? { |klass| node.is_a?(klass) }
              return nil if source_paragraph?(node)

              if node.is_a?(::Ceradoc::CoreModel::SectionElement)
                return section_title_bookmark_location(node)
              end
              if node.is_a?(::Ceradoc::CoreModel::TermElement)
                return nil if node.content.to_s.strip.empty?

                return BookmarkLocation.new(node, :children, 0)
              end

              WalkableAttributes.names(node.class).each do |name|
                next if %i[element_order metadata_entries element_attributes
                           edges].include?(name)

                value = node.public_send(name)
                if name == :children && value.is_a?(Array)
                  value.each_with_index do |child, i|
                    if child.is_a?(::Ceradoc::CoreModel::TextContent)
                      return BookmarkLocation.new(node, :children, i) unless
                        child.text.to_s.strip.empty?
                    elsif child.is_a?(::Ceradoc::CoreModel::Base)
                      location = bookmark_text_location(child)
                      return location if location
                    end
                  end
                elsif value.is_a?(Array)
                  value.each do |child|
                    location = bookmark_text_location(child)
                    return location if location
                  end
                elsif value.is_a?(::Ceradoc::CoreModel::Base)
                  location = bookmark_text_location(value)
                  return location if location
                end
              end
              paragraph_text_location(node, :children)
            end

            def source_paragraph?(node)
              return false unless node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

              role = node.attr("role").to_s
              style = node.attr("style").to_s.strip
              role.split(/[%,]/).map(&:strip).include?("source") ||
                style == ".source" || style.split("%").include?("source")
            end

            def section_title_bookmark_location(node)
              children = Array(node.title_children)
              if children.empty?
                title = node.title.to_s
                return nil if title.strip.empty?

                run = ::Ceradoc::CoreModel::TextContent.new(text: title)
                node.title_children = [run]
                return BookmarkLocation.new(node, :title_children, 0)
              end
              children.each_with_index do |child, index|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  return BookmarkLocation.new(node, :title_children, index) unless
                    child.text.to_s.strip.empty?
                elsif child.is_a?(::Ceradoc::CoreModel::Base) &&
                    !BOOKMARK_SKIP.any? { |klass| child.is_a?(klass) }
                  location = bookmark_text_location(child)
                  return location if location
                end
              end
              nil
            end

            # A block whose text lives only in its flattened content string
            # (no children): materialize the text run so the bookmark has
            # a place to sit.
            def paragraph_text_location(node, attribute)
              return nil unless node.class.attributes.key?(:children)
              return nil unless Array(node.public_send(attribute)).empty?
              return nil unless node.class.attributes.key?(:content)

              text = node.content.to_s
              return nil if text.strip.empty?

              run = ::Ceradoc::CoreModel::TextContent.new(text: text)
              node.public_send("#{attribute}=", [run])
              BookmarkLocation.new(node, attribute, 0)
            end

            def insert_bookmark(location, anchor)
              items = Array(location.owner.public_send(location.attribute)).dup
              items.insert(location.index, anchor)
              location.owner.public_send("#{location.attribute}=", items)
            end

            # A bare-URL link macro (`url[]`) parses to a link whose content
            # is its target plus the empty-label bracket text left as a
            # sibling text node; the brackets are markup, not content.
            def bare_link_labels(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              kids = node.respond_to?(:children) ? node.children : nil
              if kids.is_a?(Array)
                kids.each_with_index do |child, index|
                  prev = index.positive? ? kids[index - 1] : nil
                  if child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                      prev.is_a?(::Ceradoc::CoreModel::LinkElement)
                    child.text =
                      child.text.to_s.sub(/\A\[\]/, "")
                  end
                  unless child.is_a?(::Ceradoc::CoreModel::TextContent)
                    bare_link_labels(child, seen)
                  end
                end
              end
              if node.respond_to?(:items)
                Array(node.items).each { |item| bare_link_labels(item, seen) }
              end
            end

            # The AsciiDoc stem styles: [asciimath], [latexmath], and the
            # unqualified [stem], which takes the document's stem
            # attribute (AsciiMath unless set).
            STEM_STYLES = %w[stem asciimath latexmath].freeze
            private_constant :STEM_STYLES

            # The CoreModel block language of an AsciiDoc stem style.
            NOTATIONS = {
              "asciimath" => "asciimath", "latexmath" => "latex"
            }.freeze
            private_constant :NOTATIONS

            # A stem block's style names its notation ([stem] the
            # document's stem attribute); Ceradoc records both [stem] and
            # [latexmath] blocks as "latex", so the style the parse model
            # kept restores the notation. The inline stem:[] macro has the
            # same default.
            def stem_notation(parsed, core)
              # An unqualified `[stem]` block or `stem:[]` macro takes the
              # document's `stem` attribute (AsciiMath unless set), as
              # Asciidoctor's parser applies it to the style.
              default = NOTATIONS.fetch(document_attribute(core, "stem"),
                                        "asciimath")
              pass_blocks(parsed, core, default)
              collect_nodes(core,
                            ::Ceradoc::CoreModel::StemElement).each do |node|
                node.stem_type = default if node.stem_type.to_s == "stem"
              end
            end

            # The AsciiDoc `++++` pass blocks: the parse model keeps every
            # one as a Block::Pass carrying the block attribute list, while
            # the CoreModel reads the plain stem styles as a StemBlock (the
            # `%`-option stem style as either a StemBlock or a PassBlock) and
            # the tagged pass blocks (`[format=html]`) as a PassBlock,
            # dropping the style, options and named attributes. Pair the two
            # sequences and restore: a stem-styled PassBlock records its
            # notation in the `stem` element attribute, a stem StemBlock its
            # language, and both carry the block options (`unnumbered`) and
            # named attributes (`format`, `number-format`) the builder reads.
            def pass_blocks(parsed, core, default)
              originals = collect_nodes(
                parsed, ::Ceradoc::AsciiDoc::Model::Block::Pass,
              )
              originals.empty? and return
              converted = collect_nodes(
                core,
                [::Ceradoc::CoreModel::PassBlock,
                 ::Ceradoc::CoreModel::StemBlock,],
              )

              Pairing.pair(originals, converted).each do |original, node|
                restore_pass_attributes(original, node, default)
              end
            end

            def restore_pass_attributes(original, node, default)
              attrs = original.attributes
              # Stacked block attribute lists (`[%unnumbered]` then `[stem]`)
              # arrive as two positional tokens; find the stem style among
              # them and collect every option.
              tokens = Array(attrs&.positional).map { |attr| attr.value.to_s }
              style = nil
              options = []
              tokens.each do |token|
                token_style, *token_options = token.split("%")
                if STEM_STYLES.include?(token_style)
                  style ||= token_style
                end
                options.concat(token_options)
              end

              if style
                restore_stem_style(node, style, default)
              elsif node.is_a?(::Ceradoc::CoreModel::StemBlock)
                return
              end

              options.each do |option|
                next if option.to_s.empty?

                node.set_attr(option.to_s, "true")
              end
              Array(attrs&.named).each do |attr|
                node.set_attr(attr.name.to_s,
                              Array(attr.value)
                                .map { |value| unquote_attribute(value) }
                                .join(","))
              end
            end

            # An attribute list value written in quotes (`format="rfc,html"`)
            # carries the quotes in the parse model; the quoted value is the
            # text inside them.
            def unquote_attribute(value)
              text = value.to_s
              return text[1...-1] if text.length >= 2 &&
                text.start_with?('"') && text.end_with?('"')

              text
            end

            def restore_stem_style(node, style, default)
              notation = style == "stem" ? default : NOTATIONS.fetch(style)
              if node.is_a?(::Ceradoc::CoreModel::StemBlock)
                node.language = notation
              else
                node.set_attr("stem", notation)
              end
            end

            def document_attribute(core, name)
              Array(core.attributes&.entries).find do |entry|
                entry.key.to_s == name
              end&.value
            end

            # Ceradoc's parser gives every section an id (the title slug,
            # nested under the parent's id); a section the source gave no
            # id carries none into the CoreModel.
            def authored_ids(source, core)
              source_sections = Array(source.sections)
                .grep(::Ceradoc::AsciiDoc::Model::Section)
              core_sections = Array(core.children)
                .grep(::Ceradoc::CoreModel::SectionElement)
              return if source_sections.size != core_sections.size

              source_sections.zip(core_sections).each do |original, converted|
                converted.id = nil if original.id.nil?
                authored_ids(original, converted)
              end
            end

            # A cross reference the source wrote without display text
            # renders from its target.
            # A single inline cell/title parsed without the AsciiDoc
            # parse model: recover the bare/explicit-display distinction of
            # its `<<target>>` cross references from the source text itself.
            def apply_bare_cross_references_from_source(core, text)
              return unless text.include?("<<")

              occurrences = Hash.new { |hash, key| hash[key] = [] }
              scan = 0
              while (start = text.index("<<", scan))
                if start.positive? && text[start - 1] == "\\"
                  scan = start + 2
                  next
                end
                finish = text.index(">>", start + 2)
                unless finish
                  scan = start + 2
                  next
                end
                inner = text[(start + 2)...finish]
                if inner.include?("<")
                  scan = start + 2
                  next
                end
                comma = inner.index(",")
                if comma.nil?
                  target = inner.strip
                  occurrences[target] << :bare unless target.empty?
                else
                  target = inner[0...comma].strip
                  display = inner[(comma + 1)..].to_s
                  unless target.empty?
                    occurrences[target] <<
                      (display.strip.empty? ? :bare : :explicit)
                  end
                end
                scan = finish + 2
              end
              return if occurrences.empty?

              collect_nodes(core,
                            ::Ceradoc::CoreModel::CrossReferenceElement).each do |node|
                kind = occurrences[node.target.to_s].shift
                case kind
                when :bare
                  node.content = nil
                when :explicit
                  node.set_attr("explicit-display", "true") if
                    node.content.to_s == node.target.to_s
                end
              end
            end

            def bare_cross_references(source, core)
              originals = collect_nodes(
                source, ::Ceradoc::AsciiDoc::Model::Inline::CrossReference,
              )
              originals.empty? and return
              converted = collect_nodes(core,
                                        ::Ceradoc::CoreModel::CrossReferenceElement)
              return if converted.empty?

              if originals.size == converted.size
                originals.zip(converted).each do |original, node|
                  clear_bare_cross_reference(original, node)
                end
              else
                queues = Hash.new { |hash, key| hash[key] = [] }
                originals.each { |original| queues[original.href.to_s] << original }
                converted.each do |node|
                  original = queues[node.target.to_s].shift
                  clear_bare_cross_reference(original, node) if original
                end
              end
            end

            def clear_bare_cross_reference(original, node)
              args = Array(original.args)
              bare = args.empty? || args.all? { |arg| arg.to_s.strip.empty? }
              if bare
                node.content = nil
              elsif node.content.to_s == node.target.to_s
                node.set_attr("explicit-display", "true")
              end
            end

            # A cross reference whose display text carries a passthrough
            # (`<<target,text:pass:[<tab/>]text>>`) reaches the CoreModel as
            # literal text around its inline siblings; the AsciiDoc syntax
            # is a cross reference whose display text is that inline content.
            def literal_cross_references(node, seen = {}.compare_by_identity)
              return if node.nil? ||
                node.is_a?(::Ceradoc::CoreModel::TextContent)
              return if seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each do |child|
                  next unless child.is_a?(Lutaml::Model::Serializable) ||
                    child.is_a?(Array)
                  next if child.is_a?(::Ceradoc::CoreModel::TextContent)

                  literal_cross_references(child, seen)
                end
                return
              end
              return unless node.is_a?(Lutaml::Model::Serializable)

              WalkableAttributes.names(node.class).each do |name|
                next if CHILD_LIST_SKIP.include?(name)

                value = node.public_send(name)
                if value.is_a?(Array)
                  next if value.empty?

                  if array_has_literal_xref?(value)
                    merged = merge_literal_cross_references(value)
                    node.public_send("#{name}=", merged) unless merged.equal?(value)
                    value = merged
                  end
                  value.each do |child|
                    next unless child.is_a?(Lutaml::Model::Serializable) ||
                      child.is_a?(Array)
                    next if child.is_a?(::Ceradoc::CoreModel::TextContent)

                    literal_cross_references(child, seen)
                  end
                elsif value.is_a?(Lutaml::Model::Serializable)
                  literal_cross_references(value, seen)
                end
              end
            end

            def array_has_literal_xref?(items)
              items.any? do |item|
                item.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  item.text.to_s.include?("<<")
              end
            end

            def merge_literal_cross_references(items)
              return items unless array_has_literal_xref?(items)

              out = []
              index = 0
              while index < items.length
                item = items[index]
                if item.is_a?(::Ceradoc::CoreModel::TextContent) &&
                   item.text.to_s.include?("<<")
                  replacement, next_index =
                    literal_xref_sequence(items, index)
                  if replacement
                    out.concat(replacement)
                    index = next_index
                    next
                  end
                end
                out << item
                index += 1
              end
              out
            end

            def literal_xref_sequence(items, start)
              text = items[start].text.to_s
              open_at = text.index("<<")
              prefix = text[0...open_at]
              pieces = [text[(open_at + 2)..] || ""]
              suffix = nil
              index = start + 1
              while index < items.length
                item = items[index]
                if item.is_a?(::Ceradoc::CoreModel::TextContent)
                  value = item.text.to_s
                  close_at = value.index(">>")
                  if close_at
                    pieces << value[0...close_at]
                    suffix = value[(close_at + 2)..]
                    break
                  end
                  pieces << value
                elsif item.is_a?(::Ceradoc::CoreModel::InlineElement)
                  pieces << item
                else
                  return nil
                end
                index += 1
              end
              return nil if suffix.nil?

              target, display = split_literal_xref(pieces)
              return nil if target.nil? || target.empty?

              xref = ::Ceradoc::CoreModel::CrossReferenceElement.new(
                target: target,
              )
              xref.children = display
              result = []
              unless prefix.empty?
                result << ::Ceradoc::CoreModel::TextContent.new(text: prefix)
              end
              result << xref
              unless suffix.to_s.empty?
                result << ::Ceradoc::CoreModel::TextContent.new(text: suffix)
              end
              [result, index + 1]
            end

            def split_literal_xref(pieces)
              head = pieces.first.to_s
              comma = head.index(",")
              if comma
                target = head[0...comma].strip
                display_head = head[(comma + 1)..]
              else
                target = head.strip
                display_head = ""
              end
              display = []
              unless display_head.to_s.empty?
                display << ::Ceradoc::CoreModel::TextContent.new(
                  text: display_head,
                )
              end
              pieces[1..].to_a.each do |piece|
                if piece.is_a?(String)
                  unless piece.empty?
                    display << ::Ceradoc::CoreModel::TextContent.new(text: piece)
                  end
                else
                  display << piece
                end
              end
              [target, display]
            end

            # The display text of a cross reference whose display carries
            # inline markup (`<<target,*bold* text>>`): the CoreModel keeps
            # the display as one content string, so parse the inline
            # content back into its inline children.
            def xref_display_children(core)
              collect_nodes(core,
                            ::Ceradoc::CoreModel::CrossReferenceElement)
                .each do |xref|
                  content = xref.content.to_s
                  next if content.empty? ||
                    content == xref.target.to_s ||
                    !Array(xref.children).empty? ||
                    !inline_display_markup?(content)

                  children = parse_inline_content(content)
                  xref.children = children unless children.empty?
                end
            end

            INLINE_DISPLAY_MARKUP = /(
              \*\S|_\S|stem:\[|\(\(|link:|https?:\[|index
            )/x

            def inline_display_markup?(text)
              INLINE_DISPLAY_MARKUP.match?(text)
            end

            # A single word of letters, digits, underscore, dot and hyphen
            # carries no AsciiDoc inline markup: the native parser returns
            # one TextContent with the same text. Recognising it avoids a
            # native parse per cross-reference display (part 41: ~1,750 of
            # ~2,270 display parses are plain identifiers).
            PLAIN_INLINE_DISPLAY = /\A[A-Za-z][A-Za-z0-9_.-]*\z/.freeze

            def parse_inline_content(text)
              if PLAIN_INLINE_DISPLAY.match?(text)
                return [::Ceradoc::CoreModel::TextContent.new(text: text)]
              end
              core = ::Ceradoc::AsciiDoc.parse_to_core(text)
              paragraph = collect_nodes(
                core, [::Ceradoc::CoreModel::ParagraphBlock],
              ).first
              paragraph ||= collect_nodes(
                core, [::Ceradoc::CoreModel::ListItem],
              ).first
              paragraph ? Array(paragraph.children) : []
            end

            # The typographic substitutions on the text runs of the source
            # (formatted spans, titles, verbatim and stem content are
            # substituted differently in AsciiDoc and are left alone).
            #
            # The CoreModel turns a source line break into a space. In the
            # legacy front end a line break between CJK characters joins
            # without a space, while an authored same-line space remains:
            # the raw source lines say which of the CoreModel's CJK-CJK
            # spaces were authored.
            CJK_GAP = /(#{::Metanorma::Utils::CJK})[ \t]+(?=(#{::Metanorma::Utils::CJK}))/.freeze
            CJK_CHAR = /\A(?:#{::Metanorma::Utils::CJK})\z/.freeze
            CJK_ANY = /(?:#{::Metanorma::Utils::CJK})/.freeze
            private_constant :CJK_GAP, :CJK_CHAR, :CJK_ANY

            # Ceradoc's CoreModel collapses the paragraph's source line
            # breaks in its inline runs to spaces, while legacy keeps them
            # until after typographic substitution: a hyphen at a line
            # break (`December,\n2016` / `PDF/A-3 -\nISO 19005-3`) must not
            # read as a spaced dash. Restore the source line breaks in
            # plain-text paragraphs so the substitutions see them.
            def restore_content_newlines(core, texts)
              sources = nil
              collect_nodes(core, ::Ceradoc::CoreModel::ParagraphBlock)
                .each do |node|
                content = node.content.to_s
                children = Array(node.children)
                next if children.empty?
                unless children.all? do |child|
                  child.is_a?(::Ceradoc::CoreModel::TextContent)
                end
                  source_paragraph_runs(children).each do |run|
                    text = run.text.to_s
                    next if text.empty? || text.include?("\n")
                    next unless ::Metanorma::Utils::SmartFormat.triggers?(text)

                    sources ||= source_paragraph_lines(texts)
                    restored = restore_source_paragraph(sources, text)
                    run.text = restored if restored
                  end
                  next
                end
                joined = if children.length == 1
                           children[0].text.to_s
                         else
                           children.map { |child| child.text.to_s }.join
                         end
                if content.include?("\n")
                  next unless joined == content.gsub("\n", " ")

                  node.children = [::Ceradoc::CoreModel::TextContent.new(
                    text: content,
                  )]
                  next
                end
                next unless ::Metanorma::Utils::SmartFormat.triggers?(joined)

                sources ||= source_paragraph_lines(texts)
                restored = restore_source_paragraph(sources, joined)
                next unless restored

                node.children = [::Ceradoc::CoreModel::TextContent.new(
                  text: restored,
                )]
              end
            end

            def source_paragraph_runs(children, out = [])
              Array(children).each do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  out << child
                elsif child.is_a?(::Ceradoc::CoreModel::InlineElement)
                  nested = Array(child.children)
                  source_paragraph_runs(nested, out) unless nested.empty?
                end
              end
              out
            end

            # Offsets are source bytes, not characters: the joined text is
            # UTF-8, where String#length rescans from the start per call
            # (quadratic over a section's lines) while bytesize is O(1).
            def source_paragraph_lines(texts)
              Array(texts).map do |text|
                lines = text.to_s.lines.map { |line| line.chomp.strip }
                joined = +""
                boundaries = []
                lines.each_with_index do |line, index|
                  joined << line
                  next if index == lines.length - 1

                  boundaries << joined.bytesize
                  joined << " "
                end
                { text: joined, boundaries: boundaries }
              end
            end

            def restore_source_paragraph(sources, text)
              restored = restore_source_needle(sources, text)
              return restored if restored

              collapsed = text.gsub(/\s+/, " ").strip
              return nil if collapsed.empty? || collapsed == text

              restore_source_needle(sources, collapsed)
            end

            def restore_source_needle(sources, needle)
              return nil if needle.empty?

              size = needle.bytesize
              sources.each do |source|
                position = source[:text].byteindex(needle) or next
                boundaries = source[:boundaries]
                index = boundaries.bsearch_index { |boundary| boundary >= position } ||
                  boundaries.length
                finish = position + size
                relative = []
                while index < boundaries.length && boundaries[index] < finish
                  relative << boundaries[index] - position
                  index += 1
                end
                next if relative.empty?

                restored = needle.dup
                relative.each do |offset|
                  restored.setbyte(offset, 0x0a) if
                    restored.getbyte(offset) == 0x20
                end
                return restored
              end
              nil
            end

            def quote_adjacent_monospace(core)
              each_child_list(core) do |parent, attribute, children|
                updated = []
                changed = false
                index = 0
                while index < children.length
                  child = children[index]
                  previous = updated.last
                  following = children[index + 1]
                  if smart_quote_monospace?(previous, child, following)
                    open_smart_quote(previous)
                    spliced = Array(child.children)
                    if spliced.empty?
                      node = ::Ceradoc::CoreModel::TextContent.new(
                        text: Replacements.apply(child.content.to_s),
                      )
                      node.source_line = child.source_line if child.source_line
                      updated << node
                    else
                      updated.concat(spliced)
                    end
                    close_smart_quote(following)
                    updated << following unless following.text.to_s.empty?
                    changed = true
                    index += 2
                    next
                  end
                  preceded_quote = previous.is_a?(
                    ::Ceradoc::CoreModel::TextContent,
                  ) && previous.text.to_s.match?(/["”'‘’]\z/)
                  if !preceded_quote &&
                      child.is_a?(::Ceradoc::CoreModel::MonospaceElement) &&
                      Array(child.children).empty? &&
                      following.is_a?(::Ceradoc::CoreModel::TextContent) &&
                      following.text.to_s.match?(/\A["”']/)
                    text = child.content.to_s
                    node = ::Ceradoc::CoreModel::TextContent.new(
                      text: "`#{text}",
                    )
                    node.source_line = child.source_line if child.source_line
                    updated << node
                    changed = true
                  else
                    updated << child
                  end
                  index += 1
                end
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            # The AsciiDoc smart quote markup `"`text`"`: the opening and
            # closing quotes of the markup are curly quotes, whatever
            # character precedes the markup (`(`, a table cell boundary, a
            # word).
            def open_smart_quote(text)
              text.text = text.text.to_s.sub(/"\z/, "“")
            end

            def close_smart_quote(text)
              text.text = text.text.to_s.sub(/\A"/, "”")
            end

            # The AsciiDoc smart quote markup `"`text`"`: Ceradoc reads the
            # backticks as a monospace span between literal quotes, while
            # the legacy front end treats the backticks as the quote
            # delimiters and renders the quoted content without monospace.
            # The quoted content may carry inline markup (a stem macro).
            def smart_quote_monospace?(previous, child, following)
              previous.is_a?(::Ceradoc::CoreModel::TextContent) &&
                previous.text.to_s.end_with?('"') &&
                child.is_a?(::Ceradoc::CoreModel::MonospaceElement) &&
                following.is_a?(::Ceradoc::CoreModel::TextContent) &&
                following.text.to_s.start_with?('"')
            end

            def recover_sourcecode_angles(core, texts)
              blocks = collect_nodes(core, ::Ceradoc::CoreModel::SourceBlock)
              return if blocks.empty?

              lines = Array(texts).flat_map do |text|
                text.to_s.lines.map(&:chomp)
              end
              normalize = lambda do |line|
                line.to_s.gsub("<<", "").gsub(">>", "")
                  .gsub(/\s+/, " ").strip
              end
              cursor = 0
              blocks.each do |block|
                first_unit = block.content.to_s.lines.map do |line|
                  normalize.call(line)
                end.find { |unit| !unit.empty? }
                next unless first_unit

                start = cursor
                start += 1 while start < lines.length &&
                  normalize.call(lines[start]) != first_unit
                next if start >= lines.length

                closing = sourcecode_closing_line(lines, start)
                next unless closing

                block.content = lines[start...closing].join("\n")
                cursor = closing + 1
              end
            end

            # The closing delimiter of the verbatim block whose content
            # starts at +start+: the opening fence is the line before it,
            # and a closing fence is that same character run at least as
            # long as the opening (an interior shorter dash run — e.g. the
            # `----------` separator in geometric_model_schema — is
            # content). Falls back to any delimiter line when the block was
            # not fenced.
            def sourcecode_closing_line(lines, start)
              opening = start.positive? ? lines[start - 1].to_s.strip : ""
              if opening.match?(/\A(?:-{4,}|\.{4,})\z/)
                char = Regexp.escape(opening[0])
                length = opening.length
                closing_match = /\A#{char}{#{length},}\z/
                return ((start + 1)...lines.length).find do |index|
                  lines[index].to_s.strip.match?(closing_match)
                end
              end

              ((start + 1)...lines.length).find do |index|
                lines[index].match?(/\A(?:-{2,}|\.{4,})\z/)
              end
            end

            def escaped_backtick_links(core, texts)
              targets = {}
              Array(texts).each do |text|
                text = text.to_s
                next unless text.include?("`") && text.include?("\\")

                text.scan(
                  /`\\((?:https?|file|ftp|irc):\/\/[^`\n]+)`/
                ) { |match| targets[match[0]] = true }
              end
              return if targets.empty?

              collect_nodes(core, ::Ceradoc::CoreModel::MonospaceElement)
                .each do |node|
                links = Array(node.children).select do |child|
                  child.is_a?(::Ceradoc::CoreModel::LinkElement)
                end
                target = links.map { |link| link.target.to_s }
                  .find { |url| targets[url] }
                next unless target

                node.children = [::Ceradoc::CoreModel::TextContent.new(
                  text: target,
                )]
                node.content = target
              end
            end

            def collapse_consecutive_line_breaks(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? do |child|
                  line_break_element?(child)
                end

                updated = []
                changed = false
                children.each do |child|
                  if line_break_element?(child) &&
                      line_break_element?(updated.last)
                    changed = true
                    next
                  end
                  updated << child
                end
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            def line_break_element?(node)
              node.is_a?(::Ceradoc::CoreModel::InlineElement) &&
                %w[hard_line_break line_break].include?(
                  node.resolve_format_type,
                )
            end

            # An inline stem whose source escapes a closing bracket
            # (`stem:[< f,[a\],b >]`) stops at the escaped bracket in the
            # parser; the rest of the macro is the following text run.
            def repair_stem_continuations(core)
              each_child_list(core) do |parent, attribute, children|
                next unless children.any? do |child|
                  child.is_a?(::Ceradoc::CoreModel::StemElement) &&
                    child.content.to_s.end_with?("\\")
                end

                updated = repair_stem_children(children)
                parent.public_send("#{attribute}=", updated) unless
                  updated == children
              end
            end

            # AsciiDoc escapes in an AsciiMath stem (`V^\+`) are removed
            # before the math is read; the parser leaves the backslash.
            def unescape_stem_content(core)
              collect_nodes(core, ::Ceradoc::CoreModel::StemElement)
                .each do |node|
                next if %w[latex mathml].include?(
                  node.stem_type.to_s.downcase
                )

                text = node.content.to_s
                next unless text.include?("\\+")

                node.content = text.gsub(/\\\+/, "+")
              end
            end

            def repair_stem_children(children)
              result = []
              index = 0
              while index < children.length
                child = children[index]
                if child.is_a?(::Ceradoc::CoreModel::StemElement) &&
                    child.content.to_s.end_with?("\\")
                  following = children[index + 1]
                  if following.is_a?(::Ceradoc::CoreModel::TextContent)
                    text = following.text.to_s
                    close = text.index("]")
                    if close
                      base = child.content.to_s.sub(/\\\z/, "]")
                      child.content = "#{base}#{text[0...close]}"
                      rest = text[(close + 1)..].to_s
                      result << child
                      unless rest.empty?
                        replacement =
                          ::Ceradoc::CoreModel::TextContent.new(text: rest)
                        replacement.source_line = following.source_line if
                          following.source_line
                        result << replacement
                      end
                      index += 2
                      next
                    end
                  end
                end
                result << child
                index += 1
              end
              result
            end

            def pseudocode_blocks(core)
              collect_nodes(core, ::Ceradoc::CoreModel::ExampleBlock)
                .each do |node|
                next unless pseudocode_block?(node)

                node.set_attr("pseudocode", "true")
                Array(node.children).each do |child|
                  next unless child.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

                  transform_pseudocode_paragraph(child)
                end
              end
            end

            def pseudocode_block?(node)
              return false unless node.is_a?(::Ceradoc::CoreModel::ExampleBlock)

              node.attr("role").to_s.split.include?("pseudocode") ||
                node.attr("style").to_s.strip == "pseudocode" ||
                node.attr("class").to_s.split.include?("pseudocode")
            end

            def transform_pseudocode_paragraph(paragraph)
              children = Array(paragraph.children)
              if children.empty?
                text = paragraph.content.to_s
                return if text.empty?

                children = [::Ceradoc::CoreModel::TextContent.new(text: text)]
              end
              converted = []
              at_line_start = true
              children.each_with_index do |child, index|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  at_line_start = append_pseudocode_text(
                    converted, child, at_line_start,
                    strip_trailing: index == children.length - 1,
                  )
                elsif line_break_element?(child)
                  mark_pseudocode_node(child)
                  converted << child
                  at_line_start = true
                else
                  mark_pseudocode_node(child)
                  converted << child
                  at_line_start = false
                end
              end
              paragraph.children = converted
            end

            # The paragraph's inline content with indentation converted on
            # each line; every inline element (emphasis, subscripts, stems,
            # hard line breaks) is kept in place.
            def append_pseudocode_text(result, node, at_line_start,
                                       strip_trailing: false)
              text = node.text.to_s
              text = text.sub(/\n\z/, "") if strip_trailing
              lines = text.split("\n", -1)
              lines.each_with_index do |line, index|
                if index.positive?
                  result << ::Ceradoc::CoreModel::HardLineBreakElement.new
                  at_line_start = true
                end
                next if line.empty?

                converted_text = at_line_start ? pseudocode_line(line) : line
                converted = ::Ceradoc::CoreModel::TextContent.new(
                  text: converted_text,
                )
                converted.source_line = node.source_line if node.source_line
                converted.set_attr("pseudocode", "true")
                result << converted
                at_line_start = false
              end
              at_line_start
            end

            def mark_pseudocode_node(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| mark_pseudocode_node(child, seen) }
                return
              end
              return unless node.is_a?(Lutaml::Model::Serializable)

              if node.is_a?(::Ceradoc::CoreModel::TextContent)
                node.set_attr("pseudocode", "true")
              end
              WalkableAttributes.names(node.class).each do |name|
                next if %i[element_order metadata_entries element_attributes
                           edges].include?(name)

                value = node.public_send(name)
                mark_pseudocode_node(value, seen) if
                  value.is_a?(Array) ||
                    value.is_a?(Lutaml::Model::Serializable)
              end
            end

            def pseudocode_line(line)
              match = /\A([ \t]*)(.*)\z/m.match(line.to_s)
              return line.to_s unless match

              prefix = match[1].to_s.gsub("\t", "\u00a0\u00a0\u00a0\u00a0")
                .tr(" ", "\u00a0")
              "#{prefix}#{match[2]}"
            end

            # The source language of a source block from its AsciiDoc block
            # attribute lists: a stacked `[%unnumbered]` before `[source,xml]`
            # shifts the parser's attribute names, so read the value after
            # the `source` style entry.
            def sourcecode_languages(core)
              collect_nodes(core, ::Ceradoc::CoreModel::SourceBlock)
                .each do |node|
                language = source_block_language(node)
                node.language = language if language
              end
            end

            def source_block_language(node)
              attrs = Array(node.element_attributes).map do |attr|
                [attr.name.to_s, attr.value.to_s]
              end
              index = attrs.index { |_name, value| value == "source" }
              return nil unless index

              following = attrs[index + 1]
              return nil unless following

              value = following[1].to_s
              return nil if value.empty? || value.start_with?("%") ||
                %w[linenums nowrap unnumbered].include?(value)

              value
            end

            def typography(core, texts)
              protected_spaces = authored_cjk_spaces(texts)
              # One walk collects the text runs outside table cells for the
              # replacements and drops the pseudocode marker from every run
              # (table cell runs included, as the marker is builder-only).
              stack = [[core, false]]
              seen = {}.compare_by_identity
              names_cache = {}
              until stack.empty?
                current, in_cell = stack.pop
                next if current.nil? || seen[current]

                seen[current] = true
                case current
                when Array
                  current.reverse_each do |child|
                    if child.is_a?(Array) ||
                        child.is_a?(Lutaml::Model::Serializable)
                      stack << [child, in_cell]
                    end
                  end
                  next
                when ::Ceradoc::CoreModel::TextContent
                  pseudocode = current.attr("pseudocode").to_s == "true"
                  if pseudocode
                    unless in_cell == :definition
                      current.element_attributes =
                        Array(current.element_attributes).reject do |attr|
                          attr.name.to_s == "pseudocode"
                        end
                    end
                    next
                  end
                  next if in_cell == true

                  text = collapse_cjk_spaces(current.text.to_s,
                                             protected_spaces)
                  current.text = Replacements.apply(text)
                  next
                when ::Ceradoc::CoreModel::DefinitionItem
                  # Term and definition runs are reachable only through the
                  # item's reader accessors, not its model attributes.
                  child = Array(current.definition_children)
                  child.reverse_each { |c| stack << [c, :definition] }
                  term = Array(current.term_children)
                  term.reverse_each { |c| stack << [c, :definition] }
                end
                next unless current.is_a?(Lutaml::Model::Serializable)

                child_cell = if in_cell == :definition
                               :definition
                             elsif in_cell == true ||
                                 current.is_a?(::Ceradoc::CoreModel::TableCell)
                               true
                             end
                names = names_cache[current.class] ||=
                  WalkableAttributes.names(current.class)
                names.reverse_each do |name|
                  next if CHILD_LIST_SKIP.include?(name)

                  value = current.public_send(name)
                  if value.is_a?(Array)
                    value.reverse_each { |c| stack << [c, child_cell] }
                  elsif value.is_a?(Lutaml::Model::Serializable)
                    stack << [value, child_cell]
                  end
                end
              end
              collapse_cjk_boundaries(core)
            end

            # The pseudocode marker on a text run only tells typography to
            # leave the run alone; typography drops it during its walk.
            def clear_pseudocode_attributes(core)
              collect_nodes(core, ::Ceradoc::CoreModel::TextContent).each do |node|
                next unless node.attr("pseudocode").to_s == "true"

                node.element_attributes = Array(node.element_attributes).reject do |attr|
                  attr.name.to_s == "pseudocode"
                end
              end
            end

            def authored_cjk_spaces(texts)
              contexts = {}
              Array(texts).each do |text|
                text.to_s.each_line do |raw_line|
                  line = raw_line.chomp
                  next if line.ascii_only?

                  line.scan(CJK_GAP) do
                    match = Regexp.last_match
                    gap_start = match.begin(0) + match[1].length
                    gap_end = match.end(0)
                    left = line[0...gap_start]
                    right = line[gap_end..].to_s
                    (1..4).each do |size|
                      next if left.length < size || right.length < size

                      contexts[[size, left[-size..], right[0, size]]] =
                        true
                    end
                  end
                end
              end
              contexts
            end

            def collapse_cjk_spaces(text, protected_spaces)
              return text if text.empty?
              # The pass only collapses gaps between CJK characters; a run
              # without one is returned as it is without building a char array.
              return text if text.ascii_only? || !CJK_ANY.match?(text)
              return text unless text.include?(" ") || text.include?("\n")

              chars = text.chars
              out = []
              chars.each_with_index do |char, index|
                if char == "\n" && index.positive? &&
                    index < chars.length - 1 &&
                    cjk_char?(chars[index - 1]) &&
                    cjk_char?(chars[index + 1])
                  next
                end
                if char == " " && index.positive? &&
                    index < chars.length - 1 &&
                    cjk_char?(chars[index - 1]) &&
                    cjk_char?(chars[index + 1])
                  next unless authored_cjk_gap?(
                    protected_spaces, text, index,
                  )

                  out << char
                else
                  out << char
                end
              end
              out.join
            end

            def authored_cjk_gap?(contexts, text, index)
              left = text[0...index]
              right = text[(index + 1)..].to_s
              size = [4, left.length, right.length].min
              return false if size.zero?

              contexts[[size, left[-size..], right[0, size]]] ||
                false
            end

            def collapse_cjk_boundaries(core)
              each_child_list(core) do |_parent, _attribute, children|
                children.each_with_index do |child, index|
                  next unless child.is_a?(::Ceradoc::CoreModel::TextContent)

                  text = child.text.to_s
                  next if text.empty?
                  next unless text.end_with?(" ") || text.start_with?(" ")
                  next if text.ascii_only? || !CJK_ANY.match?(text)

                  updated = text
                  if updated.end_with?(" ") &&
                      cjk_char?(updated.rstrip[-1]) &&
                      cjk_char?(sibling_first_char(children, index))
                    updated = updated.rstrip
                  end
                  if updated.start_with?(" ") &&
                      cjk_char?(updated.lstrip[0]) &&
                      cjk_char?(sibling_last_char(children, index))
                    updated = updated.lstrip
                  end
                  child.text = updated unless updated.equal?(text)
                end
              end
            end

            def sibling_first_char(children, index)
              node = children[index + 1]
              inline_endpoint_char(node, :first)
            end

            def sibling_last_char(children, index)
              node = children[index - 1]
              inline_endpoint_char(node, :last)
            end

            def inline_endpoint_char(node, endpoint)
              case node
              when ::Ceradoc::CoreModel::TextContent
                text = node.text.to_s
                endpoint == :first ? text[0] : text[-1]
              when ::Ceradoc::CoreModel::InlineElement,
                   ::Ceradoc::CoreModel::LinkElement
                children = Array(node.children)
                if children.empty?
                  text = node.content.to_s
                  endpoint == :first ? text[0] : text[-1]
                else
                  ordered = endpoint == :first ? children : children.reverse
                  ordered.each do |child|
                    char = inline_endpoint_char(child, endpoint)
                    return char if char && !char.empty?
                  end
                  nil
                end
              end
            end

            def cjk_char?(char)
              char && !char.empty? && CJK_CHAR.match?(char)
            end

            # The source's declared front matter must have reached the
            # CoreModel as front matter entries.
            def check_frontmatter(parsed, core)
              declared = parsed.frontmatter.to_s.strip
              frontmatter = Array(core.children)
                .grep(::Ceradoc::CoreModel::FrontmatterBlock).first
              entries = frontmatter && Array(frontmatter.entries)
              arrived = entries && !(entries.empty? && frontmatter.schema.nil?)
              return if declared.empty? || arrived

              raise UnsupportedNode,
                    "Empty or malformed source frontmatter at document/frontmatter"
            end

            def collect_nodes(node, klass, seen = {}.compare_by_identity)
              out = []
              klasses = klass.is_a?(Array) ? klass : nil
              stack = [node]
              names_cache = {}
              until stack.empty?
                current = stack.pop
                next if current.nil? || seen[current]

                seen[current] = true
                if current.is_a?(Array)
                  current.reverse_each do |child|
                    if child.is_a?(Array) ||
                        child.is_a?(Lutaml::Model::Serializable)
                      stack << child
                    end
                  end
                  next
                end
                next unless current.is_a?(Lutaml::Model::Serializable)

                if klasses
                  if klasses.length == 1
                    out << current if current.is_a?(klasses[0])
                  elsif klasses.any? { |k| current.is_a?(k) }
                    out << current
                  end
                elsif current.is_a?(klass)
                  out << current
                end
                names = names_cache[current.class] ||=
                  WalkableAttributes.names(current.class)
                names.reverse_each do |name|
                  next if CHILD_LIST_SKIP.include?(name)

                  value = current.public_send(name)
                  if value.is_a?(Array)
                    value.reverse_each do |child|
                      next unless child.is_a?(Lutaml::Model::Serializable) ||
                        child.is_a?(Array)

                      stack << child
                    end
                  elsif value.is_a?(Lutaml::Model::Serializable)
                    stack << value
                  end
                end
              end
              out
            end
          end
        end
      end
    end
  end
end
