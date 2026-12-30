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
        # A string conversion without base_dir anchors Asciidoctor at the
        # process working directory: asset macro targets and the
        # safe-mode include jail all resolve against it, making the
        # compile output depend on where it was invoked from. An
        # explicit base_dir anchors them at the given directory instead.
        options[:base_dir] and
          out_opts[:base_dir] = File.expand_path(options[:base_dir])
        ::Asciidoctor.convert(file, out_opts)
      end

      # Split a raw Asciidoc file into its header and body. The header
      # spans the doctitle line and the attribute entries that follow
      # it; Asciidoctor permits blank lines and comments between the
      # entries, so a split at the first blank line would silently drop
      # every attribute after it (metanorma-cli#528: "Please specify a
      # standard type" on the second document of a site generate).
      #
      # @param file [String] raw Asciidoc source.
      # @return [Array<(String, String), (nil, nil)>] +[header, body]+;
      #   +[nil, nil]+ if +file+ does not split.
      def header(file)
        file or return [nil, nil]
        lines = file.delete_prefix("\uFEFF").split("\n")
        trailing = file.end_with?("\n") ? "\n" : ""
        idx = header_end(lines)
        hdr = lines.take(idx)
        hdr.pop while hdr.last&.strip == ""
        ["#{hdr.join("\n")}\n", "#{lines.drop(idx).join("\n")}#{trailing}"]
      end

      # Comments, attributes and preprocessor directives may precede the
      # title. Only the title block can contain free-form author details.
      def header_end(lines)
        idx, body_start = scan_header_entries(lines, 0)
        idx += 1 while lines[idx]&.match?(/\A\[.*\]\s*\z/)
        return body_start unless document_title?(lines, idx)

        # A blank line inside a block comment does not end the title block.
        while idx < lines.length && !lines[idx].strip.empty?
          idx = next_header_line(lines, idx)
        end
        scan_header_entries(lines, idx).last
      end
      private :header_end

      def document_title?(lines, idx)
        lines[idx]&.match?(/\A[=#]\s+/) ||
          lines[idx + 1]&.match?(/\A={2,}\s*\z/)
      end
      private :document_title?

      HEADER_ENTRY = %r{\A(?:\s*\z|//|:|(?:ifn?def|ifeval|endif|include)::)}

      # A leading include or conditional may start the body. An attribute
      # confirms it belongs to the header only if the conditional closes
      # before the body. Never split a conditional to insert attributes.
      def scan_header_entries(lines, idx)
        first_directive = nil
        conditions = []
        while HEADER_ENTRY.match?(lines[idx])
          line = lines[idx]
          first_directive ||= idx if body_directive?(line, conditions)
          first_directive = nil if line.start_with?(":")
          track_header_condition(conditions, line, idx)
          idx = next_header_line(lines, idx)
        end
        [idx, first_directive || conditions.fetch(0, idx)]
      end
      private :scan_header_entries

      def body_directive?(line, conditions)
        conditions.empty? && line.start_with?("include::", "if")
      end
      private :body_directive?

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

        idx += 1 while idx < lines.length && lines[idx].rstrip != line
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
      # @param file [String] raw Asciidoc source (header is
      #   re-extracted internally).
      # @return [Hash] subset of the keys +:type+, +:extensions+,
      #   +:relaton+, +:asciimath+, +:novalid+.
      def extract_metanorma_options(file)
        hdr, = header(file)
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
      def extract_options(file)
        hdr, = header(file)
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
    end
  end
end
