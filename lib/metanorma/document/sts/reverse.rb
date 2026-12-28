# frozen_string_literal: true

require "metanorma/document"
require "metanorma/standoc/document"

module Metanorma
  module Document
    module Sts
      # Reverse direction of the STS transformer engine: read a NISO/ISO
      # STS XML document through the sts-ruby typed model and build the
      # Metanorma typed document model, serialized as Metanorma XML.
      #
      #   Metanorma::Document::Sts::Reverse.convert(sts_xml)
      #   Metanorma::Document::Sts.reverse(sts_xml, profile: nil)
      #
      # The forward engine maps presentation XML to the STS typed
      # model; this module maps the STS typed model back to the
      # flavor-agnostic Metanorma document model
      # ({Metanorma::Standoc::Document::Root}). Nothing here inspects
      # XML strings: every input is the parsed sts-ruby model and every
      # output is a typed Metanorma model serialized by lutaml-model.
      #
      # Open/closed: every builder is constructed through
      # {Context#build}, so a flavor {Profile} can register a subclass
      # override (Profile#class_overrides) for any reverse step,
      # exactly like the forward engine.
      module Reverse
        autoload :Context, "metanorma/document/sts/reverse/context"
        autoload :StandardAdapter,
                 "metanorma/document/sts/reverse/standard_adapter"
        autoload :TextExtractor,
                 "metanorma/document/sts/reverse/text_extractor"
        autoload :Builder, "metanorma/document/sts/reverse/builder"
        autoload :InlineBuilder,
                 "metanorma/document/sts/reverse/inline_builder"
        autoload :BlockBuilder,
                 "metanorma/document/sts/reverse/block_builder"
        autoload :FrontBuilder,
                 "metanorma/document/sts/reverse/front_builder"
        autoload :BodyBuilder,
                 "metanorma/document/sts/reverse/body_builder"
        autoload :BackBuilder,
                 "metanorma/document/sts/reverse/back_builder"

        class << self
          # Convert a NISO STS XML string (or a parsed
          # {Sts::NisoSts::Standard}) into Metanorma XML.
          #
          # @param input [String, Pathname, #read, Sts::NisoSts::Standard]
          # @param profile [Profile, Symbol, nil]
          # @return [String] Metanorma XML.
          def convert(input, profile: nil)
            build(input, profile: profile).to_xml
          end

          # Build the typed Metanorma document model.
          #
          # @return [Metanorma::Standoc::Document::Root]
          def build(input, profile: nil)
            Context.new(parse(input), profile: resolve_profile(profile))
              .document
          end

          # Parse NISO STS XML through sts-ruby's typed model. A model
          # already parsed is returned unchanged.
          #
          # @return [Sts::NisoSts::Standard]
          def parse(input)
            return input if input.is_a?(::Sts::NisoSts::Standard)

            xml = input.is_a?(String) ? input : input.read
            ::Sts::NisoSts::Standard.from_xml(xml)
          end

          private

          def resolve_profile(profile)
            case profile
            when nil then Profiles.default
            when Profile then profile
            when Symbol then Profiles.resolve(profile)
            else
              raise ArgumentError,
                    "profile must be a Metanorma::Document::Sts::Profile, " \
                    "a registered profile name, or nil"
            end
          end
        end
      end
    end
  end
end
