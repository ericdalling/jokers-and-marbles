# CI/CD operations and rollback

## Local reproduction

```bash
scripts/build-web-artifact.sh "$(git rev-parse HEAD)"
python3 scripts/verify-web-artifact.py "$(git rev-parse HEAD)" Web/Controller/dist
python3 -m unittest discover -s Tests/CI -v
swift test
```

On macOS, run `scripts/install-xcodegen.sh`, `xcodegen generate`, then the relevant `xcodebuild` command from the workflow.

## Cache verification

1. A clean run is one where the Actions cache reports a miss. Confirm the workflow builds and tests successfully.
2. Rerun the exact commit to exercise exact-key warm caches. Confirm checksum verification and all tests pass.
3. Change `package-lock.json`, `Package.swift`, `project.yml`, Xcode version, scheme or relevant source and confirm the corresponding key changes.
4. If a cache appears corrupt, delete only that named Actions cache or change its version prefix. All jobs must fall back to a clean build.

## Artifact failures

- Missing manifest: rebuild the bundle; do not synthesize a manifest.
- SHA mismatch: verify the artifact name and checkout ref; never override the expected SHA.
- Checksum mismatch: discard and rebuild the artifact.
- Visual DerivedData incompatibility: remove the reusable visual artifact and rerun its native build; do not use `test-without-building` against another Xcode/runtime/configuration.

## Release retry

TestFlight is serialized and never cancels an active release. A manual retry must target `main`. The workflow revalidates trust, rebuilds the browser bundle in the trusted workflow and uses the workflow run attempt in the Apple build number, preserving idempotent retry behavior.

## Rollback

Revert the CI optimization commit or PR with a normal revert commit. Do not delete recovery branches, change branch protection, or reuse PR artifacts for release. If only artifact reuse is implicated, restore local web builds in each native job first while retaining the classifier and stable gates.

Physical-device acceptance is separate from CI and must remain open until actual iPhone, iPad and Apple TV testing is documented.
