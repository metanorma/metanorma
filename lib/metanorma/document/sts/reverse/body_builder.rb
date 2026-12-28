# frozen_string_literal: true

module Metanorma
  module Document
    module Sts
      module Reverse
        # Builds the Metanorma <sections> container from the STS body:
        # every STS <sec> becomes a Metanorma <clause>, nested <sec>s
        # become nested <clause>s, and block content is appended at its
        # document position. Blocks sitting outside any <sec> are
        # collected into an untitled clause so nothing is dropped.
        class BodyBuilder < Builder
          def build
            Metanorma::Standoc::Document::Sections::Sections.new do |sections|
              append_body_children(sections)
            end
          end

          # Build a Metanorma clause from an STS <sec>.
          def build_clause(node)
            Metanorma::Standoc::Document::Sections::ClauseSection
              .new do |clause|
                apply_attributes(node, clause)
                adapter.children(node).each do |child|
                  append_section_child(child, clause)
                end
              end
          end

          private

          def append_body_children(sections)
            loose = nil
            adapter.body_children.each do |child|
              if section_node?(child)
                loose = append_top_section(sections, child)
              else
                loose ||= append_loose_clause(sections)
                append_child(child, loose)
              end
            end
          end

          def append_top_section(sections, node)
            clause = build_clause(node)
            sections.clause clause if clause
            nil
          end

          def section_node?(node)
            node.class.name.split("::").last == "Section"
          end

          def append_loose_clause(sections)
            clause = Metanorma::Standoc::Document::Sections::ClauseSection.new
            sections.clause clause
            clause
          end

          def apply_attributes(node, clause)
            id = field(node, :id)
            clause.id = id if present?(id)
            type = field(node, :type)
            clause.type = type.to_s if present?(type)
          end

          def append_section_child(child, clause)
            case child.class.name.split("::").last
            when "Label" then append_label(clause, child)
            when "Title" then append_title(clause, child)
            when "Section" then append_nested_clause(clause, child)
            when "TermSection" then append_term_section(clause, child)
            else append_child(child, clause)
            end
          end

          def append_label(clause, node)
            label = TextExtractor.text(node).strip
            clause.number = label unless label.empty?
          end

          def append_title(clause, node)
            title = inline_builder.title(node)
            clause.title title if title
          end

          def append_nested_clause(clause, node)
            nested = build_clause(node)
            clause.clause nested if nested
          end

          def append_term_section(clause, node)
            nested = build_term_section(node)
            clause.clause nested if nested
          end

          def build_term_section(node)
            Metanorma::Standoc::Document::Sections::ClauseSection
              .new do |clause|
                apply_attributes(node, clause)
                adapter.children(node).each do |child|
                  append_child(child, clause)
                end
              end
          end

          def append_child(child, target)
            return if child.nil?

            name = child.class.name.split("::").last
            return if name == "Label"

            if name == "Paragraph"
              append_paragraph(target, child)
            elsif name == "Section"
              append_nested_clause(target, child)
            else
              append_dispatched(target, child)
            end
          end

          def append_paragraph(target, node)
            para = inline_builder.paragraph(node)
            append_block(target, para, :paragraph) if para
          end

          def append_dispatched(target, child)
            kind, model = block_builder.dispatch(child)
            append_block(target, model, kind) if model && kind
          end
        end
      end
    end
  end
end
