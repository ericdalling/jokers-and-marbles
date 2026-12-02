#!/usr/bin/env python3
import hashlib
import json
import pathlib
import sys


def fail(message: str) -> None:
    raise SystemExit(f"web artifact verification failed: {message}")


if len(sys.argv) != 3:
    fail("usage: verify-web-artifact.py EXPECTED_SHA DIST")

expected_sha, dist_arg = sys.argv[1:]
dist = pathlib.Path(dist_arg)
manifest_path = dist / "artifact-manifest.json"
if not manifest_path.is_file():
    fail("artifact-manifest.json is missing")

manifest = json.loads(manifest_path.read_text())
if manifest.get("schema") != 1:
    fail("unsupported manifest schema")
if manifest.get("source_sha") != expected_sha:
    fail(f"source SHA {manifest.get('source_sha')} does not match {expected_sha}")
if manifest.get("configuration") != "production":
    fail("artifact is not a production bundle")

expected_files = manifest.get("files")
if not isinstance(expected_files, dict) or not expected_files:
    fail("manifest has no files")

actual_files = {
    str(path.relative_to(dist)): hashlib.sha256(path.read_bytes()).hexdigest()
    for path in sorted(dist.rglob("*"))
    if path.is_file() and path.name != manifest_path.name
}
if actual_files != expected_files:
    missing = sorted(set(expected_files) - set(actual_files))
    extra = sorted(set(actual_files) - set(expected_files))
    changed = sorted(
        path for path in set(actual_files) & set(expected_files)
        if actual_files[path] != expected_files[path]
    )
    fail(f"checksum mismatch; missing={missing}, extra={extra}, changed={changed}")
if "index.html" not in actual_files:
    fail("index.html is missing")

print(f"verified {len(actual_files)} web artifact files for {expected_sha}")
