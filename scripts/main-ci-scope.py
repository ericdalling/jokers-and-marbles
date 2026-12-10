#!/usr/bin/env python3
"""Return a narrow, trusted docs-only set for a single ordinary main push."""
from __future__ import annotations

import os
import re
import subprocess
import sys


DOC_PATH = re.compile(rb"(?:README\.md|docs/ci/[A-Za-z0-9][A-Za-z0-9._-]*\.md)")
SHA = re.compile(r"[a-f0-9]{40}")


def git(*args: str) -> bytes:
    return subprocess.check_output(["git", *args], stderr=subprocess.DEVNULL)


def main_docs_paths(before: str, after: str) -> list[str]:
    """Empty means use the existing full, release-eligible main plan."""
    if not (SHA.fullmatch(before) and SHA.fullmatch(after)) or "0" * 40 in (before, after):
        return []
    try:
        # Squash merges and ordinary commits only; keep merge, history rewrites,
        # and multi-commit pushes on the existing full validation path.
        if git("rev-parse", "HEAD").strip() != after.encode():
            return []
        if git("show", "-s", "--format=%P", after).strip() != before.encode():
            return []
        raw = git("diff", "--raw", "-z", "--no-renames", "--no-ext-diff", before, after, "--")
        if not raw or not raw.endswith(b"\0"):
            return []
        entries = raw[:-1].split(b"\0")
        if len(entries) % 2:
            return []
        paths = []
        for metadata, path in zip(entries[::2], entries[1::2]):
            oldmode, newmode, _, _, status = metadata.split()
            # Keep deletes, renames (represented as A + D), and mode/type
            # changes full. Allow only ordinary non-executable Markdown.
            if (oldmode, newmode, status) not in (
                (b":000000", b"100644", b"A"),
                (b":100644", b"100644", b"M"),
            ) or not DOC_PATH.fullmatch(path):
                return []
            paths.append(path.decode("ascii"))
        return paths
    except (OSError, ValueError, subprocess.CalledProcessError):
        return []


if __name__ == "__main__":
    if (
        os.environ.get("GITHUB_EVENT_NAME") == "push"
        and os.environ.get("GITHUB_REF") == "refs/heads/main"
        and os.environ.get("FORCED_PUSH") == "false"
    ):
        paths = main_docs_paths(os.environ.get("PUSH_BEFORE", ""), os.environ.get("GITHUB_SHA", ""))
        sys.stdout.writelines(path + "\n" for path in paths)
