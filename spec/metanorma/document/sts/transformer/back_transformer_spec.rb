# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Sts::Transformer::BackTransformer do
  let(:profile) do
    Metanorma::Document::Sts::Profile.new(
      name: :annex_deflist_spec,
      reader_class: Metanorma::Iso::Document::Root,
    )
  end
  let(:input_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard">
          <title language="en" type="main">Annex def-list</title>
          <language>en</language>
        </bibdata>
        <sections>
          <clause id="scope"><title>Scope</title><p>Scope text.</p></clause>
        </sections>
        <annex id="AnnexA" anchor="AnnexA" inline-header="false" obligation="informative" autonum="A" displayorder="2">
          <title>Glossary of terminology</title>
          <dl>
            <dt>Policy makers</dt><dd><p>Means civil servants.</p></dd>
          </dl>
        </annex>
      </metanorma>
    XML
  end
  let(:sts_xml) { Metanorma::Document::Sts.convert(input_xml, profile: profile) }

  before { Metanorma::Document::Sts::Profiles.register(profile) }
  after { Metanorma::Document::Sts::Profiles.delete(profile.name) }

  it "places an annex def-list inside the app element" do
    expect(sts_xml).to match(
      %r{<app[^>]*>.*<def-list>.*<term>Policy makers</term>.*</def-list>.*</app>}m,
    )
  end
end
