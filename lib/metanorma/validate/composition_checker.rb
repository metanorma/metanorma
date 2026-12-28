# frozen_string_literal: true

module Metanorma
  module Standoc
    class Validate
      class CompositionChecker
        def initialize(composition)
          @clauses = Array(composition.clauses)
        end

        def check(doc)
          return [] if @clauses.empty?

          @violations = []
          @root = doc.root
          @matches = @clauses.map { |clause| @root.xpath(clause.selector) }
          check_presence
          check_sequence
          @violations
        end

        private

        def present_roles
          @clauses.each_index.filter_map do |index|
            @clauses[index].role if @matches[index].any?
          end
        end

        def check_presence
          accounted_for = present_roles
          @clauses.each_with_index do |clause, index|
            clause.required or next
            accounted_for.include?(clause.role) and next
            report("STANDOC_77", clause, insertion_point(index))
            accounted_for << clause.role
          end
        end

        # Point at the next clause where the missing one should have
        # been inserted, or at the enclosing document when empty.
        def insertion_point(index)
          following = @matches.drop(index + 1).find(&:any?)
          return following.first if following

          preceding = @matches.take(index).reverse.find(&:any?)
          return preceding.last if preceding

          @root.at("./sections") || @root
        end

        def clause_ranks
          ranks = {}
          @matches.each_with_index do |nodes, index|
            nodes.each { |node| ranks[node] = index }
          end
          ranks
        end

        def check_sequence
          ranks = clause_ranks
          highest = -1
          @root.xpath(@clauses.map(&:selector).join(" | ")).each do |node|
            rank = ranks.fetch(node)
            clause = @clauses[rank]
            report("STANDOC_78", clause, node) if rank < highest
            highest = [highest, rank].max
            check_attributes(clause, node)
          end
        end

        def check_attributes(clause, node)
          Array(clause.required_attributes).each do |name|
            node[name].to_s.strip.empty? or next
            report("STANDOC_79", clause, node, name)
          end
        end

        def report(rule_id, clause, node, attribute_name = nil)
          violation = Document::Composition::Violation.new(
            rule_id: rule_id, role: clause.role, attribute_name: attribute_name,
          )
          violation.node = node
          @violations << violation
        end
      end
    end
  end
end
