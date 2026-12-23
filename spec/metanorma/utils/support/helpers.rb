# frozen_string_literal: true

# metanorma-utils' own spec helpers, carried over from its
# spec/spec_helper.rb and mixed into the utils example groups.
require_relative "../../../../lib/utils/html_entities"
module UtilsSpecHelpers
  class Dummy
    attr_accessor :id, :docfile

    def initialize(id = nil)
      @id = id
    end

    def attr(elem)
      case elem
      when "docfile" then @docfile
      end
    end
  end

  def break_up_test(str)
    Metanorma::HtmlEntities.new.encode(Metanorma::Utils
        .break_up_long_str(str), :hexadecimal)
  end
end

# Separator-agnostic: the file_path metadata carries OS-native separators.
RSpec.configure do |config|
  config.include UtilsSpecHelpers,
                 file_path: %r{spec[/\\]metanorma[/\\]utils[/\\]}
end
