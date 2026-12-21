# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        # The label a LADL labelling processor (metanorma-ladl) computed for
        # a labelled presentation element: its local and global label text,
        # the formatted sequence value, the text direction of each label, and
        # the id of the labeller that produced it.
        #
        # Presentation metadata only: it never carries semantic content and
        # has no dependency on the processor that writes it. Persisted as an
        # empty `<fmt-ladl-label-data/>` element whose fields are attributes.
        class FmtLadlLabelData < Lutaml::Model::Serializable
          include RenderedDisplay

          attribute :local, :string
          attribute :global, :string
          attribute :value, :string
          attribute :direction, :string
          attribute :global_direction, :string
          attribute :labeller, :string

          xml do
            element "fmt-ladl-label-data"
            map_attribute "local", to: :local
            map_attribute "global", to: :global
            map_attribute "value", to: :value
            map_attribute "direction", to: :direction
            map_attribute "global-direction", to: :global_direction
            map_attribute "labeller", to: :labeller
          end
        end
      end
    end
  end
end
