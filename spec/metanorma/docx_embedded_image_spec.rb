# frozen_string_literal: true

require "spec_helper"
require "metanorma/docx"

RSpec.describe Metanorma::Docx::ModelUtils do
  it "keeps the file of an embedded image while its renderer is in use" do
    renderer = Class.new { include Metanorma::Docx::ModelUtils }.new
    paths = Array.new(50) do
      renderer.extract_data_uri_to_tempfile("data:image/png;base64,iVBORw0KGgo=")
    end
    GC.start
    expect(paths.reject { |path| File.exist?(path) }).to be_empty
  end
end
