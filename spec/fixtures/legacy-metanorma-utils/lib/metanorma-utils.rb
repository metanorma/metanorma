# frozen_string_literal: true

# Mirrors the entry point of the archived metanorma-utils 2.0.18 gem: a
# top-level metanorma-utils.rb that loads the legacy utils/* files by
# relative path, reopening Metanorma::Utils when the consolidated metanorma
# gem is already loaded.
require_relative "utils/log"
require_relative "utils/random_uuid"
require_relative "utils/stable_uuid"
require_relative "utils/anchor"
