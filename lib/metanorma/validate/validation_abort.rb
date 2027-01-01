# frozen_string_literal: true

module Metanorma
  # Raised by the converter in place of aborting the process when a
  # library caller runs validation that stops the build (a compile created
  # with on_error: :return needs to return diagnostics in a result object).
  # The diagnostics themselves are already recorded in the compile log;
  # this exception only unwinds the semantic stage.
  class ValidationAbort < StandardError
  end
end
