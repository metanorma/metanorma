# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name          = "metanorma-standoc"
  spec.version       = "3.6.0"
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "Compatibility shim: the metanorma-standoc body lives in the consolidated metanorma gem"
  spec.description   = "metanorma-standoc, isodoc, metanorma-core, metanorma-utils and metanorma "     "consolidated into one gem. This shim keeps existing metanorma-standoc pins resolving by "     "depending on the consolidated metanorma gem, which carries the body."
  spec.homepage      = "https://github.com/metanorma/metanorma"
  spec.license       = "BSD-2-Clause"

  spec.required_ruby_version = Gem::Requirement.new(">= 3.3.0")
  spec.files = []
  spec.add_dependency "metanorma", "~> 3.0.1"
  spec.metadata["rubygems_mfa_required"] = "true"
end
