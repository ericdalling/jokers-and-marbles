#!/usr/bin/env bash
set -euo pipefail

SOURCE_SHA="${1:-${GITHUB_SHA:-}}"
test -n "$SOURCE_SHA"
WEB_DIR="${WEB_DIR:-Web/Controller}"
MANIFEST="$WEB_DIR/dist/artifact-manifest.json"

npm --prefix "$WEB_DIR" ci
npm --prefix "$WEB_DIR" run build

python3 - "$SOURCE_SHA" "$WEB_DIR" "$MANIFEST" <<'PY'
import hashlib
import json
import pathlib
import platform
import subprocess
import sys

source_sha, web_dir, manifest_path = sys.argv[1:]
root = pathlib.Path(web_dir)
dist = root / "dist"

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

files = {
    str(path.relative_to(dist)): digest(path)
    for path in sorted(dist.rglob("*"))
    if path.is_file() and path.name != "artifact-manifest.json"
}
manifest = {
    "schema": 1,
    "source_sha": source_sha,
    "configuration": "production",
    "node": subprocess.check_output(["node", "--version"], text=True).strip(),
    "npm": subprocess.check_output(["npm", "--version"], text=True).strip(),
    "platform": platform.machine(),
    "inputs": {
        "package_lock_sha256": digest(root / "package-lock.json"),
        "tsconfig_sha256": digest(root / "tsconfig.json"),
        "vite_config_sha256": digest(root / "vite.config.ts"),
    },
    "files": files,
}
pathlib.Path(manifest_path).write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
PY

python3 scripts/verify-web-artifact.py "$SOURCE_SHA" "$WEB_DIR/dist"
