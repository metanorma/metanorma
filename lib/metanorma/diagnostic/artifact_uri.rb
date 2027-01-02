# frozen_string_literal: true

require "erb"
require "lutaml/model"

module Metanorma
  class Diagnostic < Lutaml::Model::Serializable
    # A source path as the URI reference SARIF and LSP ask for: forward
    # slashes, percent-encoded segments, and the file scheme for an
    # absolute path. A value that is already a URI is kept; nil or empty
    # gives nil.
    module ArtifactUri
      SCHEME = /\A[a-z][a-z0-9+.-]+:/i
      DRIVE = /\A[a-z]:\z/i

      def self.for(path)
        path.nil? || path.empty? and return nil
        SCHEME.match?(path) and return path

        segments = path.tr("\\", "/").split("/", -1)
        encoded = segments.map { |s| encode(s) }.join("/")
        DRIVE.match?(segments.first) and return "file:///#{encoded}"
        absolute(encoded)
      end

      def self.absolute(encoded)
        encoded.start_with?("/") ? "file://#{encoded}" : encoded
      end

      def self.encode(segment)
        DRIVE.match?(segment) ? segment : ERB::Util.url_encode(segment)
      end
      private_class_method :absolute, :encode
    end
  end
end
