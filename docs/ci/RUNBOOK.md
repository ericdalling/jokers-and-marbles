# CI/CD operations and rollback

## Local reproduction

```bash
scripts/build-web-artifact.sh "$(git rev-parse HEAD)"
python3 scripts/verify-web-artifact.py "$(git rev-parse HEAD)" Web/Controller/dist
python3 -m unittest discover -s Tests/CI -v
swift test
```

On macOS, run `scripts/install-xcodegen.sh`, `xcodegen generate`, then the relevant `xcodebuild` command from the workflow.

## Fast PR checks and on-demand visual review

Work in a draft PR. Each push runs normal CI, with the classifier selecting the needed web, Swift, asset and native checks. The Visual review workflow only runs its lightweight plan/gate on routine PR events. For UI, movement, protocol, assets and other changes classified as visual, the draft gate passes with a non-blocking warning that evidence has not yet been requested. A green draft status confirms that CI deferred visual review, not that visual tests ran. A ready (non-draft) PR with new visual-sensitive changes must request fresh evidence before its gate can pass.

When the exact revision is ready to merge, select **Ready for review**. This launches all planned simulator captures in the PR's merge context. For an already-ready PR (or after another push), convert it to draft first, then select **Ready for review**. A new push does not carry over a previous green visual gate. Before merging, verify the visual and regular gates for the current revision and that the base has not moved since validation. For unrelated changes the visual gate passes without starting any Mac runners.

Use **Actions → Visual review → Run workflow** for an occasional full regression run on a chosen ref. Such a run does not replace the PR's own visual gate. There are no scheduled runs. Branch enforcement, if enabled, should require both gates; if not, verify both before merging rather than relying on the Merge button.

## Simulator architecture

CI simulator builds and the downloadable unsigned simulator apps target ARM64 (Apple silicon Macs). Intel simulator binaries are not produced. CI checks the executable architecture before uploading each simulator app. This does not change the signed iOS and tvOS device archives or TestFlight.

Use the Xcode build timing summary to compare equivalent simulator jobs on the same source, SDK and runner image. Report elapsed time separately from runner queue and note whether the cache was cold, fallback or exact. The first run under a new simulator cache key is expected to be cold.

## Cache verification

Native and visual builds cache Swift package repository downloads, not multi-hundred-megabyte compilation intermediates. Keys include runner architecture, Xcode version, and dependency definitions and resolution files when present. Native app branding uses an exact cache keyed by artwork, generator, and pinned Pillow requirements; missing output falls back to generation. Pillow downloads have a separate cache for that fallback. TestFlight remains independent.

1. A clean run is one where the Actions cache reports a miss. Confirm the workflow builds and tests successfully.
2. Rerun the exact commit to exercise exact-key warm caches. Confirm checksum verification and all tests pass.
3. Change `package-lock.json`, `Package.swift`, `project.yml`, Xcode version, scheme or relevant source and confirm the corresponding key changes.
4. If a cache appears corrupt, delete only that named Actions cache or change its version prefix. All jobs must fall back to a clean build.

## Artifact failures

- Missing manifest: rebuild the bundle; do not synthesize a manifest.
- SHA mismatch: verify the artifact name and checkout ref; never override the expected SHA.
- Checksum mismatch: discard and rebuild the artifact.
- Visual DerivedData incompatibility: remove the reusable visual artifact and rerun its native build; do not use `test-without-building` against another Xcode/runtime/configuration.

## Docs-only main pushes

An ordinary single-parent fast-forward push to main can take the short path only when its exact before-to-after diff adds or edits regular Markdown files in the small allowlist (`README.md` and top-level `docs/ci/*.md`). Deletes, renames, mode changes, workflow changes, empty diffs and ambiguous push histories use the full existing main path. PR classification and visual checks are unchanged.

The required merge gate still runs. Only its successful docs-only main receipt from the exact upstream Actions run attempt suppresses the automatic TestFlight archive and upload. No PR artifact is downloaded into TestFlight. Missing or unreadable receipts fall back to the ordinary trusted release. There is no unsigned simulator prerelease for the short path, since native builds are skipped. Check the main gate and the downstream TestFlight summary to verify a short-path push. Use a real docs merge rather than spending runners on a synthetic GitHub push.

## Release retry

TestFlight is serialized and never cancels an active release. A manual retry must target `main`. The workflow revalidates trust, rebuilds the browser bundle in the trusted workflow and uses the workflow run attempt in the Apple build number, preserving idempotent retry behavior.

## Rollback

Revert the CI optimization commit or PR with a normal revert commit. Do not delete recovery branches, change branch protection, or reuse PR artifacts for release. If only artifact reuse is implicated, restore local web builds in each native job first while retaining the classifier and stable gates.

Physical-device acceptance is separate from CI and must remain open until actual iPhone, iPad and Apple TV testing is documented.

## Manual cross-device movement check

The browser animation uses a controlled clock in automated tests. Do not gate merges on real-time frame timestamps across browsers and hosted simulators. For synchronized movement changes, try the resulting TestFlight build on Apple TV and iPad hosts with a phone browser controller. Compare a multi-hole move and a capture on the host and browser, then reconnect a browser during movement and check that it catches up to the same board.
