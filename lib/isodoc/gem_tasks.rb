# frozen_string_literal: true

module IsoDoc
  # The SCSS build leg (and the legacy HTML/CSS assets it compiled) has
  # been removed. Flavor Rakefiles still require this file and call
  # GemTasks.install; it is a no-op until those Rakefiles are updated.
  module GemTasks
    module_function

    def install; end
  end
end
