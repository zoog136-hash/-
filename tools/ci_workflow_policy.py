#!/usr/bin/env python3
"""Fail-closed TWILIGHT Actions consolidation contract.

All historical workflow YAMLs are archived verbatim outside .github/workflows.
A change may not silently re-expand the active workflow fanout.
"""
from __future__ import annotations

import argparse
from pathlib import Path

ACTIVE = frozenset({
    "cancel-superseded-pr-ci.yml",  # artifact pruning only (schedule/manual)
    "resource-integrity.yml",
})
ARCHIVE = Path("docs/ci/workflow-archive-20261028")
ARCHIVED_COUNT = 79
# Manual-only audits removed from .github/workflows on 2026-12-08 (unrun for a
# month). Kept verbatim here; copy one back to run it again.
MANUAL_ARCHIVE = Path("docs/ci/workflow-archive-20261208")
MANUAL_ARCHIVED = frozenset({"godot-validate.yml", "twilight-integration-validate.yml",
                             "main-debug-audit.yml", "ci-consolidated-preflight.yml",
                             "godot-import-cache-contract.yml"})
# Workflows added after the 84 -> 10 consolidation. Each must be listed here
# explicitly (never silently) and must stay path-filtered so it does not run on
# every pull request.
POST_CONSOLIDATION = frozenset({"auto-hunting523-validate.yml", "twilight-android-playtest-apk.yml",
                                # complete-523 client tool unit tests (#315, #318)
                                "client523-source-tool.yml", "client523-ui-tool.yml",
                                "source-sp2-compositor.yml",
                                # optional core run with the original 523 pack (manual/nightly)
                                "core-source523-pack.yml",
                                # optional parse of the merged tree on every push to main
                                "gd-parse-main.yml",
                                # optional game-pack usage trace and missing-member gate (tools/pack)
                                "pack-usage-trace.yml",
                                # manual only: keep a sealed playtest build under a fixed release
                                "preserve-sealed-release.yml"})
# User-approved required merge gates (2026-11-02 transition policy, AGENTS.md,
# docs/CI_TRANSITION_POLICY.md) plus the focused exchange check. They run on
# every pull request to main, so they are exempt from the path-filter rule only.
REQUIRED_GATES = frozenset({"core-transition-validate.yml", "frozen-exchange-validate.yml"})


def check(root: Path) -> dict[str, int]:
    paths = root / ".github/workflows"
    current = {p.name for p in paths.glob("*.yml")} | {p.name for p in paths.glob("*.yaml")}
    allowed = ACTIVE | POST_CONSOLIDATION | REQUIRED_GATES
    if not ACTIVE <= current or not current <= allowed:
        raise ValueError(f"Unexpected active CI workflows: {sorted(current ^ allowed)}")
    for name in current & POST_CONSOLIDATION:
        text = (paths / name).read_text(encoding="utf-8")
        trigger = text.split("jobs:", 1)[0]
        if "pull_request:" in trigger and "paths:" not in trigger:
            raise ValueError(f"{name} must stay path-filtered, not run on every PR")
    for name in current:
        trigger = (paths / name).read_text(encoding="utf-8").split("jobs:", 1)[0]
        if "pull_request:" in trigger and "concurrency:" not in trigger:
            raise ValueError(f"{name} must cancel superseded PR runs with a concurrency group")
    for name in REQUIRED_GATES:
        if name not in current:
            raise ValueError(f"Required merge gate workflow missing: {name}")
        trigger = (paths / name).read_text(encoding="utf-8").split("jobs:", 1)[0]
        if "pull_request:" not in trigger or "paths:" in trigger:
            raise ValueError(f"{name} must run on every pull request")
    archive = root / ARCHIVE
    historical = {p.name for p in archive.glob("*.yml")} | {p.name for p in archive.glob("*.yaml")}
    # 84 workflows were archived at consolidation; the five PR122 authoring
    # workflows were removed with the PR122 pipeline on 2026-11-07.
    if len(historical) != ARCHIVED_COUNT:
        raise ValueError(f"Expected all {ARCHIVED_COUNT} archived source workflows, found {len(historical)}")
    manual = {p.name for p in (root / MANUAL_ARCHIVE).glob("*.yml")}
    if manual != MANUAL_ARCHIVED or not current.isdisjoint(manual):
        raise ValueError(f"Manual audit archive mismatch: {sorted(manual ^ MANUAL_ARCHIVED)}")
    return {"active_workflows": len(current), "archived_workflows": len(historical) + len(manual),
            "post_consolidation_workflows": len(current & POST_CONSOLIDATION),
            "required_gate_workflows": len(current & REQUIRED_GATES)}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("."))
    args = parser.parse_args()
    print("TWILIGHT_CI_CONSOLIDATION_OK", check(args.root.resolve()), flush=True)


if __name__ == "__main__":
    main()
