require "spec_helper"

RSpec.describe Metanorma::Presentation do
  # An unresolved cross-doc eref survives HTML conversion as an empty
  # <eref> plus a <semx element="eref" source="<eref id>"> companion
  # carrying the display text.
  let(:presxml) do
    <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
        <preface>
          <foreword displayorder="1" id="_">
            <title id="_">Foreword</title>
            <fmt-title id="_" depth="1">Foreword</fmt-title>
            <p id="_">
              <eref id="eref1" bibitemid="express_representation_schema_ISO_10303-41_2025" citeas="ISO 10303-41"/>
              <semx element="eref" source="eref1">
                <fmt-eref bibitemid="express_representation_schema_ISO_10303-41_2025" citeas="ISO 10303-41">ISO 10303-41, Representation schema</fmt-eref>
              </semx>
            </p>
          </foreword>
        </preface>
        <sections/>
      </iso-standard>
    INPUT
  end
end
