# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Resolves internal link targets inside rendered document content to
      # site routes and anchors. Missing targets are recorded and reported as
      # diagnostics by the builder.
      class ContentLinkResolver
        EXTERNAL_PATTERN = %r{\A(?:https?://|mailto:)}i

        # A relative file link resolved to a site asset path.
        MemberLink = Struct.new(:href)

        attr_reader :missing

        def initialize(targets, current_route: nil, file_resolver: nil,
                       locality_resolver: nil, scoped_targets: nil)
          @targets = targets
          @scoped_targets = scoped_targets || {}
          @current_route = current_route
          @file_resolver = file_resolver
          @locality_resolver = locality_resolver
          @missing = {}
        end

        def href_for(target, citation: false, locality: nil)
          value = target.to_s
          return value if external?(value)

          if locality && @locality_resolver
            resolved = @locality_resolver.call(value, locality.to_s)
            return resolved if resolved
          end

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

        def member_link(target)
          return nil if @file_resolver.nil?

          @file_resolver.call(target.to_s)
        end

        def unmapped_hotspot(_target)
          nil
        end

        private

        def lookup(value)
          lookup_in(@scoped_targets, value) || lookup_in(@targets, value)
        end

        def lookup_in(targets, value)
          href = targets[value]
          return href if href

          stripped = value.delete_prefix("#")
          return nil if stripped == value

          targets[stripped]
        end

        def external?(value)
          value.match?(EXTERNAL_PATTERN)
        end
      end
    end
  end
end
