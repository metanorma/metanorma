# frozen_string_literal: true

module Metanorma
  module Document
    module Sts
      module Reverse
        # Per-conversion state: the parsed STS standard, the active
        # profile, and the lazily-built collaborator steps. Every step
        # is constructed through {#build}, which resolves the class
        # through the profile's structure-hook registry — a flavor may
        # replace any reverse builder with a subclass.
        class Context
          attr_reader :standard, :profile

          def initialize(standard, profile: nil)
            @standard = standard
            @profile = profile || Profiles.default
          end

          def adapter
            @adapter ||= build(StandardAdapter).new(self)
          end

          def inline_builder
            @inline_builder ||= build(InlineBuilder).new(self)
          end

          def block_builder
            @block_builder ||= build(BlockBuilder).new(self)
          end

          def front_builder
            @front_builder ||= build(FrontBuilder).new(self)
          end

          def body_builder
            @body_builder ||= build(BodyBuilder).new(self)
          end

          def back_builder
            @back_builder ||= build(BackBuilder).new(self)
          end

          # Resolve a builder class through the profile overrides.
          #
          # @param base_class [Class]
          # @return [Class]
          def build(base_class)
            profile.resolve(base_class)
          end

          # Build the flavor-agnostic Metanorma document model: the
          # Standoc root with bibdata, sections and (when the STS back
          # matter carries a ref-list) bibliography.
          #
          # @return [Metanorma::Standoc::Document::Root]
          def document
            Metanorma::Standoc::Document::Root.new do |root|
              root.type = "semantic"
              root.bibdata front_builder.build
              root.sections body_builder.build
              bibliography = back_builder.build
              root.bibliography bibliography if bibliography
            end
          end
        end
      end
    end
  end
end
