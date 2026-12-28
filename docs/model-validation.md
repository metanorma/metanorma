# Declarative flavor validation

Standoc's Schematron layer reads [YAML rules](../lib/metanorma/validate/rules.yaml)
through Lutaml models and interprets them at runtime. YAML uses the same
loader as validation suppression. Runtime interpretation keeps one source
of truth for the rules and requires no generated Schematron files.

The validator loads semantic XML with
`Metanorma::Standoc::Document::Root.from_xml` and walks the typed model.
Stage 1 covers image figure and table titles. The rule below applies to
image figures and requires the model's caption child.

```yaml
rules:
  - id: figure-title
    context:
      - Metanorma::Document::Components::AncillaryBlocks::FigureBlock
    when_present: image
    required: name
    code: STANDOC_48
    message: Figure should have title
    severity: warning
```

`id` identifies the declaration. `context` lists exact model classes.
The optional `except_under` list excludes descendants of those model
classes. `when_present` and `required` name mapped attributes. A nil
value or an empty collection counts as absent. Add missing mappings to
the document model so the same rules can run on an in-memory document.

Flavors can extend `schematron_rules` with
`super + Schematron::RuleSet.from_yaml(yaml).interpreted_rules`.
Each rule extends `Lutaml::Model::Validation::Rule`. The interpreter
returns issues with the declared severity and the model node's ID.
Standoc uses that ID to recover the original log context and line.
`@log.add` uses the registered `code` and passes `message` as the
template parameter. The code's registered severity governs the validation
diagnostic, so use the matching severity in YAML. Existing suppression,
severity overrides and the error gate apply to the resulting diagnostic.
