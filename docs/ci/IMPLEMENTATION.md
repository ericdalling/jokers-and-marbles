# Priority 2.25 implementation checklist and decision log

This file is the durable resume point for issue #86.

## Checklist

- [x] Capture 10-run PR CI and visual baselines; identify critical path.
- [x] Cancel superseded PR validation without cancelling trusted releases.
- [x] Pin and checksum XcodeGen; add npm, Playwright, SwiftPM and native caches.
- [x] Build immutable React artifacts once per workflow and verify provenance in consumers.
- [x] Build iOS visual products once for iPhone/iPad capture; use `test-without-building` for iPad.
- [x] Add dependency-aware classification and fail-closed stable gates with regression tests.
- [x] Preserve parallel iOS/tvOS TestFlight archives while building React once in trusted context.
- [x] Verify successful cold and warm runs for the #92 native source/branding keys; broad cache hit-rate and controlled comparisons remain open.
- [ ] Expand the [initial after measurements](AFTER.md) to enough comparable samples and report cancellation/retry rates.
- [ ] Merge all implementation PRs and verify `main`.
- [x] Verify iOS/iPadOS and tvOS on TestFlight build 237.0.1 ([release evidence](AFTER.md#trusted-release-evidence)).
- [ ] Update issue #86 and roadmap #8; keep physical acceptance open.

## Decisions

- 2026-12-02: Treat the native simulator builds, not React compilation or XcodeGen installation, as the measured PR critical path.
- 2026-12-02: Keep release artifacts inside a trusted `workflow_run`; never consume pull-request artifacts with signing credentials.
- 2026-12-02: Use exact artifact manifests rather than relying on artifact names alone.
- 2026-12-02: Documentation-only changes may skip executable validation, while unknown and mixed changes fail closed.
- 2026-12-02: Preserve separate physical-device acceptance even after simulator, integration and TestFlight evidence is green.
