# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # The framework-neutral content enhancement script shared by the SPA
      # runtime and the pre-rendered multipage site. It adds source-code copy
      # buttons, STEM source-format dropdowns, image lightbox, sortable-table
      # behavior, theme controls and page actions to rendered entry content.
      module ContentEnhancements
        SCRIPT_PATH = File.expand_path("site_content.js", __dir__)
        Ractor.make_shareable(SCRIPT_PATH)

        module_function

        def script
          File.read(SCRIPT_PATH)
        end
      end
    end
  end
end
