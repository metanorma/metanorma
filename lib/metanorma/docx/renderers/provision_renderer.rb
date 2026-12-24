# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Renders a requirement, recommendation or permission: its label,
      # then <fmt-provision>, which holds the formatted form of the
      # semantic children. A block without <fmt-provision> is walked.
      class ProvisionRenderer
        include Base

        def render(provision, doc)
          render_label(provision, doc)
          body = provision.fmt_provision
          return @walker.walk(provision, doc) unless body

          @walker.walk(body, doc)
        end

        private

        def render_label(provision, doc)
          return unless provision.fmt_name

          para = build_paragraph(:provision_title)
          @inline_renderer.render(provision.fmt_name, para)
          doc << para
        end
      end
    end
  end
end
