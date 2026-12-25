# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Walk terms like any clause. Identical introductions can lead
      # different lists, so each occurrence belongs in the document.
      class TermsSectionRenderer < ClauseRenderer
      end
    end
  end
end
