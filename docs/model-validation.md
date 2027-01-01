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
    code: standoc.style.figure-title
    message: Figure should have title
    severity: warning
```

`id` identifies the declaration. `context` lists exact model classes.
The optional `except_under` list excludes descendants of those model
classes. `when_present` and `required` name mapped attributes. A nil
value or an empty collection counts as absent.

The XML reader accepts unqualified input before schema validation or XML
in the flavor root's namespace. It skips embedded vocabularies such as SVG
and XHTML when matching rule contexts and child fields.
It follows the flavor's Lutaml mappings and builds models only for rule
contexts and excluded ancestors. For a child presence check,
it populates the mapped field with one typed child if present. This keeps
table rows and embedded image data out of title checks. Rules that need
scalar element content use normal Lutaml parsing for that context.

Content validation runs before schema validation, so some blocks can
appear where their parent model has no mapping for them. At a gap the
reader continues through the source and resumes at the next declared
context or excluded ancestor. Each model retains the nearest ancestor
needed by the rules. This lets the same rule check a figure inside a
flavor wrapper or a clause. If several classes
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

## Flavor Schematron file

A flavor's validator can name a Schematron file, relative to the directory of the file that defines the method:

```ruby
def schematron_file
  "flavor.sch"
end
```

Failed assertions and successful reports are logged as `STANDOC_80` warnings.
The rules read the XML before the Metanorma namespace is added, so contexts and tests name elements without a prefix.
A file that is missing or does not compile stops the build.

The Leptris Schematron engine has limits:

- `<value-of>` and `<name/>` in a message give no text.
- A `role` attribute does not change the severity.
- An XPath expression it cannot read raises no error, and the rule reports nothing.
- A rule whose context is an attribute gives findings with no element or line.
