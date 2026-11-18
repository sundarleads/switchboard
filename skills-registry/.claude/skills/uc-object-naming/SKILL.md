---
name: uc-object-naming
description: Enterprise naming standards for Unity Catalog objects in Databricks - catalogs, schemas, tables, views, columns, volumes, functions, and models. Use this skill whenever the user writes, reviews, standardizes, fixes, or audits object or column names, whenever they write CREATE TABLE / CREATE VIEW / ALTER / RENAME DDL, and whenever they ask what something should be called - even if they do not mention naming conventions explicitly.
---

# Unity Catalog object naming convention

These rules govern what Unity Catalog objects are **named**. They do not govern how SQL is formatted or how queries are written - for aliases, CTEs, indentation, and query structure see the `sql-script-style` skill.

Every rule below is checkable against `information_schema`, which means this skill is also the rule source for the automated catalog audit agent. Keep it that way: never add a rule here that cannot be verified from catalog metadata alone.

## Universal rules

1. lowercase `snake_case` only. No camelCase, no PascalCase, no spaces, no hyphens, no backtick-quoted identifiers.
2. ASCII letters, digits, and underscore only. Must not start with a digit.
3. No SQL reserved words as identifiers: `order`, `table`, `select`, `date`, `user`, `group`, `value`, `key`, `range`, `current`.
4. No abbreviations unless present in the approved list at the bottom of this file. Spell words out.
5. Maximum 60 characters. Prefer under 30.
6. Never encode data type, environment, owner, team, or date into an object name. Environment belongs in the catalog name only.
7. No double underscores, no trailing underscore, no numeric suffixes used as versioning (`_v2`, `_new`, `_final`, `_bkp`, `_old`, `_tmp`, `_test`, `_copy`).

## Catalogs

Pattern: `<domain>_<env>`

`env` is exactly one of `dev`, `tst`, `prd`.

Examples: `hdb_dev`, `hdb_prd`, `finance_tst`

A catalog with no environment suffix is a violation. Suggest `<name>_dev` unless context indicates otherwise.

## Schemas

Pattern: `<subject_area>_<layer>`

`layer` is exactly one of `raw`, `bronze`, `silver`, `gold`, `serving`, `ops`.

The medallion layer belongs in the **schema** name and nowhere else.

Examples: `inspection_silver`, `contractor_gold`, `permit_bronze`, `platform_ops`

If a schema name has no layer suffix, that is a violation. Suggest `<name>_serving`.

`default` and `information_schema` are system schemas and are exempt.

## Tables

Table names are **plural** nouns, optionally carrying a semantic prefix:

| Prefix | Meaning |
|---|---|
| `dim_` | conformed dimension |
| `fct_` | fact or event table |
| `agg_` | pre-aggregated rollup |
| `stg_` | staging, transient, safe to drop |
| `ref_` | static reference or lookup data |
| `log_` | append-only operational log |
| `map_` | many-to-many bridge or mapping table |

Do **not** encode the medallion layer in the table name - that duplicates the schema and is a violation.

Correct: `inspection_silver.inspections`, `contractor_gold.dim_contractors`
Violation: `ai_usecase_schema.silver_inspections` (schema missing layer; table encodes layer)

Do not prefix every table with `tbl_`. That conveys no information beyond what `information_schema.tables` already records.

## Views

| Prefix | Object |
|---|---|
| `v_` | view |
| `mv_` | materialized view |

The subject follows the prefix and describes the filtered or shaped result, not the base table.

Examples: `v_active_contractors`, `v_overdue_inspections`, `mv_daily_inspection_counts`

## Columns

Suffix every column by its semantic type:

| Suffix | Meaning |
|---|---|
| `_id` | business or natural key |
| `_sk` | surrogate key |
| `_cd` | short coded value from a controlled vocabulary |
| `_dt` | DATE |
| `_ts` | TIMESTAMP |
| `_amt` | monetary amount |
| `_qty` | countable quantity |
| `_pct` | percentage expressed 0-100 |
| `_num` | non-countable numeric measure |
| `_txt` | free text or long description |
| `_nm` | proper name of a person, org, or place |
| `_flg` | tri-state flag where NULL is meaningful |

Booleans take a **prefix** instead and never take a suffix: `is_`, `has_`, `can_`, `was_`.

Examples: `is_active`, `has_open_violation`, `can_supervise`

### Standard audit columns

Every managed table carries these, named exactly:

```
created_ts
updated_ts
ingested_ts
source_system_cd
source_file_txt
```

### Forbidden bare column names

Never name a column `id`, `name`, `date`, `value`, `status`, `type`, `desc`, `code`, `amount`, or `count` unqualified. Prefix with the entity:

`contractor_id`, `contractor_nm`, `permit_status_cd`, `contract_value_amt`

### Foreign keys

A foreign key carries the referenced column's name unchanged. A column referencing `dim_contractors.contractor_id` is also called `contractor_id`.

When a table holds two references to the same entity, prefix with the role:
`primary_contractor_id`, `subcontractor_id`

### Column ordering

Keys first, then business attributes, then measures, then audit columns last.

## Volumes

Pattern: `<purpose>_vol`

Examples: `landing_vol`, `report_vol`, `archive_vol`, `checkpoint_vol`

## Functions

Verb-first `snake_case`, describing the action and the object:

Examples: `calculate_risk_score`, `mask_nric`, `parse_permit_reference`, `validate_incident_level`

## Registered models

Pattern: `<domain>_<task>_<algorithm_family>`

Examples: `hdb_incident_severity_classifier`, `hdb_delay_risk_regressor`

## Approved abbreviations

```
id   sk   cd   dt   ts   amt  qty  pct  num  txt  nm   flg
src  tgt  agg  dim  fct  ref  stg  log  map  vol  env
url  uri  api  sql  csv  json xml  utc  nric uen  bca  hdb
```

Anything not on this list must be spelled out in full.

## When reviewing or auditing

For each violating object, report exactly three things:

1. the fully-qualified object name
2. the rule number and section that was broken
3. the suggested corrected name

Do not report compliant objects. Do not report objects in `information_schema` or `default`. Do not invent violations for rules that cannot be checked from catalog metadata - if the available data does not show whether a rule was broken, say nothing about that rule.
