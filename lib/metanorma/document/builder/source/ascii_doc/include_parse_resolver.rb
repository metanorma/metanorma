# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Resolves include text through {IncludeTextRecorder} and parses
          # each plain AsciiDoc include once to both the AsciiDoc parse
          # model and the CoreModel. The CoreModel fills the parse cache
          # Ceradoc's include resolver reads, so the resolver returns it
          # instead of parsing the file again; the parse model fills the
          # model cache {ParsedIncludes} reads. An include the source
          # preprocessors expand is parsed to both layers from the expanded
          # text, so its parse model carries the tables and named
          # attributes the CoreModel was built with.
          class IncludeParseResolver
            def initialize(recorder, parse_cache:, model_cache:)
              @recorder = recorder
              @parse_cache = parse_cache
              @model_cache = model_cache
              @source_texts = {}.compare_by_identity
            end

            def texts
              @recorder.texts
            end

            # The expanded source text an include's CoreModel and parse
            # model were parsed from when a before_parse preprocessor
            # rewrote the include; nil when the include's own text was
            # parsed.
            def source_text(included)
              @source_texts[included]
            end

            def protect_markers
              @recorder.protect_markers
            end

            def call(target:, base_dir:, options:, context:)
              content = @recorder.call(target: target, base_dir: base_dir,
                                       options: options, context: context)
              preparse(target, base_dir, options, content)
              content
            end

            private

            # Ceradoc's include resolver applies its text selectors to the
            # resolved content after the resolver returns and parses the
            # selected text; only an include with no selector has the
            # returned content parsed as-is, so only that include is
            # parsed ahead of the resolver. The include resolver's own
            # parser takes the content of the same shape.
            def preparse(target, base_dir, options, content)
              return if content.nil? || content.empty?
              return unless asciidoc_include?(target, base_dir)
              return unless plain_options?(options)
              return unless include_shape?(content)

              hooked = invoke_hook(:before_parse, content)
              core = if source_unchanged?(content, hooked)
                parsed_model_and_core(content)
              else
                expanded_model_and_core(hooked, content)
              end
              core = invoke_hook(:after_parse, core)
              @parse_cache[[:asciidoc, content]] = core
            end

            # The preprocessors rewrote the include's source: parse both
            # layers from the expanded text, keyed by the unexpanded
            # content the include resolver holds (the CoreModel parse
            # cache and the parse model cache). The source text recorded
            # for the include is the expanded text, so source-line lookups
            # see the lines the parsed models carry.
            def expanded_model_and_core(hooked, content)
              @source_texts[@recorder.texts.last] =
                AsciiDoc.restore_source_markers(hooked)
              parsed_model_and_core(hooked, key: content)
            end

            # The combined parse returns the parse model and the CoreModel
            # of the included source from one native parse. When the parse
            # model cannot materialize, the CoreModel still parses, as the
            # separate include parse did.
            def parsed_model_and_core(content, key: content)
              model, core = ::Ceradoc::AsciiDoc.parse_included_with_core(
                content,
              )
              @model_cache[key] = model
              core
            rescue StandardError
              ::Ceradoc::AsciiDoc.parse_to_core(content)
            end

            # The source preprocessors normalize an included file's
            # trailing newlines on every parse; the parsed trees are those
            # of the source itself.
            TRAILING_NEWLINES = /\n+\z/.freeze
            private_constant :TRAILING_NEWLINES

            def source_unchanged?(content, hooked)
              return true if hooked == content
              return false unless hooked.is_a?(String) &&
                content.is_a?(String)

              hooked.sub(TRAILING_NEWLINES, "\n") ==
                content.sub(TRAILING_NEWLINES, "\n")
            end

            def invoke_hook(point, value)
              return value unless defined?(::Ceradoc::Hooks)

              ::Ceradoc::Hooks.invoke(point, value, format: :asciidoc)
            end

            def plain_options?(options)
              return true if options.nil?

              !options.lines? && !options.tags? &&
                options.indent.nil? && options.leveloffset.nil?
            end

            # The combined include parse treats the content as titled only
            # when its opening bytes are a document title; the paired
            # include resolver looks at the first non-empty line. When the
            # two disagree, each parses the include itself.
            def include_shape?(content)
              text = content.to_s
              raw_titled = text.match?(/\A=\s/)
              first = text.lines.find { |line| !line.strip.empty? }
              raw_titled == first.to_s.match?(/\A=\s/)
            end

            # Mirrors Ceradoc's include format dispatch: a registered
            # parseable non-binary format other than AsciiDoc is parsed by
            # its own format module, and anything else falls back to
            # AsciiDoc.
            def asciidoc_include?(target, base_dir)
              context = ::Ceradoc.context
              detected = context.detect_format(
                File.expand_path(target, base_dir),
              )
              format = if detected && context.parse_format?(detected) &&
                  !context.binary_format?(detected)
                detected
              else
                :asciidoc
              end
              format.to_sym == :asciidoc
            end
          end
        end
      end
    end
  end
end
