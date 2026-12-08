#!/usr/bin/env python3
"""Compare independently built startup bakes from two compiled releases.

Use cache directories from independently verified compiled releases with
--device-caches. To support an installed seed, supply the sealed outputs of
build_startup_bakes.py instead. Provide the source identities recorded by the
runs. Include the resulting JSON in the new release, beside the existing pin.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import zipfile

from build_startup_bakes import (
    BUILD_ARCHIVE_LIMIT, BUILD_SCHEMA, COMPACT_ENCODING, HEX, INDEX, MAX_BUILD_ARCHIVES,
    MAX_FILES, MAX_INDEX, MAX_PAYLOAD, SCHEMA, collect,
)

REUSE_SCHEMA = "twilight.current523.startup-bake-reuse.v1"
INSTALLED_REUSE_SCHEMA = "twilight.current523.installed-seed-reuse.v1"
IDENTIFIER = re.compile(r"[a-zA-Z_][a-zA-Z_0-9]{0,179}")
ITEM_TEMPLATES = frozenset({"native_item_templates"})


def read_pinned_bundle(directory):
    pin = json.loads((directory / "startup_bake_pin.json").read_bytes())
    return read_pinned_archive(directory / "twilight523-startup-bakes.zip", pin)


def read_pinned_archive(archive, pin):
    if (not isinstance(pin, dict) or type(pin.get("archive_bytes")) is not int
            or not 0 < pin["archive_bytes"] <= MAX_PAYLOAD
            or archive.stat().st_size != pin["archive_bytes"]):
        raise ValueError("startup archive size does not match the pin")
    with archive.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != pin.get("archive_sha256"):
            raise ValueError("startup archive SHA-256 does not match the pin")
    with zipfile.ZipFile(archive) as bundle:
        indices = [info for info in bundle.infolist() if info.filename == INDEX]
        if len(indices) != 1 or not 0 < indices[0].file_size <= MAX_INDEX:
            raise ValueError("invalid startup archive index")
        raw_index = bundle.read(indices[0])
    index_sha = hashlib.sha256(raw_index).hexdigest()
    if index_sha != pin.get("index_sha256"):
        raise ValueError("startup index SHA-256 does not match the pin")
    index = json.loads(raw_index)
    files = index.get("files") if isinstance(index, dict) else None
    if not isinstance(files, dict) or not 0 < len(files) <= MAX_FILES or index.get("schema") != SCHEMA:
        raise ValueError("invalid startup archive manifest")
    total = 0
    for name, meta in files.items():
        if not IDENTIFIER.fullmatch(name) or not isinstance(meta, dict):
            raise ValueError("invalid startup archive entry")
        if not all(isinstance(meta.get(field), str) and HEX.fullmatch(meta[field])
                   for field in ("key", "sha256")):
            raise ValueError("invalid startup archive entry digest")
        if type(meta.get("bytes")) is not int or not 0 < meta["bytes"] <= MAX_PAYLOAD:
            raise ValueError("invalid startup archive entry size")
        total += meta["bytes"]
    if total > MAX_PAYLOAD:
        raise ValueError("startup archive payload exceeds the installer limit")
    return index_sha, files


def read_verified_cache(directory, *, only=None, required=None):
    entries = collect(directory, only=only, required=required)
    for name, (meta, payload) in entries.items():
        with payload.open("rb") as stream:
            digest = hashlib.file_digest(stream, "sha256").hexdigest()
        if digest != meta["sha256"] or payload.stat().st_size != meta["bytes"]:
            raise ValueError(f"device cache bytes do not match the verified metadata: {name}")
    return {name: meta for name, (meta, _) in entries.items()}


def sha_field(value):
    return isinstance(value, str) and HEX.fullmatch(value) is not None


def approved_indexes(raw, source):
    pin = json.loads(raw) if 2 <= len(raw) <= 4096 else None
    if not isinstance(pin, dict) or pin.get("schema") != BUILD_SCHEMA or pin.get("source") != source or not sha_field(source):
        raise ValueError("previous PCK does not pin a startup seed for the current original selection")
    archives = pin.get("archives")
    if not isinstance(archives, list) or not 0 < len(archives) <= MAX_BUILD_ARCHIVES:
        raise ValueError("invalid previous startup seed pin")
    indexes = set()
    digests = set()
    for archive in archives:
        if (not isinstance(archive, dict) or not sha_field(archive.get("index_sha256"))
                or not sha_field(archive.get("archive_sha256")) or type(archive.get("archive_bytes")) is not int
                or not 0 < archive["archive_bytes"] < BUILD_ARCHIVE_LIMIT):
            raise ValueError("invalid previous startup seed shard pin")
        if archive["index_sha256"] in indexes or archive["archive_sha256"] in digests:
            raise ValueError("duplicate previous startup seed shard")
        indexes.add(archive["index_sha256"])
        digests.add(archive["archive_sha256"])
    return indexes


def installed_index(seed, index):
    directory = seed / "startup_bakes" / index
    path = directory / INDEX
    if not path.is_file():
        return {}
    if directory.resolve() != directory or path.is_symlink() or not 0 < path.stat().st_size <= MAX_INDEX:
        raise ValueError("invalid installed startup index path or size")
    raw = path.read_bytes()
    if hashlib.sha256(raw).hexdigest() != index:
        raise ValueError("installed startup index does not match the previous PCK pin")
    value = json.loads(raw)
    files = value.get("files") if isinstance(value, dict) and value.get("schema") == SCHEMA else None
    if not isinstance(files, dict) or not 0 < len(files) <= MAX_FILES:
        raise ValueError("invalid installed startup index")
    total = 0
    for name, meta in files.items():
        if (not IDENTIFIER.fullmatch(name) or not isinstance(meta, dict) or not sha_field(meta.get("key"))
                or not sha_field(meta.get("sha256")) or type(meta.get("bytes")) is not int
                or not 0 < meta["bytes"] <= MAX_PAYLOAD):
            raise ValueError(f"invalid installed startup entry: {name}")
        if meta.keys() & {"encoding", "stored_bytes", "stored_sha256"}:
            if (meta.get("encoding") != COMPACT_ENCODING or type(meta.get("stored_bytes")) is not int
                    or not 0 < meta["stored_bytes"] < meta["bytes"] or not sha_field(meta.get("stored_sha256"))):
                raise ValueError(f"invalid compact startup entry: {name}")
        total += meta["bytes"]
    if total > MAX_PAYLOAD:
        raise ValueError("installed startup index exceeds the payload limit")
    return files


def payload_matches(path, length, expected):
    if path.is_symlink() or not path.is_file() or path.stat().st_size != length:
        return False
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest() == expected


def build_installed_reuse(seed, previous_pin, candidate_cache, source, engine, build_sha256, *, require_intact_seed=False):
    """Use the current build's verified product bytes and the installed pin of the old PCK."""
    candidate = collect(candidate_cache)
    indexes = {}
    seen = set()
    for index in sorted(approved_indexes(previous_pin, source)):
        old = installed_index(seed, index)
        if require_intact_seed and not old:
            raise ValueError("a pinned installed startup shard is missing")
        authorized = {}
        for name, previous in old.items():
            if name in seen:
                raise ValueError(f"duplicate startup entry across pinned shards: {name}")
            seen.add(name)
            current, path = candidate.get(name, ({}, None))
            equivalent = (previous["sha256"], previous["bytes"]) == (current.get("sha256"), current.get("bytes"))
            if not equivalent and not require_intact_seed:
                continue
            if equivalent and not payload_matches(path, current["bytes"], current["sha256"]):
                raise ValueError(f"candidate cache does not match its generated metadata: {name}")
            installed = seed / "startup_bakes" / index / (name + ".bin")
            if not payload_matches(installed, previous.get("stored_bytes", previous["bytes"]),
                                   previous.get("stored_sha256", previous["sha256"])):
                if require_intact_seed:
                    raise ValueError(f"installed startup payload does not match its pinned index: {name}")
                continue
            if equivalent:
                authorized[name] = {**current, "previous_key": previous["key"]}
        if authorized:
            indexes[index] = authorized
    return {"schema": INSTALLED_REUSE_SCHEMA, "source": source, "engine": engine,
            "build_sha256": build_sha256, "indexes": indexes}


def build(previous, current, previous_source, current_source, engine, *, device_caches=False, native_item_templates_only=False):
    if not HEX.fullmatch(current_source) or current_source != previous_source:
        raise ValueError("verified original inputs differ between the builds")
    if not engine or "|" not in engine:
        raise ValueError("the compiled game's engine identity is required")
    if native_item_templates_only and not device_caches:
        raise ValueError("the item-templates-only scope requires independently built device caches")
    if device_caches:
        only = ITEM_TEMPLATES if native_item_templates_only else None
        old_index = ""
        old_files = read_verified_cache(previous, only=only)
        new_files = read_verified_cache(current, only=only)
    else:
        old_index, old_files = read_pinned_bundle(previous)
        _, new_files = read_pinned_bundle(current)
    reuse = {}
    for name, new in sorted(new_files.items()):
        old = old_files.get(name)
        if (old is not None and old["key"] != new["key"]
                and old["sha256"] == new["sha256"] and old["bytes"] == new["bytes"]):
            reuse[name] = {"previous_key": old["key"], "key": new["key"],
                           "sha256": new["sha256"], "bytes": new["bytes"]}
    return {"schema": REUSE_SCHEMA, "index_sha256": old_index, "source": current_source,
            "engine": engine, "files": reuse}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--device-caches", action="store_true",
                        help="Read and hash current523_bake directories. Authorize device caches only.")
    parser.add_argument("--native-item-templates-only", action="store_true",
                        help="Prove only the native item template from both device caches.")
    parser.add_argument("--previous", type=Path, required=True)
    parser.add_argument("--current", type=Path, required=True)
    parser.add_argument("--previous-source", required=True)
    parser.add_argument("--current-source", required=True)
    parser.add_argument("--engine", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    proof = build(args.previous, args.current, args.previous_source, args.current_source, args.engine,
                  device_caches=args.device_caches, native_item_templates_only=args.native_item_templates_only)
    encoded = json.dumps(proof, sort_keys=True, separators=(",", ":")).encode()
    if len(encoded) > MAX_INDEX:
        raise ValueError("startup reuse proof exceeds the game limit")
    with args.output.open("xb") as out:
        out.write(encoded)
    print(json.dumps({"reusable_files": len(proof["files"]), "sha256": hashlib.sha256(encoded).hexdigest()}))


if __name__ == "__main__":
    main()
