# frozen_string_literal: true

# metanorma-utils' own spec constants and helper, carried over from its
# spec/spec_helper.rb. They cannot live in the root spec/spec_helper.rb: the
# root helper's HTML_HDR is the standoc document header, and a bare constant
# reference inside an example group resolves to the top-level one before any
# included module (so an unscoped HTML_HDR silently compares against the
# wrong header). The method is mixed into the utils example groups; the
# constants are qualified at the use site.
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

  HTML_HDR = <<~HTML
    <meta charset="UTF-8"/>
    <style> pre { white-space: pre-wrap; }
    thead th { font-weight: bold; background-color: aqua; }
    .severity0 { font-weight: bold; background-color: lightpink }
    .severity1 { font-weight: bold; }
    .severity2 { }
    .severity3 { font-style: italic; color: grey; }
    </style>
  HTML

  TBL_HDR = <<~HTML
    <thead><th width="5%">Line</th><th width="20%">ID</th><th width="10%">Error</th>
    <th width="20%">Message</th><th width="40%">Context</th><th width="5%">Severity</th></thead>
  HTML

  def break_up_test(str)
    HTMLEntities.new.encode(Metanorma::Utils
        .break_up_long_str(str), :hexadecimal)
  end
end

# Separator-agnostic: the file_path metadata carries OS-native separators.
RSpec.configure do |config|
  config.include UtilsSpecHelpers,
                 file_path: %r{spec[/\\]metanorma[/\\]utils[/\\]}
end
