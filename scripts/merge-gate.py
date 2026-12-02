#!/usr/bin/env python3
import json
import sys


ACCEPTED_SKIP = "skipped"
SUCCESS = "success"


def validate(plan: dict[str, bool], results: dict[str, str]) -> list[str]:
    failures = []
    for job, required in plan.items():
        actual = results.get(job, "missing")
        expected = SUCCESS if required else ACCEPTED_SKIP
        if actual != expected:
            failures.append(f"{job}: expected {expected}, got {actual}")
    return failures


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: merge-gate.py PLAN_JSON RESULTS_JSON")
    failures = validate(json.loads(sys.argv[1]), json.loads(sys.argv[2]))
    if failures:
        raise SystemExit("merge gate failed:\n- " + "\n- ".join(failures))
    print("merge gate passed")
