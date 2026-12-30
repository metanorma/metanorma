require "svg_conform"
require "png_conform"
require "yaml"
require "crass"
require "uri"
require "tempfile"
require "fontisan"
require_relative "../standoc/conform_profiles"

module Metanorma
  module Standoc
    class Validate
      module Image
        SVG_NS = "http://www.w3.org/2000/svg".freeze
        SVG_TEXT_XPATH = ".//*[local-name() = 'text' or " \
                         "local-name() = 'textArea'][normalize-space()]".freeze
        SVG_FONT_XPATH = ".//m:font[m:font-face[normalize-space(@font-family)]]" \
                         "/m:glyph[string-length(@unicode) > 0]" \
                         "[normalize-space(@d) or m:*]".freeze
        # first bytes of a WOFF, WOFF2, OpenType, TrueType or collection file
        FONT_SIGNATURE_RE = /\A(?:wOFF|wOF2|OTTO|true|ttcf|\x00\x01\x00\x00)/n
        # Only shorten complete URLs. Let Crass decode CSS escapes such as
        # line continuations in quoted strings before checking the font.
        LONG_DATA_URI_RE = %r{data:[^,"'()\s]*,[\w+/=%-]{64,}(?=["']|\s*\))}i

        def image_validate(doc)
          image_exists(doc)
          image_toobig(doc)
          png_validate(doc)
          svg_validate(doc)
        end

        def image_exists(doc)
          doc.xpath("//image[@src] | //altmedia[@src]").each do |i|
            Vectory::Utils::url?(i["src"]) and next
            Vectory::Utils::datauri?(i["src"]) and next
            expand_path(i["src"]) and next
            @log.add("STANDOC_44", i.parent, params: [i["src"]])
          end
        end

        def expand_path(loc)
          relative_path = File.join(@localdir, loc)
          [loc, relative_path].detect do |p|
            File.exist?(p) ? p : nil
          end
        end

        # Metanorma owns the operative profiles; the engines' bundled
        # samples are reachable only through the explicit "svg:"/"png:"
        # prefix (see ConformProfiles). Resolution: the
        # <type>-conform-profile document attribute, then the flavor's
        # shipped profile directory (conform_profile_dir, overridable per
        # flavor), then the standoc default; "none" disables that type's
        # validation for the document.
        def svg_conform_profile
          kind, value = conform_profile_resolution(:svg)
          case kind
          when :disabled then nil
          when :engine then SvgConform::Profiles.get(value)
          when :file then SvgConform::Profile.load_from_file(value)
          end
        end

        # The PNG mirror: returns :disabled (validation skipped), or a
        # descriptor passed to the engine through the service options.
        # png_conform 0.1.5 does not yet read profile selection from
        # options (claricle/png_conform#34); the descriptor is inert
        # until it does.
        def png_conform_profile
          kind, value = conform_profile_resolution(:png)
          case kind
          when :disabled then :disabled
          when :engine then { engine_profile: value }
          else { profile_file: value }
          end
        end

        def conform_profile_resolution(type)
          registry = ConformProfiles::Registry.new(
            type: type,
            standoc_dir: conform_profile_dir(type, own: false),
            flavor_dir: conform_profile_dir(type, own: true),
          )
          registry.resolve(
            instance_variable_get("@#{type}_conform_profile")
          )
        end

        # The flavor seam: flavors define their own requirements
        # collections by shipping a directory per type
        # (lib/metanorma/<flavor>/<type>_conform_profile/) — overridable
        # per type for nonstandard locations.
        def conform_profile_dir(type, own: true)
          if own
            dir = Metanorma::Core::GemDirs.dir("metanorma-#{validation_flavor}")
            return File.join(dir, "lib", "metanorma",
                             validation_flavor, "#{type}_conform_profile") if dir
          end
          File.expand_path("../standoc/#{type}_conform_profile", __dir__)
        end

        def png_validate(doc)
          return if png_conform_profile == :disabled
          profile = png_conform_engine_profile(png_conform_profile)
          profile.nil? and return
          doc.xpath("//image[@mimetype = 'image/png'][@src]").each do |i|
            Vectory::Utils::url?(i["src"]) and next
            uri = Vectory::Utils::datauri?(i["src"])
            path = uri ? save_dataimage(i["src"]) : expand_path(i["src"])
            path or next
            PngConform::Readers::StreamingReader.open(path) do |reader|
              v = PngConform::Services::ValidationService.new(
                reader, path, { profile: profile }
              )
              png_validate1(i, path, v)
            end
          end
        end

        # png_conform 0.1.6 takes a definition Hash, a built-in/YAML
        # profile name, or nil/"none" (claricle/png_conform#34). Our
        # descriptor is {profile_file:} (an owned YAML file, loaded as an
        # inline definition — the gem reads no consumer directories) or
        # {engine_profile:} (a gem-profile name, resolved loudly there).
        def png_conform_engine_profile(descriptor)
          case descriptor
          when Hash
            if (file = descriptor[:profile_file])
              YAML.safe_load(File.read(file))
            else
              descriptor[:engine_profile]
            end
          else
            descriptor
          end
        end

        def png_validate1(img, _path, validator)
          ret = validator.validate
          ret.error_messages.each do |e|
            @log.add("STANDOC_45", img.parent, params: [e])
          end
          ret.validation_result.warning_messages.each do |e|
            @log.add("STANDOC_63", img.parent, params: [e])
          end
        end

        def image_toobig(doc)
          @dataurimaxsize.zero? and return
          doc.xpath("//image[@src]").each do |i|
            i["src"].size > @dataurimaxsize and
              @log.add("STANDOC_46", i.parent)
          end
        end

        # Use SAX for fast validation
        #
        # Machine-emitted diagram images are skipped: the svgmap blocks
        # emitted for EXPRESS-G and other generated diagrams (e.g. by
        # stepmod2mn) wrap pre-baked placeholder SVG/GIF assets which are
        # not author-authored content, and their eref integrity is
        # enforced separately when svgmap targets are resolved at render
        # time. Validating them through SvgConform costs heavily on
        # diagram-heavy corpora and yields nothing the render does not
        # already catch.
        def svg_validate(doc)
          profile = svg_conform_profile
          profile.nil? and return
          svg_fonts_validate(doc)
          validator = SvgConform::Validator.new(mode: :sax)
          engine = SvgConform::RemediationEngine.new(profile)
          @svg_remediation_cache = {}
          doc.xpath("//m:svg", "m" => SVG_NS).each do |svg_element|
            svgmap_emission?(svg_element) and next
            result = svg_validate1(validator, profile, svg_element)
            if profile.remediation_count.positive? && !result.valid?
              svg_remediate(validator, profile, engine, svg_element,
                            result)
            end
          end
        end

        # Is this inline SVG a machine-generated diagram emission, rather
        # than an author-provided SVG asset? svgmaps that carry eref
        # targets survive cleanup as wrappers of their diagram, so a
        # svgmap ancestor marks the diagram as svgmap-emitted. Author
        # SVGs (plain image elements) have no svgmap ancestor and keep
        # being validated.
        def svgmap_emission?(svg)
          !svg.at_xpath("ancestor::svgmap").nil?
        end

        def svg_validate1(validator, profile, svg)
          result = validator.validate(svg, profile: profile)
          svg_error("STANDOC_55", svg, result.errors, display: false)
          svg_error("STANDOC_57", svg, result.warnings, display: false)
          svg_reference_violations(svg, result)
          result
        end

        # fonts="embedded" asks for the SVG's own fonts: warn when its text
        # has none to use, as the document fonts will render it instead. An
        # altmedia source can override the image's choice.
        def svg_fonts_validate(doc)
          images = "//image[@fonts='embedded' or altsource[@fonts='embedded']]"
          doc.xpath(images).each do |i|
            missing = [i, *i.xpath("./altsource")].any? do |source|
              (source["fonts"] || i["fonts"]) == "embedded" &&
                svg_lacks_fonts?(source)
            end
            @log.add("STANDOC_80", i.parent) if missing
          end
        end

        def svg_lacks_fonts?(img)
          svg = svg_document(img) or return false
          svg.at_xpath(SVG_TEXT_XPATH) or return false
          # Profiles allowing SVG fonts can supply glyphs as paths or
          # child graphics without any CSS @font-face rule.
          return false if svg.at_xpath(SVG_FONT_XPATH, "m" => SVG_NS)

          svg.xpath(".//*[local-name() = 'style']")
            .none? { |style| css_embeds_font?(style.text) }
        end

        # Keep large font payloads out of the CSS tokenizer, then inspect
        # the original bytes only for URLs used by a font-face src.
        def css_embeds_font?(css)
          urls = {}
          short_css = css.gsub(LONG_DATA_URI_RE) do |uri|
            key = "data:,#{urls.size}"
            urls[key] = uri
            key
          end
          css_font_faces(short_css).any? do |rule|
            descriptors = Crass.parse_properties(rule)
              .select { |n| n[:node] == :property }
              .to_h { |n| [n[:name].downcase, n] }
            family = descriptors.dig("font-family", :children)
            family&.any? { |n| font_family_name?(n) } or next
            css_urls(descriptors["src"]).any? do |url|
              font_data_uri?(urls.fetch(url, url))
            end
          end
        end

        def font_family_name?(token)
          %i[ident string].include?(token[:node]) && !token[:value].strip.empty?
        end

        # the body of each @font-face, also of those inside @media and the like
        def css_font_faces(css)
          Crass.parse(css).select { |n| n[:node] == :at_rule && n[:block] }
            .flat_map do |rule|
            body = Crass::Parser.stringify(rule[:block])
            rule[:name].casecmp?("font-face") ? [body] : css_font_faces(body)
          end
        end

        # Crass has a node for url(x), and a function holding a string for
        # url("x")
        def css_urls(property)
          (property ? property[:children] : []).filter_map do |n|
            case n[:node]
            when :url then n[:value]
            when :function
              n[:name].casecmp?("url") &&
                n[:value].find { |v| v[:node] == :string }&.dig(:value)
            end
          end
        end

        def font_data_uri?(uri)
          meta, data = uri.b.match(/\A\s*data:([^,]*),(.*)/mi)&.captures
          data or return false
          bytes = URI::DEFAULT_PARSER.unescape(data)
          if /;\s*base64\s*\z/i.match?(meta)
            payload = bytes.delete(" \t\r\n\f")
            payload << ("=" * (-payload.size % 4)) unless payload.end_with?("=")
            bytes = Base64.strict_decode64(payload)
          end
          FONT_SIGNATURE_RE.match?(bytes) && font_has_glyphs?(bytes)
        rescue ArgumentError
          false
        end

        def font_has_glyphs?(bytes)
          return false unless valid_woff_lengths?(bytes)

          Tempfile.create("svg-font", binmode: true) do |file|
            file.write(bytes)
            file.flush
            readable_font?(file.path)
          end
        end

        def valid_woff_lengths?(bytes)
          return true unless bytes.start_with?("wOFF", "wOF2")
          return false unless bytes.unpack1("@8N") == bytes.bytesize
          return true unless bytes.start_with?("wOF2")

          # Fontisan passes totalCompressedSize directly to IO#read. The
          # compressed block must fit after the 48-byte WOFF2 header.
          bytes.bytesize >= 48 &&
            bytes.unpack1("@20N").between?(1, bytes.bytesize - 48)
        end

        # Fontisan can wrap a truncated table's EOF in RuntimeError or
        # propagate EINVAL from a read using a corrupt length.
        def readable_font?(path)
          font = Fontisan::FontLoader.load(path)
          font.valid? && mapped_glyph?(font)
        rescue Fontisan::Error, IOError, ArgumentError, RangeError,
               RuntimeError, Errno::EINVAL
          false
        end

        # A symbol or Macintosh font may have no Unicode subtable. Check each
        # encoding for a readable glyph, without matching it to the SVG text.
        def mapped_glyph?(font)
          cmap = font.table("cmap") or return false
          data = font.table_data("cmap")
          glyphs = Fontisan::GlyphAccessor.new(font)
          cmap.read_encoding_records(data).any? do |record|
            table = cmap.extract_subtable_data(record, data) or next
            cmap_glyph_ids(cmap, table).any? do |id|
              id.positive? && glyphs.glyph_for_id(id)
            end
          end
        end

        def cmap_glyph_ids(cmap, table)
          mappings = {}
          case table.unpack1("n")
          when 0 # byte encoding table
            return table.byteslice(6, 256).bytes if table.bytesize >= 262
          when 6 # trimmed array
            table.bytesize >= 10 or return []
            count = table.unpack1("@8n")
            return table.unpack("@10n#{count}") if table.bytesize >= 10 + (count * 2)
          when 4 then cmap.parse_format_4(table, mappings)
          when 12 then cmap.parse_format_12(table, mappings)
          end
          mappings.values
        end

        def svg_document(img)
          inline = img.at("./m:svg", "m" => SVG_NS)
          return inline if inline

          src = img["src"]
          return if src.to_s.empty? || Vectory::Utils::url?(src)
          return unless img["mimetype"] == "image/svg+xml"

          svg = svg_source(src)
          svg && !svg.include?("\0") and Moxml.parse(svg, strict: false)&.root
        end

        def svg_source(src)
          if Vectory::Utils::datauri?(src)
            meta, data = src.split(",", 2)
            data or return
            data = URI::DEFAULT_PARSER.unescape(data)
            /;base64\z/i.match?(meta) ? Base64.decode64(data) : data
          else
            path = expand_path(src)
            File.binread(path) if path && File.file?(path)
          end
        end

        # we are ignoring external references as out of our scope to resolve;
        # example code just in case this comes up
        #
        #  manifest = result.reference_manifest
        #  if result.has_external_references?
        #    puts "External references found: #{result.external_references.size}"
        #    result.external_references.each do |ref|
        #      puts "#{ref.class.name}: #{ref.value}"
        #      puts "  Element: #{ref.element_name} at line #{ref.line_number}"
        #     end
        #   end
        #   puts "IDs defined: #{result.available_ids.map(&:id_value).join(', ')}"

        # Check for unresolved internal references
        def svg_reference_violations(svg, result)
          result.unresolved_internal_references&.each do |ref|
            val = ref.value.sub(/^#/, "")
            @doc_ids.include?(val) and next
            @doc_anchors.include?(val) and next
            @log.add("STANDOC_59", svg,
                     params: [ref.value, ref.line_number])
          end
        end

        # Apply remediation if needed
        def svg_remediate(validator, profile, engine, svg, result)
          id = svg["id"]
          svg.delete("id") # cache will be tripped up by unique @id
          key = Digest::MD5.hexdigest(svg.to_xml)
          unless ret = @svg_remediation_cache[key]
            ret = svg_validate_fix(validator, profile, engine, svg,
                                   result)
            @svg_remediation_cache[key] = ret
          end
          svg.replace(ret.to_xml)
          svg["id"] = id
        end

        def svg_validate_fix(validator, profile, engine, svg, result)
          # Load DOM only for remediation
          doc = SvgConform::Document.from_content(svg.to_xml)
          remeds = engine.apply_remediations(doc, result)
          svg_remed_log(remeds, svg)
          # Use root to avoid processing instructions that may break SAX parser
          remediated_xml = doc.root
          result = validator.validate(remediated_xml.to_xml,
                                      profile: profile)
          svg_error("STANDOC_56", svg, result.errors) # we still have errors
          remediated_xml
        end

        def svg_remed_log(remeds, svg)
          remeds.each do |e|
            e.changes_made.each do |c|
              @log.add("STANDOC_58", svg,
                       params: [e.remediation_id, e.message,
                                c[:type], c[:message], c[:node]])
            end
          end
        end

        def svg_error(id, svg, errors, options = {})
          errors.each do |err|
            # reference violations are handled separately
            err.violation_type == :reference_violation and next
            elem, loc = svg_error_locations(err)
            @log.add(id, svg, params: [err.rule&.id, err.message, elem, loc],
                              **options)
          end
        end

        def svg_error_locations(err)
          err.respond_to?(:element) && err.element and
            elem = " Element: #{err.element}"
          err.respond_to?(:location) && err.location and
            loc = " Location: #{err.location}"
          err.respond_to?(:node) && err.node.respond_to?(:path_id) and
            loc2 = " Location: #{err.node.path_id}"
          [elem, loc || loc2]
        end

        def save_dataimage(uri, _relative_dir = true)
          imgtype, imgdata = save_dataimage_prep(uri)
          Tempfile.open(["image", ".#{imgtype}"],
                        mode: File::BINARY | File::SHARE_DELETE) do |f|
            f.binmode
            f.write(Base64.strict_decode64(imgdata))
            @files_to_delete << f # persist to the end
            f.path
          end
        end

        def save_dataimage_prep(uri)
          %r{^data:(?:image|application)/(?<imgtype>[^;]+);(?:charset=[^;]+;)?base64,(?<imgdata>.+)$} =~ uri
          # imgtype = "emf" if emf?("#{imgclass}/#{imgtype}")
          imgtype = imgtype.sub(/\+[a-z0-9]+$/, "") # svg+xml
          imgtype = "png" unless /^[a-z0-9]+$/.match? imgtype
          imgtype == "postscript" and imgtype = "eps"
          [imgtype, imgdata]
        end
      end
    end
  end
end
