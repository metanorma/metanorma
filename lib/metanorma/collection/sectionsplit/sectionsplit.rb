require "yaml"
require "fileutils"
require "moxml"
require_relative "../../../metanorma/core"
require_relative "../xrefprocess/xrefprocess"
require_relative "collection"
require "concurrent-ruby"

module Metanorma
  class Collection
    # Sectionsplit is a collection render nested inside a collection render:
    # a document is split into one output file per section, and those files are
    # then rendered as their own (sub-)collection.
    #
    # Two output-location invariants matter (both load-bearing -- see the
    # collection architecture review plan and metanorma/iso-10303#208):
    #
    # * XML section files are always written FLAT to the split directory
    #   (basename only). HTML output may instead carry a directory taken from
    #   sectionsplit_filename, reattached only at HTML compile time
    #   (preserve_directory_structure?).
    # * A sectionsplit document's content is emitted at the sectionsplit output
    #   location (the collection root, unless sectionsplit_filename sets a
    #   directory), NOT at the document's own :out_path. Anything relativising a
    #   URL for such a document (e.g. attachment/citation links) must base it on
    #   the split location, or the ../../ overshoots.
    class Sectionsplit
      attr_accessor :filecache, :key, :whole_presentation_file

      def initialize(opts)
        @input_filename = opts[:input]
        @base = opts[:base]
        @output_filename = opts[:output]
        @xml = opts[:xml]
        @dir = opts[:dir]
        @compile_opts = opts[:compile_opts] || {}
        @fileslookup = opts[:fileslookup]
        @ident = opts[:ident]
        @isodoc = opts[:isodoc]
        @isodoc_presxml = opts[:isodoc_presxml]
        @document_suffix = opts[:document_suffix]
        @sectionsplit_filename = opts[:sectionsplit_filename] ||
          "{basename_legacy}.{sectionsplit-num}"
        @parent_idx = opts[:parent_idx] || 0
      end

      def ns(xpath)
        @isodoc.ns(xpath)
      end

      SPLITSECTIONS =
        [["//preface/*", "preface"], ["//sections/*", "sections"],
         ["//annex", nil],
         ["//bibliography/*[not(@hidden = 'true')]", "bibliography"],
         ["//indexsect", nil], ["//colophon", nil]].freeze

      # Input XML is Semantic XML
      def sectionsplit
        xml = sectionsplit_prep(File.read(@input_filename), @base, @dir)
        # Retain the whole (un-split) Presentation XML. sectionsplit is an
        # HTML-only mechanism, but the collection PDF/presentation path must
        # inline each document intact; without this the sectionsplit parent
        # reaches concatenation with no presentation output and degrades to a
        # bibdata-only, namespace-less <metanorma> stub that mn2pdf drops.
        # https://github.com/metanorma/iso-10303/issues/208
        @whole_presentation_file = write_whole_presentation(xml)
        @key = Metanorma::Collection::XrefProcess::xref_preprocess(xml, @isodoc)
        empty = empty_doc(xml)
        empty1 = empty_attachments(empty)
        sectionsplit1(xml, empty, empty1, 0)
      end

      # xml is Presentation XML. The section jobs run on a single-thread
      # pool, which never reports a job that raised: the failures are
      # collected here and fail the split once the pool joins, because a
      # split that lost a job yields a sectionsplit document with no
      # section pages, silently (metanorma 3.6.15-3.6.17 lost every split
      # page to an adapter-only method inside a pooled job, and nothing
      # reported it).
      #
      # Per-section work mutates only its own xml.dup and the per-section
      # hidden-ref container; the shared document is read-only once
      # xref_preprocess has run serially in the caller, and the manifest
      # consumer re-sorts the results by [displayorder, split idx], so
      # completion order is unobservable. Throttled to 1 during the
      # isodoc#641 fmt-xref refactor (92bd93a) and never restored.
      # metanorma#703.
      #
      # The per-section jobs label footnotes and annotations through the
      # ONE shared @isodoc_presxml converter (renumber_document_footnote,
      # fn_ref_label, fn_body_label, comment_bookmark_*), whose state is
      # not thread-safe: with more than one thread the labels land in the
      # split pages nondeterministically, and two renders of the same
      # collection differ byte-wise (suma's reproducible-rebuild gate fails
      # on Ruby 4.0 runners). The pool stays at 1 until those label calls
      # are made thread-safe or per-section converters are introduced.
      def sectionsplit1(xml, empty, empty1, idx)
        @mutex = Mutex.new
        @failures = []
        @pool = Concurrent::FixedThreadPool.new(1)
        ret = SPLITSECTIONS.each_with_object([]) do |n, m|
          conflate_floatingtitles(xml.xpath(ns(n[0]))).each do |s|
            sectionsplit2(xml, idx.zero? ? empty : empty1, s, n[1],
                          { acc: m, idx: idx })
            idx += 1
          end
        end
        @pool.shutdown
        @pool.wait_for_termination
        @failures.empty? or raise @failures.first
        ret
      end

      def sectionsplit2(xml, empty, chunks, parentnode, opt)
        @pool.post do
          output_filename = Util.substitute_filename_pattern(
            @sectionsplit_filename,
            document_num: @parent_idx, basename: File.basename(@base, ".*"),
            basename_legacy: @base, sectionsplit_num: opt[:idx]
          )
          warn "Sectionsplit: #{output_filename}"
          a = sectionfile(xml, empty, output_filename, chunks,
                          parentnode).merge(idx: opt[:idx])
          @mutex.synchronize { opt[:acc] << a }
        rescue StandardError => e
          @mutex.synchronize { @failures << e }
        end
      end

      # TODO move to metanorma-utils
      def block?(node)
        %w(p table formula admonition ol ul dl figure quote sourcecode example
           pre note pagebreak hr bookmark requirement recommendation permission
           svgmap inputform toc passthrough annotation imagemap).include?(node.name)
      end

      def conflate_floatingtitles(nodes)
        holdover = false
        nodes.each_with_object([]) do |x, m|
          if holdover then m.last << x
          else m << [x]
          end
          holdover = block?(x)
        end
      end

      def sectionsplit_prep(file, filename, dir)
        @splitdir = dir
        xml, type = sectionsplit_preprocess_semxml(file, filename)
        flags = { format: :asciidoc, extension_keys: [:presentation],
                  type: type }.merge(@compile_opts)
        Compile.new.compile(xml, flags)
        presxml = xml.sub(/\.xml$/, ".presentation.xml")
        f = File.open(presxml, encoding: "utf-8")
        # The split trees stay on the Moxml facade: the renderer passes the
        # same nodes to the isodoc presentation functions and its own
        # cross-reference passes, which are written against the facade's
        # Nokogiri-parity API (next=, NodeSet#-). A native node of the
        # default adapter carries neither.
        r = Moxml.parse(f, strict: false)
        f.close
        # Both files sit in the working directory and are not read again;
        # @tmp_filename is used from here on for its name only.
        FileUtils.rm_f([xml, presxml])
        r.xpath("//xmlns:svgmap1").each { |x| x.name = "svgmap" }
        r
      end

      # Persist the whole, svgmap-restored Presentation XML (the in-memory doc,
      # not the on-disk tmp which still carries the internal svgmap1 marker) so
      # the collection PDF path can inline the document whole. Written flat to
      # the split output directory, where the per-section files also live.
      def write_whole_presentation(xml)
        fname = File.join(@splitdir, "#{@base}.whole.presentation.xml")
        File.write(fname, xml.to_xml, encoding: "UTF-8")
        fname
      end

      def sectionsplit_preprocess_semxml(file, filename)
        xml = Moxml.parse(file, strict: false)
        type = xml.root["flavor"]
        type ||= xml.root.name.sub("-standard", "").to_sym
        sectionsplit_update_xrefs(xml)
        xml1 = sectionsplit_write_semxml(filename, xml)
        @tmp_filename = xml1
        [xml1, type]
      end

      def sectionsplit_update_xrefs(xml)
        if c = @fileslookup&.parent
          # nested mode so unresolved erefs are not deleted
          c.with_nested { c.update_xrefs(xml, @ident, {}) }
          xml.xpath("//xmlns:svgmap").each { |x| x.name = "svgmap1" }
          # do not process svgmap until after files are split
        end
      end

      def sectionsplit_write_semxml(filename, xml)
        outname = Pathname.new("tmp_#{filename}").sub_ext(".xml").to_s
        File.open(outname, "w:UTF-8") do |f|
          f.write(@isodoc.to_xml(xml))
        end
        outname
      end

      def empty_doc(xml)
        out = xml.dup
        out.xpath(
          ns("//preface | //sections | //annex | //bibliography | " \
          "//references/bibitem[not(@hidden = 'true')] | " \
          "//indexsect | //colophon"),
        ).each(&:remove)
        ::Metanorma::Collection::Util::hide_refs(out)
        out
      end

      def empty_attachments(xml)
        xml.dup
      end

      def sectionfile(fulldoc, xml, file, chunks, parentnode)
        fname = create_sectionfile(fulldoc, xml.dup, file, chunks, parentnode)
        { order: chunks.last["displayorder"].to_i, url: fname,
          title: titlerender(chunks.last) }
      end

      def create_sectionfile(xml, out, file, chunks, parentnode)
        ins = out.at(ns("//metanorma-extension")) || out.at(ns("//bibdata"))
        sectionfile_insert(ins, chunks, parentnode)
        sectionfile_fn_filter(sectionfile_annotation_filter(out))
        Metanorma::Collection::XrefProcess::xref_process(out, xml, @key,
                                                         @ident, @isodoc, true)
        # XML files are always written flat to the splitdir (_files directory)
        # Directory structure from sectionsplit_filename is only used for HTML output
        xml_filename = "#{File.basename(file)}.xml"
        full_path = File.join(@splitdir, xml_filename)
        File.open(full_path, "w:UTF-8") { |f| f.write(out) }
        # Return full file path (with directory) for use in manifest
        # This preserves directory info for HTML rendering without affecting XML storage
        "#{file}.xml"
      end

      def sectionfile_insert(ins, chunks, parentnode)
        if parentnode
          ins.next = "<#{parentnode}/>"
          chunks.each { |c| ins.next.add_child(c.dup) }
        else chunks.each { |c| ins.next = c.dup }
        end
      end

      def sectionfile_fn_filter(xml)
        ids = sectionfile_fn_filter_prep(xml)
        xml.root.xpath(ns("./fmt-footnote-container/fmt-fn-body")).each do |f|
          ids.has_key?(f["id"]) or f.remove
        end
        seen = {}
        xml.root.xpath(ns("/fmt-footnote-container/fmt-fn-body"))
          .each_with_index do |fnbody, i|
            sectionfile_fn_filter_renumber(fnbody, i, ids, seen)
          end
        xml
      end

      # map fmt-fn-body/@id = fn/@target to fn
      def sectionfile_fn_filter_prep(xml)
        xml.xpath(ns("//fn")).each_with_object({}) do |f, m|
          m[f["target"]] ||= []
          m[f["target"]] << f
        end
      end

      FN_CAPTIONS = ".//fmt-fn-label/span[@class = 'fmt-caption-label']".freeze

      def sectionfile_fn_filter_renumber(fnbody, idx, ids, seen)
        sectionfile_fn_filter_fn_renumber(fnbody, idx, ids, seen)
        sectionfile_fn_filter_fnbody_renumber(fnbody, idx, ids)
      end

      def sectionfile_fn_filter_fn_renumber(fnbody, idx, ids, seen)
        ids[fnbody["id"]].each do |f|
          @isodoc_presxml.renumber_document_footnote(f, idx, seen)
          fnlabel = f.at(ns(FN_CAPTIONS)) and
            fnlabel.children = @isodoc_presxml.fn_ref_label(f)
        end
      end

      def sectionfile_fn_filter_fnbody_renumber(fnbody, _idx, ids)
        fnlabel = fnbody.at(ns(FN_CAPTIONS)) or return
        fnbody["reference"] = ids[fnbody["id"]].first["reference"]
        fnlabel.children = @isodoc_presxml.fn_body_label(fnbody)
      end

      # map fmt-annotation-body/@id = fmt-annotation-{start/end}/@target
      # to fmt-annotation-{start/end}
      def sectionfile_annotation_filter_prep(xml)
        xml.xpath(ns("//fmt-annotation-start | //fmt-annotation-end"))
          .each_with_object({}) do |f, m|
            m[f["target"]] ||= []
            m[f["target"]] << f
          end
      end

      def sectionfile_annotation_filter(xml)
        ids = sectionfile_annotation_filter_prep(xml)
        xml.root.xpath(ns("./annotation-container/fmt-annotation-body"))
          .each do |f|
          ids.has_key?(f["id"]) or f.remove
        end
        xml.root.xpath(ns("./annotation-container/fmt-annotation-body"))
          .each_with_index do |fnbody, i|
            sectionfile_annotation_filter_renumber(fnbody, i, ids)
          end
        xml
      end

      def sectionfile_annotation_filter_renumber(fnbody, _idx, ids)
        ids[fnbody["id"]].each do |f|
          case f.name
          when "fmt-annotation-start"
            f.children = @isodoc_presxml.comment_bookmark_start_label(f)
          when "fmt-annotation-end"
            f.children = @isodoc_presxml.comment_bookmark_end_label(f)
          end
        end
      end

      def titlerender(section)
        title = section.at(ns("./fmt-title")) or return "[Untitled]"
        t = title.dup
        t.xpath(ns(".//tab | .//br")).each { |x| x.replace(" ") }
        t.xpath(ns(".//bookmark")).each(&:remove)
        t.xpath(".//text()").map(&:text).join
      end
    end
  end
end
