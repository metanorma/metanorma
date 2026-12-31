require_relative "../presentation"
require "fileutils"

module Metanorma
  module Generic
    module BaseConvert
      def info(isoxml, out)
        @meta.ext isoxml, out
        super
      end
    end
  end
end
