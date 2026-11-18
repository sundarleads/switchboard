---
name: sql-script-style
description: Enterprise SQL authoring standards for Databricks - query structure, CTEs, table aliases, join style, formatting, DDL layout, and script organization. Use this skill whenever the user writes, refactors, reviews, or debugs any Databricks SQL, whether it is a SELECT query, a MERGE, a DDL script, or SQL embedded in a notebook - even if they only ask to "write a query" without mentioning standards.
---

# SQL script and query style convention

These rules govern **how SQL is written**. What objects are called is governed by the `uc-object-naming` skill - apply both together when writing DDL.

Unlike object names, none of this is checkable from `information_schema`. It is enforced at review time, not by the catalog audit agent.

## Keyword and identifier casing

- SQL keywords: `UPPERCASE` - `SELECT`, `FROM`, `LEFT JOIN`, `GROUP BY`, `CREATE OR REPLACE TABLE`
- Identifiers: `lowercase snake_case`, never quoted with backticks
- Built-in functions: `lowercase` - `count()`, `sum()`, `date_trunc()`, `coalesce()`
- Data types: `UPPERCASE` - `STRING`, `BIGINT`, `TIMESTAMP`, `DECIMAL(18,2)`

## Query layout

One clause per line, leading keyword left-aligned, arguments indented two spaces.

```sql
SELECT
  c.contractor_id,
  c.contractor_nm,
  count(i.inspection_id) AS inspection_qty
FROM contractor_gold.dim_contractors AS c
LEFT JOIN inspection_silver.inspections AS i
  ON i.contractor_id = c.contractor_id
WHERE c.is_active
  AND i.inspection_dt >= current_date() - INTERVAL 90 DAYS
GROUP BY
  c.contractor_id,
  c.contractor_nm
HAVING count(i.inspection_id) > 0
ORDER BY inspection_qty DESC
```

Rules:

1. Never `SELECT *` outside ad-hoc exploration. Enumerate columns.
2. Trailing commas are forbidden; leading commas are forbidden. Comma goes at the end of the line.
3. One column per line in the `SELECT` list once there is more than one column.
4. `AND` / `OR` start the line, indented under `WHERE`.
5. Line length under 120 characters.
6. One statement per cell in a notebook.

## Table aliases

- Always alias with the explicit `AS` keyword.
- Aliases are meaningful abbreviations of the table, not `a`, `b`, `t1`, `x`.
- Use the entity initials or a short stem: `dim_contractors AS c`, `fct_inspections AS insp`, `ref_permit_types AS pt`.
- The same table gets the same alias across every query in the codebase.
- When a table appears twice, suffix by role: `c_primary`, `c_sub`.
- Qualify **every** column with its alias once more than one table is in scope. No bare column references in a join.

## Column aliases

- Always `AS`, never bare juxtaposition.
- Output column names follow the `uc-object-naming` column suffix rules: `inspection_qty`, not `cnt` or `num_inspections`.
- Alias every expression. An unaliased `count(*)` in a result set is a violation.

## Joins

1. Explicit `JOIN` syntax only. Comma joins in the `FROM` clause are forbidden.
2. Always state the join type: `INNER JOIN`, not bare `JOIN`.
3. `ON` conditions go on their own indented line, right side first referencing the joined table.
4. Filter predicates belong in `WHERE`, not smuggled into `ON` - except for `LEFT JOIN`, where a filter on the right table must stay in `ON` to preserve the outer semantics.
5. `USING` is forbidden - it hides which columns matched.
6. Cross joins must be written `CROSS JOIN` explicitly.

## CTEs

Prefer CTEs over nested subqueries. Any query with more than one level of nesting must be rewritten as CTEs.

```sql
WITH active_contractors AS (
  SELECT ...
),

recent_inspections AS (
  SELECT ...
)

SELECT ...
FROM active_contractors AS ac
INNER JOIN recent_inspections AS ri
  ON ri.contractor_id = ac.contractor_id
```

Rules:

1. CTE names are `snake_case` noun phrases describing the result set, not the step: `active_contractors`, never `cte1`, `step_2`, `temp`.
2. Blank line between CTEs.
3. Maximum 6 CTEs in one statement. Beyond that, materialize an intermediate table.
4. A CTE referenced more than once in a Databricks SQL query should be materialized instead - it will otherwise be recomputed.

## DDL layout

```sql
CREATE OR REPLACE TABLE inspection_silver.inspections (
  inspection_id      BIGINT    NOT NULL COMMENT 'Natural key from source system',
  contractor_id      BIGINT    NOT NULL COMMENT 'FK to contractor_gold.dim_contractors',
  inspection_dt      DATE      NOT NULL COMMENT 'Date the inspection was carried out',
  severity_level_cd  STRING             COMMENT 'Incident severity, Level 1 to Level 5',
  is_passed          BOOLEAN   NOT NULL COMMENT 'Whether the inspection was passed',
  finding_txt        STRING             COMMENT 'Free-text inspector findings',
  created_ts         TIMESTAMP NOT NULL,
  updated_ts         TIMESTAMP NOT NULL,
  ingested_ts        TIMESTAMP NOT NULL,
  source_system_cd   STRING    NOT NULL,
  source_file_txt    STRING
)
USING DELTA
COMMENT 'One row per site inspection carried out under an active permit.'
TBLPROPERTIES (
  'delta.enableChangeDataFeed' = 'true'
)
```

Rules:

1. Always `CREATE OR REPLACE` or `CREATE TABLE IF NOT EXISTS` - never bare `CREATE TABLE` in a script that may rerun.
2. Column names, types, and constraints vertically aligned.
3. Every table carries a table-level `COMMENT`. Every non-obvious column carries a column `COMMENT`. Audit columns need no comment.
4. `NOT NULL` stated explicitly on keys and audit columns.
5. Always fully qualify with `schema.table` at minimum; prefer `catalog.schema.table` in production scripts.
6. `USING DELTA` stated explicitly even though it is the default.

## MERGE

```sql
MERGE INTO inspection_silver.inspections AS tgt
USING staged_inspections AS src
  ON tgt.inspection_id = src.inspection_id
WHEN MATCHED AND src.updated_ts > tgt.updated_ts THEN UPDATE SET *
WHEN NOT MATCHED THEN INSERT *
```

- Target alias is always `tgt`, source alias is always `src`.
- Never `WHEN MATCHED THEN UPDATE` without a change-detection predicate - it rewrites unchanged rows.
- Match keys must be the declared business key, never a concatenated string.

## Comments

- Block comment at the top of every script: purpose, source, target, owner.
- `--` for single-line comments, placed on the line **above** the code, not trailing.
- Comment the *why*, never the *what*. `-- exclude cancelled permits, they never reach inspection` is useful; `-- filter the table` is noise.
- No commented-out code left in a committed script.

## Parameters

- Use named parameter markers `:parameter_name`, never string concatenation.
- Parameter names are `snake_case` and match the widget or job parameter feeding them.
- Never interpolate a value directly into SQL text.

## Script organization

Order within a single SQL file:

1. Header comment block
2. `USE CATALOG` / `USE SCHEMA`
3. Parameter declarations
4. DDL
5. Data load logic
6. Validation queries

## Forbidden

- `SELECT *` in production
- `ORDER BY` on ordinal position (`ORDER BY 1, 2`)
- `GROUP BY` on ordinal position
- Implicit type casting - use `cast()` or `try_cast()` explicitly
- `NATURAL JOIN`
- Nested subqueries more than one level deep
- Backtick-quoted identifiers
- `DISTINCT` used to paper over a fan-out join - fix the join instead
