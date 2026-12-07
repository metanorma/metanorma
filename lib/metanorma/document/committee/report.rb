# frozen_string_literal: true

module Metanorma
  module Document
    module Committee
      # A reference the register could not resolve, exactly as the document
      # states it: the scheme and notation attempted, the subdivision's own
      # name and type, and the reason. A reported reference is never replaced
      # by an inferred identifier.
      Unresolved = Struct.new(:scheme, :notation, :name, :type, :reason,
                              keyword_init: true)

      # The result of one transform: every contributor of the document — the
      # committee contributors rewritten to the one shape, the others passed
      # through unchanged — and the references the register could not resolve.
      Result = Struct.new(:contributors, :unresolved, keyword_init: true)
    end
  end
end
