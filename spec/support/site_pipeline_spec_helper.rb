# frozen_string_literal: true

# Minimal helper for the collection site pipeline specs. It loads the
# collection and SiteModel models directly, avoiding the full flavor
# matrix that spec_helper loads (and its known gem floor conflict).
require "lutaml/model"
require "json"
require "yaml"
require_relative "../../lib/metanorma/document/collection"
require_relative "../../lib/metanorma/document/site_bundle"
require_relative "../../lib/metanorma/document/site_model"
require_relative "collection_spec_helper"
