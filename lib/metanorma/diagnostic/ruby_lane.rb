# frozen_string_literal: true

require "lutaml/model"

module Metanorma
  class Diagnostic < Lutaml::Model::Serializable
    # Workaround: lutaml 0.12.36 native fast path writes nested integers as
    # strings. Models of native_kv_min_nodes (16) or more nodes are emitted
    # by Lutaml::Native.emit_model, which writes :integer attributes of a
    # repeated nested model as JSON strings ("startLine": "42"), so SARIF
    # fails its schema and LSP positions are not numbers. The SARIF and LSP
    # serializers run on lutaml's pure-Ruby lane for the length of the call
    # only; the previous setting is restored afterwards.
    # Upstream issue to file: lutaml/lutaml-model (no issue link yet).
    # Remove when lutaml ships a fix.
    module RubyLane
      def self.call
        config = Lutaml::Model::Config
        previous = config.native_kv_lane
        config.native_kv_lane = :ruby
        yield
      ensure
        config.native_kv_lane = previous if previous
      end
    end
    private_constant :RubyLane
  end
end
