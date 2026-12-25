# TWILIGHT GitHub Actions consolidation — 2026-10-28

> **2026-12-08 update (CI slimming).** The five manual-only audits
> (`godot-validate`, `twilight-integration-validate`, `main-debug-audit`,
> `ci-consolidated-preflight`, `godot-import-cache-contract`) had not run for a
> month and were moved verbatim to `docs/ci/workflow-archive-20261208/`.
> `cancel-superseded-pr-ci.yml` no longer starts a runner on every PR push:
> every PR workflow cancels its own superseded run through `concurrency`
> (now enforced by `tools/ci_workflow_policy.py`, which the core gate runs).
> The core gate splits its shared checks into two ordered lanes (three lanes made a timing-sensitive UI cache test flaky on 4 vCPUs)
> (`tools/ci_core.py --shared-lanes`); every lane after the first runs on its
> own stage copy with a fresh profile per check. The section below is history.

Active workflows: **10** in `.github/workflows`. Previous complete workflow
snapshot: `docs/ci/workflow-archive-20261028/` (**84 original YAML files**,
unchanged Git blob identities; no gameplay assets copied).

The prior 84 workflows frequently created dozens of simultaneous resource
imports, despite one successful run measuring 3,867,700,560 imported bytes and
774 seconds. The archived workflows are **not** executed by GitHub Actions.

## Kept
- `resource-integrity.yml`: tracked source/asset/attribution integrity.
- `ci-consolidated-preflight.yml`: offline CI contracts and focused map,
  inventory, rendering-resource, animation metadata and source verification.
- `godot-validate.yml`: real Godot smoke, world/physics and trusted-main PNG
  importer cache publishing after successful validation.
- `twilight-integration-validate.yml`: full runtime/discovered Godot test suite,
  including UI, combat, maps, shops, monster systems and existing gameplay tests.
- `animation-presentation-validate.yml`: actual eight-direction animation,
  presentation, sprite audits and real captures when related code changes.
- `twilight-android-playtest-apk.yml`: real Android ARM64 export for game changes.
- `l1j-runtime-validate.yml`: L1J integration; Linux on PR, Windows available
  for explicitly requested full manual validation.
- `godot-import-cache-contract.yml`: focused, fast importer/cache contract.
- `main-debug-audit.yml`: **manual only** deeper four-way debug. Ordinary PR
  runtime assertions are already covered by integration.
- `cancel-superseded-pr-ci.yml`: cancel obsolete PR commit runs only.

## Coverage boundaries
Game test scripts remain in `tests/` and the full test runner discovers them.
The consolidated preflight explicitly runs source and map/asset unit checks.
Legacy one-time production/review/recovery jobs whose behavior cannot be safely
automated without their prior context remain archived, **not silently claimed
as completed**. They must be explicitly reviewed before being reintroduced.

Importer caches are untrusted on PRs for publishing: only a successful trusted
`main` Godot run can write the four PNG cache shards. Every PR still performs
its own actual engine import, runtime assertions and failure reporting.

## Phone-like pictures and measurements (2026-12-24)
A PC run draws the original UI and the characters with screen copies and the
world at full size; an Android phone does neither. Use `--phone-drawing` for
every picture or drawing measurement that is meant to show the phone:

```
xvfb-run -a -s "-screen 0 2000x897x24" godot --path . --resolution 2000x897 \
  --rendering-method gl_compatibility --script res://tests/<test>.gd -- \
  --source523-pack=<pack> --phone-drawing
```

It works in every test that loads `tests/qa_class_selection.gd`; others call
`tests/support/phone_drawing.gd` `apply()` before Main. The log then says
`PHONE_DRAWING on`. `--android-blend` sets the UI blends alone: with it,
names and damage numbers came out as solid boxes at 2000x897, which the full
phone setup does not draw. Neither replaces a check on a real phone. What the
switch does not cover is listed at the top of `phone_drawing.gd`.
