# frozen_string_literal: true

require "lutaml/model"

module Metanorma
  class Diagnostic < Lutaml::Model::Serializable
    # Where in the source a diagnostic points: file, 1-based line and
    # column. Any of them may be unknown (nil).
    class SourceSpan < Lutaml::Model::Serializable
      attribute :file, :string
      attribute :line, :integer
      attribute :column, :integer

      json do
        map "file", to: :file, render_empty: true
        map "line", to: :line
        map "column", to: :column
      end
    end
  end
end
