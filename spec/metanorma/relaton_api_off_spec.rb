require "spec_helper"

# Relaton::Db asks api.relaton.org before the flavor's own `get`, which
# bypasses the mocked `Bibliography.get` in the reference specs. spec_helper
# sets RELATON_USE_API=0 before relaton loads to keep them offline.
RSpec.describe Relaton::Db::Configuration do # rubocop:disable RSpec/SpecFilePathFormat
  it "has the API tier switched off for the spec run" do
    expect(Relaton::Db.configuration.use_api).to be false
  end

  it "reads RELATON_USE_API=0 as off" do
    original = ENV.fetch("RELATON_USE_API", nil)
    ENV["RELATON_USE_API"] = "0"
    expect(described_class.new.use_api).to be false
  ensure
    ENV["RELATON_USE_API"] = original
  end
end
