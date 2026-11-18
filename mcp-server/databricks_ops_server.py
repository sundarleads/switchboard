#!/usr/bin/env python3
"""Databricks workspace MCP server.

Workspace, jobs and compute. SQL and catalog browsing are deliberately not
here - the managed system.ai.dbsql MCP service already covers those.

Serves Streamable HTTP at /mcp on 0.0.0.0.
DATABRICKS_APP_PORT sets the port (default: 8000).
DATABRICKS_HOST must be the workspace URL (injected by Databricks Apps).

Enable Apps user authorization with the required API scopes. Each request
uses its x-forwarded-access-token; there is no service-principal fallback.
Download destinations are on the server running this program.

Run it:

    python databricks_ops_server.py
"""

from __future__ import annotations

import base64
import os
from pathlib import Path

from databricks.sdk import WorkspaceClient
from databricks.sdk.service.workspace import ExportFormat, ObjectType
from fastmcp import FastMCP
from fastmcp.server.dependencies import get_http_headers

PORT = int(os.environ.get("DATABRICKS_APP_PORT") or 8000)

LANGUAGE_EXTENSION_MAP = {
    "PYTHON": ".py",
    "SQL": ".sql",
    "SCALA": ".scala",
    "R": ".r",
}


def _client() -> WorkspaceClient:
    """Use only the current request's user token, never a shared SDK client."""
    token = get_http_headers().get("x-forwarded-access-token", "").strip()
    if not token:
        raise PermissionError(
            "Missing x-forwarded-access-token. Enable Databricks Apps user authorization."
        )
    host = os.environ.get("DATABRICKS_HOST")
    if not host:
        raise RuntimeError("DATABRICKS_HOST must be set to the Databricks workspace URL.")
    # 'pat' selects bearer-token authentication, including forwarded OAuth tokens,
    # even when Apps also injects service-principal credentials.
    return WorkspaceClient(host=host, token=token, auth_type="pat")


def _extension(obj) -> str:
    """The extension a workspace object should be saved with.

    Matched as a substring because the SDK enum may print as "SQL" or
    "Language.SQL"; an exact lookup silently gives everything ".py".
    """
    if obj.object_type == ObjectType.NOTEBOOK:
        language = str(obj.language).upper() if obj.language else "PYTHON"
        for name, ext in LANGUAGE_EXTENSION_MAP.items():
            if name in language:
                return ext
        return ".py"
    if obj.object_type == ObjectType.FILE:
        return Path(obj.path).suffix
    return ""


# --------------------------------------------------------------------------
# Workspace
# --------------------------------------------------------------------------

def list_workspace(path: str = "/") -> list[dict]:
    """List one level of a workspace folder: notebooks, files and sub-folders."""
    return [
        {
            "path": o.path,
            "type": str(o.object_type),
            "language": str(o.language) if o.language else None,
            "extension": _extension(o),
        }
        for o in _client().workspace.list(path)
    ]


def list_workspace_tree(path: str = "/", max_depth: int = 5) -> list[dict]:
    """List everything under a workspace folder, walking sub-folders.

    max_depth caps how deep it goes. A folder that cannot be read is reported
    in place rather than stopping the walk.
    """
    found: list[dict] = []

    def walk(current: str, depth: int) -> None:
        if depth > max_depth:
            return
        try:
            objects = _client().workspace.list(current) or []
        except Exception as exc:  # noqa: BLE001 - report the error for this path and go on
            found.append({"path": current, "error": str(exc)})
            return
        for obj in objects:
            found.append({
                "path": obj.path,
                "type": str(obj.object_type),
                "language": str(obj.language) if obj.language else None,
                "extension": _extension(obj),
            })
            if obj.object_type == ObjectType.DIRECTORY:
                walk(obj.path, depth + 1)

    walk(path, 0)
    return found


def get_notebook(path: str, export_format: str = "SOURCE") -> str:
    """Return a notebook's source as text.

    SOURCE keeps it readable. JUPYTER returns .ipynb JSON including any saved
    cell outputs.
    """
    fmt = ExportFormat[export_format.upper()]
    r = _client().workspace.export(path, format=fmt)
    return base64.b64decode(r.content).decode("utf-8")


def get_file(path: str) -> str:
    """Return a non-notebook workspace file as text - a README, a .sql, a config."""
    r = _client().workspace.export(path, format=ExportFormat.AUTO)
    return base64.b64decode(r.content).decode("utf-8")


def download_notebook(path: str, dest: str, export_format: str = "SOURCE") -> dict:
    """Save one notebook or file to a local folder, with the right extension."""
    root = Path(dest).expanduser().resolve()
    obj = _client().workspace.get_status(path)
    ext = _extension(obj)
    fmt = ExportFormat.AUTO if obj.object_type == ObjectType.FILE else ExportFormat[export_format.upper()]
    content = base64.b64decode(_client().workspace.export(path, format=fmt).content)

    local = (root / (path.lstrip("/") + ext)).resolve()
    if root != local and root not in local.parents:
        raise PermissionError(f"refusing to write outside {root}")
    local.parent.mkdir(parents=True, exist_ok=True)
    local.write_bytes(content)
    return {"source": path, "local_path": str(local), "extension": ext, "bytes": len(content)}


def download_folder(
    source_path: str,
    dest: str,
    export_format: str = "SOURCE",
    include_extensions: list[str] | None = None,
) -> dict:
    """Save a whole workspace folder to a local folder, keeping its structure.

    include_extensions keeps only those, e.g. [".py", ".sql"]. One file failing
    does not stop the rest; failures are listed in the result.
    """
    exported, skipped, failed = [], [], []
    for obj in list_workspace_tree(source_path):
        if "error" in obj:
            failed.append(obj)
            continue
        if "DIRECTORY" in obj["type"]:
            continue
        if include_extensions and obj["extension"] not in include_extensions:
            skipped.append({
                "path": obj["path"],
                "reason": f"extension {obj['extension'] or 'none'} filtered out",
            })
            continue
        try:
            exported.append(download_notebook(obj["path"], dest, export_format))
        except Exception as exc:  # noqa: BLE001 - report the error for this file and go on
            failed.append({"path": obj["path"], "error": str(exc)})

    return {
        "summary": {"exported": len(exported), "skipped": len(skipped),
                    "failed": len(failed), "dest": dest},
        "exported": exported,
        "skipped": skipped,
        "failed": failed,
    }


# --------------------------------------------------------------------------
# Jobs
# --------------------------------------------------------------------------

def list_jobs(limit: int = 50) -> list[dict]:
    """List Workflow jobs in the workspace: id, name and creator."""
    out = []
    for j in _client().jobs.list():
        out.append({
            "job_id": j.job_id,
            "name": j.settings.name if j.settings else None,
            "creator": j.creator_user_name,
        })
        if len(out) >= limit:
            break
    return out


def get_job(job_id: int) -> dict:
    """Return one job's full definition: its tasks, schedule and clusters."""
    return _client().jobs.get(int(job_id)).as_dict()


def list_job_runs(job_id: int, limit: int = 20) -> list[dict]:
    """Recent runs of one job, newest first, with state, result and duration."""
    out = []
    for r in _client().jobs.list_runs(job_id=int(job_id), limit=limit):
        out.append({
            "run_id": r.run_id,
            "state": str(r.state.life_cycle_state) if r.state else None,
            "result": str(r.state.result_state) if r.state and r.state.result_state else None,
            "start_time": r.start_time,
            "duration_ms": r.run_duration,
        })
    return out


# --------------------------------------------------------------------------
# Compute
# --------------------------------------------------------------------------

def list_clusters() -> list[dict]:
    """List all-purpose clusters with state, node type and runtime version."""
    return [
        {
            "cluster_id": c.cluster_id,
            "name": c.cluster_name,
            "state": str(c.state),
            "node_type": c.node_type_id,
            "spark_version": c.spark_version,
            "workers": c.num_workers,
        }
        for c in _client().clusters.list()
    ]


def get_cluster(cluster_id: str) -> dict:
    """Return one cluster's full configuration."""
    return _client().clusters.get(cluster_id).as_dict()


def list_warehouses() -> list[dict]:
    """List SQL warehouses with their id, state and size."""
    return [
        {"id": w.id, "name": w.name, "state": str(w.state), "size": str(w.cluster_size)}
        for w in _client().warehouses.list()
    ]


# --------------------------------------------------------------------------

TOOLS = [
    list_workspace, list_workspace_tree, get_notebook, get_file,
    download_notebook, download_folder,
    list_jobs, get_job, list_job_runs,
    list_clusters, get_cluster, list_warehouses,
]


def main() -> None:
    server = FastMCP("databricks")
    for fn in TOOLS:
        server.tool()(fn)

    server.run(
        transport="streamable-http",
        # Safe: a Databricks App must listen on all interfaces. The Databricks proxy controls access.
        host="0.0.0.0",  # nosec B104
        port=PORT,
        path="/mcp",
        stateless_http=True,
    )


if __name__ == "__main__":
    main()
