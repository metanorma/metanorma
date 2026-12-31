require "spec_helper"

RSpec.describe Metanorma::Presentation::ClassUtils do
  it "cases text" do
    expect(::Metanorma::Presentation::Common.case_strict("ABC CDE", "lowercase", "Hans"))
      .to eq "ABC CDE"
    expect(::Metanorma::Presentation::Common.case_strict("ABC CDE", "lowercase", "Latn"))
      .to eq "aBC CDE"
    expect(::Metanorma::Presentation::Common.case_strict("abc cde", "capital", "Latn"))
      .to eq "Abc cde"
    expect(::Metanorma::Presentation::Common.case_strict("abc cde", "allcaps", "Latn"))
      .to eq "ABC cde"
    expect(::Metanorma::Presentation::Common.case_strict("ABC CDE", "lowercase", "Hans", firstonly: true))
      .to eq "ABC CDE"
    expect(::Metanorma::Presentation::Common.case_strict("ABC CDE", "lowercase", "Latn", firstonly: true))
      .to eq "aBC CDE"
    expect(::Metanorma::Presentation::Common.case_strict("abc cde", "capital", "Latn", firstonly: true))
      .to eq "Abc cde"
    expect(::Metanorma::Presentation::Common.case_strict("abc cde", "allcaps", "Latn", firstonly: true))
      .to eq "ABC cde"
    expect(::Metanorma::Presentation::Common.case_strict("ABC CDE", "lowercase", "Hans", firstonly: false))
      .to eq "ABC CDE"
    expect(::Metanorma::Presentation::Common.case_strict("ABC CDE", "lowercase", "Latn", firstonly: false))
      .to eq "aBC cDE"
    expect(::Metanorma::Presentation::Common.case_strict("abc cde", "capital", "Latn", firstonly: false))
      .to eq "Abc Cde"
    expect(::Metanorma::Presentation::Common.case_strict("abc cde", "allcaps", "Latn", firstonly: false))
      .to eq "ABC CDE"
  end

  it "cases text with formatting" do
    expect(::Metanorma::Presentation::Common
      .case_with_markup("<a>ABC</a> CDE", "lowercase", "Hans"))
      .to eq "<a>ABC</a> CDE"
    expect(::Metanorma::Presentation::Common
      .case_with_markup("<a>ABC</a> CDE", "lowercase", "Latn"))
      .to eq "<a>aBC</a> CDE"
    expect(::Metanorma::Presentation::Common
      .case_with_markup("<a>abc</a> cde", "capital", "Latn"))
      .to eq "<a>Abc</a> cde"
    expect(::Metanorma::Presentation::Common
      .case_with_markup("<a>abc</a> cde", "allcaps", "Latn"))
      .to eq "<a>ABC</a> cde"
    expect(::Metanorma::Presentation::Common
      .case_with_markup("<a>ABC</a> CDE", "lowercase", "Hans", firstonly: false))
      .to eq "<a>ABC</a> CDE"
    expect(::Metanorma::Presentation::Common
      .case_with_markup("<a>ABC</a> CDE", "lowercase", "Latn", firstonly: false))
      .to eq "<a>aBC</a> cDE"
    expect(::Metanorma::Presentation::Common
      .case_with_markup("<a>abc</a> cde", "capital", "Latn", firstonly: false))
      .to eq "<a>Abc</a> Cde"
    expect(::Metanorma::Presentation::Common
      .case_with_markup("<a>abc</a> cde", "allcaps", "Latn", firstonly: false))
      .to eq "<a>ABC</a> CDE"
  end
end
