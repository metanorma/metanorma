# frozen_string_literal: true

require "spec_helper"
require "support/flavor_registration"

# A preface can carry several sections of one kind (a taste adds national
# and regional forewords next to the ISO one): each renders.
RSpec.describe "HTML renderer preface section collections" do
  let(:renderer) { SpecFlavors::IsoRenderer.new }
  let(:preface_class) { Struct.new(:foreword, :clause, :content) }

  def foreword(id, title)
    Metanorma::Standoc::Document::Sections::ContentSection.from_xml(
      %(<foreword id="#{id}"><title>#{title}</title><p>#{title} text</p></foreword>),
    )
  end

  it "renders every foreword of the collection" do
    preface = preface_class.new([foreword("f1", "National foreword"),
                                 foreword("f2", "Foreword")], [], [])
    html = renderer.send(:section_renderer)
      .render_ordered_preface(preface, %w[foreword], [])
    expect(html).to include("National foreword text", "Foreword text")
  end
end
