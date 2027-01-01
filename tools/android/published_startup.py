#!/usr/bin/env python3
"""Prepare a compatible OTA using the exact startup ZIPs already hosted on Twm."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
from zipfile import BadZipFile, ZipFile

import startup_ota as ota
from build_startup_bake_reuse import approved_indexes, read_pinned_archive, read_verified_cache
from build_startup_bakes import CHUNK, INDEX, REQUIRED

SCHEMA = "twilight.current523.published-seed-reuse.v1"
TAG = re.compile(r"startup-523\.[1-9][0-9]{0,7}")
ADDON_NAME = re.compile(r"[a-z][0-9]{1,4}")
ADDON_FILE = re.compile(r"twilight523-addon-[a-z0-9-]{1,64}\.zip")
MAX_ADDON_FILES = 12
MAX_PIN = 4096  # startup_bake_pack.gd reads no larger receipt


def read_apk_receipt(apk_path, apk_sha, shell):
    if not ota.is_sha(apk_sha) or ota.sha256(apk_path) != apk_sha:
        raise ValueError("prepared APK SHA-256 does not match the authorized artifact")
    with ZipFile(apk_path) as apk:
        members = {}
        for item in apk.infolist():
            if not item.filename.startswith("assets/") or item.is_dir():
                continue
            name = item.filename.removeprefix("assets/")
            if name == "_cl_" or name.startswith("dexopt/"):
                continue
            if name in members:
                raise ValueError("duplicate APK asset")
            members[name] = item
        receipt = {}
        for name, item in members.items():
            if name in {ota.BUILD_INFO, ota.SEED}:
                if not 2 <= item.file_size <= 4096:
                    raise ValueError("invalid prepared APK metadata size")
                receipt[name] = apk.read(item)
        if receipt.keys() != {ota.BUILD_INFO, ota.SEED} or shell.members.keys() != members.keys():
            raise ValueError("Android verification shell is missing the exact prepared APK assets")
        for name, (size, digest) in shell.members.items():
            if size != members[name].file_size or ota.digest(apk.read(members[name])) != digest:
                raise ValueError(f"Android verification shell differs from the prepared APK: {name}")
    return receipt[ota.SEED]


def check_addon(addon):
    """The add-on the loading screen asks for: its short name and ZIP names."""
    if (not isinstance(addon, dict) or set(addon) != {"name", "files"} or not isinstance(addon["name"], str)
            or not ADDON_NAME.fullmatch(addon["name"]) or not isinstance(addon["files"], list)
            or not 0 < len(addon["files"]) <= MAX_ADDON_FILES or len(set(map(str, addon["files"]))) != len(addon["files"])
            or not all(isinstance(name, str) and ADDON_FILE.fullmatch(name) for name in addon["files"])):
        raise ValueError("invalid startup add-on name")
    return addon


def named_addon(name, report, raw):
    """`report` is addon_pack_report.json of the add-on that carries exactly
    the startup archives of the receipt `raw`."""
    if not isinstance(report, dict) or not isinstance(report.get("parts"), list) or not isinstance(report.get("startup"), list):
        raise ValueError("invalid add-on report")
    if sorted(map(str, report["startup"])) != sorted(row["index_sha256"] for row in json.loads(raw)["archives"]):
        raise ValueError("the add-on does not carry this startup archive")
    return check_addon({"name": name, "files": [part.get("file") if isinstance(part, dict) else None for part in report["parts"]]})


def check_payloads(path, files):
    """The stored bytes of every product are the ones the index lists, in the
    pieces the installer reads, and the archive holds nothing else."""
    with ZipFile(path) as bundle:
        members = {item.filename: item for item in bundle.infolist()}
        expected = {INDEX}
        for name, row in files.items():
            length = row.get("stored_bytes", row["bytes"])
            digest = hashlib.sha256()
            for part in range((length + CHUNK - 1) // CHUNK):
                member = f"data/{name}/{part}"
                expected.add(member)
                size = min(CHUNK, length - part * CHUNK)
                if member not in members or members[member].file_size != size:
                    raise ValueError(f"startup archive lacks the listed product: {name}")
                digest.update(bundle.read(members[member]))
            if digest.hexdigest() != row.get("stored_sha256", row["sha256"]):
                raise ValueError(f"startup archive product differs from its index: {name}")
        if members.keys() != expected or len(bundle.infolist()) != len(expected):
            raise ValueError("startup archive holds members its index does not list")


def merged_archives(indexes):
    """What the archives hold together. A later archive (the changed products
    of a base seed that phones already have) replaces the earlier contents of a
    name. The same contents twice are refused: startup_bake_pack.gd rejects a
    whole proof that lists a name in two archives, and selection_proof() lists
    every archive that holds the current contents."""
    merged = {}
    held = set()
    for files in indexes.values():
        for name, row in files.items():
            contents = (name, row["bytes"], row["sha256"])
            if contents in held:
                raise ValueError(f"overlapping published startup archives: {name} has the same contents twice")
            held.add(contents)
            merged[name] = row
    return merged


def published_archives(raw, directory, tag, addon=None):
    if not TAG.fullmatch(tag):
        raise ValueError("expected the existing Twm startup-523.N release tag")
    pin = json.loads(raw)
    if not isinstance(pin, dict) or set(pin) != {"schema", "source", "archives"}:
        raise ValueError("expected the receipt embedded in the prepared APK")
    approved_indexes(raw, pin["source"])
    indexes = {}
    for position, archive in enumerate(pin["archives"], 1):
        path = directory / f"twilight523-startup-{position:02d}.zip"
        index, files = read_pinned_archive(path, archive)
        check_payloads(path, files)
        indexes[index] = files
    # The game counts the rows of the proof: one per name, not the replaced ones.
    merged = merged_archives(indexes)
    if (len(merged) > ota.MAX_FILES or sum(row["bytes"] for row in merged.values()) > ota.MAX_PAYLOAD
            or not REQUIRED <= merged.keys()):
        raise ValueError("incomplete or oversized published startup data")
    named = {"addon": check_addon(addon)} if addon is not None else {}
    encoded = ota.encode({**pin, "release_tag": tag, **named})
    if len(encoded) > MAX_PIN:
        raise ValueError("startup receipt exceeds game bounds")
    return encoded, indexes


def selection_proof(indexes, candidate):
    proof = {}
    for index, previous in indexes.items():
        rows = {}
        for name, old in previous.items():
            new = candidate.get(name)
            if new is not None and (new["bytes"], new["sha256"]) == (old["bytes"], old["sha256"]):
                rows[name] = {**new, "previous_key": old["key"]}
        if rows:
            proof[index] = rows
    names = set()
    for rows in proof.values():
        ota.check_rows(rows, names, allow_equal=True)
    if not REQUIRED <= names:
        raise ValueError("an important startup model differs from the published archive")
    return proof


def verify_final(plain, final, pin, proof):
    # The two exports may order Godot's class and UID caches differently
    # (startup_ota.ORDER_FREE); every entry and every other byte must match.
    expected = {**plain.members, ota.SEED: (len(pin), ota.digest(pin)), ota.PROOF: (len(proof), ota.digest(proof))}
    if not ota.same_except_cache_order(final, expected, plain) or final.metadata.get(ota.SEED) != pin or final.metadata.get(ota.PROOF) != proof:
        raise ValueError("final PCK differs from the tested runtime or verified startup metadata")


# Mirrors scripts/boot/source523_pack.gd _startup_source_key: presentation
# sections (lobby, guardian523) are not part of the startup key.
KEY_SECTIONS = ("bank", "images", "maps", "tiles", "ui", "ui_icons", "world_links", "world_map",
                "equipment_smelt", "equipment523")
BINDINGS = "selection_bindings"


def section_of(descriptor, addons, section):
    added = addons.get(section)
    if isinstance(added, dict) and ota.is_sha(str(descriptor.get("pack_id", ""))) \
            and str(added.get("pack_id", "")) == str(descriptor["pack_id"]):
        return added
    return descriptor.get(section, added)


def startup_source_key(descriptor, addons):
    pins = {"tables": str(descriptor["tables"]["sha256"]).lower()}
    for section in KEY_SECTIONS:
        selected = section_of(descriptor, addons, section)
        if isinstance(selected, dict):
            pins[section] = str(selected["manifest_sha256"]).lower()
    return ota.digest(json.dumps(pins, sort_keys=True, separators=(",", ":")).encode())


def selection_bindings(directory):
    """The startup keys of a game pack alone and with its installed add-ons."""
    descriptor = json.loads((directory / "source523_pack.json").read_text(encoding="utf-8"))
    addons_path = directory / "source523_addons.json"
    addons = json.loads(addons_path.read_text(encoding="utf-8")) if addons_path.is_file() else {}
    if not isinstance(descriptor, dict) or not isinstance(addons, dict):
        raise ValueError("invalid original selection descriptor")
    return {"pack": startup_source_key(descriptor, {}), "pack_with_addons": startup_source_key(descriptor, addons)}


def check_proof_selections(proof):
    """A public proof covers two selections: the game pack alone and the pack
    bound to its add-ons. One selection is enough only when both keys are the
    same value, and the proof records that binding."""
    sources, bindings = proof.get("sources"), proof.get(BINDINGS)
    if isinstance(sources, dict) and len(sources) == 2 and bindings is None:
        return
    if (isinstance(sources, dict) and len(sources) == 1 and isinstance(bindings, dict)
            and set(bindings) == {"pack", "pack_with_addons"} and ota.is_sha(bindings["pack"])
            and bindings["pack"] == bindings["pack_with_addons"] and set(sources) == {bindings["pack"]}):
        return
    raise ValueError("public OTA requires both reviewed startup source selections "
                     "(or one whose pack and pack-with-add-ons keys are equal)")


def proof_bindings(selections):
    """None for two selections; for one, the binding that lets it stand alone."""
    if len(selections) != 1:
        return None
    (source, path), = selections.items()
    bindings = selection_bindings(path)
    if not bindings["pack"] == bindings["pack_with_addons"] == source:
        raise ValueError("one --selection needs equal pack and pack-with-add-ons keys; give both selections")
    return bindings


def resolve_selections(values):
    selections = {}
    for item in values:
        source, _, directory = item.partition("=")
        if not ota.is_sha(source) or not directory or source in selections:
            raise ValueError("expected a distinct --selection ORIGINAL_SHA=/path/to/verified/originals")
        selections[source] = Path(directory).resolve(strict=True)
    if not 0 < len(selections) <= 2:
        raise ValueError("verify the exact prepared source and at most one alternate original selection")
    return selections


def check_build_made_the_archive(indexes, fresh, retired=()):
    """Refuses when this build did not make a product the archive holds: the
    proof would leave it out without a word, and phones would make it again
    (2027-01-01: the icon pack, 1 of 563; the same build made it the next
    time). `retired` names the products that this commit no longer makes. An
    older archive is no reason for it, so --allow-older-seed does not skip it."""
    old = merged_archives(indexes)
    unmade = sorted(old.keys() - fresh.keys() - set(retired))
    if unmade:
        raise ValueError(f"this build did not make {len(unmade)} products the published archive holds: {unmade}; "
                         "seal again, or pass --retired NAME for each one this commit no longer makes")
    unknown = sorted(name for name in retired if name in fresh or name not in old)
    if unknown:
        raise ValueError(f"--retired names products that are still made or are not in the archive: {unknown}")


def check_archive_is_current(indexes, fresh):
    """Refuses an archive baked before this commit. selection_proof() leaves out
    what differs and the ticket still verifies, so phones would compute those
    products themselves at the first start (2026-12-25: 16 of 554). A base seed
    with its changed products counts as what they hold together."""
    old = merged_archives(indexes)
    absent = sorted(fresh.keys() - old.keys())
    changed = sorted(name for name in fresh.keys() & old.keys()
                     if any(fresh[name][field] != old[name][field] for field in ("bytes", "sha256")))
    if absent or changed:
        raise ValueError(f"the published archive is older than this commit: {len(absent)} absent {absent}, "
                         f"{len(changed)} changed {changed}; bake a new one or pass --allow-older-seed")


def export_published(args):
    root = args.root.resolve()
    selections = resolve_selections(args.selection)
    bindings = proof_bindings(selections)
    inputs = [args.prepared_apk, args.android_shell, args.previous_feed, args.previous_pack,
              args.archive_dir, *selections.values()]
    if any(path.resolve().is_relative_to(root) for path in inputs):
        raise ValueError("keep APK, ZIPs and original data outside the checkout")
    if any(target and any(target.resolve().is_relative_to(path.resolve()) for path in inputs)
           for target in (args.output, args.status)):
        raise ValueError("keep PCK and receipt output outside input directories")
    if args.status and args.output.resolve() == args.status.resolve():
        raise ValueError("use distinct output and status paths")
    proof_path = root / ota.PROOF
    if os.path.lexists(proof_path):
        raise ValueError("use a clean checkout without a staged startup proof")
    work_parent = args.output.resolve().parent
    with TemporaryDirectory(prefix=".published-startup-", dir=work_parent) as work:
        work = Path(work)
        plain_path = work / "ordinary.pck"
        ota.export_godot(root, args.godot, plain_path, ordinary=True)
        plain = ota.read_pack(plain_path)
        plain_sha = ota.sha256(plain_path)
        ota.runtime_identity(plain)
        if not ota.is_plain_seed(plain):
            raise ValueError("ordinary OTA did not clear the optional receipt")
        result = {"status": "rejected", "plain_pck_sha256": plain_sha}
        selected = plain_path
        try:
            shell = ota.read_pack(args.android_shell)
            prepared_raw = read_apk_receipt(args.prepared_apk, args.prepared_apk_sha256, shell)
            base, current = ota.pack_build(shell), ota.pack_build(plain)
            previous = ota.official_identity(args.previous_feed, args.previous_pack)
            if (any(base[name] != previous[name] for name in ota.BUILD_FIELDS)
                    or current["version_code"] <= base["version_code"] or current["compat_key"] != base["compat_key"]):
                raise ValueError("candidate must be a compatible OTA newer than the prepared APK")
            addon = None
            if args.addon_name:
                addon = named_addon(args.addon_name, json.loads(args.addon_report.read_text(encoding="utf-8")), prepared_raw)
            pin, indexes = published_archives(prepared_raw, args.archive_dir, args.release_tag, addon)
            if json.loads(pin)["source"] not in selections:
                raise ValueError("the prepared APK's original selection must be compiled")
            names = set().union(*(files.keys() for files in indexes.values()))
            engine = ""
            proofs = {}
            measurements = {}
            for source, path in selections.items():
                with TemporaryDirectory(prefix="selection-", dir=work) as isolated:
                    supplied = argparse.Namespace(godot=args.godot, previous_pack=args.android_shell,
                                                  candidate_pack=plain_path, source523_pack=path, timeout=args.timeout)
                    cache, version, first_move = ota.compile_startup_cache(supplied, plain, source, Path(isolated), prepare_all=True)
                    if engine and version != engine:
                        raise ValueError("selection proofs used different engines")
                    engine = version
                    # The helper hashes every present payload. An omitted optional
                    # product is handled by the game's normal cache-miss path.
                    candidate = read_verified_cache(cache, only=names, required=REQUIRED)
                    # Another selection bakes under other names; only the
                    # archive's own one can be compared as a whole.
                    if source == json.loads(pin)["source"]:
                        fresh = read_verified_cache(cache, required=REQUIRED)
                        check_build_made_the_archive(indexes, fresh, args.retired)
                        if not args.allow_older_seed:
                            check_archive_is_current(indexes, fresh)
                    proved = selection_proof(indexes, candidate)
                    proofs[source] = proved
                    measurements[source] = {"entries": sum(map(len, proved.values())),
                                            "left_out": sorted(names.difference(*proved.values())),
                                            "first_move_without_seed_ms": first_move}
            proof = {"schema": SCHEMA, "pin_sha256": ota.digest(pin), "engine": engine,
                     "build_sha256": ota.digest(plain.metadata[ota.BUILD_INFO]), "sources": proofs}
            if bindings:
                proof[BINDINGS] = bindings
            check_proof_selections(proof)
            proof = ota.encode(proof)
            if len(proof) > ota.MAX_INDEX:
                raise ValueError("published startup proof exceeds game bounds")
            embedded_pin = work / "receipt.json"
            embedded_pin.write_bytes(pin)
            variant = work / "verified.pck"
            staged = proof_path.open("xb")
            try:
                with staged:
                    staged.write(proof)
                ota.export_godot(root, args.godot, variant, ordinary=True, seed_pin=embedded_pin)
            finally:
                proof_path.unlink(missing_ok=True)
            variant_sha = ota.sha256(variant)
            verify_final(plain, ota.read_pack(variant), pin, proof)
            if ota.sha256(variant) != variant_sha or ota.sha256(plain_path) != plain_sha:
                raise ValueError("candidate PCK changed during verification")
            selected = variant
            result.update(status="included", release_tag=args.release_tag, proof_bytes=len(proof),
                          proof_sha256=ota.digest(proof), prepared_pin_sha256=ota.digest(pin), selections=measurements)
        except (ValueError, BadZipFile, OSError, subprocess.SubprocessError) as error:
            if isinstance(error, (OSError, subprocess.SubprocessError)):
                result["reason"] = f"startup inputs or build unavailable ({type(error).__name__})"
            else:
                result["reason"] = str(error)
        result.update(pck_sha256=ota.sha256(selected), pck_bytes=selected.stat().st_size)
        os.replace(selected, args.output)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ota.ROOT)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--timeout", type=int, default=1200)
    for name in ("prepared-apk", "android-shell", "previous-feed", "previous-pack", "archive-dir", "output", "status"):
        parser.add_argument("--" + name, type=Path, required=name != "status")
    parser.add_argument("--prepared-apk-sha256", required=True)
    parser.add_argument("--release-tag", required=True)
    parser.add_argument("--selection", action="append", required=True)
    parser.add_argument("--addon-name", help="short name of the add-on that carries the archive, e.g. a8")
    parser.add_argument("--addon-report", type=Path, help="that add-on's addon_pack_report.json")
    parser.add_argument("--allow-older-seed", action="store_true",
                        help="seal although the archive lacks or differs from products of this commit")
    parser.add_argument("--retired", action="append", default=[], metavar="NAME",
                        help="a product of the archive that this commit no longer makes (repeatable)")
    args = parser.parse_args()
    if bool(args.addon_name) != bool(args.addon_report):
        parser.error("give --addon-name and --addon-report together")
    if not 0 < args.timeout <= 3600 or (args.status and args.output.resolve() == args.status.resolve()):
        parser.error("use a bounded timeout and distinct output paths")
    try:
        result = export_published(args)
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"published startup OTA: {error}\n")
    if args.status:
        args.status.write_bytes(ota.encode(result) + b"\n")
    print(json.dumps(result))


if __name__ == "__main__":
    main()
