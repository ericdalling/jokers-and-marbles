#!/usr/bin/env python3
"""Recognize only complete trusted workflow job metadata, never artifacts."""
from __future__ import annotations

import json
import sys


def has_receipt(payload: dict, run_id: int, sha: str) -> bool:
    jobs = payload["jobs"]
    if not isinstance(jobs, list) or len(jobs) != payload["total_count"]:
        return False
    matching = [job for job in jobs if job["name"] == "Required merge gate"]
    if len(matching) != 1:
        return False
    job = matching[0]
    if (job["run_id"], job["head_sha"], job["status"], job["conclusion"]) != (
        run_id, sha, "completed", "success"
    ):
        return False
    receipts = [
        step for step in job["steps"]
        if step["name"] == "Confirm docs-only main push for release policy v1"
    ]
    return len(receipts) == 1 and (
        receipts[0]["status"], receipts[0]["conclusion"]
    ) == ("completed", "success")


if __name__ == "__main__":
    try:
        print(str(has_receipt(json.load(sys.stdin), int(sys.argv[1]), sys.argv[2])).lower())
    except (ValueError, KeyError, TypeError):
        sys.exit(1)
