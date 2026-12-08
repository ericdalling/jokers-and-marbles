# CI architecture and validation matrix

## Trust and artifact flow

The production browser bundle is built once per workflow and source revision with locked npm dependencies. Its manifest records the source SHA, Node/npm versions, input hashes and every output checksum. Regular CI makes the verified browser artifact available before unit and end-to-end tests finish. Native simulator builds and browser tests consume that same bundle in parallel. The browser tests regenerate source artwork needed by unit tests, not a second production bundle. Both jobs verify the artifact.

Pull-request artifacts never cross into a credentialed release job. TestFlight starts only from a successful trusted `main` workflow, checks out that exact commit without persisted credentials, verifies it is an ancestor of `origin/main`, builds a new trusted browser artifact and verifies it independently in each archive job.

## Change matrix

| Change class | Web unit/E2E | Swift/rules | iOS + tvOS build | Visual | Asset geometry | Release-sensitive |
| --- | --- | --- | --- | --- | --- | --- |
| Documentation only | — | — | — | — | — | — |
| React UI/style | Yes | — | Yes | Yes | — | — |
| Shared artwork/assets | Yes | Yes | Yes | Yes | Yes | — |
| Swift gameplay | — | Yes | Yes | when public UI/animation path | — | — |
| Protocol/animation | Yes | Yes | Yes | Yes | — | — |
| Build/workflow infrastructure | Yes | Yes | Yes | Yes | Yes | Yes |
| Release infrastructure | Yes | Yes | Yes | Yes | Yes | Yes |
| Mixed or unknown | Union/full | Union/full | Union/full | Union/full | Union/full | Union/full |

Rename and delete paths are included. Unknown paths fail closed to full validation. React changes still build both native hosts because the bundle is an embedded application resource.

## Stable gates

`Required merge gate` and `Required visual gate` always run. Each compares the classifier plan with actual dependency job results. The regular gate requires the plan itself to succeed, as well as both the bundle and browser test branches whenever applicable. A required job that is missing, skipped, cancelled or unsuccessful fails the gate; an expensive job that unexpectedly ran also fails, making scheduling regressions visible.

## Cache keys

- npm: lockfile plus Node version through `setup-node`.
- Playwright: OS, architecture and pinned Playwright 1.65.1.
- SwiftPM: OS, architecture and `Package.swift`.
- Native Swift source downloads: OS, architecture, selected Xcode and package/project inputs. CI does not cache compiled DerivedData across revisions. Regular, visual and trusted release caches have separate namespaces.
- Generated app branding in regular native CI: OS, architecture, generator, dependency requirements and source icon. Missing files fall back to regeneration; Pillow downloads have a separate dependency-keyed cache.
- XcodeGen: pinned 2.49.0 binary, verified against the upstream SHA-256 digest before execution.

Signing keys, App Store Connect credentials, archives and private data are never cached.
