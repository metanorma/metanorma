require "yaml"
require "relaton/render"
require_relative "../../metanorma/utils"

module Relaton
  module Render
    module IsoDoc
      class General < ::Relaton::Render::General
        STYLE_PATH = File.join(__dir__, "styles/isodoc.yml")

        def initialize(options = {})
          options = options.dup
          if options[:style].nil? &&
              (style = style_config_path(options[:config]))
            options[:style] = style
            # consumed as a CitationStyle instance: not a retired 1.x
            # liquid config, so do not emit the retired-config warning
            options.delete(:config)
          end
          options[:style] ||= STYLE_PATH
          super(options)
        end

        private

        # A taste can hand its citation style through `:relaton-render-config:`
        # (the path metanorma-taste already passes): a v2 CitationStyle
        # instance (relaton-render 3.x) is taken as the style outright; a
        # retired 1.x liquid config is left to the parent class, which
        # ignores it with a warning.
        def style_config_path(config)
          return unless config.is_a?(String) && File.file?(config)

          yaml = YAML.safe_load(File.read(config), permitted_classes: [])
          return unless yaml.is_a?(Hash) &&
            %w(name extends templates perType).any? { |k| yaml.key?(k) }

          config
        rescue StandardError
          nil
        end
      end
    end
  end
end
