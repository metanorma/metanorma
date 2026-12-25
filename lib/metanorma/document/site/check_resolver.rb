# frozen_string_literal: true

require_relative "link_resolver"

module Metanorma
  module Document
    module Site
      # The link resolver of a check: it sees one member's graph at a time. A
      # link into another member waits until every member's anchors are known
      # (settle). Links are kept as plain records, so no model outlives its
      # member.
      class CheckResolver < LinkResolver
        Doc = Struct.new(:document_key)
        # missed_only: a citation, recorded only when its target is missing.
        Record = Struct.new(:node, :target, :status, :citation, :member, :id,
                            :missed_only, :href, keyword_init: true)
        Anchor = Struct.new(:file, :fragment)
        Tally = Struct.new(:duplicates, :generated)
        Totals = Struct.new(:links, :broken, :duplicates, :used_files,
                            :missing_files, :hotspots, :source_relative,
                            :generated)

        def initialize(keys, members:, files:)
          super(nil, registry: nil, addresses: nil, members: members, files: files)
          @keys = keys.to_h { |key| [key, true] }
          @anchors = {}
          @page_ids = {}
          @all = Totals.new([], [], [], [], [], [], [], 0)
        end

        # Broken fragments as "document: target".
        def broken
          @broken.uniq
        end

        # One member at a time: enter its graph, render, leave. leave returns
        # what later members and the report need of it, as plain data, so a
        # member can be checked in another process; absorb takes it back.
        def enter(graph)
          @graph = graph
          @addresses = PageAddresses.new(graph)
          @registry = AnchorRegistry.new(graph)
          @links = []
          @broken = []
          @used_files = []
          @missing_files = []
          @unmapped_hotspots = []
          @source_relative = []
        end

        def leave(page_ids)
          key = @graph.roots.first.document_key
          @page_ids = { key => page_ids }
          records = @links.map { |link| record(link) }
          { key: key, anchors: anchors_of(key), page_ids: page_ids,
            links: records, broken: @broken,
            duplicates: @registry.duplicates,
            generated: @registry.generated.size, used_files: @used_files,
            missing_files: @missing_files, hotspots: @unmapped_hotspots,
            source_relative: @source_relative }
        end

        def absorb(member)
          key = member[:key]
          @anchors[key] = member[:anchors]
          @page_ids[key] = member[:page_ids]
          @all.links.concat(member[:links])
          @all.broken.concat(member[:broken])
          @all.duplicates.concat(member[:duplicates])
          @all.used_files.concat(member[:used_files])
          @all.missing_files.concat(member[:missing_files])
          @all.hotspots.concat(member[:hotspots])
          @all.source_relative.concat(member[:source_relative])
          @all.generated += member[:generated]
        end

        def cite(node, target)
          return if target.to_s.empty?

          link = resolve(node, target, record: false, citation: true)
          return unless %i[missing pending].include?(link.status)

          link.missed_only = true if link.status == :pending
          @links << link
        end

        # Resolves the links between members, then drops the citations found.
        def settle
          @links = @all.links
          @broken = @all.broken
          @used_files = @all.used_files
          @missing_files = @all.missing_files
          @unmapped_hotspots = @all.hotspots
          @source_relative = @all.source_relative
          @links.each { |link| settle_link(link) if link.status == :pending }
          @links.reject! { |link| link.missed_only && link.status != :missing }
          @registry = Tally.new(@all.duplicates, Array.new(@all.generated))
        end

        private

        def classify(node, target)
          link = super
          return link unless %i[missing external].include?(link.status)

          member = member_target(node, target)
          key, id = member || split(node, target)
          other = (key != node.document_key && @keys.key?(key)) ||
            (target != node.document_key && @keys.key?(target))
          return link unless other

          Record.new(node: node, target: target, status: :pending,
                     member: member && key, id: id && [key, id])
        end

        def record(link)
          return link if link.is_a?(Record) && link.node.is_a?(Doc)

          doc = Doc.new(link.node.document_key)
          if link.is_a?(Record)
            link.node = doc
            return link
          end

          note_broken(doc.document_key, link.target, local_anchor(link))
          Record.new(node: doc, target: link.target, status: link.status,
                     citation: link.citation)
        end

        def local_anchor(link)
          return unless link.target_node && link.fragment

          [link.target_node.document_key,
           Anchor.new(@addresses.file(link.target_node), link.fragment)]
        end

        def note_broken(from, target, found)
          return unless found

          key, anchor = found
          ids = @page_ids.fetch(key).fetch(anchor.file, nil)
          @broken << "#{from}: #{target}" unless ids&.include?(Metanorma::Utils.escape_html(anchor.fragment))
        end

        def anchors_of(key)
          anchors = @registry.entries_of(key).transform_values do |entry|
            Anchor.new(@addresses.file(entry.node), entry.fragment)
          end
          [anchors, @registry.id_suffix(key)]
        end

        def settle_link(link)
          key, id = link.id
          anchor = id && anchor_in(key, id)
          if anchor
            link.status = key == link.node.document_key ? :internal : :cross_document
            note_broken(link.node.document_key, link.target, [key, anchor])
            return
          end
          link.status = status_of_document(link)
        end

        def anchor_in(key, id)
          anchors, suffix = @anchors[key]
          return unless anchors

          anchors[id] || (suffix && !id.end_with?(suffix) ? anchors["#{id}#{suffix}"] : nil)
        end

        def status_of_document(link)
          key = link.member || link.target
          if (link.id.nil? || !link.member) && @anchors.key?(key)
            return key == link.node.document_key ? :internal : :cross_document
          end

          safe_external?(link.target) ? :external : :missing
        end
      end
    end
  end
end
