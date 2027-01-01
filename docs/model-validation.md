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

A rule with `allowed_values` also checks the text of its `required`
field. This rule reports a document status stage outside the list, and
leaves the status of related documents alone.

```yaml
rules:
  - id: status-stage
    context:
      - Metanorma::Document::Relaton::DocumentStatus
    except_under:
      - Metanorma::Document::Relaton::DocumentRelation
    required: stage
    allowed_values: [draft, published]
    code: STANDOC_48
    message: "%s is not a recognised status"
    severity: warning
```

`%s` in the message is replaced by the value found, and the message
must contain it. Values are compared exactly, with case, after removing
surrounding whitespace. Every value of a collection is checked, and one
finding names all the unlisted ones.

A rule with a list parses its whole context element with the model's own
XML parser, after removing comments and processing instructions, so it sees the values the model holds.
Inline markup inside a value follows the model: for an element with its own
model class only the element's own text counts. Other rules on the same
element are not affected.

The `required` field must hold text: a string, or an element whose content
is a string. Booleans, dates, numbers and elements without text content
are refused, because the model would not hold the value as written. So is
the context's own text content, which comes in fragments.

A missing field is always reported, with an empty value, whatever the list
holds. Presence means the same as in other rules: for a plain string field
an empty value is absent, while an empty element with its own model class
is present. To skip an absent field, add `when_present` naming the same
field. The rule only runs where its context element exists, so a document
with no `status` element is not reported.

The rules fail to load for an empty list, a list entry that is not a
string, a message without `%s`, or a missing or non-text `required` field.
Quote entries that YAML reads as something else, such as `'no'` or `'007'`.
A single string counts as a list of one, and an `allowed_values` key with
nothing after it counts as no list at all.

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
