# frozen_string_literal: true

require "date"
require "fileutils"

# Assertion helpers the compile and collection specs restored from
# metanorma-legacy call (spec/collection, spec/compile, spec/iala_parity_spec,
# spec/metanorma/collection_image_relocation_spec). They lived in
# metanorma-legacy's spec_helper, which this gem's spec_helper does not carry,
# so they are kept here verbatim: the specs stay at their original paths and
# unedited, and the rest of the suite is unaffected.
module LegacySpecHelpers
  def cleanup_guid(content)
    content
      .gsub(%r{cid:(?:#{GUID}|\h{64})}o, "cid:_")
      .gsub(%r{ semx-id="[^"]*"}o, "")
      .gsub(%r{ id="_#{GUID}"}o, ' id="_"')
      .gsub(%r{ id="_#{GUID}_[^"]+"}o, ' id="_"')
      .gsub(%r{ target="_#{GUID}"}o, ' target="_"')
      .gsub(%r{ source="_#{GUID}"}o, ' source="_"')
      .gsub(%r{ original-id="_#{GUID}"}o, ' original-id="_"')
      .gsub(%r{ name="_#{GUID}"}o, ' name="_"')
      .gsub(%r{ name="_#{GUID}_[^"]+"}o, ' name="_"')
      .gsub(%r{_Toc[0-9]{9}}o, "_Toc")
  end

  def read_and_cleanup(file)
    content = File.read(file, encoding: "UTF-8").gsub(
      /(?<=<fetched>)\d{4}-\d{2}-\d{2}/, Date.today.to_s
    )
    cleanup_id content
  end

  def cleanup_id(content)
    content.gsub(/(?<=<p id=")[^"]+/, "")
      .gsub(%r{data:image/svg\+xml[^<"']+}, "data:image/svg+xml")
      .gsub(%r{data:image/png[^<"']+}, "data:image/png")
      .gsub(/ schema-version="[^"]+"/, "")
      .gsub(%r{<identifier>#{GUID}</identifier>}o, "<identifier>_</identifier>")
      # isodoc 3.7.21 asset store: embedded-image cids are content-hash
      # names; the assertions pin presence, not the hash (isodoc#920).
      .gsub(%r{cid:[0-9a-f]{8,}\.(png|emf|gif|jpeg|jpg|svg|tiff)}, "cid:_.\\1")
  end

  def mock_pdf
    allow(Mn2pdf).to receive(:convert) do |url, output, _c, _d|
      FileUtils.cp(url.gsub('"', ""), output.gsub('"', ""))
    end
  end

  def mock_pdf_portfolio
    @pdf_portfolio_option = nil
    mock_pdf_portfolio_options_to_cmd
    mock_pdf_portfolio_convert
  end

  def mock_pdf_portfolio_options_to_cmd
    # Intercept options_to_cmd to capture the options
    allow(Mn2pdf).to receive(:options_to_cmd) do |options|
      # Capture what options are passed
      if options.respond_to?(:attr)
        # If it's a PdfOptionsNode with attr method
        @pdf_portfolio_option = options.attr("pdf-portfolio")
      elsif options.is_a?(Hash)
        # If it's a Hash with "--pdf-portfolio" key
        @pdf_portfolio_option = options["--pdf-portfolio"] ||
          options[:"--pdf-portfolio"]
      end
      # Return empty string as options_to_cmd normally would
      ""
    end
  end

  def mock_pdf_portfolio_convert
    # Mock convert to call options_to_cmd then copy file (not run Java)
    allow(Mn2pdf).to receive(:convert) do |url, output, _c, options_node|
      output.end_with?("collection.portfolio.pdf") or
        @pdf_portfolio_option = nil
      # Call options_to_cmd like the real method would
      Mn2pdf.options_to_cmd(options_node) if options_node
      # Then just copy the file instead of running Java
      FileUtils.cp(url.gsub('"', ""), output.gsub('"', ""))
    end
  end

  def pdf_portfolio_used?
    @pdf_portfolio_option == "true"
  end

  def mock_sts
    unless defined?(MnConvert)
      skip "mnconvert not in the bundle: the STS mock has nothing to stub"
    end

    allow(MnConvert).to receive(:convert) do |url, output, _c|
      FileUtils.cp(url.gsub('"', ""), output[:output_file].gsub('"', ""))
    end
  end

  def supress_exit
    yield
  rescue SystemExit
  end
end

RSpec.configure do |config|
  config.include LegacySpecHelpers
end
