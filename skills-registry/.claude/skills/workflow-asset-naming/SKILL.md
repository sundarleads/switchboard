---
name: workflow-asset-naming
description: Enterprise naming standards for Databricks workflow and deployment assets - notebooks, folders, jobs, job tasks, Lakeflow and DLT pipelines, clusters, serving endpoints, Git branches, and Asset Bundle resource keys and variables. Use this skill whenever the user creates, renames, organizes, or reviews notebooks, jobs, pipelines, clusters, or a databricks.yml bundle definition - even if they only ask to "set up a job" or "write a bundle".
---

# Workflow and deployment asset naming convention

These rules govern assets that live **outside** Unity Catalog - the workspace filesystem, the Jobs API, and Asset Bundle definitions. Catalog objects are governed by `uc-object-naming`.

Most of these are checkable via the Jobs and Workspace APIs, not `information_schema`, so a catalog audit will not surface them.

## Environments

Three environments, named identically everywhere they appear - catalog suffix, bundle target, cluster name, Git branch:

```
dev   tst   prd
```

Never `test`, `stage`, `staging`, `uat`, `prod`, `production`.

## Workspace folders

```
/Workspace/<domain>/<subject_area>/<layer>/
```

Example: `/Workspace/hdb/inspection/silver/`

Folder names are `snake_case`. No spaces, no personal names, no dates.

Exploratory work lives under the user's own home folder and is never promoted without renaming.

## Notebooks

Pattern: `NN_<verb>_<subject>`

`NN` is a two-digit ordinal reflecting execution order within its folder.

Examples:

```
01_ingest_contractors
02_clean_inspections
03_enrich_permits
04_publish_gold
99_validate_outputs
```

Rules:

1. Verb first, from the same vocabulary as the PySpark function prefixes: `ingest`, `clean`, `transform`, `enrich`, `aggregate`, `validate`, `publish`.
2. No spaces, no hyphens, no camelCase.
3. Never `Untitled`, never a date, never a version suffix, never a person's name.
4. `99_` is reserved for validation and reconciliation notebooks.
5. Utility modules that are imported rather than run are `snake_case.py` without an ordinal.

## Jobs

Pattern: `<domain>_<subject_area>_<layer>_<frequency>`

`frequency` is one of `hourly`, `daily`, `weekly`, `monthly`, `adhoc`, `triggered`, `continuous`.

Examples:

```
hdb_inspection_silver_daily
hdb_contractor_gold_weekly
hdb_platform_audit_weekly
```

Rules:

1. Environment does **not** appear in the job name - the bundle target already separates dev from prd deployments.
2. `triggered` for file-arrival or table-update triggers. `adhoc` for manually invoked jobs only.
3. No spaces. Job names are `snake_case` despite the UI permitting anything.

## Job tasks

Task keys are `snake_case` and describe the **step**, not the notebook path.

```yaml
tasks:
  - task_key: ingest_contractors
  - task_key: clean_inspections
    depends_on:
      - task_key: ingest_contractors
```

The task key matches the notebook it runs, minus the ordinal prefix. `01_ingest_contractors` runs under task key `ingest_contractors`.

## Lakeflow and DLT pipelines

Pattern: `<domain>_<subject_area>_<layer>_pipeline`

Example: `hdb_inspection_silver_pipeline`

Streaming table and materialized view names inside a pipeline follow the `uc-object-naming` table and view rules - the pipeline is not an exemption.

## Clusters and compute

Pattern: `<domain>_<purpose>_<size>`

`purpose` is one of `etl`, `ml`, `adhoc`, `sql`, `app`.
`size` is one of `small`, `medium`, `large`.

Examples: `hdb_etl_medium`, `hdb_ml_large`

Job clusters are defined inline in the bundle and inherit the job name - do not name them separately.

## SQL warehouses

Pattern: `<domain>_<purpose>_<size>`

Example: `hdb_bi_medium`, `hdb_audit_small`

## Model serving endpoints

Pattern: `<domain>_<model_purpose>_endpoint`

Example: `hdb_incident_severity_endpoint`

## Databricks Apps

Pattern: `<domain>-<purpose>-app`

Apps are one of the few assets requiring hyphens rather than underscores - the platform enforces DNS-safe names.

Example: `hdb-naming-audit-app`

## Secret scopes and keys

Scope: `<domain>_<system>`
Key: `<system>_<credential_type>`

Examples: scope `hdb_adf`, key `adf_client_secret`

Always accessed with `REFERENCE SECRET`, never `READ SECRET`, so the value is never materialized in plaintext.

## Asset Bundle (DABs) definitions

### Resource keys

Resource keys in `databricks.yml` are `snake_case` and match the deployed asset name exactly:

```yaml
resources:
  jobs:
    hdb_inspection_silver_daily:
      name: hdb_inspection_silver_daily
```

Key and `name` identical. No `my_job`, `job1`, `main_job`.

### Variables

`snake_case`, suffixed by what the variable holds:

| Suffix | Holds |
|---|---|
| `_id` | an identifier (warehouse, cluster, endpoint) |
| `_path` | a workspace or volume path |
| `_name` | a fully-qualified object name |
| `_catalog` | a catalog name |
| `_schema` | a schema name |

```yaml
variables:
  scan_warehouse_id:
    description: SQL warehouse used by the audit scan
  report_volume_name:
    description: Fully-qualified UC volume for audit output
  target_catalog:
    description: Catalog to scan
```

### Targets

Targets are exactly `dev`, `tst`, `prd` - matching the catalog environment suffix.

```yaml
targets:
  dev:
    default: true
  tst:
  prd:
    mode: production
```

### File layout

```
bundle_root/
├── databricks.yml
├── resources/
│   ├── hdb_inspection_silver_daily.job.yml
│   └── hdb_inspection_silver_pipeline.pipeline.yml
├── src/
│   └── inspection/
│       ├── 01_ingest_contractors.py
│       └── 02_clean_inspections.py
└── tests/
```

Resource files are named `<resource_name>.<type>.yml`.

## Git

- Repository: `<domain>-<platform>` in kebab-case, e.g. `hdb-databricks`
- Branches: `<type>/<ticket>-<short-description>` where type is `feature`, `fix`, `chore`, or `hotfix`
- Example: `feature/HDB-142-add-inspection-validation`
- Long-lived branches are `main`, `dev` only.

## Tags

Every job, pipeline, cluster, and warehouse carries these tags:

```
domain      e.g. hdb
env         dev | tst | prd
owner       team name, not an individual
cost_center
layer       raw | bronze | silver | gold | serving | ops
```

Tag keys are `snake_case` and lowercase. Tag values are lowercase except where they reference an external code.

## When reviewing

Report the asset type, its current name, the rule broken, and the suggested name. Do not rename production jobs without flagging that schedules, downstream triggers, and permissions are attached to the name.
