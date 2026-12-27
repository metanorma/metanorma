# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "fileutils"

RSpec.describe "IsoDoc::Convert#generate_css .scss twin logging (#1698)" do
  it "logs a note when substituting a co-located .scss twin for a requested .css" do
    Dir.mktmpdir do |dir|
      css_path = File.join(dir, "sample.css")
      scss_path = File.join(dir, "sample.scss")
      File.write(css_path, "body { color: black; }\n")
      File.write(scss_path, "body { font-family: $bodyfont; }\n")

      conv = IsoDoc::PresentationXMLConvert.new({})
      i18n = conv.i18n_init("en", "Latn", nil, nil)
      conv.metadata_init("en", "Latn", nil, i18n)
      out = nil
      expect do
        out = conv.generate_css(css_path, false)
      end.to output(/Style note: .*sample\.css has a \.scss twin/).to_stdout
      expect(out).not_to be_nil
      out.close! if out.respond_to?(:close!)
    end
  end
end
