# frozen_string_literal: true

require "unicode_normalize/normalize"

module Metanorma
  class Compile
    module RactorSeal
      # Marker constant for autoload of StdlibSeals seals.
      module StdlibSeals; end

      class << self
        def worker_normalize_utf8(string, form)
          case form
          when :nfc
            string.gsub(worker_normalize_regexp(:c)) { |m| ::UnicodeNormalize.nfc_one(m) }
          when :nfd
            string.gsub(worker_normalize_regexp(:d)) { |m| ::UnicodeNormalize.nfd_one(m) }
          when :nfkc
            string.gsub(worker_normalize_regexp(:k), ::UnicodeNormalize::KOMPATIBLE_TABLE)
                  .gsub(worker_normalize_regexp(:c)) { |m| ::UnicodeNormalize.nfc_one(m) }
          when :nfkd
            string.gsub(worker_normalize_regexp(:k), ::UnicodeNormalize::KOMPATIBLE_TABLE)
                  .gsub(worker_normalize_regexp(:d)) { |m| ::UnicodeNormalize.nfd_one(m) }
          else
            raise ArgumentError, "Invalid normalization form #{form}."
          end
        end

        def worker_normalize_regexp(kind)
          regexps = ::Metanorma::Context.current
            .fetch(:metanorma_unicode_normalize_regexps) do
              {
                d: Regexp.compile(::UnicodeNormalize::REGEXP_D_STRING, ::Regexp::EXTENDED),
                c: Regexp.compile(::UnicodeNormalize::REGEXP_C_STRING, ::Regexp::EXTENDED),
                k: Regexp.compile(::UnicodeNormalize::REGEXP_K_STRING, ::Regexp::EXTENDED),
              }
            end
          regexps.fetch(kind)
        end

        # String#unicode_normalize for a worker Ractor: Ruby's stdlib
        # implementation leans on UnicodeNormalize's mutable regexps and memo
        # hashes, which a worker may not read. Normalize through the module's
        # frozen tables instead (block-form gsub); the compiled regexps
        # memoize per Ractor.
        def worker_unicode_normalize(string, form = :nfc)
          encoding = string.encoding
          return worker_normalize_utf8(string, form) if encoding == ::Encoding::UTF_8
          return string if encoding == ::Encoding::US_ASCII

          worker_normalize_utf8(string.encode(::Encoding::UTF_8), form)
            .encode(encoding)
        end

        def seal_stdlib_constants!
          if defined?(::Gem::Requirement::DefaultRequirement)
            # Gem::Requirement matches versions against this unfrozen
            # [operator, version] pair in workers.
            Ractor.make_shareable(::Gem::Requirement::DefaultRequirement)
          end
          if defined?(::Logger::Severity)
            # Logger::Severity::LEVELS is a private, unfrozen Hash constant
            # read by Logger::Severity.coerce in workers.
            Ractor.make_shareable(::Logger::Severity.const_get(:LEVELS))
          end
          begin
            require "open-uri"
            Ractor.make_shareable(::OpenURI::Options) if
              defined?(::OpenURI::Options) && !Ractor.shareable?(::OpenURI::Options)
          rescue LoadError
            nil
          end
          return unless defined?(::UnicodeNormalize)

          # The stdlib regexp source strings are interpolated literals
          # (unfrozen); a worker normalizes through them (see
          # worker_unicode_normalize).
          %i[REGEXP_D_STRING REGEXP_C_STRING REGEXP_K_STRING].each do |name|
            Ractor.make_shareable(::UnicodeNormalize.const_get(name))
          end
        end

      # Ruby's String#unicode_normalize uses the stdlib UnicodeNormalize
      # implementation whose mutable regexps and memo hashes a worker Ractor
      # may not read; in a worker it normalizes through the frozen tables
      # instead (see .worker_unicode_normalize).

      end
      module StringUnicodeNormalizeSeal
        def unicode_normalize(form = :nfc)
          return super if Ractor.current == Ractor.main

          Metanorma::Compile::RactorSeal.worker_unicode_normalize(self, form)
        end
      end

    end
  end
end
