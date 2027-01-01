require_relative "../converter/utils"
require_relative "image"
require_relative "section"
require_relative "table"
require_relative "term"
require_relative "schema"
# require "iev"

module Metanorma
  module Standoc
    class Validate
      extend Forwardable

      autoload :CompositionChecker, "metanorma/validate/composition_checker"

      # Declarative validation suppression (metanorma-standoc#1369).
      module Suppression
        autoload :Config, "metanorma/validate/suppression/config"
        autoload :RuleEntry, "metanorma/validate/suppression/config"
      end

      # The flavor identity of this validator; flavors override
      # (metanorma-iso "iso", metanorma-bsi "bsi"). Names the flavor's
      # profile directories and the metanorma-<flavor> gem for the
      # profile registry.
      def validation_flavor
        "standoc"
      end

      include Image
      include Section
      include Table
      include Term
      include Schema

      attr_reader :doc_ids, :doc_anchors, :doc_xrefs, :doc_id_seq,
                  :doc_anchor_seq, :doc_id_seq_hash, :doc_anchor_seq_hash,
                  :files_to_delete

      # Instance variables to copy from converter
      def copied_instance_variables
        %i[localdir dataurimaxsize svg_conform_profile no_isobib iev_globalname
           iev_localname c lang script locale i18n doctype docstage_valid]
      end

      def initialize(converter)
        @conv= converter
        @log = converter.log
        @files_to_delete = converter.files_to_delete
        copied_instance_variables.each do |var|
          instance_variable_set("@#{var}",
                                converter.instance_variable_get("@#{var}"))
        end
        @doc_ids = {}
        @doc_anchors = {}
        @doc_xrefs = {}
      end

      class << self
        attr_accessor :_file
      end

      def self.inherited(konv) # rubocop:disable Lint/MissingSuper
        konv._file = caller_locations(1..1).first.absolute_path
      end

      # Flavors can supply a declaration for their current @doctype.
      def composition
        @composition ||= Document::Composition.standoc
      end

      def composition_validate(doc)
        CompositionChecker.new(composition).check(doc).each do |finding|
          params = [finding.role, finding.attribute_name].compact
          @log.add(finding.rule_id, finding.node, stage: :composition, params:)
        end
      end

      def content_validate(doc)
        @doctype = doc.at("//bibdata/ext/doctype")&.text
        repeat_id_validate(doc.root) # feeds xref_validate, termsect_validate
        xref_validate(doc) # feeds nested_asset_validate
        composition_validate(doc)
        section_validate(doc)
        norm_ref_validate(doc)
        # iev_validate(doc.root) # disabled, access restrictions
        concept_validate(doc, "concept", "refterm")
        concept_validate(doc, "related", "preferred//name")
        preferred_validate(doc)
        termsect_validate(doc)
        table_validate(doc)
        @conv.requirement_validate(doc)
        image_validate(doc)
        block_validate(doc)
        math_validate(doc)
        # Here, not in validate, which some flavors replace.
        schematron_file_validate(doc)
      end

      # Stops the build when a diagnostic's policy resolves to error.
      # Runs last in validate, after the content, flavour and RNG schema
      # checks; clean_abort writes the report first.
      def gate(doc)
        failures = @log.gate_failures
        failures.empty? and return
        @conv.clean_abort("\n\nFATAL ERRORS:\n\n" \
                          "#{failures.map(&:message).join("\n\n")}", doc)
      end

      MATHML_NS = "http://www.w3.org/1998/Math/MathML".freeze

      def math_validate(doc)
        doc.xpath("//m:math", "m" => MATHML_NS).each do |m|
          if m.parent["validate"] == "false"
            m.parent.delete("validate")
          else
            math = mathml_sanitise(m.dup)
            error = math_validate_memo.fetch(math) do
              math_validate_memo[math] = math_roundtrip_error(math)
            end
            error and math_validate_error(math, m, error)
          end
        rescue StandardError => e
          math_validate_error(math, m, e)
        end
      end

      def math_validate_memo
        @math_validate_memo ||= {}
      end

      # The round-trip result depends only on the sanitised MathML string,
      # so identical expressions share one parse; nil means it succeeded.
      def math_roundtrip_error(math)
        Plurimath::Math.parse(math, "mathml").to_mathml
        nil
      rescue StandardError => e
        e
      end

      # The prefix strip matches element names only: a character class that
      # lets spaces and quotes through also matches inside attribute values,
      # and a value that carries a colon — MathML 4 intent markers do, e.g.
      # plurimath's `standard-uncertainty:concise(...)` — then corrupts into
      # an element (standoc#1495). Serialized XML cannot hold a bare `<`
      # inside an attribute value, so name characters are sufficient.
      def mathml_sanitise(math)
        math.to_xml(encoding: "US-ASCII").gsub(/ xmlns=["'][^"']+["']/, "")
          .gsub(%r{<[A-Za-z_][-\w.]*:}, "<").gsub(%r{</[A-Za-z_][-\w.]*:}, "</")
          .gsub(/>\s*\n\s*</, "><") # strip pretty-print whitespace; see STANDOC_33
      end

      def math_validate_error(math, elem, error)
        a = elem.parent.at("./asciimath")
        l = elem.parent.at("./latexmath")
        orig = ""
        a and orig += "\n\tAsciimath original: #{@c.decode(a.children.to_xml)}"
        l and orig += "\n\tLatexmath original: #{@c.decode(l.children.to_xml)}"
        @log.add("STANDOC_33", elem, params: [math, error, orig])
      end

      def nested_asset_validate(doc)
        nested_asset_validate_basic(doc)
        nested_note_validate(doc)
      end

      # The outer set counts notes, the inner set does not: an asset inside a
      # note is reported here, note-in-note by nested_note_validate. The inner
      # expression is the outer one relative to a node — it used to be rebuilt
      # with a gsub per outer node.
      NESTED_ASSET_XPATH = "//example | //figure | //termnote | " \
                           "//termexample | //table".freeze
      NESTED_ASSET_OUTER_XPATH = "#{NESTED_ASSET_XPATH} | //note".freeze
      NESTED_ASSET_INNER_XPATH = ".//example | .//figure | .//termnote | " \
                                 ".//termexample | .//table".freeze

      def nested_asset_validate_basic(doc)
        doc.xpath(NESTED_ASSET_OUTER_XPATH).each do |m|
          m.xpath(NESTED_ASSET_INNER_XPATH).each do |n|
            nested_asset_report(m, n, doc)
          end
        end
      end

      def nested_note_validate(doc)
        doc.xpath("//termnote | //note").each do |m|
          m.xpath(".//note").each do |n|
            nested_asset_report(m, n, doc)
          end
        end
      end

      def nested_asset_report(outer, inner, doc)
        outer.name == "figure" && inner.name == "figure" and return
        outer.name == "table" && inner.name == "example" and return
        @log.add("STANDOC_34", inner, params: [inner.name, outer.name])
        nested_asset_xref_report(outer, inner, doc)
      end

      def nested_asset_xref_report(outer, inner, _doc)
        i = @doc_xrefs[inner["anchor"]] or return
        @log.add("STANDOC_35", i,
                 params: [inner.name, outer.name, i.to_xml])
      end

      def validate(doc)
        @log.add_error_ranges(doc)
        content_validate(doc)
        stripped = formattedstr_strip_for_validation(doc)
        add_validation_namespace(doc)
        add_validation_namespace(stripped)
        schema_validate(stripped, schema_location)
        gate(doc)
      end

      # Content checks address the unqualified tree the cleanup passes
      # produced; the document namespace is declared for schema
      # validation (which reads the serialized form) and the result.
      def add_validation_namespace(doc)
        root = doc.root or return
        return if root.namespace&.href == @conv.xml_namespace

        root.add_namespace(nil, @conv.xml_namespace)
      end

      # Check should never happen with content ids, but will check it anyway
      # since consequences are so catastrophic
      def repeat_id_validate1(elem)
        if @doc_ids[elem["id"]]
          @log.add("STANDOC_36", elem,
                   params: [elem["id"], @doc_ids[elem["id"]][:line]])
        else
          @doc_ids[elem["id"]] =
            { line: elem.line_number, anchor: elem["anchor"] }.compact
        end
      end

      def repeat_anchor_validate1(elem)
        if @doc_anchors[elem["anchor"]]
          @log.add("STANDOC_36", elem,
                   params: [elem["anchor"], @doc_anchors[elem["anchor"]][:line]])
        else
          @doc_anchors[elem["anchor"]] =
            { line: elem.line_number, id: elem["id"] }
          @doc_anchor_seq << elem["anchor"]
        end
      end

      # Check should never happen with content ids, but will check it anyway
      def repeat_id_validate(doc)
        repeat_id_validate_prep
        doc.xpath("//*[@id]").each do |x|
          @doc_id_seq << x["id"]
          repeat_id_validate1(x)
          x["anchor"] and repeat_anchor_validate1(x)
        end
        @doc_id_seq_hash = @doc_id_seq.each_with_index
          .with_object({}) do |(x, i), m|
            m[x] = i
        end
        @doc_anchor_seq_hash = @doc_anchor_seq.each_with_index
          .with_object({}) do |(x, i), m|
            m[x] = i
        end
      end

      def repeat_id_validate_prep
        @doc_ids = {} # hash of all ids in document to line number, anchor
        @doc_anchors = {} # hash of all anchors in document to line number, id
        @doc_id_seq = [] # ordered list of all ids in document
        @doc_anchor_seq = [] # ordered list of all anchors in document
      end

      # Retrieve anchors between two nominated values
      # (exclusive of start_id AND exclusive of end_id)
      def get_anchors_between(start_id, end_id)
        start_index = @doc_anchor_seq_hash[start_id]
        end_index = @doc_anchor_seq_hash[end_id]
        start_index.nil? || end_index.nil? and return []
        start_index >= end_index and return []
        @doc_anchor_seq[start_index...end_index]
      end

      # manually check for xref/@target et sim. integrity
      def xref_validate(doc)
        xref_validate_exists(doc)
        xref_validate_unnumbered(doc)
        xref_range_record(doc)
      end

      def xref_validate_unnumbered(doc)
        targets = {}
        doc.xpath("//formula[@unnumbered='true']").each do |formula|
          [formula["id"], formula["anchor"]].compact.each do |target|
            targets[target] = formula
          end
        end
        return if targets.empty?

        doc.xpath("//xref/@target | //fmt-xref/@target").each do |x|
          formula = targets[x.text] or next
          @log.add("STANDOC_76", x.parent,
                   params: [x.text, formula.name])
        end
      end

      def xref_validate_exists(doc)
        @doc_xrefs = {}
        Metanorma::Utils::anchor_attributes.each do |a|
          doc.xpath("//#{a[0]}/@#{a[1]}").each do |x|
            @doc_xrefs[x.text] = x.parent
            @doc_anchors[x.text] and next
            @log.add("STANDOC_38", x.parent, params: [x.text])
          end
        end
      end

      # If there is an xref range, record the IDs between the two targets
      def xref_range_record(doc)
        doc.xpath("//xref//location[@connective = 'to']").each do |to|
          process_range_location(to)
        end
      end

      def process_range_location(to_location)
        # Get the preceding location element if it exists
        from = to_location.previous_element
        from && from.name == "location" or return
        from["target"] && to_location["target"] or return
        get_anchors_between(from["target"], to_location["target"])
          .each { |id| @doc_xrefs[id] = from }
      end

      def block_validate(doc)
        nested_asset_validate(doc)
        all_empty_block_validate(doc)
      end

      def all_empty_block_validate(doc)
        %w(note example admonition figure quote pre).each do |tag|
          empty_block_validate(doc, "//#{tag}", nil)
        end
        empty_block_validate(doc, "//sourcecode", "body")
        empty_block_validate(doc, "//formula", "stem")
        empty_block_validate(doc, "//ol", "li")
        empty_block_validate(doc, "//ul", "li")
        empty_block_validate(doc, "//dl", "dt")
      end

      def empty_block_validate(doc, tag, body)
        # require "debug"; binding.b
        doc.xpath(tag).each do |t|
          body and t = t.at("./#{body}")
          empty_block?(t) or next
          @log.add("STANDOC_39", t, params: [tag.sub(/^\/\//, "")])
        end
      end

      def empty_block?(block)
        block.nil? and return
        content = block.children.reject { |n| n.name == "name" }
        # A non-text child always serializes to a non-empty string, so the
        # text children alone decide emptiness; reading them replaces a
        # serialization of every child.
        content.reject { |n| n.text? && n.text.strip.empty? }.empty?
      end
    end
  end
end
