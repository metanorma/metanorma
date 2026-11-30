# frozen_string_literal: true

require "spec_helper"

RSpec.describe IsoDoc::Convert do
  # Font names injected into SCSS variables must reach font-family
  # declarations quoted (metanorma-pdfa#128): a raw multi-word name or
  # stack emits unquoted and browsers reject or mis-parse it.
  describe "#scss_fontheader" do
    subject do
      described_class.new(bodyfont: "Source Sans 3",
                          headerfont: "Cambria",
                          monospacefont: "Courier New")
    end

    it "quotes multi-word font names" do
      vars = subject.scss_fontheader(true)
      expect(vars).to include('$bodyfont: "Source Sans 3";')
      expect(vars).to include('$headerfont: "Cambria";')
      expect(vars).to include('$monospacefont: "Courier New";')
    end

    it "leaves flavors' own quoting intact" do
      klass = described_class.new(bodyfont: %('Arial', sans-serif))
      expect(klass.scss_fontheader(true))
        .to include("$bodyfont: 'Arial', sans-serif;")
    end

    it "quotes each segment of a stack whose segments carry their own quotes" do
      # whole-value wrapping produces font-family: "Lato, "Source Sans
      # Pro", sans-serif"; the string token ends at the embedded quote
      klass = described_class.new(
        bodyfont: "Lato, \"Source Sans Pro\", sans-serif",
      )
      expect(klass.scss_fontheader(true))
        .to include('$bodyfont: "Lato", "Source Sans Pro", sans-serif;')
    end

    it "quotes a plain stack and leaves generic keywords bare" do
      klass = described_class.new(bodyfont: "Arial, sans-serif")
      expect(klass.scss_fontheader(true))
        .to include('$bodyfont: "Arial", sans-serif;')
    end

    it "compiles to a quoted font-family declaration" do
      require "sassc"
      vars = subject.scss_fontheader(true)
      css = SassC::Engine.new(vars + "p { font-family: $bodyfont; }").render
      expect(css).to include('font-family: "Source Sans 3";')
    end
  end
end
