# frozen_string_literal: true

module Metanorma
  module Document
    module Reference
      module Validators
        autoload :Svg, "#{__dir__}/validators/svg"
        autoload :Structured, "#{__dir__}/validators/structured"
      end
    end
  end
end
