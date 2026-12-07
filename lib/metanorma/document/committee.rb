# frozen_string_literal: true

module Metanorma
  module Document
    # Stage 2 of the committee reference (relaton/relaton#680, part 6).
    #
    # Stage 2 reads the presentation XML a modernised flavour parses into the
    # document model and emits the one committee shape: a contributor whose
    # role is the document function, whose organization carries the
    # organization's own name, abbreviation and identifiers, and whose
    # subdivision references a unit record (identifier scheme + notation +
    # optional date) resolved through the unit register.
    #
    # Stage 1 is untouched. A flavour that has not modernised keeps producing
    # its own shape in the presentation XML, and no existing document changes
    # meaning: the mapping lives here, not in the shared parser.
    module Committee
      autoload :Mappings, "metanorma/document/committee/mappings"
      autoload :Register, "metanorma/document/committee/register"
      autoload :Result, "metanorma/document/committee/report"
      autoload :Transformer, "metanorma/document/committee/transformer"
      autoload :Unresolved, "metanorma/document/committee/report"
    end
  end
end
