# frozen_string_literal: true

# The committed extract of relaton/org-units-data (snapshot of 2026-12-07)
# the committee specs resolve against: ISO/TC 1, ISO/TC 34/SC 4, IHO HSSC,
# and one CSA record whose status carries a validity, for the at-date test.
# The register's own query surface reads it; nothing is stubbed.
module CommitteeSpecHelpers
  REGISTER_PATH = File.expand_path("../fixtures/committee/register", __dir__)

  def committee_register
    Metanorma::Document::Committee::Register.new(REGISTER_PATH)
  end

  # A presentation-XML fixture under spec/fixtures/committee
  def presentation_fixture(*path)
    File.read(File.expand_path(File.join("../fixtures/committee", *path),
                               __dir__), encoding: "utf-8")
  end

  # The contributor of +result+ whose role is +type+ and whose subdivision
  # carries a unit reference
  def committee_contributor(result, type:)
    result.contributors.find do |contributor|
      Array(contributor.role).any? { |role| role.type == type } &&
        Array(contributor.organization&.subdivision).any?(&:unit_ref)
    end
  end
end

RSpec.configure { |config| config.include CommitteeSpecHelpers }
