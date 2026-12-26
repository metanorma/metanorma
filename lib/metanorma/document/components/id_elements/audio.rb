# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module IdElements
        # Container for audio content.
        class Audio < Media
          attribute :altsource, AltSource, collection: true

          xml do
            element "audio"
            map_element "alt-source", to: :altsource
            map_attribute "filename", to: :filename
            map_attribute "title", to: :title
            map_attribute "longdesc", to: :longdesc
            map_attribute "alt", to: :alt, render_empty: true
          end
        end
      end
    end
  end
end
