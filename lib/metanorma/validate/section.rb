require "nokogiri"

module Metanorma
  module Standoc
    class Validate
      module Section
        # A StandardError a check raises becomes an error-policy
        # :composition Diagnostic, and content_validate's gate then stops
        # the build. It is re-raised when the log drops or downgrades the
        # diagnostic (novalid, suppression), so the gate would not fail.
        def section_validate(doc)
          sourcecode_style(doc.root)
          hanging_para_style(doc.root)
          clause_title_style(doc.root)
          asset_style(doc.root)
        rescue StandardError => e
          diagnostic = Metanorma::Diagnostic.from_exception(e,
                                                            stage: :composition)
          @log.emit(diagnostic)&.policy == "error" or raise
        end

        def sourcecode_style(root)
          root.xpath("//sourcecode").each do |x|
            callouts = x.xpath("./body/callout")
            annotations = x.xpath("./callout-annotation")
            callouts_error(x, callouts, annotations)
          end
        end

        def callouts_error(elem, callouts, annotations)
          callouts.size != annotations.size or return
          if annotations.empty?
            @log.add("STANDOC_62", elem)
          else
            @log.add("STANDOC_47", elem,
                     params: [callouts.size, annotations.size])
          end
        end

        def style_warning(node, msg, text = nil)
          w = msg
          w += ": #{text}" if text
          @log.add("STANDOC_48", node, params: [w])
        end

        def reject_metanorma_extension
          ->(node) {
            node.ancestors.detect do |x|
              x.name == "metanorma-extension"
            end
          }
        end

        def asset_title_style(root)
          root.xpath("//figure[image][not(name)]")
            .reject(&reject_metanorma_extension).each do |node|
            style_warning(node, "Figure should have title", nil)
          end
          (root.xpath("//table[not(name)]") - root.xpath("//sourcecode//table"))
            .reject(&reject_metanorma_extension).each do |node|
            style_warning(node, "Table should have title", nil)
          end
        end

        def clause_title_style(root)
          root.xpath("//*[self::clause or self::appendix]" \
                     "[not(title or @untitled = 'true')]" \
                     "[not(@unnumbered = 'true')]" \
                     "[not(ancestor::preface or ancestor::boilerplate or " \
                     "ancestor::metanorma-extension)]").each do |node|
            style_warning(node, "Clause should have title")
          end
        end

        def asset_style(root)
          asset_title_style(root)
        end

        def hanging_para_style(root)
          root.xpath("//clause | //annex | //foreword | //introduction | " \
                     "//acknowledgements | //executivesummary").each do |c|
            c.at("./clause") or next
            c.elements.reject do |n|
              %w(clause title).include? n.name
            end.empty? and next
            style_warning(c, "Hanging paragraph in clause")
          end
        end

        def norm_ref_validate(doc)
          doc.xpath("//references[@normative = 'true']/bibitem").each do |b|
            docid = b.at("./docidentifier[@type = 'metanorma']") or next
            /^\[\d+\]$/.match?(docid.text) or next
            @log.add("STANDOC_49", b)
          end
        end
      end
    end
  end
end
