# frozen_string_literal: true

require "spec_helper"
require "tempfile"
require "metanorma/standoc"
require "metanorma/html/generator"

RSpec.describe Metanorma::Html::Labeller, "a term note that stands alone" do
  let(:iso_profile) do
    File.expand_path("../../../data/label_profiles/iso_label_style.lml", __dir__)
  end
  let(:note_id) { ' id="termnote"' }
  # A formatted name as isodoc marks it up.
  let(:caption) { "Note to entry" }
  let(:delimiter) { " –" }
  let(:caption_xml) do
    "<fmt-name><span class=\"fmt-caption-label\">#{caption}</span>" \
      "<span class=\"fmt-label-delim\">#{delimiter}</span></fmt-name>"
  end
  let(:note) do
    "<termnote#{note_id}>#{caption_xml}<p>About the thing.</p></termnote>"
  end
  let(:body) { note }
  let(:document) do
    Metanorma::Standoc::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <sections>
          <terms id="terms"><title>Terms</title>
            <term id="term"><preferred><expression><name>thing</name></expression></preferred>
              #{body}
            </term>
          </terms>
        </sections>
      </metanorma>
    XML
  end

  def render(profile_path)
    Metanorma::Html::Generator.generate(document,
                                        labeller_profile: profile_path)
  end

  # The ISO profile with a term note sequence of its own added.
  def profile_with_term_note_sequence(sequence = "DecimalNumericSequence")
    source = File.read(iso_profile).sub('"id:note_labeller",', '\0 "id:termnote_labeller",')
      .sub("templates = [", '\0 TermNoteLabelTemplate,')
    file = Tempfile.new(["termnote", ".lml"])
    file.write(source, <<~LML)

      instance TermNoteLabelTemplate < LabelTemplate {
        pattern = "Note %n"
        definition "Template for term notes"
      }

      instance TermNoteLabeller < Labeller {
        id = "termnote_labeller"
        sequence = #{sequence}
        context = SubclauseContext
        type = "termnote"
        template = TermNoteLabelTemplate
        definition "Labeller for term notes"
      }
    LML
    file.close
    file
  end

  it "prints its number when term notes have their own sequence" do
    profile = profile_with_term_note_sequence
    expect(render(profile.path)).to include("Note 1 –")
  ensure
    profile&.unlink
  end

  context "with neither id nor anchor" do
    let(:note_id) { "" }

    it "prints its number too" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path)).to include("Note 1 –")
    ensure
      profile&.unlink
    end
  end

  context "with a colon after the caption" do
    let(:delimiter) { ": " }

    it "keeps the colon" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path)).to include("Note 1:")
    ensure
      profile&.unlink
    end
  end

  context "with text outside the marked caption" do
    let(:delimiter) { " — ISO 9001:" }

    it "keeps that text" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path)).to include("Note 1 — ISO 9001:")
    ensure
      profile&.unlink
    end
  end

  ["Note to entry / Scope:", "Note to entry. A caption"].each do |text|
    context "with the unmarked name #{text.inspect}" do
      let(:caption_xml) { "<fmt-name>#{text}</fmt-name>" }

      it "leaves it as it is" do
        profile = profile_with_term_note_sequence
        expect(render(profile.path)).to include(text)
      ensure
        profile&.unlink
      end
    end
  end

  context "with a name the author gave" do
    let(:caption_xml) do
      "<name>My caption</name><fmt-name>" \
        "<span class=\"fmt-caption-label\">My caption</span></fmt-name>"
    end

    it "keeps that name" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path)).to include("My caption")
    ensure
      profile&.unlink
    end
  end

  context "with no formatted name" do
    let(:caption_xml) { "" }

    it "prints its number too" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path)).to include("Note 1:")
    ensure
      profile&.unlink
    end
  end

  context "with no formatted name but an autonum" do
    let(:note_id) { ' id="termnote" autonum="1"' }
    let(:caption_xml) { "" }

    it "prints the profile's label" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path)).to include("Note 1:")
    ensure
      profile&.unlink
    end
  end

  # The page does not print a note standing there, so it takes no number.
  context "directly in a formatted definition beside its original" do
    let(:body) do
      original = note.sub('id="termnote"', 'id="original"')
      copy = note.sub('id="termnote"', 'id="copy"')
      "<definition id=\"d\">#{original}</definition>" \
        "<fmt-definition id=\"fd\">#{copy}</fmt-definition>#{note}"
    end

    it "counts neither" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path)).to include("Note 1 –")
    ensure
      profile&.unlink
    end
  end

  context "inside a definition and its formatted copy" do
    let(:body) do
      "<definition id=\"d\">#{note.sub('id="termnote"', 'id="original"')}" \
        "</definition><fmt-definition id=\"fd\">" \
        "<semx element=\"definition\" source=\"d\">#{note}</semx></fmt-definition>" \
        "#{note.sub('id="termnote"', 'id="next"')}"
    end

    it "takes one number, not two" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path).scan(/Note \d –/)).to eq ["Note 1 –", "Note 2 –"]
    ensure
      profile&.unlink
    end
  end

  context "with the author's name marked apart from the caption" do
    let(:caption_xml) do
      "<name>Scope</name><fmt-name>" \
        "<span class=\"fmt-caption-label\">Note to entry</span>" \
        "<span class=\"fmt-caption-delim\"> – </span>" \
        "<semx element=\"name\" source=\"n\">Scope</semx></fmt-name>"
    end

    it "numbers the caption and keeps the name" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path)).to include("Note 1 – Scope")
    ensure
      profile&.unlink
    end
  end

  context "with a caption numbered in Roman numerals" do
    let(:note_id) { ' id="termnote" autonum="i"' }
    let(:caption) { "Note i to entry" }

    it "keeps the number it has" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path)).to include("Note i to entry –")
    ensure
      profile&.unlink
    end
  end

  context "with a number the author set" do
    let(:note_id) { ' id="termnote" number="7" autonum="7"' }
    let(:caption) do
      'Note <semx element="autonum" source="termnote">7</semx> to entry'
    end

    it "keeps that number" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path)).to include("Note 7 to entry –")
    ensure
      profile&.unlink
    end
  end

  context "after a note marked unnumbered" do
    let(:body) do
      "<termnote id=\"plain\" unnumbered=\"true\"><p>Aside.</p></termnote>" \
        "#{note}"
    end

    it "is the first to take a number" do
      profile = profile_with_term_note_sequence
      page = render(profile.path)
      expect(page).to include("Note to entry:", "Note 1 –")
      expect(page).not_to include("Note 2")
    ensure
      profile&.unlink
    end
  end

  context "after a definition whose formatted copy leaves the note out" do
    let(:body) do
      original = note.sub('id="termnote"', 'id="original"')
      "<definition id=\"d\">#{original}</definition>" \
        "<fmt-definition id=\"fd\"><p>A thing.</p></fmt-definition>#{note}"
    end

    it "does not count the note that is not printed" do
      profile = profile_with_term_note_sequence
      expect(render(profile.path)).to include("Note 1 –")
    ensure
      profile&.unlink
    end
  end

  context "with a Roman number joined to the caption" do
    let(:note_id) { ' id="termnote" autonum="i"' }
    let(:caption) { '注釈<semx element="autonum" source="termnote">i</semx>' }

    it "keeps the number it has" do
      profile = profile_with_term_note_sequence("RomanLowerNumericSequence")
      expect(render(profile.path)).to include("注釈i –")
    ensure
      profile&.unlink
    end
  end

  it "keeps its formatted name under a shared note sequence" do
    expect(render(iso_profile)).to include("Note to entry –")
  end
end
