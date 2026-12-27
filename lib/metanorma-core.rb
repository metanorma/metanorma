# frozen_string_literal: true

# The consolidated metanorma gem replaces the former metanorma-core gem.
# Downstream gems (metanorma-taste among them) still require
# "metanorma-core"; keep that entry point resolving to the core namespace.
require_relative "metanorma/core"
