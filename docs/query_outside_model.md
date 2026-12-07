# QueryOutsideModel: the cases behind the rule

Implemented. Decisions: rake tasks are checked, and every A7 case below fails the run (not info).

Question: which `where` / `where.not` / `find_by` calls outside a model should become a scope?

Short answer: the condition, not the call, decides. **A query that looks records up by values from
input is fine where it is. A query that encodes a business rule, meaning a fixed value, an SQL
fragment or a long chain, belongs on the model as a named scope.**

A large Rails app today, outside `app/models`, `app/queries` and `app/finders` (2,143 calls):

| Kind | Calls | Verdict |
|---|---|---|
| Every value comes from input (ids, params, variables) | 1,596 | accepted |
| A fixed value on a state/flag column (literal, `nil`, boolean, constant list, constant range) | 325 | flagged |
| An SQL string | 198 | flagged, except plain comparisons with input (see A4) |
| 3+ `where`/`joins`/`merge` in one chain | 24 | flagged as info |

## Flagged (with my suggested fix)

| # | Code (real, file:line) | Why it's a rule, not a lookup | Suggestion |
|---|---|---|---|
| F1 | `Report.where(state: "fetching")` | "fetching" is a lifecycle state | `Report.fetching` (free with `enum :state`) |
| F2 | `@company.stores.where(is_active: false).any?` | a flag with a meaning | `@company.stores.inactive.any?` |
| F3 | `Store.unscope(:order).shopify.where(is_active: false)` | same rule repeated | `Store.shopify.inactive` |
| F4 | `DefaultPlan.where(display: true)` | same rule in two controllers | `DefaultPlan.displayed` |
| F5 | `shipments.where(is_insured: true).count` | duplicated | `shipments.insured.count` |
| F6 | `Company.where(...).where.not(hubspot_company_id: nil)` | `IS NOT NULL` means "synced to HubSpot" | `Company.synced_to_hubspot` |
| F7 | `.where(fraud_state: ELIGIBLE_FRAUD_STATES)` | the constant names a set, and the set is a rule | `Company.fraud_eligible` |
| F8 | `.where(created_at: LAUNCH_FLOOR..)` | a domain cutoff | `Policy.since_cart_launch` |
| F9 | `Report.find_by(state: ["pending", "fetching"], bulk_operation_id:)` | mixes input with a rule | `Report.in_progress.find_by(bulk_operation_id:)`; only the literal half moves |
| F10 | `store.shipments.active...where(store_state: "waiting_for_batch")` | state | `.waiting_for_batch` |
| F11 | `@reports.where(job_type: %w[product_upload bulk_product_upload])` | a category made of several values | `Report.product_uploads` |
| F12 | `Shipment.unscoped.not_cancelled.where(id: ids, label_state: Shipment::CANCELLABLE_LABEL_STATES).where.not(shipment_state: %w[cancelling cancelled])` | two rules inline | `Shipment.cancellable.where(id: ids)` |
| F13 | `.where("buyer_insurance_fulfillments.metadata->>'units_taken_at' IS NULL")` | jsonb path, which only the model should know | `BuyerInsuranceFulfillment.units_not_taken` |
| F14 | `.where("jsonb_exists_any(stores.webhook_settings -> 'subscribed_events', array[:topics])", topics:)` | jsonb plus a Postgres function | `Store.subscribed_to_any(topics)` |
| F15 | `.where("handover_options.category = 'pickup'")` | a fixed value written as SQL | `.merge(HandoverOption.pickup)` |
| F16 | `.where("company_balances.available_credit_balance < 0")` | "in debt" is a business rule | `Company.joins(:company_balance).merge(CompanyBalance.negative)` |
| F17 | `@reports.where("failure > ?", 0)` | a fixed value, even though it's bound | `Report.with_failures` |
| F18 | `company.stores.where("infos->>'shopify_bfs' = ?", "true")` | jsonb plus a literal. | `company.stores.shopify_bfs` |
| F19 | `Policy.joins(:shipment).where(created_at: LAUNCH_FLOOR..).where.not(provider_policy_id: nil).where(shipments: {...}).where("...quote_id' IS NOT NULL").where.not(...exists)` | 6-step chain | `Policy.cart_settleable` built from 3–4 small scopes |
| F20 | `Store.shopify.active.joins(:company).merge(Company.active).where(username: current_shop_domain).exists?` | 3-step chain in a controller, borderline | `Store.shopify.active.of_active_company.exists?(username: current_shop_domain)`. Info only, since you may well accept it |

## Accepted (not flagged)

| # | Code (real) | Why it stays |
|---|---|---|
| A1 | `User.find_by(id: user_id)`, `Shipment.find_by!(external_shipment_id: params[:external_shipment_id])` | lookup by input. A scope like `by_external_id(x)` adds nothing |
| A2 | `Shipment.where(id: ids)`, `ShipmentCost.where(shipment_id: ids).delete_all` | input ids |
| A3 | `@stores.where(company_id: params[:company_id]) if params[:company_id].present?` | a filter built from params |
| A4 | `@shipments.where("shipments.updated_at >= ?", parse_params_date(:updated_at_from))` | the only value is input. Better as `where(updated_at: from..)`, but that's `Rails/WhereRange`'s job, not this cop's |
| A5 | `@company.products.where(store_id: @store&.id, identifier: identifiers)` | input values through an association |
| A6 | `shipments.where(created_at: month_start...month_start.next_month)` | computed range |
| A7 | `Platform.find_by(name: "Sellbrite")`, `couriers.where(admin_name: "CanadaPost_DomesticPriority_CA")`, `find_by(umbrella_name: "Hubbed")` | literal on an **identifier** column: it picks one known record rather than defining a set. (Platform already defines `Platform.<name>` readers, so A7 could be a separate info rule) |
| A8 | `@shipment.shipping_documents.find_or_initialize_by(category: "All", format: "PDF", page_size:)` | builds a record; it's not a filter |
| A9 | anything in `app/models`, `app/queries`, `app/finders` | queries already live there |
| A10 | `Company.where(external_company_id: PARTNER_COMPANY_IDS)` | constant list on an identifier column: an allowlist of records (same as A7) |

## Rule as I'd implement it

Applies outside `AllowedPaths` (default `app/models`, `app/queries`, `app/finders`, `db`). It flags
`where`, `where.not`, `find_by`, `find_by!`, `exists?(hash)` and `rewhere` when:

1. **Fixed value**: a hash value is a literal (string, symbol, number, `true`/`false`/`nil`), a
   constant, an array of those, or a range with a constant/literal end, **on a column not in
   `IdentifierColumns`** (default `id`, `*_id`, `*_ids`, `name`, `admin_name`, `umbrella_name`,
   `code`, `slug`, `token`, `email`, `username`, `alpha2`, `identifier`). `nil`/`true`/`false` are
   flagged even on identifier columns (F6). Message: "`where(state: "fetching")` encodes a rule:
   name it as a scope on the model (e.g. `Report.fetching`)."
2. **SQL string**: the first argument is a string, **unless** it is only `column op ?` with every
   bind non-literal (A4). Strings with `->`, `->>`, `@>`, `jsonb_`, `IS NULL`, `IS NOT NULL`, quoted
   literals or numeric literals are always flagged.
3. **Long chain** (info): `Max` (default 2) `where`/`joins`/`merge`/`or` in one chain. Message:
   "extract a scope or a query object".

Fixes 1 and 2 fail the run; 3 is info. In diff mode only changed lines report, so the 523 existing
hits don't matter.

Rake tasks are checked (decided): `lib/tasks` is not in `AllowedPaths`.

## A7 in detail: a fixed value on an identifier column (149 calls)

Grouped by column, these calls aren't one case but four, and each gets its own verdict:

| Case | Calls | Real examples | Proposal |
|---|---|---|---|
| **A7a. Magic integer id** | ~60 | `@company.shipments.find_by(last_status_message_id: 12)`; `status_records.where(status_message_id: [9, 107, 140, 142, 143, 12])`; `current_company.stores.active.where(platform_id: 1301)`; `StatusMessage.where.not(id: 198)`; `Shipments::Ebay.find_by(..., origin_country_id: 39)`; `Zipcode.where(country_id: 234)` | **Flag (fail).** Nobody reading `12` knows it means "in transit", so this is worse than F1: name it. `where(platform_id: 1301)` → `stores.sellbrite`; `status_message_id: [12, 18, 19, 23]` → `StatusRecord.in_transit`. (`find_or_initialize_by(automation_rule_id: 6)` in seeds/creators: same, but `find_or_*` could be exempt.) |
| **A7b. Natural key written in several places** | ~35 | `umbrella_name: "USPS"` 15 times and `"UPS"` 13 times across jobs, controllers and services (e.g. `CourierAccount.where(umbrella_name: "USPS", company_id: ..., id: ...)` in two workers); `Country.find_by(alpha2: "GB")` 3 times | **Flag.** The scope earns its place by being reused: `CourierAccount.usps`, `Country.gb`. (Cross-file repetition can't be detected per file, so the cop reports each one as info.) |
| **A7c. Natural key, one fixed record** | ~30 | `Platform.find_by(name: "Sellbrite")`; `ItemCategory.find_by(name: "Documents")`; `ItemCategory.find_by(slug: "accessory_no_battery")`; `Country.find_by!(name: "France")`; `couriers.where(admin_name: "UPS_Ground_US")` ×10 | **Flag.** Name the record. A named reader is nicer when the model already has the pattern: `Platform` defines `Platform.<name>` readers, so `Platform.find_by(name: "Sellbrite")` → `Platform.sellbrite`. |
| **A7d. Constant on an identifier column** | ~25 | `Company.where(external_company_id: PARTNER_COMPANY_IDS)`; `Country.where(alpha2: SUPPORTED_ALPHA2)`; `Platform.where(slug: Platform::PLATFORMS_ALLOW_REACTIVATE_WHILE_ACTIVE)`; `GoogleSheet.find_by(name: GOOGLE_SHEETS_FILE_NAME)` | **Flag.** A scope still beats a constant passed to `where` from outside. |
| **A7e. Personal data as a literal** | 1 | `User.find_by(email: "<an employee's address>")` | **Flag (fail)**, on `email`/`phone` columns: personal data doesn't belong in code. |

How the cop tells them apart:

- a literal `int` (or an array of them) on `id`/`*_id` → A7a;
- a `str`/`sym` on an identifier column → A7b/A7c (info);
- a constant → A7d (silent);
- a `str` on `email`/`phone*` → A7e.

On a large Rails app, A7a would add about 60 failing calls (fine in diff mode), A7b/c about 65 and A7d about 25, all failing (fine in diff mode).
