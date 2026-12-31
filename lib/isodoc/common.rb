require_relative "class_utils"

module IsoDoc
  class Common
    include SourceHighlightBackend

    extend ::IsoDoc::ClassUtils
  end
end
