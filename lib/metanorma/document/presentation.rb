# frozen_string_literal: true

module Metanorma
  module Document
    # Rules that write presentation data onto a parsed Metanorma document.
    module Presentation
      autoload :LabelData, "metanorma/document/presentation/label_data"
      autoload :LabelSource, "metanorma/document/presentation/label_source"
      autoload :Walk, "metanorma/document/presentation/walk"
    end
  end
end
