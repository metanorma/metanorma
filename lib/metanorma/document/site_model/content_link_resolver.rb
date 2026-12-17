# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Resolves internal link targets inside rendered document content to
      # site routes and anchors. Missing targets are recorded and reported as
      # diagnostics by the builder.
      class ContentLinkResolver
        EXTERNAL_PATTERN = %r{\A(?:https?://|mailto:)}i

        attr_reader :missing

        def initialize(targets, current_route: nil)
          @targets = targets
          @current_route = current_route
          @missing = {}
        end

        def href_for(target, citation: false)
          value = target.to_s
          return value if external?(value)

          href = lookup(value)
          return href if href

          @missing[value] = true unless citation
          nil
        end

        def cite(_target)
          nil
        end

        def source_link(_target)
          nil
        end

        def member_link(_target)
          nil
        end

        def unmapped_hotspot(_target)
          nil
        end

        private

        def lookup(value)
          href = @targets[value]
          return href if href

          stripped = value.delete_prefix("#")
          return nil if stripped == value

          @targets[stripped]
        end

        def external?(value)
          value.match?(EXTERNAL_PATTERN)
        end
      end
    end
  end
end
