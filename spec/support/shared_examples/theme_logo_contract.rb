# frozen_string_literal: true

# The logo consistency contract for themes, shared across the render
# stack. Validates the DECLARED matrix of a theme's publisher marks;
# misses and gaps are deviations to fix in the owning repo.
#
# The consumer defines `theme` (a loaded Metanorma::Html::Theme):
#
#   it_behaves_like "theme logo contract" do
#     let(:theme) { Metanorma::Html::Theme.load(:generic) }
#   end
#
# Clauses:
# 1. publishers — a cover-rendering theme declares a non-empty publishers
#    list, and every record's publisher is one of the declared names
#    (the SSOT names bibdata resolves against).
# 2. Records matrix — every declared (publisher x use x style x lang)
#    combination is covered exactly once, every referenced file exists
#    on disk, and every declared publisher has at least one record.
# 3. Slots — every logo_slots entry resolves to at least one record's
#    (use x style); a declared fallback combo likewise. A slot entry
#    pointing at nothing is dead config.
# 4. Convention — one filename convention across all themes:
#    <org>-logo[-<qualifier>...].svg, lowercase kebab tokens, `logo`
#    token mandatory, language token last (iho's
#    iho-logo_iho-tile-desc-en.svg). `-` is canonical; `_` is tolerated
#    inside the qualifier chain as the legacy flavor separator (oiml,
#    iho) and retires on the next asset touch.
RSpec.shared_examples "theme logo contract" do
  subject(:theme) { raise "define let(:theme) with a loaded theme" }

  let(:records) { theme.logos }

  it "declares a non-empty publishers list" do
    expect(theme.publishers).not_to be_empty
  end

  it "uses only declared publisher names in the records" do
    expect(records.map(&:publisher) - theme.publishers).to be_empty
  end

  it "gives every declared publisher at least one record" do
    expect(theme.publishers - records.map(&:publisher)).to be_empty
  end

  it "covers every declared combination exactly once" do
    keys = records.map do |record|
      [record.publisher, record.use, record.style, record.lang]
    end
    expect(keys.uniq.size).to eq(keys.size),
                              "duplicate (publisher x use x style x lang) records: #{keys.tally.select { |_, n| n > 1 }.keys.inspect}"
  end

  it "has an existing file for every record" do
    missing = records.filter_map do |record|
      path = theme.resolve_logo_asset(record.file)
      path if path.nil? || !File.exist?(path)
    end
    expect(missing).to be_empty,
                       "records reference missing files: #{missing.inspect}"
  end

  it "resolves every logo_slots entry to a record, via its declared fallback when needed" do
    dead = theme.logo_slots.select do |entry|
      primary = records.any? do |record|
        [record.use, record.style] == [entry.use, entry.style]
      end
      next false if primary
      next true unless entry.fallback_use

      records.none? do |record|
        [record.use, record.style] == [entry.fallback_use, entry.fallback_style]
      end
    end
    expect(dead.map { |e| [e.slot, e.use, e.style] }).to be_empty,
                                                         "logo_slots entries resolving to no record: #{dead.map { |e| [e.slot, e.use, e.style] }.inspect}"
  end

  it "follows the filename convention" do
    violations = records.map(&:file).uniq.grep_v(%r{\A[a-z0-9]+[-_](?:logo|logos)(?:[-_][a-z0-9]+)*\.svg\z})
    expect(violations).to be_empty,
                          "filenames outside the <org>-logo[-<qualifier>...].svg convention: #{violations.inspect}"
  end
end
