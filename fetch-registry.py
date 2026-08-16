#!/usr/bin/env python3
"""Fetch the Omarchy plugin registry and installed plugin list.

Writes two JSON files to ~/.local/state/omarchy/marketplace/:
  - registry.json: all available plugins from the community registry
  - installed.json: currently installed plugins (from omarchy plugin list)

The registry is fetched from GitHub; installed list from the local CLI.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import urllib.request
import urllib.error
from pathlib import Path

REGISTRY_URL = "https://raw.githubusercontent.com/HANCORE-linux/omarchy-plugin-marketplace/main/registry.json"
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "omarchy/marketplace"


def fetch_registry() -> dict | None:
    """Fetch registry.json from GitHub."""
    try:
        req = urllib.request.Request(REGISTRY_URL, headers={"User-Agent": "omarchy-marketplace/1.0"})
        with urllib.request.urlopen(req, timeout=15) as resp:
            return json.loads(resp.read())
    except Exception as exc:
        print(f"fetch-registry: failed to fetch registry: {exc}", file=sys.stderr)
        return None


def get_installed() -> list[dict]:
    """Get list of installed plugins from omarchy CLI."""
    try:
        result = subprocess.run(
            ["omarchy", "plugin", "list", "--json"],
            capture_output=True, text=True, timeout=10
        )
        if result.returncode == 0:
            return json.loads(result.stdout)
    except Exception as exc:
        print(f"fetch-registry: failed to list installed: {exc}", file=sys.stderr)
    return []


def guess_description(plugin_id: str, repo: str) -> str:
    """Generate a human-readable description from the plugin ID and repo URL."""
    # Extract the short name: "author.plugin-name" → "plugin-name"
    parts = plugin_id.split(".")
    short = parts[-1] if len(parts) > 1 else plugin_id
    # Convert kebab-case to Title Case
    words = short.replace("-", " ").replace("_", " ").split()
    title = " ".join(w.capitalize() for w in words)
    return title


def flatten_plugins(registry: dict) -> list[dict]:
    """Flatten registry sources into a list of installable plugins."""
    plugins = []
    for source in registry.get("sources", []):
        repo = source.get("repo", "")
        branch = source.get("listingValidatedBranch", "main")
        source_type = source.get("type", "plugin-source")
        added = source.get("addedAt", "")
        validated = source.get("listingValidatedAt", "")

        # Suite: single plugin with install command
        if source_type == "suite":
            catalog = source.get("catalog", {})
            pid = catalog.get("id", repo.split("/")[-1])
            desc = catalog.get("description", "") or guess_description(pid, repo)
            plugins.append({
                "id": pid,
                "name": catalog.get("name", repo.split("/")[-1]),
                "description": desc,
                "author": catalog.get("author", repo.split("/")[-2] if "/" in repo else ""),
                "version": catalog.get("version", ""),
                "category": catalog.get("category", "Other"),
                "tags": catalog.get("tags", []),
                "accent": catalog.get("accent", "blue"),
                "initials": catalog.get("initials", "??"),
                "kind": "Suite",
                "status": catalog.get("status", "Stable"),
                "repo": repo,
                "branch": branch,
                "installCommand": catalog.get("installCommand", f"git clone {repo}"),
                "installNote": catalog.get("installNote", ""),
                "addedAt": added,
                "validatedAt": validated,
            })
        # Plugin source: one or more plugins from a repo
        elif source_type == "plugin-source":
            plugins_in_repo = source.get("plugins", {})
            catalog = source.get("catalog", {})
            for pid, pdata in plugins_in_repo.items():
                desc = pdata.get("description", "") or catalog.get("description", "") or guess_description(pid, repo)
                plugins.append({
                    "id": pid,
                    "name": pdata.get("name", catalog.get("name", pid)),
                    "description": desc,
                    "author": pdata.get("author", catalog.get("author", repo.split("/")[-2] if "/" in repo else "")),
                    "version": pdata.get("version", catalog.get("version", "")),
                    "category": pdata.get("category", catalog.get("category", "Other")),
                    "tags": pdata.get("tags", catalog.get("tags", [])),
                    "accent": pdata.get("accent", catalog.get("accent", "blue")),
                    "initials": pdata.get("initials", pid[:2].upper()),
                    "kind": "Plugin",
                    "status": pdata.get("status", catalog.get("status", "Stable")),
                    "repo": repo,
                    "branch": branch,
                    "pluginDir": pdata.get("pluginDir", ""),
                    "addedAt": added,
                    "validatedAt": validated,
                })

    # Sort by added date (newest first)
    plugins.sort(key=lambda p: p.get("addedAt", ""), reverse=True)
    return plugins


def main() -> None:
    STATE_DIR.mkdir(parents=True, exist_ok=True)

    # Fetch and flatten registry
    registry = fetch_registry()
    if registry:
        plugins = flatten_plugins(registry)
        registry_out = {
            "fetchedAt": __import__("datetime").datetime.now(__import__("datetime").timezone.utc).isoformat(),
            "totalSources": len(registry.get("sources", [])),
            "totalPlugins": len(plugins),
            "plugins": plugins,
        }
        tmp = STATE_DIR / ".registry.json.tmp"
        tmp.write_text(json.dumps(registry_out, indent=None, ensure_ascii=False))
        tmp.rename(STATE_DIR / "registry.json")
        print(f"fetch-registry: {len(plugins)} plugins from {len(registry.get('sources', []))} sources")
    else:
        print("fetch-registry: registry fetch failed, keeping cached data", file=sys.stderr)

    # Get installed plugins
    installed = get_installed()
    tmp = STATE_DIR / ".installed.json.tmp"
    tmp.write_text(json.dumps(installed, indent=None, ensure_ascii=False))
    tmp.rename(STATE_DIR / "installed.json")
    print(f"fetch-registry: {len(installed)} installed plugins")


if __name__ == "__main__":
    main()
