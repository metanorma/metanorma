# frozen_string_literal: true

require "json"
require "semalume"

module IsoDoc
  # Model-driven sourcecode highlighting for presentation backends.
  # Classification is queried as a derived semantic stream from the Semalume
  # engine; themes are applied only when a backend renders its output.
  module SourceHighlighter
    ESCAPE_PATTERN = /\{\^\^\{(.*?)\}\^\^\}/m
    HTML_ESCAPE = { "&" => "&amp;", "<" => "&lt;", ">" => "&gt;", "\r" => "" }.freeze

    RenderedToken = Struct.new(:text, :role, :modifiers, :style, :raw, keyword_init: true)

    module_function

    # The Semalume catalog memo: the main Ractor keeps it in the module
    # ivar; a non-main Ractor cannot, so it keeps its own in a Thread-local
    # slot.
    def catalog
      if Ractor.current == Ractor.main
        @catalog ||= Semalume::Catalog.new
      else
        Thread.current[:isodoc_semalume_catalog] ||= Semalume::Catalog.new
      end
    end

    def reset_catalog!
      if Ractor.current == Ractor.main
        @catalog = nil
      else
        Thread.current[:isodoc_semalume_catalog] = nil
      end
    end

    def theme_name(theme = nil)
      name = theme || ENV["SEMALUME_THEME"] || "metanorma"
      name.to_s.empty? ? "metanorma" : name
    end

    def theme_json(theme = nil)
      catalog.theme_json(theme_name(theme))
    end

    def theme_prefix(theme = nil)
      JSON.parse(theme_json(theme)).dig("media", "html", "class_prefix") || "sl-"
    rescue StandardError
      "sl-"
    end

    def css(theme: nil, scope: nil)
      catalog.css(theme: theme_name(theme), scope: scope)
    end

    def split_escapes(source)
      code_parts = []
      raws = []
      position = 0
      bytes = 0
      while (match = ESCAPE_PATTERN.match(source, position))
        before = source[position...match.begin(0)] || ""
        bytes += before.bytesize
        code_parts << before
        raws << { pos: bytes, text: match[1] }
        position = match.end(0)
      end
      code_parts << (source[position..] || "")
      [code_parts.join, raws]
    end

    def tokenize(source, lang, theme: nil)
      code, raws = split_escapes(source)
      spans = semantic_spans(code, lang, theme)
      interleave(spans, code, raws)
    end

    def semantic_spans(code, lang, theme)
      return [] if code.empty?

      id = catalog.resolve_language(lang || "plaintext")
      unless id
        return [{ "offset" => 0, "length" => code.bytesize, "role" => "text",
                  "modifiers" => [], "style" => { "foreground" => "#444444" } }]
      end

      runtime = catalog.runtime(id)
      payload = runtime.present_json(code, theme_json: theme_json(theme),
                                     vocabulary_json: catalog.vocabulary_json)
      JSON.parse(payload).fetch("spans", [])
    end

    def interleave(spans, code, raws)
      out = []
      raw_index = 0
      spans.each do |span|
        offset = span["offset"].to_i
        length = span["length"].to_i
        end_byte = offset + length
        cursor = offset
        while raw_index < raws.length && raws[raw_index][:pos] <= cursor
          out << RenderedToken.new(text: raws[raw_index][:text], raw: true)
          raw_index += 1
        end
        while raw_index < raws.length && raws[raw_index][:pos] < end_byte
          boundary = raws[raw_index][:pos]
          if boundary > cursor
            out << RenderedToken.new(text: code.byteslice(cursor...boundary).to_s,
                                     role: span["role"], modifiers: span["modifiers"] || [],
                                     style: span["style"] || {}, raw: false)
          end
          out << RenderedToken.new(text: raws[raw_index][:text], raw: true)
          raw_index += 1
          cursor = boundary
        end
        next unless end_byte > cursor

        out << RenderedToken.new(text: code.byteslice(cursor...end_byte).to_s,
                                 role: span["role"], modifiers: span["modifiers"] || [],
                                 style: span["style"] || {}, raw: false)
      end
      while raw_index < raws.length
        out << RenderedToken.new(text: raws[raw_index][:text], raw: true)
        raw_index += 1
      end
      out
    end

    def escape_html(text)
      text.gsub(/[&<>\r]/, HTML_ESCAPE)
    end

    def html_classes(token, prefix)
      classes = ["#{prefix}#{token.role.to_s.tr('.', '-')}"]
      Array(token.modifiers).each { |modifier| classes << "#{prefix}mod-#{modifier}" }
      classes.join(" ")
    end

    def render_html(tokens, theme: nil)
      prefix = theme_prefix(theme)
      out = +""
      tokens.each do |token|
        if token.raw
          out << token.text
        else
          out << %(<span class="#{escape_html(html_classes(token, prefix))}">#{escape_html(token.text)}</span>)
        end
      end
      out
    end

    def word_style(token)
      style = token.style || {}
      parts = []
      parts << "color:#{style['foreground']}" if style["foreground"]
      background = style["highlight"] || style["background"]
      parts << "background-color:#{background}" if background
      if style["font_weight"]
        parts << "font-weight:#{style['font_weight']}"
      elsif style["bold"]
        parts << "font-weight:bold"
      end
      if style["font_style"]
        if %w[italic oblique].include?(style["font_style"])
          parts << "font-style:#{style['font_style']}"
        end
      elsif style["italic"]
        parts << "font-style:italic"
      end
      parts << "font-family:#{style['font_family']}" if style["font_family"]
      parts << "font-stretch:#{style['font_width']}" if style["font_width"]
      decorations = []
      decorations << "underline" if style["underline"]
      decorations << "overline" if style["overline"]
      decorations << "line-through" if style["strikethrough"]
      parts << "text-decoration:#{decorations.join(' ')}" unless decorations.empty?
      if style["superscript"]
        parts << "vertical-align:super"
        parts << "font-size:smaller"
      end
      if style["subscript"]
        parts << "vertical-align:sub"
        parts << "font-size:smaller"
      end
      parts.join(";")
    end

    def render_word(tokens)
      out = +""
      tokens.each do |token|
        if token.raw
          out << token.text
        else
          css = word_style(token)
          if css.empty?
            out << escape_html(token.text)
          else
            out << %(<span style="#{escape_html(css)}">#{escape_html(token.text)}</span>)
          end
        end
      end
      out
    end

    def token_lines(tokens)
      lines = []
      current = []
      tokens.each do |token|
        token.text.scan(/\n|[^\n]+/) do |chunk|
          if chunk == "\n"
            lines << current
            current = []
          else
            current << RenderedToken.new(text: chunk, role: token.role,
                                         modifiers: token.modifiers, style: token.style,
                                         raw: token.raw)
          end
        end
      end
      lines << current if current.any?
      lines
    end

    def line_table_html(tokens, renderer: :html, theme: nil,
                        table_class: "sourcecode-line-table",
                        gutter_class: "sourcecode-gutter",
                        code_class: "sourcecode-code",
                        line_class: "lineno", line_id: "line-%i", start_line: 1)
      buffer = +%(<table class="#{table_class}"><tbody>)
      token_lines(tokens).each_with_index do |line_tokens, offset|
        lineno = start_line + offset
        rendered = renderer == :word ? render_word(line_tokens) : render_html(line_tokens, theme: theme)
        buffer << %(<tr id="#{format(line_id, lineno)}" class="#{line_class}">)
        buffer << %(<td class="#{gutter_class} gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">)
        buffer << %(<pre>#{lineno}</pre></td>)
        buffer << %(<td class="#{code_class}"><pre><code>#{rendered}\n</code></pre></td></tr>)
      end
      buffer << %(</tbody></table>)
      buffer
    end

    def xml_escape_text(value)
      value.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
    end

    def xml_escape_attr(value)
      xml_escape_text(value.to_s).gsub('"', "&quot;")
    end

    def pdf_style_attributes(role, modifiers, style)
      style ||= {}
      attrs = [%(role="#{xml_escape_attr(role)}")]
      attrs << %(modifiers="#{xml_escape_attr(Array(modifiers).join(' '))}") unless Array(modifiers).empty?
      %w[foreground background highlight].each do |key|
        attrs << %(#{key}="#{xml_escape_attr(style[key])}") if style[key]
      end
      %w[bold italic underline overline strikethrough superscript subscript].each do |key|
        attrs << %(#{key}="true") if style[key]
      end
      { "font_family" => "font-family", "font_style" => "font-style",
        "font_weight" => "font-weight", "font_width" => "font-width" }.each do |key, attr|
        attrs << %(#{attr}="#{xml_escape_attr(style[key])}") if style[key]
      end
      attrs.join(" ")
    end

    def pdf_span(token)
      return token.text if token.raw

      attrs = pdf_style_attributes(token.role, token.modifiers, token.style)
      "<span #{attrs}>#{xml_escape_text(token.text)}</span>"
    end

    def render_pdf_projection(tokens)
      tokens.map { |token| pdf_span(token) }.join
    end

    def pdf_line_table_html(tokens, table_class: "sourcecode-line-table",
                            gutter_class: "sourcecode-gutter",
                            code_class: "sourcecode-code",
                            line_class: "lineno", line_id: "line-%i", start_line: 1)
      buffer = +%(<table class="#{table_class}"><tbody>)
      token_lines(tokens).each_with_index do |line_tokens, offset|
        lineno = start_line + offset
        buffer << %(<tr id="#{format(line_id, lineno)}" class="#{line_class}">)
        buffer << %(<td class="#{gutter_class} gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;"><pre>#{lineno}</pre></td>)
        buffer << %(<td class="#{code_class}"><sourcecode>#{render_pdf_projection(line_tokens)}</sourcecode></td></tr>)
      end
      buffer << %(</tbody></table>)
      buffer
    end
  end

  # Backend-side application of the derived semantic stream to an
  # already-parsed presentation XML sourcecode block.
  module SourceHighlightBackend
    def sourcecode_highlight_enabled?
      @sourcehighlighter ? true : false
    end

    def sourcecode_css_for_backend(scope)
      return nil unless sourcecode_highlight_enabled?

      IsoDoc::SourceHighlighter.css(theme: @source_theme, scope: scope)
    end

    def project_sourcecode_for_pdf(docxml)
      return docxml unless sourcecode_highlight_enabled?

      docxml.xpath(ns("//sourcecode")).each do |source_element|
        fmt = source_element.at(ns("./fmt-sourcecode"))
        next unless fmt

        sourcecode_project_pdf_node(source_element, fmt)
      end
      docxml
    end

    def sourcecode_project_pdf_node(source_element, s)
      dl_nodes = s.xpath(ns("./dl")).map(&:remove)
      callouts = []
      line_index = 0
      s.children.to_a.each do |child|
        if child.element? && child.name == "callout"
          callouts << { xml: child.remove, line: line_index }
        else
          line_index += child.text.count("\n")
        end
      end
      source_collapse_markup_newlines(s)
      source = to_xml(s.children).gsub("<", "{^^{<").gsub(">", ">}^^}")
      tokens = IsoDoc::SourceHighlighter.tokenize(@c.decode(source),
                                                  source_element["lang"],
                                                  theme: @source_theme)
      linenums = source_element["linenums"] == "true"
      if linenums
        table = IsoDoc::SourceHighlighter.pdf_line_table_html(tokens)
        restored = sourcecode_restore_callouts_pdf_table(table, callouts)
        s.children = restored
        sourcecode_disambiguate_line_ids(s, source_element, s)
      else
        rendered = IsoDoc::SourceHighlighter.render_pdf_projection(tokens)
        restored = sourcecode_restore_callouts_text(rendered, callouts,
                                                    pdf: true)
        s.children = restored
      end
      dl_nodes.each { |dl| s.add_child(dl) }
    end

    def sourcecode_restore_callouts_pdf_table(table_html, callouts)
      return table_html if callouts.empty?

      table = Nokogiri::XML(table_html).root
      sourcecode_restore_callouts_table(table, callouts, pdf: true)
      table.to_xml
    end

    def sourcecode_disambiguate_line_ids(container, source_element, fmt_sourcecode)
      source_id = source_element["original-id"] || source_element["id"] ||
        fmt_sourcecode["id"]
      return unless source_id

      container.xpath(".//*[local-name() = 'tr'][@id]").each do |tr|
        tr["id"] = "#{source_id}_#{tr['id']}"
      end
    end

    def sourcecode_highlight_block(source_element, fmt_sourcecode, renderer:)
      return unless sourcecode_highlight_enabled?
      return unless fmt_sourcecode

      s = fmt_sourcecode
      dl_nodes = s.xpath(ns("./dl")).map(&:remove)
      callouts = []
      line_index = 0
      s.children.to_a.each do |child|
        if child.element? && child.name == "callout"
          callouts << { xml: child.remove, line: line_index }
        else
          line_index += child.text.count("\n")
        end
      end
      source_collapse_markup_newlines(s)
      source = to_xml(s.children).gsub("<", "{^^{<").gsub(">", ">}^^}")
      tokens = IsoDoc::SourceHighlighter.tokenize(@c.decode(source),
                                                  source_element["lang"],
                                                  theme: @source_theme)
      linenums = source_element["linenums"] == "true"
      s.children.remove
      if linenums
        table = IsoDoc::SourceHighlighter.line_table_html(
          tokens, renderer: renderer, theme: @source_theme,
        )
        element = Nokogiri::XML(table).root
        element.xpath(".//td[@class = 'sourcecode-code']/pre").each do |pre|
          %w(style).each { |name| source_element[name] and pre[name] = source_element[name] }
          pre.name = "sourcecode"
          pre.children = to_xml(unwrap_highlighted_code(pre.children)).sub(/\s+$/, "")
        end
        sourcecode_restore_callouts_table(element, callouts)
        sourcecode_disambiguate_line_ids(element, source_element, s)
        s.add_child(element)
      else
        html = if renderer == :word
                 IsoDoc::SourceHighlighter.render_word(tokens)
               else
                 IsoDoc::SourceHighlighter.render_html(tokens, theme: @source_theme)
               end
        html = sourcecode_restore_callouts_text(html, callouts)
        fragment = Nokogiri::XML.fragment(html)
        fragment.children.each { |child| s.add_child(child) }
      end
      dl_nodes.each { |dl| s.add_child(dl) }
    end

    def sourcecode_restore_callouts_text(html, callouts, pdf: false)
      lines = html.split(/[\n\r]/)
      lines.each_with_index do |line, index|
        while !callouts.empty? && callouts[0][:line] == index
          # The rendered line ends in a closing tag (a token span), so
          # there is no trailing whitespace in the string to substitute:
          # append the marker after the line's markup. The callout
          # renderer supplies its own leading space.
          line << "#{callout_marker(callouts[0][:xml], pdf: pdf)} "
          callouts.shift
        end
      end
      lines.join("\n")
    end

    def sourcecode_restore_callouts_table(table, callouts, pdf: false)
      table.xpath(".//td[@class = 'sourcecode-code']/sourcecode")
        .each_with_index do |cell, index|
        while !callouts.empty? && callouts[0][:line] == index
          cell << " #{callout_marker(callouts[0][:xml], pdf: pdf)} "
          callouts.shift
        end
      end
    end

    def callout_marker(node, pdf: false)
      pdf ? reinsert_pdf_callout(node) : reinsert_callout(node)
    end

    def reinsert_callout(node)
      # The marker is styled like a comment, in the theme's class vocabulary:
      # Rouge rendered the callout as a comment token (.c -> #FF0000). The
      # inline style carries the colour into Word, where the theme CSS is
      # not present.
      prefix = IsoDoc::SourceHighlighter.theme_prefix(@source_theme)
      styling = callout_marker_style
      style_attr = styling.empty? ? "" : %( style="#{styling}")
      "<span class='#{prefix}comment'#{style_attr}>#{to_xml(node)}</span>"
    end

    def reinsert_pdf_callout(node)
      attrs = IsoDoc::SourceHighlighter.pdf_style_attributes(
        "comment", [], callout_marker_style_hash
      )
      "<span #{attrs}>#{to_xml(node)}</span>"
    end

    def callout_marker_style_hash
      theme = JSON.parse(IsoDoc::SourceHighlighter.theme_json(@source_theme))
      selector = Array(theme["selectors"]).find { |s| s["role"] == "comment" }
      (selector && selector["style"]) || {}
    rescue StandardError
      {}
    end

    def callout_marker_style
      IsoDoc::SourceHighlighter.word_style(
        IsoDoc::SourceHighlighter::RenderedToken.new(
          text: "", style: callout_marker_style_hash,
        ),
      )
    end

    def unwrap_highlighted_code(children)
      codes = children.select do |child|
        child.element? && child.name == "code" && child.keys.empty?
      end
      return children if codes.empty?

      unwrapped = Nokogiri::XML::DocumentFragment.parse("")
      children.each do |child|
        if child.element? && child.name == "code" && child.keys.empty?
          child.children.each { |item| unwrapped.add_child(item) }
        else
          unwrapped.add_child(child)
        end
      end
      unwrapped.children
    end

    # Collapse whitespace inside embedded markup so multiline markup stays on
    # one code line under line numbering.
    def source_collapse_markup_newlines(elem)
      elem.elements.each do |element|
        element.xpath(".//text()").each do |text|
          /[\n\r]/.match?(text.content) and
            text.content = text.content.gsub(/\s*[\n\r]+\s*/, " ")
        end
      end
    end
  end
end
