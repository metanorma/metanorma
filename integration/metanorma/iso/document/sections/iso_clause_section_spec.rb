# frozen_string_literal: true

# With metanorma-gb (~> 1.5.25) in the consumer bundle, run this file
# with bundle exec rspec integration/
# Loading ISO registers its HTML engine globally, so run this spec separately.
require "spec_helper"
require "metanorma/gb/document"

RSpec.describe Metanorma::Iso::Document::Sections::IsoClauseSection do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <sections>
          <clause id="_outer" untitled="true">
            <p>Outer text</p>
            <clause id="_inner" untitled="true"><p>Inner text</p></clause>
          </clause>
        </sections>
      </metanorma>
    XML
  end

  [Metanorma::Iso::Document::Root,
   Metanorma::Gb::Document::Root].each do |model|
    it "preserves untitled on clauses and subclauses in #{model}" do
      clause = model.from_xml(xml).sections.clause.first
      marked = be_a(described_class).and(have_attributes(untitled: true))

      expect([clause, clause.clause.first]).to all(marked)
    end
  end
end
