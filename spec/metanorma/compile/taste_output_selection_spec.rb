require "spec_helper"

# Taste-aware output selection in the compile driver (metanorma-core#12): a
# taste-declared document-model format (e.g. the OIML taste's :oimlsts) becomes
# selectable, gets its suffix, and picks its presentation/semantic leg, and the
# active taste is carried into isodoc options for the taste-aware Processor.
RSpec.describe "Metanorma::Compile taste-aware output selection" do
  # Real stand-in processor (no mocking library): only the methods the
  # helpers call.
  let(:processor) do
    Class.new do
      def output_formats = { html: "html", xml: "xml" }
      def use_presentation_xml(ext) = ext == :html
      def document_transformers = {}
    end.new
  end

  let(:compile) do
    Metanorma::Compile.allocate.tap do |c|
      c.instance_variable_set(:@processor, processor)
    end
  end

  # Stand-in for the per-taste hook metanorma-taste provides once released
  # (metanorma-taste#188): define the class method the compile helpers call, so
  # this spec is self-contained and passes on the released taste gem too.
  around do |example|
    klass = Metanorma::TasteRegister.singleton_class
    had = Metanorma::TasteRegister.respond_to?(:document_transformers_for)
    orig = klass.instance_method(:document_transformers_for) if had
    klass.send(:define_method, :document_transformers_for) do |taste|
      next {} unless taste.to_sym == :widget

      { widgetsts: { suffix: "widget.sts.xml", presentation: true } }
    end
    example.run
  ensure
    if had
      klass.send(:define_method, :document_transformers_for, orig)
    else
      klass.send(:remove_method, :document_transformers_for)
    end
  end

  it "merges a taste's format suffix into the effective output formats" do
    fmts = compile.send(:effective_output_formats, supplied_type: :widget)
    expect(fmts[:widgetsts]).to eq("widget.sts.xml")
  end

  it "keeps the processor's own formats" do
    fmts = compile.send(:effective_output_formats, supplied_type: :widget)
    expect(fmts[:html]).to eq("html")
  end

  it "offers no taste format when no taste is active" do
    expect(compile.send(:effective_output_formats, {}))
      .not_to have_key(:widgetsts)
  end

  it "picks the presentation leg from the taste spec's :presentation flag" do
    leg = compile.send(
      :uses_presentation_xml?, :widgetsts, supplied_type: :widget
    )
    expect(leg).to be(true)
  end

  it "carries :supplied_type into isodoc options" do
    ret = {}
    compile.send(:copy_isodoc_options_attrs, { supplied_type: :widget }, ret)
    expect(ret[:supplied_type]).to eq(:widget)
  end

  it "back-fills :presentation into extension_keys when html is requested" do
    # Compile#get_extensions implicitly adds :presentation whenever any
    # requested format renders from presentation XML, and mirrors that into
    # options[:extension_keys] — get_isodoc_options filters output_formats by
    # that key, so without the mirror :presentation is silently stripped.
    options = { extension_keys: %i[html] }
    keys = compile.send(:get_extensions, options)
    expect(keys).to include(:presentation)
    expect(options[:extension_keys]).to include(:presentation)
  end

  it "get_isodoc_options does not mutate its output_formats source" do
    # The processor's formats table is the shared configuration.hash by default
    # (generic, iala taste). select! there would permanently drop :presentation
    # for every subsequent html/doc build.
    shared = {
      html: "html", doc: "doc", xml: "xml", presentation: "presentation.xml",
    }
    processor = Class.new do
      define_method(:output_formats) { shared }
      def extract_options(_file) = { output_formats: {
        html: "html", doc: "doc", xml: "xml", presentation: "presentation.xml",
      } }
    end.new
    c = Metanorma::Compile.allocate.tap do |x|
      x.instance_variable_set(:@processor, processor)
    end
    original = shared.dup
    ret = c.send(
      :get_isodoc_options, "spec/assets/test.adoc",
      { extension_keys: %i[html], filename: "spec/assets/test.adoc" },
      :html,
    )
    expect(ret[:output_formats][:presentation]).to be_nil
    expect(shared).to eq(original)
  end

  context "with a processor-declared document-model format" do
    let(:processor) do
      Class.new(Metanorma::Processor) do
        def initialize # rubocop:disable Lint/MissingSuper
          @short = :widget
        end

        def output_formats
          { html: "html", xml: "xml" }
        end

        def document_transformers
          { widgetsts: { suffix: "widget.sts.xml", presentation: true } }
        end
      end.new
    end

    it "offers the flavor's own format without a taste" do
      fmts = compile.send(:effective_output_formats, {})
      expect(fmts[:widgetsts]).to eq("widget.sts.xml")
    end

    it "takes the presentation leg from the processor's spec" do
      expect(compile.send(:uses_presentation_xml?, :widgetsts, {}))
        .to be(true)
    end
  end
end
