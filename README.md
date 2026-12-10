# Even Better Ruby

Deterministic code review rules for Ruby and Rails app code, as RuboCop cops, with a CLI that runs in any
project, including ones without `rubocop` in their Gemfile. Specs are left to
[even_better_specs](https://github.com/evenbetterspecs/even_better_specs).

Every rule comes from a review comment written again and again on real pull requests.

## Usage

Install the gem globally (do **not** add it to the Gemfile) and run it from the project root:

```sh
gem install even_better_ruby
even_better_ruby                  # lines changed since HEAD, plus untracked files
even_better_ruby --diff=develop   # lines changed since develop (a whole branch)
even_better_ruby --all            # whole files, legacy included
even_better_ruby --all -a app/x.rb  # autocorrect (only with --all)
```

Diff mode is the default: you are judged on what you wrote, not on the file's legacy. An offense is
reported when it starts on a changed line. Offenses that cover a whole method or class (`Metrics/*`,
`GrowingLargeFile`) are reported when any changed line falls inside them. Autocorrect would rewrite
lines outside the diff, so it only runs with `--all`. The CLI runs with its own config, so the project's
`.rubocop.yml` is ignored; run it from the project root so RuboCop reads the project's `.ruby-version`.

Info offenses are judgement calls: they are reported but do not fail the run.

## Rules

| Rule | Cop | Fails the run |
|---|---|---|
| Ask the object, don't compare its state or name to a literal (`quote.state == "linked"` → `quote.linked?`, `platform.name == "Shopify"` → `platform.shopify?`, `platform_id == Platform.shopify.id` → `platform.shopify?`, `label_state.in?(GENERATED_LABEL_STATES)` → `label_generated?`) | `EvenBetterRuby/PredicateOverLiteralComparison` | yes |
| Change another object's state through a method named after why (`row.update!(state: "refund_pending")` → `row.refund_pending!`) | `EvenBetterRuby/StateWriteOutsideModel` | yes |
| A list of states validated by inclusion is an `enum` | `EvenBetterRuby/EnumForStates` | yes |
| Controllers have only the 7 RESTful actions; routes point only at them | `EvenBetterRuby/RestfulActions` | yes |
| Every route has a name (`as:` on a route with a `:id`-style segment), so code uses its helper | `EvenBetterRuby/NamedRoute` | yes |
| Controller names are nouns (`SyncProductVariantsController` → `ProductVariantSyncsController`) | `EvenBetterRuby/ControllerNounName` | info |
| Don't dig into another object's serialized data (`shipment.shopify_order_data&.dig("shopify_order_id")` → `shipment.shopify_order_id`) | `EvenBetterRuby/ReachIntoData` | info |
| Name values after what they hold, not `row`/`data`/`record`/`obj` | `EvenBetterRuby/GenericName` | info |
| A query with a fixed value (state, flag, magic id, natural key, constant) or an SQL fragment is a named scope on the model; lookups by input stay. Personal data literals are flagged. Long query chains are info | `EvenBetterRuby/QueryOutsideModel` | yes (chains: info) |
| Short methods | `Metrics/MethodLength` (`Max: 10`) | info |
| Simple methods | `Metrics/CyclomaticComplexity` (`Max: 7`), `Metrics/AbcSize` (`Max: 20`), `Metrics/PerceivedComplexity` (`Max: 8`) | info |
| Don't grow a large class: put new behaviour in a new class | `EvenBetterRuby/GrowingLargeFile` (`Max: 200`) | info |
| At most 3 positional parameters; a job takes at most 4 arguments (pass the record's id) | `EvenBetterRuby/LongParameterList` | yes |
| The same domain string added in several files is a constant or enum (diff mode only) | `EvenBetterRuby/DuplicateDomainLiteral` | info |
| A new file under `app/` or `lib/` comes with its spec (diff mode only) | `EvenBetterRuby/MissingSpec` | yes |

Thresholds were calibrated on a large Rails app (25k methods); see `config/size.yml`.

The real cases behind `QueryOutsideModel` are in `docs/query_outside_model.md`.

## Development

```sh
bundle install
bundle exec rspec
```
