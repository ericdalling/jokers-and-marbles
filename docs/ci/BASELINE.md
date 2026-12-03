# CI/CD performance baseline

Baseline captured 2026-12-02 before Priority 2.25 changes. Durations come from the GitHub Actions run and job timestamps, not estimates. Queue time is reported separately. Apple processing time is external and is not included in CI duration.

## Pull-request CI

Ten successful, comparable `Build, test and release` pull-request runs were sampled (runs 46786124877 through 46224116440).

| Metric | Sample | P50 | P95 |
| --- | ---: | ---: | ---: |
| Required-green workflow wall time | 10 | 8.38 min | 12.70 min |
| Initial runner queue | 10 | 0.05 min | 0.38 min |
| macOS runner consumption per run | 10 | 14.31 min | 17.38 min |
| Linux runner consumption per run | 10 | 0.79 min | 0.93 min |
| iOS simulator build | 10 | 6.93 min | 8.35 min |
| tvOS simulator build | 10 | 6.89 min | 9.20 min |
| Swift test job | 10 | 0.99 min | 1.12 min |
| Browser build/test job | 10 | 0.79 min | 0.93 min |

Nearest-rank P95 is used. The critical path is either native simulator build. In representative run 46786124877, compilation consumed 430–440 seconds per platform while React compilation took 4–7 seconds and Homebrew XcodeGen installation took 7 seconds.

## Visual validation

Ten successful, comparable `Visual review` pull-request runs were sampled.

| Metric | Sample | P50 | P95 |
| --- | ---: | ---: | ---: |
| Workflow wall time | 10 | 19.93 min | 33.85 min |
| Total macOS runner consumption | 10 | 36.03 min | 44.50 min |
| iPhone job | 10 | 17.22 min | 19.48 min |
| iPad job | 10 | 12.27 min | 18.97 min |
| tvOS job | 10 | 6.46 min | 7.98 min |

The critical path is iPhone native/browser integration, with repeated native compilation on all three device jobs. The previous workflow also built the current React bundle three times and the base React bundle once inside the iPad job.

## Release lifecycle

The Priority 2 card lifecycle rebuilt React 11 times, installed XcodeGen via Homebrew 7 times, performed 7 simulator compilations and then performed 2 signed archives. Representative evidence:

- PR CI: run 46786124877
- Visual review: run 46786124899
- Main CI: run 46788648476
- TestFlight: run 46789796715

There are fewer than ten recent, directly comparable successful TestFlight runs with identical workflow structure, so no release P50/P95 is claimed. Run 46789796715 took 18.58 minutes of CI wall time after main CI; this includes upload and polling but cannot isolate Apple processing from the available run-level timestamp alone.

## Baseline limitations

- GitHub does not expose cache-hit history for steps that did not previously use explicit caches, so the pre-change cache hit rate is unknown rather than zero.
- Cancelled and failed runs are excluded from duration percentiles; their rates are reported in the final after report.
- Physical-device acceptance is outside this measurement and remains open.
