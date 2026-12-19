#!/usr/bin/env python3
"""Move the audit-only raw candidate declaration bodies out of an existing bank.

Applies the rule of build_reference_sp2_bank.split_candidate_audit (PR #1895)
to a bank that was built before it, in place, without the original client
files: every action JSON keeps its raw candidates' identity only and the five
literal body fields go to bank/audit/raw_candidates/<sha>.json plus the index
bank/audit/raw_candidates.json, exactly as the builder now writes them.

Byte identity with a fresh build: the builder writes sorted JSON whose
integer-keyed dicts are ordered numerically, so re-sorting parsed text would
reorder them. This tool keeps the file's own key order instead; every input
file is first checked to re-serialize to its exact bytes, so the output is
what the builder writes for the same record. The manifest and the
manifest.actions-only.json written by add_static_pictures.py get the new
action SHA-256s, everything else stays byte-identical.

  slim_bank_candidates.py --bank <bank dir> [--config <current523_source_bank.json>]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_reference_sp2_bank as builder  # noqa: E402

MANIFESTS = ("manifest.json", "manifest.actions-only.json")


def ordered_bytes(value) -> bytes:
    """The builder's json_bytes format without re-sorting (file order kept)."""
    return (json.dumps(value, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_exact(path: Path):
    body = path.read_bytes()
    value = json.loads(body)
    builder.require(ordered_bytes(value) == body, f"{path}: not in the builder's JSON form; refusing to rewrite")
    return body, value


def replace_file(path: Path, body: bytes) -> None:
    temporary = path.with_name(path.name + ".slim-tmp")
    with temporary.open("xb") as stream:
        stream.write(body)
    temporary.chmod(0o600)
    os.replace(temporary, path)


def slim_bank(bank: Path) -> dict:
    bank = bank.resolve()
    builder.require((bank / "manifest.json").is_file(), "bank/manifest.json is required")
    builder.require(not (bank / "audit").exists(), "bank already has audit/: it is slim or partly processed")
    manifests = {}
    for name in MANIFESTS:
        if (bank / name).is_file():
            manifests[name] = read_exact(bank / name)
    _, manifest = manifests["manifest.json"]
    builder.require(manifest.get("kind") == "current523_reference_sp2_action_bank", "not a reference SP2 bank")
    changed, audit_files, audit_index = {}, {}, {}
    actions = before_bytes = after_bytes = 0
    for actor, entries in manifest["actors"].items():
        for action, entry in entries.items():
            path = bank / entry["path"]
            body, record = read_exact(path)
            builder.require(sha(body) == entry["sha256"], f"{entry['path']}: SHA-256 differs from the manifest")
            actions += 1
            slim, candidates = builder.split_candidate_audit(record)
            if candidates is None:
                continue
            audit_body = ordered_bytes({"raw_candidate_declarations": candidates, "schema": builder.CANDIDATE_AUDIT_SCHEMA})
            audit_sha = sha(audit_body)
            audit_files.setdefault(audit_sha, audit_body)
            audit_index.setdefault(actor, {})[action] = audit_sha
            new_body = ordered_bytes(slim)
            changed[entry["path"]] = (entry["sha256"], new_body)
            before_bytes += len(body)
            after_bytes += len(new_body)
    # Write the audit store first: a failure leaves the bank untouched.
    store = bank / "audit" / "raw_candidates"
    store.mkdir(parents=True, mode=0o700)
    for audit_sha, body in audit_files.items():
        builder.write_file(bank, f"audit/raw_candidates/{audit_sha}.json", body)
    if audit_index:
        builder.write_file(bank, "audit/raw_candidates.json", builder.json_bytes({
            "schema": builder.CANDIDATE_AUDIT_SCHEMA, "omitted_keys": list(builder.CANDIDATE_AUDIT_KEYS),
            "files": {key: {"path": f"audit/raw_candidates/{key}.json", "bytes": len(body)} for key, body in sorted(audit_files.items())},
            "actions": audit_index}))
    for relative, (_, body) in changed.items():
        replace_file(bank / relative, body)
    shas = {relative: sha(body) for relative, (_, body) in changed.items()}
    results = {}
    for name, (_, value) in manifests.items():
        updated = 0
        for entries in value.get("actors", {}).values():
            for entry in entries.values():
                if entry.get("path") in shas:
                    old = changed[entry["path"]][0]
                    builder.require(entry["sha256"] == old, f"{name}: {entry['path']} pin differs from manifest.json")
                    entry["sha256"] = shas[entry["path"]]
                    updated += 1
        body = ordered_bytes(value)
        replace_file(bank / name, body)
        results[name] = {"sha256": sha(body), "updated_actions": updated}
    return {"actions": actions, "slimmed_actions": len(changed), "audit_files": len(audit_files),
            "action_bytes_before": before_bytes, "action_bytes_after": after_bytes,
            "audit_bytes": sum(len(body) for body in audit_files.values()), "manifests": results}


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--bank", type=Path, required=True)
    args = parser.parse_args(argv)
    print(json.dumps(slim_bank(args.bank), ensure_ascii=False, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
