---
name: pyspark-code-style
description: Enterprise Python and PySpark conventions for Databricks - naming of variables, functions and DataFrames, module structure, imports, column references, widgets, error handling, and testability. Use this skill whenever the user writes, refactors, reviews, or debugs PySpark or Python code in Databricks notebooks or modules, including ingestion, transformation, and data quality logic - even if they only ask to "write some PySpark".
---

# PySpark and Python code convention

These rules govern **code**. Any Unity Catalog object name appearing as a string literal in that code must additionally follow the `uc-object-naming` skill, and any embedded SQL must follow `sql-script-style`.

## Identifiers

| Kind | Convention | Example |
|---|---|---|
| Module / file | `snake_case.py` | `transform_inspections.py` |
| Function | `snake_case`, verb-first | `clean_contractor_names` |
| Variable | `snake_case` | `active_contractors_df` |
| Class | `PascalCase` | `InspectionValidator` |
| Constant | `UPPER_SNAKE_CASE` at module top | `TARGET_CATALOG` |
| Private helper | leading underscore | `_build_severity_filter` |
| Type alias | `PascalCase` | `ViolationRecord` |

No single-character names except loop counters in a genuinely trivial loop. Never `l`, `O`, or `I` at all.

## DataFrames

1. Suffix every DataFrame variable with `_df`: `contractors_df`, `inspections_df`.
2. Never `df`, `df1`, `df2`, `temp`, `tmp`, `data`, `result`, `output`, `final`.
3. Name intermediates after **what they contain**, not the step that produced them.
   - Good: `active_contractors_df`, `overdue_inspections_df`
   - Violation: `df_step3`, `df_after_join`, `df_filtered`
4. A DataFrame that has been aggregated says so: `inspection_counts_by_contractor_df`.
5. Streaming DataFrames use `_stream_df`.

## Functions

Verb-first and single-responsibility. The verb states the category:

| Prefix | Responsibility |
|---|---|
| `read_` | source ingestion, returns raw DataFrame |
| `clean_` | type coercion, trimming, null handling |
| `transform_` | reshaping, pivoting, deriving |
| `enrich_` | joining reference or dimension data |
| `aggregate_` | grouping and rollups |
| `validate_` | returns a DataFrame of rule violations, never raises |
| `write_` | sink persistence, returns None |

Rules:

1. Every function takes DataFrames and primitives as arguments and returns a DataFrame - except `write_*`, which returns None.
2. No function both reads a source and writes a sink.
3. No function reads a table it was not passed the name of. Table names arrive as arguments or module constants.
4. Type-hint every signature: `def enrich_inspections(inspections_df: DataFrame, contractors_df: DataFrame) -> DataFrame:`
5. Docstring on every public function: one line stating what it returns, then Args and Returns.
6. Maximum 40 lines per function. Beyond that, decompose.

## Imports

```python
from pyspark.sql import DataFrame, SparkSession
from pyspark.sql import functions as F
from pyspark.sql import types as T
from pyspark.sql.window import Window
```

Rules:

1. Always `functions as F` and `types as T`. Never any other alias.
2. Never `from pyspark.sql.functions import *`.
3. Never import individual functions (`from pyspark.sql.functions import col, when`) - the `F.` prefix makes provenance obvious at the call site.
4. Import order: standard library, third party, PySpark, local modules - separated by blank lines.
5. All imports at the top of the module or the first notebook cell. Never mid-file.

## Column references

1. Use `F.col("column_nm")` inside expressions. Never attribute access `df.column_nm`, never `df["column_nm"]` in transformation logic.
2. Column string literals must exactly match the Unity Catalog name - no aliasing away the convention.
3. Chain with explicit parentheses; one operation per line:

```python
active_contractors_df = (
    contractors_df
    .filter(F.col("is_active"))
    .filter(F.col("registration_dt") >= F.lit(cutoff_dt))
    .select(
        F.col("contractor_id"),
        F.col("contractor_nm"),
        F.col("registration_dt"),
    )
)
```

4. Maximum 5 chained operations before assigning to a named variable.
5. `withColumn` in a loop is forbidden - use a single `select` or `withColumns`.
6. Always alias derived columns explicitly: `.alias("inspection_qty")`.

## Constants and configuration

```python
TARGET_CATALOG = "hdb_prd"
SILVER_SCHEMA = "inspection_silver"
INSPECTIONS_TABLE = f"{TARGET_CATALOG}.{SILVER_SCHEMA}.inspections"
SEVERITY_LEVELS = ("Level 1", "Level 2", "Level 3", "Level 4", "Level 5")
```

1. No table name, path, threshold, or magic number written inline in logic. Assign it a named constant first.
2. Constants live at the top of the module, after imports, before functions.
3. Nothing but constants and imports at module scope. No business logic runs on import.

## Widgets and parameters

```python
dbutils.widgets.text("target_catalog", "hdb_dev")
target_catalog = dbutils.widgets.get("target_catalog")
```

- Widget name and the variable it populates are identical, `snake_case`.
- Widget names match the corresponding job parameter and DABs variable name exactly.
- Read every widget in one block near the top. Never call `dbutils.widgets.get` inside a function.

## Schemas

1. Declare explicit `StructType` schemas for every raw read. Never rely on `inferSchema` in a production path.
2. Schema definitions are module constants named `<ENTITY>_SCHEMA`.
3. Field names in the schema follow the `uc-object-naming` column rules.

## Data quality

- `validate_*` functions return a DataFrame with columns `rule_cd`, `object_nm`, `violation_txt`, `record_qty`, `checked_ts`.
- Validation never raises and never drops rows silently. It reports.
- The caller decides whether a violation halts the pipeline.

## Error handling

1. Catch specific exceptions. Bare `except:` and `except Exception:` are forbidden outside a top-level handler that re-raises.
2. Never swallow an exception without logging it.
3. Use `logging`, not `print`, in modules. `print` is acceptable only in exploratory notebook cells.
4. Log messages state the object and the count: `logger.info("Wrote %s rows to %s", row_qty, INSPECTIONS_TABLE)`.

## Notebook structure

Order of cells:

1. Markdown header - purpose, inputs, outputs, owner
2. Imports
3. Widgets
4. Constants
5. Function definitions
6. A single orchestration cell that calls them in order
7. Validation and row-count checks

No business logic outside a function except in the orchestration cell.

## Forbidden

- `collect()` on anything not known to be small; use `limit()` first
- `toPandas()` outside a deliberate, bounded, commented step
- `count()` called for control flow inside a loop
- `.cache()` without a matching `.unpersist()`
- UDFs where a built-in `F.` function exists; if a UDF is unavoidable, prefer `pandas_udf` and comment why
- `spark.sql()` with f-string interpolation of user input - use parameter markers
- Mutable default arguments
- Wildcard imports
- Hardcoded credentials or tokens; use Unity Catalog secrets with `REFERENCE SECRET`
