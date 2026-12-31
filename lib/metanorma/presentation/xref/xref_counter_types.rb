require_relative "xref_counter"

module Metanorma
  module Presentation
  class Xref
    def clause_counter(num = 0, opts = {})
      opts[:numerals] ||= :arabic
      ::Metanorma::Presentation::XrefGen::Counter.new(num, opts)
    end

    def list_counter(num = 0, opts = {})
      ::Metanorma::Presentation::XrefGen::Counter.new(num, opts)
    end
  end
end
end
