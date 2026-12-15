require "nokogiri"
require "pathname"
require "html2doc"
require "relaton_iev"
require "forwardable"
require_relative "attachment"
require_relative "block"
require_relative "table"
require_relative "footnotes"
require_relative "ref"
require_relative "asciibib"
require_relative "boilerplate"
require_relative "bibdata"
require_relative "bibitem"
require_relative "section"
require_relative "section_names"
require_relative "index"
require_relative "terms"
require_relative "symbols"
require_relative "xref"
require_relative "inline"
require_relative "amend"
require_relative "maths"
require_relative "metadata"
require_relative "image"
require_relative "reqt"
require_relative "text"
require_relative "toc"
require_relative "review"
require_relative "dochistory"
require_relative "terms_designations"
require_relative "merge_bibitems"
require_relative "spans_to_bibitem"
require_relative "spans_to_bibitem_preprocessing"
require_relative "log"

module Metanorma
  module Standoc
    class Cleanup
      extend Forwardable

      attr_reader :log, :files_to_delete

      # XPath expressions for boilerplate insertion
      NORM_REF =
        "//bibliography/references[@normative = 'true'][not(@hidden)] | " \
        "//bibliography/clause[.//references[@normative = 'true']]".freeze

      TERM_CLAUSE =
        "//sections//terms[not(.//ancestor::clause[@type = 'terms'])] | " \
        "//sections/clause[descendant::terms][@type = 'terms'] | " \
        "//sections/clause[not(@type = 'terms')]//terms".freeze

      # Use metaprogramming to copy instance variables from converter
      def copied_instance_variables
        %i[
          datauriattachment datauriimage local_log isodoc anchors localdir c
          refids sourcecode_markup_start sourcecode_markup_end smartquotes
          toclevels htmltoclevels doctoclevels pdftoclevels stage_published
          numberfmt_default svg_conform_profile dataurimaxsize index_terms
          boilerplateauthority embed_hdr embed_id erefstyle originstyle
          xrefstyle blockunnumbered keepasciimath numberfmt_formula
          numberfmt_prof sort_biblio reqt_models default_requirement_model
          document_scheme publisher_sort_config
        ]
      end

      def initialize(converter)
        @conv= converter
        @anchor_alias = {}
        @internal_eref_namespaces = []

        # Shadow instance variables from converter (attributes/accessors)
        @log = converter.log
        @bibdb = converter.bibdb
        @lang = converter.lang
        @script = converter.script
        @libdir = converter.libdir
        @locale = converter.locale
        @novalid = converter.novalid
        @output_dir = converter.output_dir
        @filename = converter.filename
        @files_to_delete = converter.files_to_delete

        copied_instance_variables.each do |var|
          instance_variable_set("@#{var}",
                                converter.instance_variable_get("@#{var}"))
        end

        # Special handling for derived values
        @i18n = @isodoc&.i18n

        # Reuse converter's relaton_log instead of creating a new one
        @relaton_log = converter.relaton_log
      end

      def to_xml(xml)
        @conv.to_xml(xml)
      end

      class << self
        attr_accessor :_file
      end

      def self.inherited(konv) # rubocop:disable Lint/MissingSuper
        konv._file = caller_locations(1..1).first.absolute_path
      end

      # Include all cleanup modules
      include Attachment
      include Block
      include Table
      include Footnotes
      include Ref
      include Asciibib
      include Boilerplate
      include Bibdata
      include Bibitem
      include Section
      include SectionNames
      include Index
      include Terms
      include Symbols
      include Xref
      include Inline
      include Amend
      include Maths
      include Image
      include Reqt
      include Text
      include Toc
      include Review
      include Dochistory
      include TermsDesignations
      include Metadata

      # The cleanup suite, in application order. Passes are whole-document
      # mutators; several run more than once by design
      # (element_name_cleanup, xref_cleanup). The "feeds:" notes record
      # which later passes consume a pass's output, so a reorder can be
      # reasoned about. This table is also the profile's spine: with
      # METANORMA_CLEANUP_PROFILE set, every entry is timed (wall, GC,
      # RSS) so the suite can be measured pass by pass instead of as one
      # opaque block.
      CLEANUP_PASSES = [
        :element_name_cleanup,
        :source_include_cleanup, # feeds: misccontainer_cleanup
        :passthrough_cleanup, # feeds: smartquotes_cleanup
        :annotation_cleanup,
        :unnumbered_blocks_cleanup,
        :termdocsource_cleanup, # feeds: metadata_cleanup
        :metadata_cleanup, # feeds: boilerplate_cleanup, bibdata_cleanup,
        # docidentifier_cleanup
        :misccontainer_cleanup,
        :sections_cleanup, # feeds: obligations_cleanup, toc_cleanup,
        # floatingtitle_cleanup
        :obligations_cleanup,
        :index_cleanup,
        :key_cleanup, # feeds: table_cleanup, figure_cleanup, formula_cleanup
        :table_cleanup, # feeds: blocksource_cleanup
        :formula_cleanup,
        :form_cleanup,
        :sourcecode_cleanup, # feeds: callout_cleanup
        :figure_cleanup,
        :blocksource_cleanup,
        :requirement_cleanup, # feeds: xref_cleanup
        :element_name_cleanup,
        :ref_cleanup, # feeds: bibitem_cleanup
        :note_cleanup,
        :figure_units_note_cleanup,
        :clausebefore_cleanup, # feeds: floatingtitle_cleanup
        :floatingtitle_cleanup,
        :bibitem_cleanup, # feeds: normref_cleanup, biblio_cleanup,
        # reference_names, bpart_cleanup, attachment_cleanup
        :normref_cleanup,
        :biblio_cleanup,
        :reference_names,
        :terms_terms_cleanup, # feeds: boilerplate_cleanup
        :asciimath_cleanup, # feeds: mathml_cleanup, termdef_cleanup,
        # symbols_cleanup
        :symbols_cleanup, # feeds: termdef_cleanup
        :xref_cleanup, # feeds: concept_cleanup, origin_cleanup
        :concept_cleanup, # feeds: related_cleanup, termdef_cleanup
        :related_cleanup, # feeds: termdef_cleanup
        :origin_cleanup, # feeds: termdef_cleanup
        :bookmark_cleanup,
        :termdef_cleanup, # feeds: relaton_iev_cleanup, term_index_cleanup
        :relaton_iev_cleanup,
        :relaton_log_cleanup,
        :element_name_cleanup,
        :term_index_relocate, # feeds: term_index_cleanup
        :term_index_cleanup,
        :bpart_cleanup,
        :quotesource_cleanup,
        :callout_cleanup,
        :footnote_cleanup,
        :ol_cleanup,
        :mathml_cleanup,
        :script_cleanup,
        :docidentifier_cleanup, # feeds: bibdata_cleanup
        :ext_contributor_cleanup, # feeds: bibdata_cleanup
        :ext_dochistory_cleanup, # feeds: bibdata_cleanup
        :bibdata_cleanup, # feeds: boilerplate_cleanup
        :boilerplate_cleanup, # feeds: xref_cleanup for new <<>>,
        # pres_metadata_cleanup
        :pres_metadata_cleanup,
        :xref_cleanup,
        :unresolved_xref_cleanup,
        :svgmap_cleanup, # feeds: img_cleanup
        :review_cleanup,
        :toc_cleanup,
        :smartquotes_cleanup,
        :linebreak_cleanup,
        :variant_cleanup,
        :para_cleanup,
        :source_id_cleanup,
        :empty_element_cleanup,
        :img_cleanup,
        :anchor_cleanup,
        :link_cleanup,
        :passthrough_metanorma_cleanup,
        :metadata_cleanup_final,
      ].freeze

      def cleanup(xmldoc)
        @doctype = xmldoc.at("//bibdata/ext/doctype")&.text
        CLEANUP_PASSES.each { |name| run_cleanup_pass(name, xmldoc) }
        dump_cleanup_profile if cleanup_profile?
        xmldoc
      end

      TEXT_ELEMS =
        %w{status language script version author name callout phone email
           street city state country postcode identifier referenceFrom surname
           referenceTo docidentifier docnumber prefix initial addition forename
           title draft secretariat title-main title-intro title-part
           verbal-definition non-verbal-representation}.freeze
      TEXT_ELEMS_SET = TEXT_ELEMS.each_with_object({}) { |e, h| h[e] = true }.freeze

      # it seems Nokogiri::XML is treating the content of <script> as cdata,
      # because of its use in HTML. Bad Nokogiri. Undoing that, since we use
      # script as a normal tag
      def script_cleanup(xmldoc)
        xmldoc.xpath("//script").each { |x| x.content = x.to_str }
      end

      def empty_element_cleanup(xmldoc)
        xmldoc.xpath("//*[not(node())]").each do |x|
          next unless TEXT_ELEMS_SET[x.name]
          next if x.name == "name" && x.parent&.name == "expression"

          x.remove
        end
      end

      def element_name_cleanup(xmldoc)
        i = 0
        xmldoc.xpath("//*[contains(local-name(), '_')]").each do |n|
          Metanorma::Utils::GcBudget.gc_when_bloated! if ((i += 1) % 1000).zero?
          n.name = n.name.tr("_", "-")
        end
      end

      private

      # Opt-in per-pass statistics (METANORMA_CLEANUP_PROFILE=1): wall,
      # GC time, and RSS delta for every entry in CLEANUP_PASSES, plus a
      # summary of the heaviest passes. Each pass is a whole-document
      # mutation, so this is the data needed to decide what to merge,
      # skip, or rewrite.
      def run_cleanup_pass(name, xmldoc)
        cleanup_profile? or return public_send(name, xmldoc)

        # RSS is sampled before the clock starts: on platforms without
        # /proc the sample spawns `ps`, and that cost belongs to the
        # instrument, not to the pass being measured.
        rss_start = current_rss_kb
        start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        gc_start = GC.stat(:time)
        result = public_send(name, xmldoc)
        record_cleanup_pass(name, start, gc_start, rss_start)
        result
      end

      def record_cleanup_pass(name, start, gc_start, rss_start)
        wall = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - start) * 1000
        gc_used = GC.stat(:time) - gc_start
        rss_used = (current_rss_kb - rss_start) / 1024.0
        @cleanup_profile << [name, wall, gc_used, rss_used]
        warn format("[cleanup-profile] %-34s %9.2fms gc=%9.2fms rss=%+7.1fMB",
                    name, wall, gc_used, rss_used)
      end

      def dump_cleanup_profile
        warn format("[cleanup-profile] total=%.1fms gc=%.1fms passes=%d",
                    @cleanup_profile.sum { |entry| entry[1] },
                    @cleanup_profile.sum { |entry| entry[2] },
                    @cleanup_profile.size)
        @cleanup_profile.sort_by { |entry| -entry[1] }.first(10).each do |name, wall, gc_used, rss|
          warn format("[cleanup-profile]   top %-30s %9.2fms gc=%9.2fms rss=%+7.1fMB",
                      name, wall, gc_used, rss)
        end
      end

      def cleanup_profile?
        return @cleanup_profile_enabled unless @cleanup_profile_enabled.nil?

        @cleanup_profile_enabled = !ENV["METANORMA_CLEANUP_PROFILE"].to_s.empty?
        @cleanup_profile = [] if @cleanup_profile_enabled
        @cleanup_profile_enabled
      end

      def current_rss_kb
        if File.exist?("/proc/self/status")
          File.read("/proc/self/status")[/VmRSS:\s+(\d+)/, 1].to_i
        else
          `ps -o rss= -p #{Process.pid}`.to_i
        end
      end
    end
  end
end
