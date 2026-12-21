# frozen_string_literal: true

module Metanorma
  module Html
    module Concerns
      # Publisher-mark emission from the theme's logo records.
      #
      # The engine hardcodes only the selection semantics: resolve the
      # publishers (bibdata first, the records' publisher set otherwise),
      # take the slot's declared (use × style) combos from `logo_slots`,
      # and resolve each combo exactly against the `logos` records for the
      # document language. Every declared combo is emitted as a tagged
      # span whose class carries the style value (cover-logo-color-light,
      # brand-logo-color-dark, cover-logo-bw, ...); CSS selects the active
      # style client-side.
      #
      # Misses skip the slot and surface a typed diagnostic — never a
      # silent drop. An undeclared primary combo falls back ONLY to the
      # slot's explicitly declared fallback combo, itself data on the
      # record; that substitution is diagnosed too.
      module PublisherLogos
        # Per-publisher span HTML for one render slot: an array of joined
        # span strings, one entry per publisher that has at least one
        # resolvable mark.
        def publisher_logo_spans(slot:, height:, span_class:)
          publishers = flavor_publishers(extract_primary_doc_id)
          records = theme.logos
          return [] if publishers.empty? && records.empty?

          doc_lang = language
          display_pubs = publishers.empty? ? records.map(&:publisher).uniq : publishers

          display_pubs.filter_map do |pub|
            spans = publisher_slot_spans(pub, slot, doc_lang, height, span_class)
            next if spans.empty?

            spans.join("\n")
          end
        end

        private

        def publisher_slot_spans(publisher, slot, doc_lang, height, span_class)
          entries = theme.logo_slots_for(slot)
          if entries.empty?
            record_render_warning(
              "logo miss: theme declares no logo_slots entries for slot " \
              "#{slot.inspect} — publisher #{publisher.inspect} slot skipped",
            )
            return []
          end

          spans = entries.filter_map do |entry|
            file = theme.logo_file(publisher: publisher, use: entry.use,
                                   style: entry.style, lang: doc_lang)
            if file.nil? && entry.fallback_use
              file = theme.logo_file(publisher: publisher,
                                     use: entry.fallback_use,
                                     style: entry.fallback_style,
                                     lang: doc_lang)
              if file
                record_render_warning(
                  "logo fallback: publisher #{publisher.inspect} slot " \
                  "#{slot.inspect} (#{entry.use}/#{entry.style}) has no " \
                  "record — declared fallback " \
                  "(#{entry.fallback_use}/#{entry.fallback_style}) used",
                )
              end
            end
            next record_logo_miss(publisher, slot, entry, doc_lang) if file.nil?

            svg = load_logo_svg(file, height: height)
            next record_logo_load_failure(publisher, slot, entry, file) unless svg

            %(<span class="#{span_class} #{span_class}-#{entry.style}" aria-label="#{publisher} logo">#{svg}</span>)
          end
          spans.compact
        end

        def record_logo_miss(publisher, slot, entry, doc_lang)
          record_render_warning(
            "logo miss: no #{entry.use}/#{entry.style} record for " \
            "publisher #{publisher.inspect} (document language " \
            "#{doc_lang.inspect}) — slot #{slot.inspect} skipped",
          )
          nil
        end

        def record_logo_load_failure(publisher, slot, entry, file)
          record_render_warning(
            "logo load failed: #{file} (publisher #{publisher.inspect}, " \
            "slot #{slot.inspect}, #{entry.use}/#{entry.style}) — skipped",
          )
          nil
        end
      end
    end
  end
end
