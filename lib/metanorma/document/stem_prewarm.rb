# frozen_string_literal: true

require "etc"

module Metanorma
  module Document
    # Parses the document's unique stem expressions in parallel Ractors
    # before the document model is built. AsciiMath parsing is the largest
    # CPU cost of stem-heavy documents and is pure per expression; each
    # worker returns the finished MathML fragments (shareable strings) that
    # the builder stores in its normal @stem_mathml cache. Any failure
    # leaves the cache empty and the serial builder path handles the stem.
    module StemPrewarm
      MIN_ENTRIES = 16
      MAX_WORKERS = 4

      module_function

      def fragments(document, keep_asciimath: false)
        return {} unless ractor_parallel_available?

        entries = collect_entries(document, keep_asciimath)
        return {} if entries.size < MIN_ENTRIES

        workers = [Etc.nprocessors, MAX_WORKERS, entries.size].min
        return {} if workers < 2

        notations = entries.values.map(&:first).uniq
        if ::Plurimath.respond_to?(:warm!)
          ::Plurimath.warm!(types: notations)
        end
        out = parse_parallel(entries.values, workers)
        warn "SteinPrewarm DEBUG entries=#{entries.size} workers=#{workers} out=#{out.size} cpus=#{Etc.nprocessors}"
        out
      rescue StandardError => e
        warn "SteinPrewarm DEBUG rescued #{e.class}: #{e.message} entries=#{defined?(entries) ? entries&.size : nil} cpus=#{Etc.nprocessors}"
        {}
      end

      def ractor_parallel_available?
        defined?(Ractor) && Ractor.current == Ractor.main &&
          Ractor.instance_methods.include?(:value)
      end

      def collect_entries(document, keep_asciimath)
        entries = {}
        seen = {}.compare_by_identity
        collect(document, seen, entries, keep_asciimath)
        entries
      end

      def collect(node, seen, entries, keep_asciimath)
        return if node.nil? || seen[node]

        seen[node] = true
        if node.is_a?(Array)
          node.each { |child| collect(child, seen, entries, keep_asciimath) }
        elsif node.is_a?(Lutaml::Model::Serializable)
          if node.is_a?(::Ceradoc::CoreModel::StemElement) ||
              node.is_a?(::Ceradoc::CoreModel::StemBlock)
            entry = Builder::StemMath.entry(node,
                                            keep_asciimath: keep_asciimath)
            if entry
              # Copy the node's text: shareable job strings are frozen and
              # must not freeze the CoreModel's own content strings.
              text = entry[4].dup
              entries[[entry[2], entry[3], text]] ||= [entry[2], entry[3], text]
            end
            return
          end
          WalkableAttributes.names(node.class).each do |name|
            value = node.public_send(name)
            collect(value, seen, entries, keep_asciimath) if
              value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
          end
        end
      end

      def parse_parallel(jobs, workers)
        chunks = Array.new(workers) { [] }
        jobs.each_with_index { |job, i| chunks[i % workers] << job }
        chunks.map! { |chunk| Ractor.make_shareable(chunk) }
        ractors = with_warning_silenced do
          chunks.map do |chunk|
            Ractor.new(chunk) { |items| StemPrewarm.worker(items) }
          end
        end
        out = {}
        ractors.each do |ractor|
          rows = ractor_result(ractor)
          rows.each { |key, fragment| out[key] = fragment }
        end
        out
      end

      def with_warning_silenced
        return yield unless Warning.categories.include?(:experimental)

        previous = Warning[:experimental]
        Warning[:experimental] = false
        yield
      ensure
        Warning[:experimental] = previous if defined?(previous)
      end

      def ractor_result(ractor)
        if Ractor.instance_methods.include?(:value)
          ractor.value
        else
          ractor.take
        end
      end

      def worker(items)
        rows = []
        items.each do |notation, block, text|
          fragment = Builder::StemMath.parse_fragment(
            notation: notation, block: block, text: text,
          )
          rows << [[notation, block, text], fragment]
        rescue StandardError
          # Leave this expression to the serial builder path, which raises
          # the supported diagnostic with its document path.
          next
        end
        Ractor.make_shareable(rows)
      end
    end
  end
end
