require_relative "../../isodoc"
require "fileutils"

module IsoDoc
  module Generic
    module BaseConvert
      def info(isoxml, out)
        @meta.ext isoxml, out
        super
      end
    end
  end
end
