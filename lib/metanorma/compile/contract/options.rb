# frozen_string_literal: true

require "lutaml/model"

module Metanorma
  class Compile
    class Contract < ::Lutaml::Model::Serializable
      # Compile options a contract may request. Defaults are side-effect
      # free: no font download or installation and no licence consent
      # unless the caller explicitly opts in.
      class Options < ::Lutaml::Model::Serializable
        attribute :agree_to_terms, :boolean, default: -> { false }
        attribute :install_fonts, :boolean, default: -> { false }
        attribute :continue_without_fonts, :boolean, default: -> { true }
        attribute :unresolved_eref_markers, :boolean, default: -> { false }
        attribute :fonts, :string
        attribute :base_asset_path, :string
        attribute :filename_template, :string

        key_value do
          map "agree_to_terms", to: :agree_to_terms
          map "install_fonts", to: :install_fonts
          map "continue_without_fonts", to: :continue_without_fonts
          map "unresolved_eref_markers", to: :unresolved_eref_markers
          map "fonts", to: :fonts
          map "base_asset_path", to: :base_asset_path
          map "filename_template", to: :filename_template
        end
      end
    end
  end
end
