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
      # @return [Array<(String, String), (nil, nil)>] +[header, body]+;
      #   +[nil, nil]+ if +file+ does not split.
      # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
      # rubocop:disable Metrics/MethodLength, Metrics/PerceivedComplexity
      def header(file)
        file or return [nil, nil]
        trailing = file.end_with?("\n") ? "\n" : ""
        blank = ->(l) { l.match?(/\A\s*\z/) }
        attr_like = ->(l) { l.match?(%r{\A//}) || l.match?(/\A:/) }
        lines = []
        offsets = []
        pos = 0
        read_line = lambda do
          next if pos >= file.length

          offsets << pos
          nl = file.index("\n", pos)
          if nl
            lines << file[pos...nl]
            pos = nl + 1
          else
            lines << file[pos..]
            pos = file.length
          end
          next unless pos >= file.length

          while !lines.empty? && lines.last == ""
            lines.pop
            offsets.pop
          end
        end
        line_at = lambda do |i|
          read_line.call while lines.length <= i && pos < file.length
          lines[i]
        end
        first = 0
        first += 1 while line_at.call(first) && blank.(line_at.call(first))
        return ["\n", trailing] unless line_at.call(first)

        # A document starting with blank lines and no doctitle or
        # attribute entry has no header: the leading blanks are not a
        # header boundary but must not swallow the body either.
        if first.positive? && !attr_like.(line_at.call(first)) &&
            !line_at.call(first).to_s.start_with?("= ")
          return ["\n", rest_body(file, offsets[first], trailing)]
        end

        boundary = header_boundary(line_at, first, blank, attr_like)
        hdr = lines[0...(boundary || lines.length)]
        hdr.pop while !hdr.empty? && blank.(hdr[-1])
        rest = if boundary
                 rest_body(file, offsets[boundary], trailing)
               else
                 trailing
               end
        ["#{hdr.join("\n")}\n", rest]
      end
      # rubocop:enable Metrics/AbcSize, Metrics/CyclomaticComplexity
      # rubocop:enable Metrics/MethodLength, Metrics/PerceivedComplexity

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

      # The line index where the body starts, or nil when the header
      # runs to the end of the file. Leading blanks, the doctitle/author
      # block and blank-separated attribute/comment entries belong to
      # the header; the first other block after the attribute region
      # (or after the author block when no attributes follow) starts the
      # body.
      # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
      # rubocop:disable Metrics/MethodLength, Metrics/PerceivedComplexity
      def header_boundary(line_at, first, blank, attr_like)
        block_end = first
        block_end += 1 while line_at.call(block_end) &&
            !blank.(line_at.call(block_end))
        seen_attr = (first...block_end).any? do |i|
          attr_like.(line_at.call(i))
        end
        current = block_end
        while line_at.call(current)
          nxt = current + 1
          nxt += 1 while line_at.call(nxt) && blank.(line_at.call(nxt))
          break unless line_at.call(nxt)

          blk_end = nxt
          blk_end += 1 while line_at.call(blk_end) &&
              !blank.(line_at.call(blk_end))
          return nxt unless header_block?(
            line_at, attr_like, seen_attr, nxt, blk_end
          )

          seen_attr ||= (nxt...blk_end).any? do |i|
            attr_like.(line_at.call(i))
          end
          current = blk_end
        end
        nil
      end
      # rubocop:enable Metrics/AbcSize, Metrics/CyclomaticComplexity
      # rubocop:enable Metrics/MethodLength, Metrics/PerceivedComplexity

      # Whether the block at +from...+to+ continues the header: an
      # attribute/comment block, a block carrying attribute entries, or
      # the author/revision block before the attribute region.
      # rubocop:disable-next Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
      def header_block?(line_at, attr_like, seen_attr, from, to)
        return true if attr_like.(line_at.call(from))
        return true if !seen_attr && (from...to).any? do |i|
          attr_like.(line_at.call(i))
        end
        return true if !seen_attr && author_block?(line_at, from) &&
          next_block_attr?(line_at, attr_like, to)

        false
      end

      # A non-heading, non-block-delimiter block before the attribute
      # region (the doctitle's author and revision lines).
      def author_block?(line_at, from)
        line = line_at.call(from).to_s
        !line.match?(/\A={1,6}\s/) &&
          !line.match?(/\A\[.*\]\s*\z/) &&
          !line.match?(/\A(-{4,}|={4,}|\.{4,}|\+{4,}|\*{4,}|_{4,})\s*\z/)
      end

      def next_block_attr?(line_at, attr_like, from)
        idx = from
        idx += 1 while line_at.call(idx) && blank?(line_at.call(idx))
        !line_at.call(idx).nil? && attr_like.(line_at.call(idx))
      end

      def blank?(line)
        line.match?(/\A\s*\z/)
      end

      def rest_body(file, offset, trailing)
        file[offset..].to_s.sub(/\n+\z/, "") + trailing
      end
    end
  end
end
