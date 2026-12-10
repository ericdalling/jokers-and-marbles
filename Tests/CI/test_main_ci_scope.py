import json
import os
import pathlib
import subprocess
import tempfile
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]
SCOPE = ROOT / "scripts/main-ci-scope.py"
RECEIPT = ROOT / "scripts/main-release-receipt.py"
SHA = "a" * 40


class MainPushScopeTests(unittest.TestCase):
    def setUp(self):
        local = tempfile.TemporaryDirectory()
        self.addCleanup(local.cleanup)
        self.directory = pathlib.Path(local.name)
        self.git("init", "-q")
        self.git("config", "user.email", "ci@example.invalid")
        self.git("config", "user.name", "CI fixture")
        self.write("docs/ci/OLD.md", "previous")
        self.write("README.md", "previous")
        self.write("Apps/App.swift", "previous")
        self.before = self.commit()

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.directory, text=True).strip()

    def write(self, path, body):
        target = self.directory / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(body, encoding="utf-8")

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "fixture")
        return self.git("rev-parse", "HEAD")

    def resolve(self, branch="refs/heads/main", event="push", forced="false", before=None, after=None):
        return subprocess.check_output(
            ["python3", str(SCOPE)],
            cwd=self.directory,
            text=True,
            env={
                **os.environ, "GITHUB_EVENT_NAME": event, "GITHUB_REF": branch,
                "FORCED_PUSH": forced,
                "PUSH_BEFORE": self.before if before is None else before,
                "GITHUB_SHA": self.git("rev-parse", "HEAD") if after is None else after,
            },
        ).splitlines()

    def test_normal_docs_edit_and_add_pass(self):
        self.write("README.md", "new text")
        self.write("docs/ci/AFTER.md", "measurement")
        self.commit()
        self.assertCountEqual(["README.md", "docs/ci/AFTER.md"], self.resolve())

    def test_only_expected_event_ref_and_sha_are_eligible(self):
        self.write("README.md", "new text")
        self.commit()
        for override in (
            {"event": "workflow_dispatch"}, {"event": "pull_request"}, {"forced": "true"},
            {"forced": ""}, {"branch": "refs/heads/topic"}, {"before": "0" * 40},
            {"before": SHA}, {"after": SHA},
        ):
            with self.subTest(override=override):
                self.assertEqual([], self.resolve(**override))

    def test_mixed_or_outside_allowlist_keeps_full(self):
        self.write("README.md", "new")
        self.write("Apps/App.swift", "new")
        self.commit()
        self.assertEqual([], self.resolve())

    def test_multiple_docs_commits_keep_full(self):
        self.write("README.md", "first")
        self.commit()
        self.write("README.md", "second")
        self.commit()
        self.assertEqual([], self.resolve())

    def test_delete_and_rename_keep_full(self):
        self.git("mv", "docs/ci/OLD.md", "docs/ci/NEW.md")
        self.commit()
        self.assertEqual([], self.resolve())

    def test_executable_change_keeps_full(self):
        self.write("README.md", "new")
        (self.directory / "README.md").chmod(0o755)
        self.commit()
        self.assertEqual([], self.resolve())

    def test_weird_path_is_not_split_into_safe_lines(self):
        self.write("docs/ci/PREFIX.md\nREADME.md", "new")
        self.commit()
        self.assertEqual([], self.resolve())

    def test_merge_commit_keeps_full(self):
        self.git("checkout", "-qb", "docs-side")
        self.write("docs/ci/AFTER.md", "new")
        self.commit()
        self.git("checkout", "--detach", self.before)
        self.git("merge", "--no-ff", "-qm", "merge docs side", "docs-side")
        self.assertEqual([], self.resolve())


class ReceiptTests(unittest.TestCase):
    def setUp(self):
        self.step = {
            "name": "Confirm docs-only main push for release policy v1",
            "status": "completed", "conclusion": "success",
        }
        self.job = {
            "name": "Required merge gate", "run_id": 42, "head_sha": SHA,
            "status": "completed", "conclusion": "success", "steps": [self.step],
        }

    def invoke(self, payload):
        return subprocess.run(
            ["python3", str(RECEIPT), "42", SHA], input=json.dumps(payload),
            capture_output=True, text=True, check=False,
        )

    def assertReceipt(self, expected, jobs, total=None):
        result = self.invoke({"jobs": jobs, "total_count": len(jobs) if total is None else total})
        self.assertEqual(0, result.returncode, result.stderr)
        self.assertEqual(str(expected).lower(), result.stdout.strip())

    def test_requires_exact_successful_docs_receipt(self):
        self.assertReceipt(True, [self.job])
        self.assertReceipt(False, [])
        self.assertReceipt(False, [self.job], total=2)
        self.assertReceipt(False, [self.job, self.job])
        self.assertReceipt(False, [{**self.job, "run_id": 43}])
        self.assertReceipt(False, [{**self.job, "head_sha": "b" * 40}])
        self.assertReceipt(False, [{**self.job, "conclusion": "failure"}])
        self.assertReceipt(False, [{**self.job, "steps": [self.step, self.step]}])
        self.assertReceipt(False, [{**self.job, "steps": [{**self.step, "conclusion": "skipped"}]}])

    def test_malformed_data_cannot_suppress_release(self):
        result = self.invoke({"jobs": [{"unexpected": True}], "total_count": 1})
        self.assertNotEqual(0, result.returncode)
        self.assertEqual("", result.stdout)


if __name__ == "__main__":
    unittest.main()
