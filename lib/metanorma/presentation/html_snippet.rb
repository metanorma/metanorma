require_relative "html_snippet/blocks"
require_relative "html_snippet/reqt"
require_relative "html_snippet/form"
require_relative "html_snippet/inline"
require_relative "html_snippet/footnotes"
require_relative "html_snippet/lists"
require_relative "html_snippet/references"
require_relative "html_snippet/section"
require_relative "html_snippet/table"
require_relative "html_snippet/terms"
require_relative "html_snippet/parse"

module Metanorma
  module Presentation
  # HTML fragment rendering inherited by Metanorma::Presentation::Convert. Its live callers
  # are collection prefatory/final content snippets
  # (Metanorma::Collection::Util::MetadataConverter#parse) and flavor
  # metadata helpers that render title markup through #parse (e.g. ITU).
  # The legacy HTML document shell (make_body/define_head) that used to sit
  # alongside these parsers was removed with the legacy HTML converter.
  module HtmlSnippet
    include Blocks
    include Form
    include Inline
    include Footnotes
    include Lists
    include References
    include Section
    include Table
    include Terms
    include Parse
  end
end
end
