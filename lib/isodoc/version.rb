require_relative "../metanorma/version"

module IsoDoc
  # isodoc ships inside the consolidated metanorma gem: one gem, one
  # version. A literal here would be bumped by nothing and read by the
  # generator metadata as a version this gem never ships.
  VERSION = Metanorma::VERSION
end
