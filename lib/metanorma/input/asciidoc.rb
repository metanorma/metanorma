require_relative "../semantic_bibdata"

module Metanorma
  module Input
    # Asciidoc input processor. Wraps Asciidoctor to convert raw
    # Asciidoc source into the flavor's semantic XML, and parses the
    # document header to extract metanorma- and Asciidoctor-level
    # configuration attributes (used by {Metanorma::Processor#extract_options}
    # and friends).
    class Asciidoc < Base
      # Convert +file+ to the target backend's output by running
      # +Asciidoctor.convert+ with safe-mode and metanorma-specific
      # attributes.
      #
      # @param file [String] raw Asciidoc source.
      # @param filename [String] +docfile+ value, used by Asciidoctor
      #   for include-relative path resolution.
      # @param type [Symbol] Asciidoctor backend symbol (e.g. +:iso+,
      #   +:standoc+).
      # @param options [Hash] passthrough options. Recognised:
      #   +:log+ (Asciidoctor logger), +:novalid+ (skip validation),
      #   +:validation_config+ (invocation validation policy path),
      #   +:output_dir+ (forwarded as the +output_dir+ attribute),
      #   +:base_dir+ (asset anchor: the directory that Asciidoctor
      #   resolves relative asset paths against and jails includes
      #   within; defaults to the process working directory).
      # @return [String] Asciidoctor convert output.
      # Enable STEM syntax handling (`stem:[...]`, `[stem]` blocks) for
      # every compile, without deciding the STEM flavor on the
      # document's behalf. The trailing `@` marks the attribute as a
      # soft set: it applies only when the document itself does not
      # carry a `:stem:` attribute entry. A hard set would clobber the
      # document's `:stem: latexmath` with Asciidoctor's empty default,
      # forcing every stem through the AsciiMath parser.
      STEM_ENABLE_ATTR = "stem@".freeze

      def process(file, filename, type, options = {})
        require "asciidoctor"
        attrs = ["nodoc", STEM_ENABLE_ATTR, "docfile=#{filename}",
                 "output_dir=#{options[:output_dir]}"]
        # The converter reads novalid as a document ATTRIBUTE; the bare
        # Asciidoctor option never reaches it, so --no-valid silently
        # failed to skip validation (suma's --no-valid included).
        attrs << "novalid" if options[:novalid]
        out_opts = { to_file: false, safe: :safe, backend: type,
                     header_footer: true, log: options[:log],
                     novalid: options[:novalid],
                     validation_config: options[:validation_config],
                     syntax_highlighter_factory:
                       Metanorma::Core::NullSyntaxHighlighterFactory,
                     attributes: attrs }
        # The compile's sink for the bibdata node the converter re-roots
        # from the semantic DOM it serialises (metanorma#2150). The
        # converter reads it back off the Asciidoctor document options.
        forward_bibdata_sink(options, out_opts)
        # A string conversion without base_dir anchors Asciidoctor at the
        # process working directory: asset macro targets and the
        # safe-mode include jail all resolve against it, making the
        # compile output depend on where it was invoked from. An
        # explicit base_dir anchors them at the given directory instead.
        options[:base_dir] and
          out_opts[:base_dir] = File.expand_path(options[:base_dir])
        ::Asciidoctor.convert(file, out_opts)
      end

      # Forward the compile's bibdata sink (metanorma#2150) into the
      # Asciidoctor options, where the converter reads it.
      def forward_bibdata_sink(options, out_opts)
        sink = options[Metanorma::SemanticBibdata::SINK_OPTION]
        out_opts[Metanorma::SemanticBibdata::SINK_OPTION] = sink if sink
      end

      # Split a raw Asciidoc file into its header and body. The header
      # spans the doctitle line and the attribute entries that follow
      # it; Asciidoctor permits blank lines and comments between the
      # entries, so a split at the first blank line would silently drop
      # every attribute after it (metanorma-cli#528: "Please specify a
      # standard type" on the second document of a site generate).
      #
      # Only the header region is scanned: lines are read from the start
      # until the boundary with the body, and the body is returned as
      # the remaining slice of +file+.
      #
      # @param file [String] raw Asciidoc source.
      # @param for_compile [Boolean] attach separated author lines to the
      #   title and retain the original separator in the remaining source.
      # @return [Array<(String, String), (nil, nil)>] +[header, body]+;
      #   +[nil, nil]+ if +file+ does not split.
      def header(file, for_compile: false)
        file or return [nil, nil]
        file = file.delete_prefix("\uFEFF")
        lines = HeaderLines.new(file)
        idx, author_gap = header_end(lines)
        hdr = lines.take(idx)
        hdr.pop while hdr.last&.strip == ""
        # An adjacent directive can supply header attributes or body text.
        # Preserve its spacing until Asciidoctor expands it.
        offset = lines.offset(for_compile ? hdr.length : idx)
        [header_text(hdr, for_compile && author_gap), rest_body(file, offset)]
      end

      def header_text(hdr, gap)
        hdr[gap] = hdr[gap].reject { |line| line.strip.empty? } if gap
        "#{hdr.join("\n")}\n"
      end
      private :header_text

      # Comments, attributes and preprocessor directives may precede the
      # title. Scan directives after it even when there is no blank line.
      def header_end(lines)
        idx, body_start = scan_header_entries(lines, 0)
        idx += 1 while lines[idx]&.match?(/\A\[.*\]\s*\z/)
        after_title = document_title_end(lines, idx) or return [body_start, nil]

        after_title_block, gap = title_block_end(lines, after_title)
        [scan_header_entries(lines, after_title_block).last, gap]
      end
      private :header_end

      def document_title_end(lines, idx)
        return idx + 1 if lines[idx]&.match?(/\A[=#]\s+/)

        idx + 2 if lines[idx + 1]&.match?(/\A={2,}\s*\z/)
      end
      private :document_title_end

      # A conditional author or revision is still part of the title block.
      # If the conditional reaches an include or the body, let the entry
      # scanner handle it from its opening directive.
      def title_block_end(lines, idx)
        seen_attribute = false
        conditions = []
        while title_line?(lines[idx])
          track_header_condition(conditions, lines[idx], idx)
          seen_attribute = true if lines[idx].start_with?(":")
          idx = next_header_line(lines, idx)
        end
        return [conditions.first, nil] unless conditions.empty?
        return [idx, nil] if seen_attribute

        separated_author_end(lines, idx)
      end
      private :title_block_end

      # Before the first attribute, a blank-separated author or revision
      # block is distinguished from a paragraph by the attributes after it.
      def separated_author_end(lines, start)
        first = skip_header_spacing(lines, start)
        idx = first
        idx += 1 while author_line?(lines[idx])
        return [start, nil] if idx == first

        attrs = skip_header_spacing(lines, idx)
        return [start, nil] unless lines[attrs].to_s.start_with?(":")

        [idx, attrs == idx ? (start...first) : nil]
      end
      private :separated_author_end

      def skip_header_spacing(lines, idx)
        while lines[idx]&.match?(%r{\A(?:\s*\z|//)})
          idx = next_header_line(lines, idx)
        end
        idx
      end
      private :skip_header_spacing

      def author_line?(line)
        line && !HEADER_ENTRY.match?(line) &&
          !line.match?(/\A(?:[=#]{1,6}\s|\[.*\]\s*\z|[-=.+*_]{4,}\s*\z)/)
      end
      private :author_line?

      TITLE_ENTRY = %r{\A(?::|//|(?:ifn?def|ifeval|endif)::)}
      HEADER_ENTRY = Regexp.union(TITLE_ENTRY, /\A(?:\s*\z|include::)/)

      def title_line?(line)
        TITLE_ENTRY.match?(line) || author_line?(line)
      end
      private :title_line?

      # A directive can introduce attributes within the same block. Once
      # a body include stands on its own, later attributes belong to the body.
      def scan_header_entries(lines, start)
        idx = start
        pending = nil
        conditions = []
        while HEADER_ENTRY.match?(lines[idx])
          break if body_block_end?(pending, start, lines[idx], conditions)

          pending = pending_directive(lines[idx], idx, pending, conditions)
          track_header_condition(conditions, lines[idx], idx)
          idx = next_header_line(lines, idx)
        end
        [idx, pending || conditions.fetch(0, idx)]
      end
      private :scan_header_entries

      # The scan at zero can still lead to a title. After the title, a
      # directive right at the scan start is attached to the title block
      # and can supply shared header attributes.
      def body_block_end?(pending, start, line, conditions)
        start.positive? && pending && pending > start &&
          conditions.empty? && line.strip.empty?
      end
      private :body_block_end?

      def pending_directive(line, idx, first, conditions)
        return nil if line.start_with?(":")
        return first if first || !conditions.empty?

        idx if line.start_with?("include::", "if")
      end
      private :pending_directive

      def track_header_condition(conditions, line, idx)
        case line
        when /\Aifn?def::[^\[]*\[\]\s*\z/, /\Aifeval::/
          conditions << idx
        when /\Aendif::/
          conditions.pop
        end
      end
      private :track_header_condition

      def next_header_line(lines, idx)
        line = lines[idx].rstrip
        return next_attribute_line(lines, idx) if line.start_with?(":")

        idx += 1
        return idx unless line.match?(%r{\A/{4,}\z})

        idx += 1 while lines[idx] && lines[idx].rstrip != line
        idx + 1
      end
      private :next_header_line

      def next_attribute_line(lines, idx)
        while lines[idx].rstrip.end_with?(" \\") &&
            !lines[idx + 1].to_s.strip.empty?
          idx += 1
        end
        idx += 1
        # A standalone + continues the attribute onto the following line.
        idx += 2 while lines[idx].to_s.match?(/\A\+\s*\z/)
        idx
      end
      private :next_attribute_line

      # Read metanorma-specific attributes from an Asciidoc header.
      # Supports both bare (e.g. +:document-class:+) and +mn-+ prefixed
      # forms (e.g. +:mn-document-class:+); +document-class+ and +flavor+
      # are aliases. Returns a +.compact+'d hash so absent keys are
      # omitted entirely.
      #
      # @param file [String] raw Asciidoc source.
      # @param header [String, nil] the already-extracted header of
      #   +file+, when the caller has it.
      # @return [Hash] subset of the keys +:type+, +:extensions+,
      #   +:relaton+, +:asciimath+, +:novalid+.
      def extract_metanorma_options(file, header = nil)
        hdr = header || self.header(file).first
        /\n:(?:mn-)?(?:document-class|flavor):\s+(?<type>\S[^\n]*)\n/ =~ hdr
        /\n:(?:mn-)?output-extensions:\s+(?<extensions>\S[^\n]*)\n/ =~ hdr
        /\n:(?:mn-)?relaton-output-file:\s+(?<relaton>\S[^\n]*)\n/ =~ hdr
        /\n(?<asciimath>:(?:mn-)?keep-asciimath:[^\n]*)\n/ =~ hdr
        /\n(?<novalid>:novalid:[^\n]*)\n/ =~ hdr
        if defined?(asciimath)
          asciimath =
            !asciimath.nil? && !/keep-asciimath:\s*false/.match?(asciimath)
        end
        asciimath = nil if asciimath == false
        {
          type: defined?(type) ? type&.strip : nil,
          extensions: defined?(extensions) ? extensions&.strip : nil,
          relaton: defined?(relaton) ? relaton&.strip : nil,
          asciimath: asciimath, novalid: !novalid.nil? || nil
        }.compact
      end

      # Normalise a bare-attribute form (e.g. +":use-xinclude:"+) so a
      # value-less attribute reads as +"true"+, while a present-value
      # attribute is left in its natural shape.
      #
      # @param attr [String, nil] line matching +":NAME:"+ ...
      # @param name [String] attribute name (without colons).
      # @return [String, nil] +"true"+ if value-less, the value
      #   otherwise; +nil+ if +attr+ was +nil+.
      def empty_attr(attr, name)
        attr&.sub(/^#{name}:\s*$/, "#{name}: true")&.sub(/^#{name}:\s+/, "")
      end

      # Asciidoc attributes whose presence is parsed as a string value
      # (no boolean default). See {#extract_options}.
      ADOC_OPTIONS =
        %w(htmlstylesheet htmlcoverpage htmlintropage scripts
           scripts-override scripts-pdf wordstylesheet i18nyaml
           standardstylesheet header wordcoverpage wordintropage
           ulstyle olstyle htmlstylesheet-override bare toclevels
           htmltoclevels doctoclevels sectionsplit base-asset-path
           body-font header-font monospace-font title-font
           align-cross-elements wordstylesheet-override ieee-dtd
           pdf-encrypt pdf-encryption-length pdf-user-password
           pdf-owner-password pdf-allow-copy-content pdf-allow-edit-content
           pdf-allow-assemble-document pdf-allow-edit-annotations
           pdf-allow-print pdf-allow-print-hq pdf-allow-fill-in-forms
           pdf-stylesheet pdf-stylesheet-override relaton-render-config
           fonts font-license-agreement pdf-allow-access-content
           pdf-encrypt-metadata iso-word-template document-scheme
           localize-number iso-word-bg-strip-color modspec-identifier-base
           html-site-chrome)
          .freeze

      # Boolean Asciidoc attributes that default to +true+ if the
      # attribute is bare (no value).
      EMPTY_ADOC_OPTIONS_DEFAULT_TRUE =
        %w(data-uri-image suppress-asciimath-dup use-xinclude
           source-highlighter).freeze

      # Boolean Asciidoc attributes that default to +false+ if the
      # attribute is bare (no value).
      EMPTY_ADOC_OPTIONS_DEFAULT_FALSE =
        %w(hierarchical-assets break-up-urls-in-tables toc-figures
           toc-tables toc-recommendations toc-examples).freeze

      # Convert an Asciidoc-style attribute name (kebab-case, possibly
      # ending in +-override+ or +-pdf+) into the Ruby symbol used in
      # this gem's option hashes.
      #
      # @param name [String] attribute name from Asciidoc header.
      # @return [Symbol]
      def attr_name_normalise(name)
        name.delete("-").sub(/override$/, "_override").sub(/pdf$/, "_pdf")
          .to_sym
      end

      # Read processor-relevant options from an Asciidoc header. Three
      # categories are scanned: string-valued ({ADOC_OPTIONS}), boolean
      # default-true ({EMPTY_ADOC_OPTIONS_DEFAULT_TRUE}), and boolean
      # default-false ({EMPTY_ADOC_OPTIONS_DEFAULT_FALSE}). The result
      # is +.compact+'d so absent keys are omitted.
      #
      # @param file [String] raw Asciidoc source.
      # @return [Hash{Symbol => String, Boolean}]
      def extract_options(file, header = nil)
        hdr = header || self.header(file).first
        ret = ADOC_OPTIONS.each_with_object({}) do |w, acc|
          m = /\n:#{w}:\s+([^\n]+)\n/.match(hdr) or next
          acc[attr_name_normalise(w)] = m[1]&.strip
        end
        ret2 = EMPTY_ADOC_OPTIONS_DEFAULT_TRUE.each_with_object({}) do |w, acc|
          m = /\n:#{w}:([^\n]*)\n/.match(hdr) || [nil, "true"]
          acc[attr_name_normalise(w)] = (m[1].strip != "false")
        end
        ret3 = EMPTY_ADOC_OPTIONS_DEFAULT_FALSE.each_with_object({}) do |w, acc|
          m = /\n:#{w}:([^\n]*)\n/.match(hdr) || [nil, "false"]
          acc[attr_name_normalise(w)] = !["false"].include?(m[1].strip)
        end
        ret.merge(ret2).merge(ret3).compact
      end

      private

      def rest_body(file, offset)
        body = file[offset..].to_s
        return "\n" if body.empty? && file.end_with?("\n")
        return body unless body.end_with?("\n\n")

        # Keep one trailing line feed, leaving other whitespace intact.
        size = body.bytesize
        size -= 1 while size.positive? && body.getbyte(size - 1) == "\n".ord
        body.byteslice(0, size + 1)
      end

      # The lines of a source string, split off only as far as they are
      # asked for, so that finding the header does not split the body.
      class HeaderLines
        def initialize(source)
          @source = source
          @lines = []
          @offsets = [0]
        end

        # @return [String, nil] line +index+, or nil past the last line.
        def [](index)
          read_line while @lines.length <= index &&
              @offsets.last < @source.length
          @lines[index]
        end

        def take(count)
          count.positive? and self[count - 1]
          @lines.take(count)
        end

        # Where line +index+ starts; the end of the source past the last.
        def offset(index)
          index.positive? and self[index - 1]
          @offsets.fetch(index, @source.length)
        end

        private

        def read_line
          start = @offsets.last
          stop = @source.index("\n", start) || @source.length
          @lines << @source[start...stop]
          @offsets << [stop + 1, @source.length].min
        end
      end
      private_constant :HeaderLines
    end
  end
end
