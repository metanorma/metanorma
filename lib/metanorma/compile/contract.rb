# frozen_string_literal: true

require "lutaml/model"
require_relative "contract/options"
require_relative "contract/validation"
require_relative "contract/timing"
require_relative "contract/metadata"
require_relative "contract/artifact"
require_relative "contract/result"
require_relative "contract/capture_log"
require_relative "contract/runner"

module Metanorma
  class Compile
    # A typed contract describing one document compilation requirement,
    # and the entry point of the result-object compile API:
    #
    #   contract = Metanorma::Compile::Contract.new(
    #     document: "doc.adoc",
    #     flavor: :generic,
    #     outputs: [:xml, :html],
    #     options: { agree_to_terms: true, install_fonts: false },
    #   )
    #   result = contract.compile
    #   result.ok?
    #   result.artifact(:xml).content
    #
    # A contract has no filesystem side effects on the caller's source
    # directory or working directory: any file-based compile leg runs in
    # a private temporary root that is removed before the Result returns,
    # and every requested artifact is returned in memory as a typed
    # {Artifact} carrying its bytes, size, digest and (for XML) its
    # parsed document model. Diagnostics and errors are returned in the
    # {Result} rather than written or aborting the process.
    #
    # Attributes:
    # * +document+: path to the source file (.adoc or .xml);
    # * +source+: inline source text (mutually exclusive with +document+);
    # * +filename+: logical source file name for inline +source+
    #   (default +document.adoc+; its extension selects the input format);
    # * +base_dir+: base directory for relative includes and assets
    #   (defaults to the document's directory, or the staged source
    #   directory for inline source);
    # * +flavor+: the standard type (e.g. +generic+, +iso+);
    # * +frontend+: the source front end (default +model+);
    # * +outputs+: requested output formats (default +["xml"]+);
    # * +options+: typed {Options};
    # * +validation+: typed {Validation} (enabled by default);
    # * +profile+: enable the compile phase profiler (default false; the
    #   Result always carries the phase timings).
    class Contract < ::Lutaml::Model::Serializable
      DEFAULT_FRONTEND = "model"
      DEFAULT_OUTPUTS = ["xml"].freeze

      attribute :document, :string
      attribute :source, :string
      attribute :filename, :string
      attribute :base_dir, :string
      attribute :flavor, :string
      attribute :frontend, :string,
                default: -> { DEFAULT_FRONTEND.dup }
      attribute :outputs, :string, collection: true,
                                   default: -> { DEFAULT_OUTPUTS.dup }
      attribute :options, Options, default: -> { Options.new }
      attribute :validation, Validation, default: -> { Validation.new }
      attribute :profile, :boolean, default: -> { false }

      key_value do
        map "document", to: :document
        map "source", to: :source
        map "filename", to: :filename
        map "base_dir", to: :base_dir
        map "flavor", to: :flavor
        map "frontend", to: :frontend
        map "outputs", to: :outputs, render_empty: true
        map "options", to: :options
        map "validation", to: :validation
        map "profile", to: :profile
      end

      # Compile this contract in a private temporary root and return its
      # typed {Result}. Never raises for a compile or validation failure;
      # the Result carries the diagnostics, errors, and any artifacts that
      # were produced.
      def compile
        Runner.new(self).call
      end

      alias call compile

      # Build a contract from keyword attributes and compile it.
      def self.compile(**attributes)
        new(**attributes).compile
      end
    end

    # Compile a Contract (or contract attributes) and return its typed
    # Result. The historical instance method +Compile.new.compile(path,
    # options)+ is unchanged for existing callers.
    def self.compile(contract = nil, **attributes)
      contract ||= Contract.new(**attributes)
      contract.is_a?(Contract) or
        raise ArgumentError,
              "expected a Metanorma::Compile::Contract, got #{contract.class}"
      contract.compile
    end
  end
end
