import importlib.util
import hashlib
import json
import pathlib
import subprocess
import tempfile
import unittest


ROOT = pathlib.Path(__file__).parents[2]


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


classifier = load("classifier", "classify-ci-changes.py")
gate = load("gate", "merge-gate.py")


class ClassificationTests(unittest.TestCase):
    def test_docs_only(self):
        result = classifier.classify(["docs/CI.md", "README.md"])
        self.assertTrue(result["docs_only"])
        self.assertFalse(result["web"])
        self.assertFalse(result["native"])

    def test_react_requires_web_native_and_visual(self):
        result = classifier.classify(["Web/Controller/src/Gameplay.tsx"])
        self.assertTrue(result["web"])
        self.assertTrue(result["visual"])
        self.assertTrue(result["native"])

    def test_shared_assets_require_both_platforms(self):
        result = classifier.classify(["Assets/Approved/Cards/AS.svg"])
        self.assertTrue(result["web"])
        self.assertTrue(result["native"])
        self.assertTrue(result["visual"])

    def test_protocol_and_mixed_changes_take_union(self):
        result = classifier.classify(["Sources/GameCore/BrowserWire.swift", "Web/Controller/src/wire.ts"])
        self.assertTrue(result["full"])
        self.assertTrue(result["native"])
        self.assertTrue(result["web"])

    def test_unknown_fails_closed(self):
        result = classifier.classify(["unexpected/new.input"])
        self.assertTrue(result["full"])
        self.assertTrue(result["release"])

    def test_delete_and_rename_paths_are_classified(self):
        result = classifier.classify(["Apps/Shared/MovementAnimation.swift", "Apps/Shared/Old.swift"])
        self.assertTrue(result["native"])
        self.assertTrue(result["visual"])


class MergeGateTests(unittest.TestCase):
    def test_required_success_and_expected_skip_pass(self):
        self.assertEqual([], gate.validate({"web": True, "native": False}, {"web": "success", "native": "skipped"}))

    def test_missing_cancelled_failed_and_unexpected_skip_fail(self):
        plan = {"missing": True, "cancelled": True, "failed": True, "skipped": True}
        results = {"cancelled": "cancelled", "failed": "failure", "skipped": "skipped"}
        self.assertEqual(4, len(gate.validate(plan, results)))

    def test_unexpected_execution_fails(self):
        self.assertTrue(gate.validate({"native": False}, {"native": "success"}))


class ArtifactIntegrityTests(unittest.TestCase):
    def artifact(self, root, source_sha="abc123"):
        dist = pathlib.Path(root)
        (dist / "index.html").write_text("ok")
        digest = hashlib.sha256(b"ok").hexdigest()
        (dist / "artifact-manifest.json").write_text(json.dumps({
            "schema": 1,
            "source_sha": source_sha,
            "configuration": "production",
            "files": {"index.html": digest},
        }))
        return dist

    def verify(self, expected, dist):
        return subprocess.run(
            ["python3", str(ROOT / "scripts/verify-web-artifact.py"), expected, str(dist)],
            capture_output=True,
            text=True,
        )

    def test_matching_artifact_passes(self):
        with tempfile.TemporaryDirectory() as directory:
            self.assertEqual(0, self.verify("abc123", self.artifact(directory)).returncode)

    def test_wrong_revision_fails(self):
        with tempfile.TemporaryDirectory() as directory:
            self.assertNotEqual(0, self.verify("different", self.artifact(directory)).returncode)

    def test_tampered_artifact_fails(self):
        with tempfile.TemporaryDirectory() as directory:
            dist = self.artifact(directory)
            (dist / "index.html").write_text("tampered")
            self.assertNotEqual(0, self.verify("abc123", dist).returncode)


if __name__ == "__main__":
    unittest.main()
