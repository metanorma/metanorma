module IsoDoc
  class Convert < ::IsoDoc::Common
    # Check if already compiled version(.css) exists,
    #   if not, return original scss file. During release
    #   we compile scss into css files in order to not depend on scss
    def precompiled_style_or_original(stylesheet_path)
      # Already have compiled stylesheet, use it
      return stylesheet_path if stylesheet_path.nil? ||
        File.extname(stylesheet_path) == ".css"

      basename = File.basename(stylesheet_path, ".*")
      compiled_path = File.join(File.dirname(stylesheet_path),
                                "#{basename}.css")
      return stylesheet_path unless File.file?(compiled_path)

      compiled_path
    end

    def localpath(path)
      return path if %r{^[A-Z]:|^/|^file:/}.match?(path)
      return path unless (@sourcedir || @localdir) && path

      File.expand_path(File.join((@sourcedir || @localdir), path))
    end

    # run this after @meta is populated
    def populate_css
      @htmlstylesheet = generate_css(localpath(@htmlstylesheet_name), true)
      @wordstylesheet = generate_css(localpath(@wordstylesheet_name), false)
      @standardstylesheet =
        generate_css(localpath(@standardstylesheet_name), false)
      @htmlstylesheet_override_name and
        @htmlstylesheet_override = File.open(localpath(@htmlstylesheet_override_name))
      @wordstylesheet_override_name and
        @wordstylesheet_override = File.open(localpath(@wordstylesheet_override_name))
    end

    def default_fonts(_options)
      {
        bodyfont: "Arial",
        headerfont: "Arial",
        monospacefont: "Courier New",
      }
    end

    # none for this parent gem, but will be populated in child gems
    # which have access to stylesheets &c
    def default_file_locations(_options)
      {}
    end

    def fonts_options
      {
        "bodyfont" => options[:bodyfont] || "Arial",
        "headerfont" => options[:headerfont] || "Arial",
        "monospacefont" => options[:monospacefont] || "Courier New",
        "normalfontsize" => options[:normalfontsize],
        "monospacefontsize" => options[:monospacefontsize],
        "smallerfontsize" => options[:smallerfontsize],
        "footnotefontsize" => options[:footnotefontsize],
      }
    end

    # Font names reach font-family declarations through SCSS variables;
    # a raw multi-word name ("Source Sans 3") or a stack ("Arial, sans-serif")
    # emits unquoted and browsers reject or mis-parse it. Quote per
    # comma-separated segment: whole-value wrapping mangles stacks whose
    # segments carry their own quotes (the string token ends at the first
    # embedded quote), and generic family keywords must never be quoted.
    GENERIC_CSS_FAMILIES = /\A(?:inherit|serif|sans-serif|monospace|cursive|fantasy|system-ui|ui-sans-serif|ui-serif|ui-monospace|ui-rounded|math|fangsong)\z/i.freeze

    def quote_css_font(value)
      value.to_s.split(",").map do |segment|
        s = segment.strip
        next s if s.empty? || GENERIC_CSS_FAMILIES.match?(s) ||
                  s.start_with?("\"", "'")

        "\"#{s}\""
      end.join(", ")
    end

    def scss_fontheader(is_html_css)
      b = quote_css_font(options[:bodyfont] || "Arial")
      h = quote_css_font(options[:headerfont] || "Arial")
      m = quote_css_font(options[:monospacefont] || "Courier New")
      ns = options[:normalfontsize] || (is_html_css ? "1.0em" : "12.0pt")
      ms = options[:monospacefontsize] || (is_html_css ? "0.8em" : "11.0pt")
      ss = options[:smallerfontsize] || (is_html_css ? "0.9em" : "10.0pt")
      fs = options[:footnotefontsize] || (is_html_css ? "0.9em" : "9.0pt")
      "$bodyfont: #{b};\n$headerfont: #{h};\n$monospacefont: #{m};\n"\
        "$normalfontsize: #{ns};\n$monospacefontsize: #{ms};\n"\
        "$smallerfontsize: #{ss};\n$footnotefontsize: #{fs};\n"
    end

    def convert_scss(filename, stylesheet, stripwordcss)
      load_paths = scss_load_paths(filename)
      Dir.mktmpdir do |dir|
        variables_file_path = File.join(dir, "variables.scss")
        File.write(variables_file_path, scss_fontheader(stripwordcss))
        modified_stylesheet = %( @use "variables" as *;\n#{stylesheet})
        compile_scss(modified_stylesheet, load_paths + [dir])
      end
    end

    def compile_scss(modified_stylesheet, load_paths = [])
      SassC::Engine
        .new(modified_stylesheet, quiet_deps: true, syntax: :scss,
                                  load_paths: load_paths,
                                  importer: SasscImporter)
        .render.gsub(/__WORD__/, "")
    end

    def scss_load_paths(filename)
      require "sassc-embedded"
      require_relative "sassc_importer"
      # The isodoc code lives in this gem; the retired standalone gem's
      # spec is absent from Gem.loaded_specs, so the path resolves from
      # this file's own location (lib/isodoc).
      [__dir__, File.dirname(filename)]
    end

    def sassc_available?
      require "sassc-embedded"
      true
    rescue LoadError
      false
    end

    # stripwordcss if HTML stylesheet, !stripwordcss if DOC stylesheet
    def generate_css(filename, stripwordcss)
      filename.nil? and return nil
      filename = precompiled_style_or_original(filename)
      # The release's precompiled .css twins bake in the DEFAULT font
      # variables, so a flavor overriding default_fonts would be silently
      # dropped when its stylesheet is consumed as precompiled
      # (metanorma-un, metanorma-m3aawg font regressions). When the scss
      # source is present and the consumer bundle carries the optional
      # sassc-embedded toolchain, compile at runtime so the flavor's
      # fonts template in; plain installs without the toolchain keep the
      # precompiled fallback.
      scss = filename.sub(/\.css\z/, ".scss")
      if File.extname(filename) == ".css" && File.file?(scss) &&
          sassc_available?
        # The scss twin is preferred over a shipped precompiled css (its font
        # variables template in), but the substitution must never be silent:
        # the requested file's bytes are not what gets served (#1698).
        Metanorma::Util.log(
          "Style note: #{filename} has a .scss twin; compiling the twin so " \
          "the flavor's font declarations template in.", :warning,
        )
        filename = scss
      end
      stylesheet = File.read(filename, encoding: "UTF-8")
      stylesheet = preprocess_css(stylesheet, stripwordcss)
      File.extname(filename) == ".scss" and
        stylesheet = convert_scss(filename, stylesheet, stripwordcss)
      write_css(filename, stylesheet)
    end

    def write_css(filename, stylesheet)
      Tempfile.open([File.basename(filename, ".*"), "css"],
                    mode: File::BINARY | File::SHARE_DELETE,
                    encoding: "utf-8") do |f|
                      f.write(stylesheet)
                      f
                    end
    end

    def preprocess_css(stylesheet, html)
      stylesheet = populate_template(stylesheet, :word)
      html and stylesheet.gsub!(/(\s|\{)mso-[^:]+:[^;]+;/m, "\\1")
      !html and stylesheet.gsub!(/--/, "-DOUBLE_HYPHEN_ESCAPE-")
      !html and stylesheet.gsub!(%r<([a-z])\.([0-9])(?=[^{}]*{)>m,
                                 "\\1.__WORD__\\2")
      stylesheet
    end
  end
end
