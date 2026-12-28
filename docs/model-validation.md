# Declarative flavor validation

Standoc's Schematron layer reads [YAML rules](../lib/metanorma/validate/rules.yaml)
through Lutaml models and interprets them at runtime. YAML uses the same
loader as validation suppression. Runtime interpretation keeps one source
of truth for the rules and requires no generated Schematron files.

The validator loads semantic XML with the root model registered for the
document's `flavor`. If that lookup yields no model, it tries the converter
backend, then the validator's flavor, and finally the Standoc root.
This selects the right model even when several flavors share the
`metanorma` tag. Rules inspect typed model objects and their mapped
attributes. Stage 1 covers image figure and table titles. The rule below
applies to image figures and requires the model's caption child.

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
value or an empty collection counts as absent.

Content validation runs before schema validation, so some blocks can
appear where their parent model has no mapping for them. The reader
pairs mapped children with their source elements in order. At a gap it
continues through the source and loads the next recognized fragment
using the XML root mapping of a declared context or excluded ancestor.
The fragment retains its nearest typed parent. This lets the same rule
check a figure inside a flavor wrapper or a clause. If several classes
share an element name, the parent mapping takes precedence, followed by
the first declared class. For an existing model, `schematron_diagnostics`
checks the objects already present in that model.

Flavors can extend `schematron_rules` with
`super + Schematron::RuleSet.from_yaml(yaml).interpreted_rules`.
Each rule extends `Lutaml::Model::Validation::Rule`. The interpreter
returns issues with the declared severity and the model node's ID.
Standoc logs against the paired source element so missing or repeated
IDs preserve the original context and line.
`@log.add` uses the registered `code` and passes `message` as the
template parameter. The code's registered severity governs the validation
diagnostic, so use the matching severity in YAML. Existing suppression,
severity overrides and the error gate apply to the resulting diagnostic.
