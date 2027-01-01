# frozen_string_literal: true

module Metanorma
  module Presentation
    # Presentation metadata's reconstructed Relaton bibdata hash. Building it
    # runs Relaton's flavor dispatch and YAML round-trip over //bibdata, which
    # only Liquid templates that reference +bibdata+ (or code reading the
    # value directly) need. The loader keeps the value transparent to those
    # consumers while leaving templates that never mention it free of the
    # work.
    class LazyBibdata
      def initialize(&loader)
        @loader = loader
      end

      def materialize
        @materialized ||= @loader.call
      end

      def to_liquid
        materialize
      end

      def to_hash
        materialize
      end

      def to_h
        materialize
      end

      def [](key)
        materialize[key]
      end

      def []=(key, value)
        materialize[key] = value
      end

      def dig(*keys)
        materialize.dig(*keys)
      end

      def ==(other)
        materialize == other
      end

      def eql?(other)
        materialize.eql?(other)
      end

      def hash
        materialize.hash
      end

      def respond_to_missing?(name, include_private = false)
        materialize.respond_to?(name, include_private)
      end

      def method_missing(name, *args, **kwargs, &block)
        materialize.public_send(name, *args, **kwargs, &block)
      end
    end
  end
end
