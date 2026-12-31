# frozen_string_literal: true

module Metanorma
  # The SCSS build leg (and the legacy HTML/CSS assets it compiled) has
  # been removed; Rakefiles require this file and call GemTasks.install,
  # which is a no-op.
  module GemTasks
    module_function

    def install; end
  end
end
