# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Collection graph views" do
  let(:collection) { Metanorma::Document::Collection }
  let(:graph) { collection_section_graph }

  def view_entries(name, query, source = graph)
    collection::View.new(name: name, query: query).entries(source)
  end

  def predicate_ids(operator, **attributes)
    query = collection::NodeQuery.new(
      kind: "clause",
      predicates: [
        collection::Predicate.new(field: "metadata.topic",
                                  operator: operator, **attributes),
      ],
    )
    view_entries(operator, query).map { |entry| entry.node.id }
  end

  describe "view entry context at multiple grains" do
    it "selects a whole publication grain with root context" do
      entries = view_entries("publications",
                             collection::NodeQuery.new(kind: "publication"))

      expect(entries.length).to eq(1)
      entry = entries.first
      expect(entry.node).to equal(graph.resolve("pub"))
      expect([entry.title, entry.address, entry.anchor, entry.level,
              entry.numbering])
        .to eq(["Demo Publication", "urn:demo:pub", "pub", 0, nil])
      expect(entry.ancestors).to be_empty
      expect(entry.breadcrumb.map(&:id)).to eq(["pub"])
      expect(entry.outgoing_links.map do |link|
        [link.type, link.target, link.target_title]
      end).to eq([["contains", "ed", "First edition"]])
    end

    it "selects section grain with ancestors, numbering and outgoing links" do
      entries = view_entries("sections",
                             collection::NodeQuery.new(kind: "section"))

      expect(entries.map { |entry| entry.node.id })
        .to eq(%w[section-1 section-2])
      entry = entries.first
      expect([entry.title, entry.address, entry.level, entry.numbering])
        .to eq(["Scope", "urn:demo:pub#section-1", 3, "1.1.1"])
      expect(entry.ancestors.map(&:id)).to eq(%w[pub ed part-a])
      expect(entry.ancestors.map(&:title))
        .to eq(["Demo Publication", "First edition", "Part A"])
      expect(entry.ancestors.last.address)
        .to eq("urn:demo:pub#part-a")
      expect(entry.breadcrumb.map(&:id))
        .to eq(%w[pub ed part-a section-1])
      expect(entry.outgoing_links.map(&:target))
        .to eq(%w[clause-1 clause-2 figure-1])
      expect(entry.outgoing_links.map(&:type))
        .to eq(%w[contains contains contains])
      expect(entry.outgoing_links.last.role).to eq("figure")
    end

    it "selects clause grain with full context and resolved links" do
      entries = view_entries("clauses", collection::NodeQuery.new(kind: "clause"))

      expect(entries.map { |entry| entry.node.id })
        .to eq(%w[clause-1 clause-2 clause-3])
      first = entries.first
      expect([first.title, first.address, first.level, first.numbering])
        .to eq(["Purpose", "urn:demo:pub#clause-1", 4, "1.1.1.1"])
      expect(first.ancestors.map(&:id)).to eq(%w[pub ed part-a section-1])
      expect(first.breadcrumb.map(&:id))
        .to eq(%w[pub ed part-a section-1 clause-1])
      expect(first.outgoing_links.map do |link|
        [link.type, link.target, link.target_title]
      end).to eq([["xref", "clause-2", "Terms"]])

      third = entries.last
      expect([third.node.id, third.numbering]).to eq(["clause-3", "1.1.2.1"])
      expect(third.ancestors.map(&:id)).to eq(%w[pub ed part-a section-2])
      expect(third.outgoing_links.map do |link|
        [link.type, link.target, link.target_title]
      end).to eq([["normative-reference", "clause-1", "Purpose"]])
    end

    it "returns identical node content and context across query grains" do
      clause_entry = view_entries(
        "by_kind", collection::NodeQuery.new(kind: "clause")
      ).first
      others = [
        view_entries("by_ids", collection::NodeQuery.new(ids: ["clause-1"])).first,
        view_entries("by_canonical",
                     collection::NodeQuery.new(ids: ["urn:demo:clause-1"])).first,
        view_entries("by_parent",
                     collection::NodeQuery.new(kind: "clause",
                                               parent: "section-1")).first,
      ]
      expect(others.map(&:node)).to all(equal(clause_entry.node))
      expect(others.map(&:node)).to all(equal(graph.resolve("clause-1")))
      expect(others.map { |entry| entry.node.to_yaml })
        .to all(eq(clause_entry.node.to_yaml))
      expect(others.map(&:address)).to all(eq(clause_entry.address))
      expect(others.map(&:anchor)).to all(eq(clause_entry.anchor))
      expect(others.map(&:title)).to all(eq(clause_entry.title))
      expect(others.map(&:numbering)).to all(eq(clause_entry.numbering))
      expect(others.map(&:level)).to all(eq(clause_entry.level))
      expect(others.map do |entry|
        entry.ancestors.map(&:id)
      end).to all(eq(clause_entry.ancestors.map(&:id)))
      expect(others.map do |entry|
        entry.outgoing_links.map(&:target)
      end).to all(eq(clause_entry.outgoing_links.map(&:target)))
      expect(graph.nodes.length).to eq(9)
    end

    it "resolves explicit identity sets including aliases" do
      entries = view_entries(
        "cited", collection::NodeQuery.new(ids: ["clause-cited"])
      )
      expect(entries.map { |entry| entry.node.id }).to eq(["clause-3"])
      expect(entries.first.node).to equal(graph.resolve("clause-3"))
    end
  end

  describe "declarative filters" do
    it "filters by metadata equality and prefix predicate" do
      metadata_entries = view_entries(
        "normative",
        collection::NodeQuery.new(kind: "clause",
                                  metadata: { "status" => "normative" }),
      )
      expect(metadata_entries.map { |entry| entry.node.id })
        .to eq(%w[clause-1 clause-3])
      expect(predicate_ids("prefix", value: "ref")).to eq(["clause-3"])
    end

    it "supports contains, in, exists and ne predicates" do
      expect(predicate_ids("contains", value: "erm")).to eq(["clause-2"])
      expect(predicate_ids("in", values: %w[scope references]))
        .to eq(%w[clause-1 clause-3])
      expect(predicate_ids("exists")).to eq(%w[clause-1 clause-2 clause-3])
      expect(predicate_ids("ne", value: "scope")).to eq(%w[clause-2 clause-3])
    end

    it "filters by structural parent, level and depth" do
      by_parent = view_entries(
        "children",
        collection::NodeQuery.new(kind: "clause", parent: "section-1"),
      )
      expect(by_parent.map { |entry| entry.node.id }).to eq(%w[clause-1 clause-2])

      by_canonical_parent = view_entries(
        "canonical_parent",
        collection::NodeQuery.new(kind: "clause",
                                  parent: "urn:demo:section-1"),
      )
      expect(by_canonical_parent.map { |entry| entry.node.id })
        .to eq(%w[clause-1 clause-2])

      at_level = view_entries(
        "level4", collection::NodeQuery.new(kind: "clause", level: 4)
      )
      expect(at_level.map { |entry| entry.node.id })
        .to eq(%w[clause-1 clause-2 clause-3])

      shallow = view_entries(
        "shallow", collection::NodeQuery.new(kind: "section", depth: 3)
      )
      expect(shallow.map { |entry| entry.node.id })
        .to eq(%w[section-1 section-2])

      too_shallow = view_entries(
        "too_shallow", collection::NodeQuery.new(kind: "clause", depth: 3)
      )
      expect(too_shallow).to be_empty

      deep = view_entries(
        "deep", collection::NodeQuery.new(kind: "clause", level: 4,
                                          parent: "section-2")
      )
      expect(deep.map { |entry| entry.node.id }).to eq(["clause-3"])
    end

    it "selects variant scopes and disambiguates by variant fields" do
      variants = collection_variant_graph
      all_terms = view_entries("terms", collection::NodeQuery.new(kind: "term"),
                               variants)
      expect(all_terms.map { |entry| entry.node.id })
        .to eq(%w[term-en term-fr term-es])

      french = view_entries(
        "french", collection::NodeQuery.new(kind: "term", locale: "fr",
                                            script: "Latn"), variants
      )
      expect(french.map { |entry| entry.node.id }).to eq(["term-fr"])

      german = view_entries(
        "german", collection::NodeQuery.new(kind: "term", locale: "de"),
        variants
      )
      expect(german).to be_empty
    end
  end

  describe "query and view validation" do
    it "reports invalid predicates" do
      query = collection::NodeQuery.new(
        predicates: [
          collection::Predicate.new(field: "metadata.topic",
                                    operator: "nope", value: "x"),
        ],
      )
      diagnostics = query.validate_structure.diagnostics
      expect(diagnostics.map(&:code)).to eq(["invalid_query_predicate"])
      expect(diagnostics.first.details["reason"])
        .to eq("unsupported_operator")

      bad_field = collection::NodeQuery.new(
        predicates: [
          collection::Predicate.new(field: "nonsense", operator: "eq",
                                    value: "x"),
        ],
      )
      expect(bad_field.validate_structure.diagnostics.first.details["reason"])
        .to eq("unsupported_field")
    end

    it "validates parent resolution and ambiguity" do
      unresolved = collection::NodeQuery.new(parent: "missing")
      result = unresolved.validate(graph)
      expect(result.error_codes).to include("unresolved_query_parent")

      variants = collection_variant_graph
      ambiguous = collection::NodeQuery.new(parent: "urn:demo:term:1")
      expect(ambiguous.validate(variants).error_codes)
        .to include("ambiguous_query_parent")

      resolved = collection::NodeQuery.new(parent: "urn:demo:term:1",
                                           locale: "fr")
      expect(resolved.validate(variants).error_codes).to be_empty
    end

    it "reports empty views and invalid view structure" do
      empty_view = collection::View.new(
        name: "empty", query: collection::NodeQuery.new(kind: "nonexistent"),
      )
      result = empty_view.validate(graph)
      expect(result).not_to be_valid
      expect(result.error_codes).to include("empty_view")

      valid_view = collection::View.new(
        name: "clauses", query: collection::NodeQuery.new(kind: "clause"),
      )
      expect(valid_view.validate(graph)).to be_valid

      invalid_view = collection::View.new(name: nil, query: nil)
      expect(invalid_view.validate_structure.error_codes)
        .to eq(%w[invalid_view invalid_view])
    end
  end

  describe "entry serialization" do
    it "round-trips an entry with node and derived context" do
      entry = view_entries("clauses", collection::NodeQuery.new(kind: "clause"))
        .first
      parsed = collection::Entry.from_yaml(entry.to_yaml)

      expect(parsed.node.id).to eq("clause-1")
      expect(parsed.title).to eq("Purpose")
      expect(parsed.address).to eq(entry.address)
      expect(parsed.anchor).to eq("clause-1")
      expect(parsed.numbering).to eq("1.1.1.1")
      expect(parsed.level).to eq(4)
      expect(parsed.ancestors.map(&:id))
        .to eq(%w[pub ed part-a section-1])
      expect(parsed.outgoing_links.map(&:target)).to eq(["clause-2"])
    end
  end
end
