# CI/CD follow-up measurements, December 7, 2026

This is a follow-up to the [December 2 baseline](BASELINE.md) for #86. It uses existing Actions runs only. No warm-up jobs, paid runners, or scheduled workflows were added.

## Full pull-request validation

The three completed full regular CI runs on consecutive #88 revisions after the #92 cache rollout are one same-PR cohort, not three independent PRs. These were Swift/protocol/animation changes, not docs-only or React-only changes.

| #88 regular run | Required green | Initial wait | macOS runner time | iOS build job | tvOS build job |
| --- | ---: | ---: | ---: | ---: | ---: |
| [47459708960](https://github.com/ericdalling/jokers-and-marbles/actions/runs/47459708960) | 10.85 min | 2 s | 10.62 min | 4.50 min | 4.98 min |
| [47462980085](https://github.com/ericdalling/jokers-and-marbles/actions/runs/47462980085) | 6.70 min | 3 s | 10.25 min | 5.23 min | 3.70 min |
| [47534023156](https://github.com/ericdalling/jokers-and-marbles/actions/runs/47534023156) | 7.35 min | 3 s | 12.57 min | 5.13 min | 6.05 min |

Required-green time runs from workflow creation to completion of `Required merge gate`, excluding any release job. Initial wait is workflow creation to the first plan job starting, not time between stages. macOS time adds actual start-to-finish durations of Swift rules and both native jobs; it is not a billing estimate. Use the Actions jobs API for timestamps and step durations, and logs to distinguish cache misses from hits. Identify the exact head, event, path class, runner/Xcode, attempt, and whether visual validation was requested before comparing samples.

The observed median was **7.35 minutes** to regular green and **10.62 macOS minutes**, versus **8.38** and **14.31** in the historical baseline (about 12% and 26% lower, respectively). Treat the direction as provisional: the old sample was broader and the after sample comes from one PR. One run also exceeded the 10-minute target. This does not establish the 30% improvement target, P95, React-only latency, time-to-first-failure, or a meaningful retry rate.

The three uncancelled full visual #88 attempts in this cohort yielded two failures and one success; five additional visual workflow invocations were cancelled, including intentional draft/ready handoffs. Do not count them as eight independent full visual attempts. The [passing requested visual run](https://github.com/ericdalling/jokers-and-marbles/actions/runs/47534033822) took **20.72 minutes** and **41.18 macOS runner minutes**. Its iPad capture job alone took about 14.4 minutes. This is slower than the 15-minute visual target and is not an improvement over the older visual median. It is a separate run, not the routine regular-CI wait; PRs that require visual evidence still need it before merge.

## What cache reuse saves

- The [first main run with the #92 keys](https://github.com/ericdalling/jokers-and-marbles/actions/runs/47455058553) missed both native Swift source caches and both generated-branding caches. It built successfully, and a native job saved the new entries. The branding generation step took 30–31 seconds per platform.
- [Warm #88 PR CI](https://github.com/ericdalling/jokers-and-marbles/actions/runs/47534023156) restored npm, Playwright Chromium, SwiftPM and both native Swift source and branding caches. Both native jobs in the [warm main run](https://github.com/ericdalling/jokers-and-marbles/actions/runs/47536578498) also hit the source and branding keys; branding restored in 1–3 seconds, Pillow installation was skipped, and the verification step rounded to 0 seconds. Warm and cold are not otherwise controlled measurements.
- The native simulator build step still took about **4.7–5.6 minutes** per target on the final PR and **4.7–5.0 minutes** on main. XcodeGen installation and the regular browser bundle build took seconds. The source cache avoids downloads, not recompilation of Swift packages. The longest native build and the time before it remain the places to investigate; a larger cache is not yet justified by these samples.

## Trusted release evidence

[Main CI for #88](https://github.com/ericdalling/jokers-and-marbles/actions/runs/47536578498) passed on `d00145131412d236878072e1252445562d8cfb3c` and both iOS/iPadOS and tvOS were verified for internal TestFlight build **0.1.0 (237.0.1)** in [the downstream TestFlight run](https://github.com/ericdalling/jokers-and-marbles/actions/runs/47537262533). Both release jobs hit their Swift dependency cache. The release workflow took 10m 36s; the full interval from main CI creation to release workflow completion was 17m 31s. That includes Apple verification and is not an isolated Apple processing duration. [The #89 release](https://github.com/ericdalling/jokers-and-marbles/actions/runs/47460490004) took 13m 19s downstream; the intervening failed uploads before #89 are not silently treated as slow successes.

## Still open

Keep #86 open. Collect at least ten comparable samples where naturally available, separated by change class and cache state. Capture first failed actionable check and all applicable green gates separately; report cancelled and retried jobs with denominators. Use actual visual-required PRs and normal trusted releases, not artificially generated jobs. Regular CI, visual review and TestFlight reuse the browser bundle *within* their trust/workflow boundary but still build separately; sharing safe pre-merge evidence across regular and visual workflows remains a possible experiment, with no reuse of PR artifacts in release jobs. Preserve physical acceptance as a separate gate.
