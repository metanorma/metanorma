# frozen_string_literal: true

module Metanorma
  module Core
    # Asciidoctor's source-highlighter plug-in slot is not used: Metanorma
    # highlights sourcecode with Semalume during rendering. Asciidoctor
    # consults its global SyntaxHighlighter registry whenever a document
    # carries the +source-highlighter+ attribute — the same attribute
    # Metanorma reads as its own on/off switch. Passing this factory as the
    # +:syntax_highlighter_factory+ option to Asciidoctor.convert
    # short-circuits that lookup (Document#initialize checks the option
    # before the global registry) and keeps Asciidoctor's registry — which
    # is not Ractor-safe — out of the compile path.
    module NullSyntaxHighlighterFactory
      module_function

      def create(_name, _backend = "html5", **_opts)
        nil
      end
    end
  end
end
