require_relative "class_utils"

module Metanorma
  module Presentation
  class Common
    include SourceHighlightBackend

    extend ::Metanorma::Presentation::ClassUtils
  end
end
end
