#!/usr/bin/env python3
"""Classify changed paths into the validations required by CI.

Unknown and mixed changes intentionally fail closed to the union of all checks.
"""
from __future__ import annotations

import json
import os
import pathlib
import subprocess
import sys


DOC_SUFFIXES = {".md", ".txt"}
DOC_PREFIXES = ("docs/",)
WEB_PREFIXES = ("Web/Controller/",)
ASSET_PREFIXES = ("Assets/", "docs/design/", "scripts/prepare-approved-assets.py", "scripts/prepare-card-faces.py")
SWIFT_PREFIXES = ("Sources/", "Tests/", "Apps/")
PROTOCOL_MARKERS = ("Browser", "Wire", "Session", "Socket", "Movement", "Animation")
INFRA_PREFIXES = (".github/", "project.yml", "Package.swift", "scripts/testflight", "scripts/install-xcodegen", "scripts/build-web-artifact", "scripts/verify-web-artifact", "scripts/classify-ci-changes", "scripts/merge-gate")
RELEASE_PREFIXES = (".github/workflows/testflight.yml", "scripts/testflight.sh", "scripts/verify-testflight.py", "docs/RELEASING.md", "docs/TESTFLIGHT.md")


def classify(paths: list[str]) -> dict[str, bool | str]:
    categories: set[str] = set()
    unknown = False
    native_visual = False
    for raw in paths:
        path = raw.strip().replace("\\", "/")
        if not path:
            continue
        native_visual |= path.startswith(("Apps/", "Tests/VisualReview/", "scripts/capture-visual-review", "scripts/verify-tv-board"))
        suffix = pathlib.PurePosixPath(path).suffix.lower()
        if path.startswith(INFRA_PREFIXES):
            categories.add("infrastructure")
            if path.startswith(RELEASE_PREFIXES):
                categories.add("release")
        elif path.startswith(WEB_PREFIXES):
            categories.add("react")
        elif path.startswith(ASSET_PREFIXES):
            categories.add("assets")
        elif path.startswith(SWIFT_PREFIXES) or suffix == ".swift":
            categories.add("swift")
            if any(marker.lower() in path.lower() for marker in PROTOCOL_MARKERS):
                categories.add("protocol")
        elif path.startswith(DOC_PREFIXES) or suffix in DOC_SUFFIXES or path in {"LICENSE", "AGENTS.md"}:
            categories.add("docs")
        else:
            unknown = True

    executable = categories - {"docs"}
    full = unknown or "infrastructure" in categories or len(executable) > 1
    docs_only = bool(categories) and categories == {"docs"} and not unknown
    web = full or "react" in categories or "assets" in categories or "protocol" in categories
    native = full or "react" in categories or "swift" in categories or "assets" in categories or "protocol" in categories
    visual = native_visual or full or "react" in categories or "assets" in categories or "protocol" in categories
    assets = full or "assets" in categories
    release = full or "release" in categories
    if not paths:
        full = web = native = visual = assets = release = True
        docs_only = False
        unknown = True
    return {
        "categories": ",".join(sorted(categories | ({"unknown"} if unknown else set()))),
        "docs_only": docs_only,
        "web": web,
        "native": native,
        "visual": visual,
        "assets": assets,
        "release": release,
        "full": full,
    }


def visual_mode(required: bool, event: str, action: str, *, draft: bool = False) -> str:
    """A push cannot authorize visual runner spending for a new revision."""
    if event == "workflow_dispatch":
        return "run"
    if event != "pull_request":
        raise ValueError(f"Unexpected visual validation event: {event}")
    if not required:
        return "not-required"
    if action == "ready_for_review":
        return "run"
    return "draft-warning" if draft else "awaiting-request"


def main() -> None:
    if len(sys.argv) > 1:
        paths = [line for arg in sys.argv[1:] for line in pathlib.Path(arg).read_text().splitlines()]
    else:
        paths = sys.stdin.read().splitlines()
    result = classify(paths)
    visual_event = os.environ.get("VISUAL_CI_EVENT")
    if visual_event:
        result["visual_mode"] = visual_mode(
            result["visual"], visual_event, os.environ.get("VISUAL_CI_ACTION", ""),
            draft=os.environ.get("VISUAL_CI_DRAFT") == "true",
        )
    print(json.dumps(result, sort_keys=True))
    output = pathlib.Path(str(os.environ.get("GITHUB_OUTPUT", "")))
    if str(output) != ".":
        with output.open("a") as handle:
            for key, value in result.items():
                handle.write(f"{key}={str(value).lower() if isinstance(value, bool) else value}\n")


if __name__ == "__main__":
    main()
