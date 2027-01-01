# require "vcr"
#
# VCR.configure do |config|
#   config.cassette_library_dir = "spec/vcr_cassettes"
#   config.hook_into :webmock
#   config.default_cassette_options = {
#     clean_outdated_http_interactions: true,
#     re_record_interval: 1512000,
#     record: :once,
#   }
# end

require "nokogiri"
require "tmpdir"

# Relaton::Db asks api.relaton.org before the flavor's own `get` (on by
# default since relaton 3.1.5x), which bypasses the mocked
# `Bibliography.get` and ties the specs to the network. Set before relaton
# loads; an explicit RELATON_USE_API still wins.
ENV["RELATON_USE_API"] ||= "0"

require "simplecov"
SimpleCov.start do
  # coverage/ holds committed files: write each run's output elsewhere so it
  # never lands in a commit.
  coverage_dir "tmp/coverage"
  add_filter "/spec/"
end

require "bundler/setup"
require "asciidoctor"
require "rspec/matchers"
require "canon/rspec_matchers"
require "isodoc/spec_helpers/canon_html_input_guard"
require_relative "../lib/metanorma/standoc"
# the compile and collection layer's entry file (spec/collection,
# spec/compile): its constants are referenced while the specs load
require "metanorma"
# this gem's own generic flavour, which registers :generic
require "metanorma/generic"
require "canon"
require_relative "support/uuid_mock"

# spec/support/**/ also carries specs (spec/support/bench), which RSpec loads
# itself: requiring them here would run their examples twice.
Dir[File.expand_path("./support/**/**/*.rb", __dir__)]
  .reject { |f| f.end_with?("_spec.rb") }
  .sort.each { |f| require f }

Canon::Config.instance.profile = :metanorma

RSpec.configure do |config|
  # Enable flags like --only-failures and --next-failure
  config.example_status_persistence_file_path = ".rspec_status"

  # Disable RSpec exposing methods globally on `Module` and `main`
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end

  config.around :each do |example|
    example.run
  rescue SystemExit
    fail "Unexpected exit encountered"
  end
end

OPTIONS = [{ backend: :standoc, header_footer: true,
             agree_to_terms: true }].freeze

GUID = "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}".freeze

def strip_guid(xml)
  xml = xml
    .gsub(%r( id="_#{GUID}")o, ' id="_"')
    .gsub(%r( bibitemid="_#{GUID}")o, ' bibitemid="_"')
    .gsub(%r( target="_#{GUID}")o, ' target="_"')
    .gsub(%r{<fetched>[^<]+</fetched>}, "<fetched/>")
    .gsub(%r{ schema-version="[^"]+"}, "")
    .gsub(%r{ reference="_#{GUID}_}o, ' reference="__')
  # .gsub(%r{ target="_[^"]+"}, ' target="_"')
  escape_zs_chars(xml)
end

def strip_src(xml)
  xml.gsub(/\ssrc="[^"]+"/, ' src="_"')
end

def capture_stderr
  original_stderr = $stderr
  $stderr = StringIO.new
  yield
  $stderr.string
ensure
  $stderr = original_stderr
end

RSpec::Matchers.define :abort_with_message do |expected_message|
  match do |actual|
    @stderr_output = capture_stderr do
      actual.call
      @error_raised = false
    rescue SystemExit, RuntimeError => e
      @error_raised = true
      @error = e
    end

    @error_raised && (@stderr_output.include?(expected_message) || @error&.message&.include?(expected_message))
  end

  failure_message do
    if @error_raised
      "expected stderr or exception message to include '#{expected_message}', but got: stderr='#{@stderr_output}', error='#{@error&.message}'"
    else
      "expected code to raise SystemExit or RuntimeError, but it didn't"
    end
  end

  # This allows chaining with other matchers if needed
  def supports_block_expectations?
    true
  end
end

XSL = Nokogiri::XSLT(<<~XSL.freeze)
  <xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
    <xsl:output method="xml" encoding="UTF-8" indent="yes"/>
    <xsl:strip-space elements="*"/>
    <xsl:template match="/">
      <xsl:copy-of select="."/>
    </xsl:template>
  </xsl:stylesheet>
XSL

ASCIIDOC_BLANK_HDR = <<~HDR.freeze
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :novalid:
  :no-isobib:
  :data-uri-image: false

HDR

DUMBQUOTE_BLANK_HDR = <<~HDR.freeze
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :novalid:
  :no-isobib:
  :smartquotes: false

HDR

ISOBIB_BLANK_HDR = <<~HDR.freeze
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :novalid:
  :no-isobib-cache:

HDR

FLUSH_CACHE_ISOBIB_BLANK_HDR = <<~HDR.freeze
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :novalid:
  :flush-caches:

HDR

CACHED_ISOBIB_BLANK_HDR = <<~HDR.freeze
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :novalid:

HDR

LOCAL_CACHED_ISOBIB_BLANK_HDR = <<~HDR.freeze
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :novalid:
  :local-cache: spec/relatondb

HDR

# Relaton rewrites _versions.json even on a cache hit. Give each spec
# process a writable copy so cached lookups leave the fixture intact.
scratch = File.expand_path("../tmp/scratch", __dir__)
FileUtils.mkdir_p(scratch)
RELATON_SPEC_CACHE = Dir.mktmpdir("relatondb-", scratch).freeze
FileUtils.cp_r(File.join(__dir__, "relatondb/cache"), RELATON_SPEC_CACHE)
RSpec.configure do |config|
  config.after(:suite) { FileUtils.remove_entry(RELATON_SPEC_CACHE) }
end

LOCAL_ONLY_CACHED_ISOBIB_BLANK_HDR = <<~HDR.freeze
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :novalid:
  :local-cache-only: #{RELATON_SPEC_CACHE}

HDR

VALIDATING_BLANK_HDR = <<~HDR.freeze
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :no-isobib:

HDR

NORM_REF_BOILERPLATE = <<~HDR.freeze
  <p id="_">The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
HDR

BLANK_HDR_NO_METANORMA_EXT = <<~"HDR".freeze
  <metanorma xmlns="https://www.metanorma.org/ns/standoc" version="#{Metanorma::Standoc::VERSION}" type="semantic" flavor="standoc">
  <bibdata type="standard">
  <title language="en" type="main">Document title</title>
    <language>en</language>
    <script>Latn</script>
    <status><stage>published</stage></status>
    <copyright>
      <from>#{Time.new.year}</from>
    </copyright>
    <ext>
    <doctype>standard</doctype>
    <flavor>standoc</flavor>
    </ext>
  </bibdata>
HDR

METANORMA_EXT = <<~HDR.freeze
    <metanorma-extension>
       <semantic-metadata>
      <stage-published>true</stage-published>
     </semantic-metadata>
    <presentation-metadata>
      <toc-heading-levels>2</toc-heading-levels>
      <html-toc-heading-levels>2</html-toc-heading-levels>
      <doc-toc-heading-levels>2</doc-toc-heading-levels>
      <pdf-toc-heading-levels>2</pdf-toc-heading-levels>
    </presentation-metadata>
  </metanorma-extension>
HDR

BLANK_HDR = BLANK_HDR_NO_METANORMA_EXT + METANORMA_EXT

HTML_HDR = <<~HDR.freeze
  <html xmlns:epub="http://www.idpf.org/2007/ops">
    <head>
      <title>test</title>
    </head>
    <body lang="EN-US" link="blue" vlink="#954F72">
      <div class="title-section">
        <p>&#160;</p>
      </div>
      <br/>
      <div class="prefatory-section">
        <p>&#160;</p>
      </div>
      <br/>
      <div class="main-section">
HDR

WORD_HDR = <<~HDR.freeze
  <html xmlns:epub="http://www.idpf.org/2007/ops">
    <head>
      <title>test</title>
    </head>
    <body lang="EN-US" link="blue" vlink="#954F72">
      <div class="WordSection1">
        <p>&#160;</p>
      </div>
      <br clear="all" class="section"/>
      <div class="WordSection2">
        <p>&#160;</p>
      </div>
      <br clear="all" class="section"/>
      <div class="WordSection3">
HDR

def examples_path(path)
  File.join(File.expand_path("./examples", __dir__), path)
end

def fixtures_path(path)
  File.join(File.expand_path("./fixtures", __dir__), path)
end

def stub_fetch_ref(**opts)
  xml = ""

  hit = double("hit")
  expect(hit).to receive(:[]).with("title") do
    Nokogiri::XML(xml).at("//docidentifier").content
  end.at_least(:once)

  hit_instance = double("hit_instance")
  expect(hit_instance).to receive(:hit).and_return(hit).at_least(:once)
  expect(hit_instance).to receive(:to_xml) do |builder, opt|
    expect(builder).to be_instance_of Nokogiri::XML::Builder
    expect(opt).to eq opts
    builder << xml
  end.at_least :once

  hit_page = double("hit_page")
  expect(hit_page).to receive(:first).and_return(hit_instance).at_least :once

  hit_pages = double("hit_pages")
  expect(hit_pages).to receive(:first).and_return(hit_page).at_least :once

  expect(Relaton::Iso::Bibliography).to receive(:search)
    .and_wrap_original do |search, *args|
    code = args[0]
    # relaton #205 part 2 passes the parsed pubid object; accept both
    # it and the legacy raw code string.
    expect(code).to respond_to(:to_s)
    xml = get_xml(search, code, opts)
    hit_pages
  end.at_least :once
end

def get_xml(search, code, opts)
  c = code.to_s.gsub(%r{[/\s:-]}, "_").sub(%r{_+$}, "").downcase
  file = examples_path("#{[c, opts.keys.join('_')].join '_'}.xml")
  if File.exist? file
    File.read file
  else
    xml = search.call(code)&.first&.first&.to_xml nil, opts
    File.write file, xml
    xml
  end
end

def mock_open_uri(code)
  expect(OpenURI).to receive(:open_uri).and_wrap_original do |m, *args|
    # expect(args[0]).to be_instance_of String
    file = examples_path("#{code.tr('-', '_')}.html")
    File.write file, m.call(*args).read unless File.exist? file
    File.read file, encoding: "utf-8"
  end.at_least :once
end

def metanorma_process(input)
  Metanorma::Input::Asciidoc
    .new
    .process(input, "test.adoc", :standoc)
end

def xml_string_content(xml)
  strip_guid(xml)
end

# Converts all characters in a string matching Unicode regex character class \p{Zs},
# except for space (U+0020), to their HTMLEntities escaped counterparts.
# Note: Tab (U+0009) is not in \p{Zs}, it's in \p{Cc} (control characters)
def escape_zs_chars(str)
  # Match all characters in \p{Zs} except space (U+0020)
  str.gsub(/[\p{Zs}&&[^\u0020]]/) do |char|
    "\\u#{char.ord.to_s(16).rjust(4, '0')}"
  end
end

# The diagnostics of a <basename>.diagnostics.json report as plain text,
# one diagnostic per block: "<rule_id> <message>", then its context. A
# diagnostic with a message_ref (the schema channel's rng:* findings,
# under STANDOC_7) reads "<rule_id> (<message_ref>) <message>". The
# message is the log message as raised (backticks, quotes and angle
# brackets unescaped). "" when the report does not exist.
def diagnostics_text(file = "test.diagnostics.json")
  File.exist?(file) or return ""
  JSON.parse(File.read(file, encoding: "utf-8"))["diagnostics"].map do |d|
    ref = d["message_ref"].to_s.empty? ? "" : "(#{d['message_ref']}) "
    ["#{d['rule_id']} #{ref}#{d['message']}", d["context"]].compact.join("\n")
  end.join("\n")
end

# Helper module for in-memory error capture in validation tests
module ValidationTestHelpers
  # VALIDATING_BLANK_HDR with the given severity-1 codes reclassified to
  # warning (:validation-warning:), for examples that check only the
  # message text, not the build gate (which stops on error-policy
  # diagnostics).
  def validating_hdr_warning(*codes)
    VALIDATING_BLANK_HDR.sub(
      ":no-isobib:\n",
      ":no-isobib:\n:validation-warning: #{codes.join(', ')}\n",
    )
  end

  # Convert document and return errors without excessive file I/O
  def convert_and_capture_errors(input, options = OPTIONS)
    error_file = "test.diagnostics.json"
    FileUtils.rm_rf(error_file)

    # Perform conversion
    Asciidoctor.convert(input, *options)

    diagnostics_text(error_file)
  end

  # Convert document expecting SystemExit/abort and capture state
  # Returns hash with :errors and :xml_exists keys
  def convert_and_expect_abort(input, options = OPTIONS)
    error_file = "test.diagnostics.json"
    xml_file = "test.xml"
    FileUtils.rm_rf([error_file, xml_file])

    begin
      expect do
        Asciidoctor.convert(input, *options)
      end.to raise_error(SystemExit)
    rescue SystemExit, RuntimeError
      # Expected - continue to check files
    end

    {
      errors: diagnostics_text(error_file),
      xml_exists: File.exist?(xml_file),
    }
  end

  # Memoized conversion helper - converts once and caches result
  def make_shared_convert(input)
    @_shared_conversion_cache ||= {}
    cache_key = input.hash

    @_shared_conversion_cache[cache_key] ||= convert_and_capture_errors(input)
  end
end

RSpec.configure do |config|
  config.include ValidationTestHelpers, type: :validation

  # Clean up conversion cache between test files
  config.before(:suite) do
    @_shared_conversion_cache = {}
  end
end
