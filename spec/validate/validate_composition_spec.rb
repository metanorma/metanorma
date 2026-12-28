# frozen_string_literal: true

require "spec_helper"

module Metanorma
  module Standoc
    RSpec.describe Validate do
      let(:log) { converter.log }
      let(:converter) do
        Converter.new("standoc", {}).tap do |conv|
          conv.init_image(Asciidoctor.load(""))
        end
      end
      let(:validator) { described_class.new(converter) }
      let(:composition) { Document::Composition.standoc }

      def require_role(role)
        composition.clauses.detect { |c| c.role == role }.required = true
      end

      def valid_doc
        document(<<~XML, <<~BACK)
          <terms obligation="normative"/>
          <clause/><clause/>
        XML
          <annex/>
          <bibliography>
            <references normative="true"/>
            <references normative="false"/>
          </bibliography>
        BACK
      end

      def missing_attribute
        document('<terms id="t"/>')
      end

      def out_of_order
        document(<<~XML)
          <terms obligation="normative"/>
          <references id="refs" normative="true"/>
          <clause id="scope" type="scope"><clause/></clause>
        XML
      end

      def document(sections, back = "")
        Moxml.new(:leptris).parse(<<~XML)
          <metanorma>
            <sections>
              #{sections}
            </sections>
            #{back}
          </metanorma>
        XML
      end

      it "allows optional Scope and repeated body clauses in cleaned XML" do
        validator.composition_validate(valid_doc)
        expect(log.diagnostics).to be_empty
      end

      it "counts relocated normative references toward the required role" do
        require_role("normative-references")
        checker = described_class::CompositionChecker.new(composition)
        expect(checker.check(valid_doc)).to be_empty
      end

      def late_clause(id, line)
        have_attributes(rule_id: "STANDOC_78", node_id: id,
                        source_span: have_attributes(line: line))
      end

      it "reports each late role at its own location and ignores subclauses" do
        validator.composition_validate(out_of_order)
        expect(log.diagnostics).to match([late_clause("refs", 4),
                                          late_clause("scope", 5)])
      end

      it "keeps a missing attribute as a model violation" do
        checker = described_class::CompositionChecker.new(composition)
        expect(checker.check(missing_attribute)).to contain_exactly(
          an_instance_of(Document::Composition::Violation)
            .and(have_attributes(node_id: "t", line: 3)),
        )
      end

      it "logs the missing attribute at its clause" do
        validator.composition_validate(missing_attribute)
        expect(log.diagnostics.first).to have_attributes(
          rule_id: "STANDOC_79", node_id: "t", policy: "warning",
          message: "Clause terms requires attribute obligation"
        )
      end

      context "with a flavor requiring Scope" do
        let(:doc) do
          document('<terms id="t" anchor="terms" obligation="normative"/>')
        end

        def policy
          described_class::Suppression::Config.from_yaml_string(<<~YAML)
            rules:
              STANDOC_77:
                severity: escalate
          YAML
        end

        before do
          require_role("scope")
          allow(validator).to receive(:composition).and_return(composition)
        end

        it "warns at the insertion point" do
          validator.content_validate(doc)
          expect(log.diagnostics.first).to have_attributes(
            rule_id: "STANDOC_77", stage: "composition", policy: "warning",
            node_anchor: "terms", source_span: have_attributes(line: 3)
          )
        end

        it "allows the build to finish by default" do
          validator.content_validate(doc)
          expect(log.gate_failures).to be_empty
        end

        it "accepts a document containing the required Scope" do
          scope = '<clause type="scope"><title>Scope</title></clause>'
          validator.content_validate(document(scope))
          expect(log.diagnostics).to be_empty
        end

        it "finishes the remaining checks before the gate" do
          log.suppression = policy
          allow(converter).to receive(:requirement_validate)
          validator.content_validate(doc)
          expect(converter).to have_received(:requirement_validate).with(doc)
        end

        it "lets policy escalate the warning at the build gate" do
          log.suppression = policy
          allow(converter).to receive(:clean_abort).and_raise(SystemExit.new(1))
          validator.content_validate(doc)
          expect { validator.gate(doc) }.to raise_error(SystemExit)
        end
      end
    end
  end
end
