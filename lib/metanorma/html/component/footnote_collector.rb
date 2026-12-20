# frozen_string_literal: true

module Metanorma
  module Html
    module Component
      # Collects footnote content encountered during rendering.
      # Deduplicates by footnote definition (target id, falling back to the
      # fn id/reference) so each definition appears once, even when several
      # <fn> references with differing reference attrs point at it.
      class FootnoteCollector
        def initialize
          @footnotes = []
          @entries_by_key = {}
        end

        def self.footnote_id(fn)
          fn.id || fn.reference.to_s
        end

        # Footnotes sharing a definition share this key: a non-empty target,
        # else the footnote's own id, else its reference. The document and
        # table collectors both use it.
        def self.identity_key(fn)
          target = fn.respond_to?(:target) ? fn.target : nil
          target.nil? || target.empty? ? footnote_id(fn) : target
        end

        # Register a footnote and return its FootnoteEntry.
        # +label_text+ is the fn's presentation autonum label; the first
        # registration's label wins.
        def register(fn, label_text: nil)
          fn_id = self.class.footnote_id(fn)
          key = self.class.identity_key(fn)

          if (seen = @entries_by_key[key])
            seen.references << "fnref-#{seen.number}-#{seen.references.size + 1}"
            seen.fmt_label ||= label_text
            return seen
          end

          entry = FootnoteEntry.new(
            id: fn_id,
            number: @footnotes.size + 1,
            reference: fn.reference.to_s,
            content: fn.p,
            fmt_label: label_text,
            source_fn: fn,
            references: ["fnref-#{@footnotes.size + 1}"],
          )
          @footnotes << entry
          @entries_by_key[key] = entry
          entry
        end

        def empty?
          @footnotes.empty?
        end

        def each(&)
          @footnotes.each(&)
        end

        def to_a
          @footnotes
        end
      end

      FootnoteEntry = Struct.new(:id, :number, :reference, :content, :fmt_label,
                                 :source_fn, :references, keyword_init: true)
    end
  end
end
