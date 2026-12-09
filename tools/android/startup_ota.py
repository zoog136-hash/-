#!/usr/bin/env python3
"""Package an optional, independently verified startup-cache proof in an OTA."""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory, gettempdir

from update_pack import ROOT, sha256

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "boot"))
from build_startup_bake_reuse import (
    IDENTIFIER, INSTALLED_REUSE_SCHEMA, ITEM_TEMPLATES, REUSE_SCHEMA,
    approved_indexes, build, build_installed_reuse, read_verified_cache,
)
from build_startup_bakes import HEX, MAX_BUILD_ARCHIVES, MAX_FILES, MAX_INDEX, MAX_PAYLOAD

PROOF = "startup_bake_reuse.json"
SEED = "prepared_startup/source523_seed.json"
SEED_PIN_ENV = "TWILIGHT_PRIVATE_STARTUP_SEED_PIN"
BUILD_INFO = "build_info.json"
PROJECT = "project.binary"
PIN = "startup_bake_pin.json"
DEFAULT_TICKET = "tools/android/startup_ota_ticket.json"
SCHEMA = "twilight.startup-ota-ticket.v1"
PACK_HEADER = struct.Struct("<4s5I2Q")
PACK_ENTRY = struct.Struct("<2Q16sI")
INT32 = struct.Struct("<I")
BUILD_FIELDS = ("version_code", "version_name", "commit", "compat_key")
EXPORTED_SCENE = re.compile(r"\.godot/exported/[0-9]+/export-[a-f0-9]{32}-[^/]+\.scn")
EXACT_ITEM_TEMPLATE_SCOPE = "exact_native_item_templates"
ITEM_TEMPLATE_SCHEMA = "twilight.current523.native-item-templates.v3"
ITEM_TEMPLATE_REUSE_SCHEMA = "twilight.current523.item-template-reuse.v2"
ITEM_TEMPLATE_NAME = next(iter(ITEM_TEMPLATES))


@dataclass
class Pack:
    members: dict[str, tuple[int, str]]
    metadata: dict[str, bytes]


@dataclass(frozen=True)
class PrivateStartupInputs:
    previous_feed: Path
    previous_pack: Path
    previous_install: Path | None
    source523_pack: Path
    source: str
    timeout: int
    base_pack: Path | None
    earlier_feed: Path | None
    earlier_pack: Path | None


def encode(value) -> bytes:
    return json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False).encode()


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def is_sha(value) -> bool:
    return isinstance(value, str) and HEX.fullmatch(value) is not None


def read_exact(stream, size: int) -> bytes:
    data = stream.read(size)
    if len(data) != size:
        raise ValueError("truncated Godot PCK")
    return data


def read_pack(path: Path, *, capture=None) -> Pack:
    """Read unencrypted, standalone Godot 4.7.2 AndroidUpdatePack v4 members."""
    members = {}
    metadata = {}
    with path.open("rb") as stream:
        length = stream.seek(0, os.SEEK_END)
        stream.seek(0)
        header = PACK_HEADER.unpack(read_exact(stream, PACK_HEADER.size))
        magic, version, major, minor, patch, flags, base, directory = header
        if (magic, version, major, minor, patch, flags) != (b"GDPC", 4, 4, 7, 2, 2):
            raise ValueError("unsupported AndroidUpdatePack format")
        if not PACK_HEADER.size <= base <= directory <= length - INT32.size:
            raise ValueError("invalid Godot PCK directory offset")
        stream.seek(directory)
        count, = INT32.unpack(read_exact(stream, INT32.size))
        if not 0 < count <= 100_000 or count > (length - stream.tell()) // (PACK_ENTRY.size + 5):
            raise ValueError("invalid Godot PCK member count")
        for _ in range(count):
            name_size, = INT32.unpack(read_exact(stream, INT32.size))
            if not 0 < name_size <= 4096:
                raise ValueError("invalid Godot PCK member name length")
            name = read_exact(stream, name_size).rstrip(b"\0").decode("utf-8")
            invalid_path = any(part in ("", ".", "..") for part in name.split("/"))
            if invalid_path or "\0" in name or "\\" in name or name in members:
                raise ValueError("invalid or duplicate Godot PCK member name")
            offset, size, expected, file_flags = PACK_ENTRY.unpack(read_exact(stream, PACK_ENTRY.size))
            if file_flags or base + offset + size > directory:
                raise ValueError(f"invalid Godot PCK member extent: {name}")
            cursor = stream.tell()
            stream.seek(base + offset)
            sha = hashlib.sha256()
            md5 = hashlib.md5(usedforsecurity=False)
            save_bytes = name in {BUILD_INFO, PIN, PROOF, SEED, *ORDER_FREE} or (capture is not None and capture(name))
            if save_bytes and size > MAX_INDEX:
                raise ValueError(f"oversized Godot PCK metadata: {name}")
            selected = bytearray() if save_bytes else None
            remaining = size
            while remaining:
                block = read_exact(stream, min(remaining, 1024 * 1024))
                sha.update(block)
                md5.update(block)
                if selected is not None:
                    selected.extend(block)
                remaining -= len(block)
            if md5.digest() != expected:
                raise ValueError(f"corrupt Godot PCK member: {name}")
            members[name] = (size, sha.hexdigest())
            if selected is not None:
                metadata[name] = bytes(selected)
            stream.seek(cursor)
    return Pack(members, metadata)


# Godot writes these two caches into every export in an order that follows the
# project's file set: staging PROOF for the second export reorders their
# entries while each entry stays the same (523 reseal, 2026-12-08). The two
# exports are compared on these entries as a multiset; every other member,
# and every entry of these two, must still match exactly.
ORDER_FREE = (".godot/global_script_class_cache.cfg", ".godot/uid_cache.bin")
CLASS_CACHE_SEPARATOR = "\n}, {\n"


def class_cache_entries(data: bytes) -> list[str]:
    text = data.decode("utf-8")
    if not text.startswith("list=[") or not text.endswith("]\n"):
        raise ValueError("unreadable global script class cache")
    body = text[len("list=["):-len("]\n")]
    if not body:
        return []
    if not body.startswith("{\n") or not body.endswith("\n}"):
        raise ValueError("unreadable global script class cache")
    return body[2:-2].split(CLASS_CACHE_SEPARATOR)


def uid_cache_entries(data: bytes) -> list[tuple[int, bytes]]:
    if len(data) < INT32.size:
        raise ValueError("unreadable UID cache")
    count, = struct.unpack_from("<I", data)
    offset, entries = 4, []
    for _ in range(count):
        if offset + 12 > len(data):
            raise ValueError("unreadable UID cache")
        uid, size = struct.unpack_from("<qi", data, offset)
        offset += 12
        if size < 0 or offset + size > len(data):
            raise ValueError("unreadable UID cache")
        entries.append((uid, data[offset:offset + size]))
        offset += size
    if offset != len(data):
        raise ValueError("unreadable UID cache")
    return entries


def same_except_cache_order(final: Pack, expected: dict, plain: Pack) -> bool:
    """final.members == expected, except that an ORDER_FREE cache whose bytes
    differ from plain's must hold exactly plain's entries in another order."""
    if final.members.keys() != expected.keys():
        return False
    for name, row in expected.items():
        if final.members[name] == row:
            continue
        if name not in ORDER_FREE or row != plain.members.get(name):
            return False
        ours, theirs = final.metadata.get(name), plain.metadata.get(name)
        if ours is None or theirs is None:
            raise ValueError(f"PCK member was not read: {name}")
        entries = class_cache_entries if name == ORDER_FREE[0] else uid_cache_entries
        if sorted(entries(ours)) != sorted(entries(theirs)):
            return False
    return True


def build_fields(value: dict) -> dict:
    if not isinstance(value, dict):
        raise ValueError("invalid build metadata")
    if type(value.get("version_code")) is not int or value["version_code"] <= 0:
        raise ValueError("invalid build version")
    if not isinstance(value.get("version_name"), str) or not value["version_name"]:
        raise ValueError("invalid version label")
    if not isinstance(value.get("commit"), str) or not re.fullmatch(r"[a-f0-9]{40}", value["commit"]):
        raise ValueError("invalid build commit")
    if not is_sha(value.get("compat_key")):
        raise ValueError("invalid build compatibility key")
    return {name: value[name] for name in BUILD_FIELDS}


def pack_build(pack: Pack) -> dict:
    value = json.loads(pack.metadata.get(BUILD_INFO, b"null"))
    if not isinstance(value, dict) or value.get("schema") != "twilight-build-info-v1":
        raise ValueError("PCK missing a valid build_info.json")
    return build_fields(value)


def runtime_identity(pack: Pack, *, native_item_templates_only=False) -> dict:
    if pack.members.keys() & {PROOF, DEFAULT_TICKET} or not {PROJECT, PIN} <= pack.members.keys():
        raise ValueError("plain PCK must have its project and seed pin and no startup proof")
    # build-info is stamped per release. The existing compat key binds the
    # unstamped project configuration, engine, updater and classes.
    runtime = {name: pack.members[name] for name in pack.members if name not in {BUILD_INFO, PROJECT}}
    if native_item_templates_only:
        # Independently imported builds can differ in these generated scene
        # and UID files. The item registrar uses the verified tables and its
        # scripts/data producer key. Keep paths and lengths in the ticket,
        # and still compare all bytes between the two exports in verify_included().
        for name in runtime:
            if name == ".godot/uid_cache.bin" or EXPORTED_SCENE.fullmatch(name):
                runtime[name] = (runtime[name][0], None)
    return {"compat_key": pack_build(pack)["compat_key"], "content_sha256": digest(encode(runtime))}


def exact_runtime_identity(pack: Pack) -> dict:
    return {**runtime_identity(pack), "content_sha256": digest(encode(pack.members))}


def is_plain_seed(pack: Pack) -> bool:
    return json.loads(pack.metadata.get(SEED, b"null")) == {}


def official_identity(feed_path: Path, pck_path: Path) -> dict:
    feed = json.loads(feed_path.read_bytes())
    if not isinstance(feed, dict) or feed.get("schema") != "twilight-update-feed-v1":
        raise ValueError("invalid previous release feed")
    info = build_fields(feed)
    if (info["version_name"] != f"523.{info['version_code']}" or type(feed.get("size")) is not int
            or feed["size"] != pck_path.stat().st_size or not is_sha(feed.get("sha256"))
            or feed["sha256"] != sha256(pck_path)):
        raise ValueError("previous PCK does not match the official feed")
    if pack_build(read_pack(pck_path)) != info:
        raise ValueError("previous PCK build identity does not match the feed")
    return {**info, "pck_sha256": feed["sha256"]}


def check_rows(rows, names, *, allow_equal=False, earlier=False) -> int:
    if not isinstance(rows, dict) or not 0 < len(rows) <= MAX_FILES or names.intersection(rows):
        raise ValueError("invalid startup proof row count")
    if earlier and rows.keys() != ITEM_TEMPLATES:
        raise ValueError("two-version proof must prove exactly the native item template")
    fields = {"previous_key", "key", "sha256", "bytes"}
    if earlier:
        fields.add("earlier_key")
    total = 0
    for name, row in rows.items():
        if (not IDENTIFIER.fullmatch(name) or not isinstance(row, dict)
                or set(row) != fields
                or not all(is_sha(row[field]) for field in ("previous_key", "key", "sha256"))
                or (not allow_equal and row["previous_key"] == row["key"])
                or (earlier and (not is_sha(row["earlier_key"]) or row["earlier_key"] in (row["previous_key"], row["key"])))
                or type(row["bytes"]) is not int or not 0 < row["bytes"] <= MAX_PAYLOAD):
            raise ValueError(f"invalid startup proof row: {name}")
        total += row["bytes"]
    names.update(rows)
    return total


def proof_bytes(proof) -> bytes:
    if not isinstance(proof, dict) or not is_sha(proof.get("source")):
        raise ValueError("invalid startup proof schema or source")
    if not isinstance(proof.get("engine"), str) or not re.fullmatch(r"4\.7\.2[^|]+\|[a-f0-9]{40}", proof["engine"]):
        raise ValueError("invalid proof engine identity")
    names = set()
    if proof.get("schema") == INSTALLED_REUSE_SCHEMA:
        if set(proof) != {"schema", "source", "engine", "build_sha256", "indexes"} or not is_sha(proof["build_sha256"]):
            raise ValueError("invalid installed-seed proof build")
        indexes = proof["indexes"]
        if not isinstance(indexes, dict) or not 0 < len(indexes) <= MAX_BUILD_ARCHIVES or not all(map(is_sha, indexes)):
            raise ValueError("invalid installed-seed proof indexes")
        total = sum(check_rows(rows, names, allow_equal=True) for rows in indexes.values())
    else:
        fields = {"schema", "source", "engine", "index_sha256", "files"}
        earlier = proof.get("schema") == ITEM_TEMPLATE_REUSE_SCHEMA
        if earlier:
            fields.add("build_sha256")
        if (set(proof) != fields or proof["schema"] not in (REUSE_SCHEMA, ITEM_TEMPLATE_REUSE_SCHEMA)
                or proof["index_sha256"] != "" or (earlier and not is_sha(proof["build_sha256"]))):
            raise ValueError("invalid device-cache proof schema or source")
        total = check_rows(proof["files"], names, earlier=earlier)
    data = encode(proof)
    if total > MAX_PAYLOAD or len(names) > MAX_FILES or len(data) > MAX_INDEX:
        raise ValueError("startup proof exceeds game bounds")
    return data


def prior_release(value):
    release = build_fields(value)
    if not is_sha(value.get("pck_sha256")) or release["version_name"] != f"523.{release['version_code']}":
        raise ValueError("invalid ticket previous release identity")
    return release


def earlier_inputs(args):
    feed = getattr(args, "earlier_feed", None)
    pack = getattr(args, "earlier_pack", None)
    if (feed is None) != (pack is None):
        raise ValueError("an earlier release requires both its official feed and PCK")
    return (feed, pack) if feed is not None else ()


def validate_ticket(ticket, plain: Pack) -> bytes:
    if not isinstance(ticket, dict) or ticket.get("schema") != SCHEMA:
        raise ValueError("invalid startup OTA ticket")
    previous = prior_release(ticket.get("previous"))
    candidate = pack_build(plain)
    if candidate["version_code"] <= previous["version_code"] or candidate["compat_key"] != previous["compat_key"]:
        raise ValueError("ticket does not target a compatible newer OTA")
    raw = proof_bytes(ticket.get("proof"))
    if digest(raw) != ticket.get("proof_sha256"):
        raise ValueError("ticket proof SHA-256 does not match")
    scope = ticket.get("scope", "full")
    if scope not in ("full", "native_item_templates", "installed_seed", EXACT_ITEM_TEMPLATE_SCOPE):
        raise ValueError("invalid startup OTA ticket scope")
    proof = ticket["proof"]
    if proof["schema"] == ITEM_TEMPLATE_REUSE_SCHEMA:
        earlier = prior_release(ticket.get("earlier"))
        if (scope != EXACT_ITEM_TEMPLATE_SCOPE or earlier["version_code"] >= previous["version_code"]
                or earlier["compat_key"] != previous["compat_key"]
                or proof["build_sha256"] != digest(plain.metadata[BUILD_INFO])):
            raise ValueError("two-version template proof does not match the exact OTA or previous releases")
    elif "earlier" in ticket:
        raise ValueError("an earlier release is only valid for the two-version item template proof")
    if scope == "installed_seed":
        if (proof["schema"] != INSTALLED_REUSE_SCHEMA or not is_sha(ticket.get("previous_seed_pin_sha256"))
                or not is_plain_seed(plain) or proof["build_sha256"] != digest(plain.metadata[BUILD_INFO])):
            raise ValueError("installed-seed proof does not match the exact ordinary OTA build")
        if exact_runtime_identity(plain) != ticket.get("candidate"):
            raise ValueError("candidate PCK contents differ from the verified ticket")
        return raw
    if proof["schema"] not in (REUSE_SCHEMA, ITEM_TEMPLATE_REUSE_SCHEMA):
        raise ValueError("invalid device-cache proof for ticket scope")
    templates_only = scope in ("native_item_templates", EXACT_ITEM_TEMPLATE_SCOPE)
    if templates_only and ticket["proof"]["files"].keys() != ITEM_TEMPLATES:
        raise ValueError("native item template ticket must prove exactly that cache")
    if scope == EXACT_ITEM_TEMPLATE_SCOPE:
        if not is_plain_seed(plain):
            raise ValueError("exact native item template proof requires an ordinary OTA")
        identity = exact_runtime_identity(plain)
    else:
        identity = runtime_identity(plain, native_item_templates_only=templates_only)
    if identity != ticket.get("candidate"):
        raise ValueError("candidate PCK contents differ from the verified ticket")
    return raw


def ticket_from_file(path: Path):
    with path.open("rb") as stream:
        raw = stream.read(MAX_INDEX + 8193)
    if len(raw) > MAX_INDEX + 8192:
        raise ValueError("startup OTA ticket is too large")
    return json.loads(raw)


def make_ticket(args) -> dict:
    previous = official_identity(args.previous_feed, args.previous_pack)
    candidate = read_pack(args.candidate_pack)
    proof = build(args.previous_cache, args.candidate_cache, args.previous_source,
                  args.candidate_source, args.engine, device_caches=True,
                  native_item_templates_only=args.native_item_templates_only)
    raw = proof_bytes(proof)
    ticket = {
        "schema": SCHEMA, "previous": previous,
        "candidate": runtime_identity(candidate, native_item_templates_only=args.native_item_templates_only),
        "proof_sha256": digest(raw), "proof": proof,
    }
    if args.native_item_templates_only:
        ticket["scope"] = "native_item_templates"
    return save_ticket(args.output, candidate, ticket)


def save_ticket(path: Path, candidate: Pack, ticket: dict) -> dict:
    raw = validate_ticket(ticket, candidate)
    with path.open("xb") as handle:
        handle.write(encode(ticket) + b"\n")
    return summary(ticket, raw)


def verify_previous_seed(ticket: dict, previous: Pack) -> None:
    proof = ticket["proof"]
    pin = previous.metadata.get(SEED, b"")
    if digest(pin) != ticket.get("previous_seed_pin_sha256"):
        raise ValueError("proof does not match the previous PCK's startup pin")
    if not proof["indexes"].keys() <= approved_indexes(pin, proof["source"]):
        raise ValueError("proof lists an index not pinned by the previous PCK")


def run_startup_tool(godot, pack, script, arguments, work, env, timeout):
    log = work / (script + ".log")
    with log.open("w") as out:
        result = subprocess.run([godot, "--headless", "--main-pack", pack, "--script",
                                 ROOT / "tools/boot" / (script + ".gd"), "--", *arguments],
                                cwd=work, env=env, timeout=timeout, stdout=out, stderr=subprocess.STDOUT)
    messages = log.read_text()
    errors = re.findall(r"^\s*(?:SCRIPT )?ERROR: ([^\n]+)", messages, re.M)
    if result.returncode or errors:
        failures = re.findall(r"^FULLSTARTUP_FAIL (.*)", messages, re.M) or errors
        detail = str(failures[:6]) if failures else f"exit status {result.returncode}"
        raise ValueError(f"{script} failed for the exact OTA: {detail}")
    return messages


def compile_startup_cache(args, candidate: Pack, source_key: str, work: Path, *,
                          prepare_all: bool = False):
    from prepare_private_startup import make_options

    source = args.source523_pack.resolve()
    if (source / "startup_bakes").exists():
        raise ValueError("compile from unpacked original inputs without an installed startup seed")
    try:
        selection = make_options(source)
    except (KeyError, TypeError) as error:
        raise ValueError("invalid original resource selection descriptor") from error
    profile = work / "profile"
    env = {name: value for name, value in os.environ.items() if not name.startswith("TWILIGHT_")}
    env.update(XDG_DATA_HOME=str(profile / "data"), XDG_CONFIG_HOME=str(profile / "config"),
               XDG_CACHE_HOME=str(profile / "cache"))
    Path(env["XDG_CACHE_HOME"]).mkdir(parents=True)
    apk = args.previous_pack.resolve()
    candidate_path = args.candidate_pack.resolve()
    candidate_sha = sha256(candidate_path)
    stage = pack_build(candidate)
    stage.update(file=f"twilight-update-{stage['version_code']}.pck", size=candidate_path.stat().st_size,
                 sha256=candidate_sha, url="https://example.invalid/twilight-update.pck")
    feed = work / "candidate-feed.json"
    feed.write_bytes(encode(stage))
    messages = run_startup_tool(args.godot, apk, "stage_startup_ota", [feed, candidate_path], work, env, args.timeout)
    if f"STARTUP_OTA_STAGED {candidate_sha}\n" not in messages:
        raise ValueError("the shipped Updater did not accept the candidate SHA")
    options = work / "options.json"
    options.write_bytes(encode(selection))
    receipt = work / "startup.json"
    env.update(TWILIGHT_ENTRY_OPTIONS=str(options), TWILIGHT_ENTRY_RESULT=str(receipt),
               TWILIGHT_FULLSTARTUP_CONDITION="first", TWILIGHT_BAKE_DISK_REQUIRED="1",
               TWILIGHT_FULLSTARTUP_MOVEMENT_PROBE="1", TWILIGHT_EXPECT_STARTUP_SOURCE=source_key,
               TWILIGHT_EXPECT_STARTUP_OTA_SHA=candidate_sha)
    if prepare_all:
        env["TWILIGHT_BUILD_PREPARED_STARTUP"] = "1"
    messages = run_startup_tool(args.godot, apk, "benchmark_full_startup", [f"--source523-pack={source}"], work, env, args.timeout)
    result = json.loads(receipt.read_bytes())
    caches = list(profile.glob("data/godot/app_userdata/*/current523_bake"))
    first_move = result.get("phases_us", {}).get("first_movement_engine_us", 0)
    if (not result.get("ok") or result.get("startup_source_key") != source_key or len(caches) != 1
            or type(first_move) is not int or first_move <= 0
            or re.search(r"\bseed=true\b[^\n]*\bresult=hit\b", messages)):
        raise ValueError("boot did not produce an independent cache for the verified original selection")
    if read_pack(candidate_path).members != candidate.members or sha256(candidate_path) != candidate_sha:
        raise ValueError("candidate PCK changed while building its cache")
    return caches[0], result["startup_engine"], first_move // 1000


def compile_ota_cache(args, candidate: Pack, source_key: str, work: Path):
    return compile_startup_cache(args, candidate, source_key, work, prepare_all=True)


def template_original_key(root: Path) -> str:
    root = root.resolve()
    descriptor = root / "source523_pack.json"
    with descriptor.open("rb") as stream:
        raw = stream.read(1024 * 1024 + 1)
    if len(raw) > 1024 * 1024:
        raise ValueError("original resource selection descriptor is too large")
    try:
        tables = json.loads(raw)["tables"]
        relative = Path(tables["path"])
        expected = tables["sha256"]
    except (KeyError, TypeError) as error:
        raise ValueError("invalid original resource selection descriptor") from error
    archive = (root / relative).resolve()
    if (relative.is_absolute() or not archive.is_relative_to(root) or not is_sha(expected)
            or not archive.is_file() or sha256(archive) != expected):
        raise ValueError("original item tables do not match the selected archive")
    return f"{expected}:{archive.stat().st_size}"


def template_runtime_key(members: dict, original: str) -> str:
    # Mirrors the shipped template key, retaining the whole scripts/data
    # fingerprint. Reconstructing it from the actual mounted PCK also detects
    # a verifier that initialized a producer before the Updater mounted it.
    files = [(path, sha) for path, (_, sha) in members.items() if path.startswith(("scripts/", "data/"))]
    if not files:
        raise ValueError("PCK has no native template producer inputs")
    code = digest("".join(f"res://{path}:{sha}\n" for path, sha in sorted(files)).encode())
    return digest(f"{original}|{ITEM_TEMPLATE_SCHEMA}|{code}".encode())


def build_template_for_ota(args, shell: Pack, original: str, path: Path, candidate: Pack):
    expected = template_runtime_key(shell.members | candidate.members, original)
    # Both release PCKs run on the same compatible Playtest shell. A PCK made
    # for OTA can omit resources that the installed shell is expected to own.
    boot_args = argparse.Namespace(**{**vars(args), "previous_pack": args.base_pack, "candidate_pack": path})
    with TemporaryDirectory(prefix="native-item-template-", dir=gettempdir()) as work:
        cache, engine, first_move_ms = compile_startup_cache(boot_args, candidate, args.source, Path(work))
        entry = read_verified_cache(cache, only=ITEM_TEMPLATES)[ITEM_TEMPLATE_NAME]
        if entry["key"] != expected:
            raise ValueError("item template key does not match the scripts and data in the mounted PCK")
        return entry, engine, first_move_ms


def make_template_ticket(args) -> dict:
    previous = official_identity(args.previous_feed, args.previous_pack)
    previous_pack = read_pack(args.previous_pack)
    earlier_paths = earlier_inputs(args)
    earlier = official_identity(*earlier_paths) if earlier_paths else None
    if earlier and (earlier["version_code"] >= previous["version_code"] or earlier["compat_key"] != previous["compat_key"]):
        raise ValueError("the additional release must be older than the immediate previous release and compatible")
    candidate = read_pack(args.candidate_pack)
    current = pack_build(candidate)
    if (current["version_code"] <= previous["version_code"] or current["compat_key"] != previous["compat_key"]
            or not is_plain_seed(candidate)):
        raise ValueError("candidate must be a compatible newer ordinary OTA")
    if not is_sha(args.source):
        raise ValueError("the verified original selection key is required")
    shell_sha = sha256(args.base_pack)
    shell = read_pack(args.base_pack)
    builtin = pack_build(shell)
    if builtin["compat_key"] != previous["compat_key"] or builtin["version_code"] >= (earlier or previous)["version_code"]:
        raise ValueError("a compatible Playtest shell older than the supplied OTA releases is required")
    original = template_original_key(args.source523_pack)
    old, old_engine, _ = build_template_for_ota(args, shell, original, args.previous_pack, previous_pack)
    new, engine, first_move_ms = build_template_for_ota(args, shell, original, args.candidate_pack, candidate)
    if old_engine != engine:
        raise ValueError("engine changed during item template verification")
    if old["key"] == new["key"] or (old["bytes"], old["sha256"]) != (new["bytes"], new["sha256"]):
        raise ValueError("expected distinct keys with identical native item template bytes")
    row = {**new, "previous_key": old["key"]}
    proof = {"schema": REUSE_SCHEMA, "source": args.source, "engine": engine, "index_sha256": "",
             "files": {ITEM_TEMPLATE_NAME: row}}
    ticket = {"schema": SCHEMA, "scope": EXACT_ITEM_TEMPLATE_SCOPE, "previous": previous,
              "candidate": exact_runtime_identity(candidate)}
    if earlier:
        earlier_pack = earlier_paths[1]
        older, older_engine, _ = build_template_for_ota(args, shell, original, earlier_pack, read_pack(earlier_pack))
        if older_engine != engine or (older["bytes"], older["sha256"]) != (new["bytes"], new["sha256"]):
            raise ValueError("the additional release did not produce identical item template bytes with the same engine")
        if sha256(earlier_pack) != earlier["pck_sha256"]:
            raise ValueError("the additional release PCK changed while building the proof")
        if older["key"] not in (old["key"], new["key"]):
            proof.update(schema=ITEM_TEMPLATE_REUSE_SCHEMA, build_sha256=digest(candidate.metadata[BUILD_INFO]))
            row["earlier_key"] = older["key"]
            ticket["earlier"] = earlier
    if template_original_key(args.source523_pack) != original:
        raise ValueError("original item tables changed during verification")
    if sha256(args.base_pack) != shell_sha or sha256(args.previous_pack) != previous["pck_sha256"]:
        raise ValueError("Playtest shell or previous PCK changed while building the proof")
    raw = proof_bytes(proof)
    ticket.update(proof_sha256=digest(raw), proof=proof)
    return {**save_ticket(args.output, candidate, ticket), "unseeded_headless_first_move_ms": first_move_ms}


def make_installed_ticket(args, *, require_intact_seed=False) -> dict:
    previous = official_identity(args.previous_feed, args.previous_pack)
    previous_pack = read_pack(args.previous_pack)
    pin = previous_pack.metadata.get(SEED, b"")
    source = args.source
    approved_indexes(pin, source)
    candidate = read_pack(args.candidate_pack)
    current = pack_build(candidate)
    if current["version_code"] <= previous["version_code"] or current["compat_key"] != previous["compat_key"]:
        raise ValueError("candidate must be a compatible newer OTA")
    candidate_identity = exact_runtime_identity(candidate)
    if not is_plain_seed(candidate):
        raise ValueError("installed-seed reuse requires an ordinary OTA with an empty build pin")
    with TemporaryDirectory(prefix="installed-seed-ota-", dir=args.output.parent) as temp:
        cache, engine, first_move_ms = compile_ota_cache(args, candidate, source, Path(temp))
        proof = build_installed_reuse(args.previous_install.resolve(), pin, cache, source, engine,
                                      digest(candidate.metadata[BUILD_INFO]), require_intact_seed=require_intact_seed)
    if sha256(args.previous_pack) != previous["pck_sha256"]:
        raise ValueError("previous PCK changed while building the proof")
    raw = proof_bytes(proof)
    ticket = {"schema": SCHEMA, "scope": "installed_seed", "previous": previous,
              "previous_seed_pin_sha256": digest(pin), "candidate": candidate_identity,
              "proof_sha256": digest(raw), "proof": proof}
    verify_previous_seed(ticket, previous_pack)
    return {**save_ticket(args.output, candidate, ticket), "unseeded_headless_first_move_ms": first_move_ms}


def verify_included(plain: Pack, final: Pack, proof: bytes) -> None:
    expected = {**plain.members, PROOF: (len(proof), digest(proof))}
    if not same_except_cache_order(final, expected, plain) or final.metadata.get(PROOF) != proof:
        raise ValueError("final PCK does not contain exactly the verified proof and plain OTA contents")


def summary(ticket: dict, raw: bytes) -> dict:
    proof = ticket["proof"]
    installed = proof["schema"] == INSTALLED_REUSE_SCHEMA
    return {
        "previous_version": ticket["previous"]["version_name"],
        "previous_pck_sha256": ticket["previous"]["pck_sha256"],
        "source_sha256": proof["source"], "engine": proof["engine"],
        "entries": sum(map(len, proof["indexes"].values())) if installed else len(proof["files"]),
        "proof_bytes": len(raw),
        "proof_sha256": ticket["proof_sha256"],
    }


def export_godot(root: Path, godot: str, target: Path, *, ordinary: bool, seed_pin: Path | None = None) -> None:
    env = os.environ.copy()
    if ordinary:
        env.pop(SEED_PIN_ENV, None)
    if seed_pin is not None:
        env[SEED_PIN_ENV] = str(seed_pin)
    subprocess.run([godot, "--headless", "--path", str(root), "--export-pack", "AndroidUpdatePack", str(target)],
                   cwd=root, env=env, stdout=sys.stderr, check=True)


def prepare_release_proof(root: Path, godot: str, plain: Path, inputs: PrivateStartupInputs) -> tuple[dict, int]:
    staging = Path(gettempdir()).resolve()
    if staging.is_relative_to(root):
        raise ValueError("private startup verification needs temporary storage outside the checkout")
    with TemporaryDirectory(prefix="private-startup-proof-", dir=staging) as temp:
        ticket_path = Path(temp) / "ticket.json"
        args = argparse.Namespace(**vars(inputs), godot=godot, candidate_pack=plain, output=ticket_path)
        receipt = (make_template_ticket(args) if inputs.previous_install is None
                   else make_installed_ticket(args, require_intact_seed=True))
        return ticket_from_file(ticket_path), receipt["unseeded_headless_first_move_ms"]


def export_ota(root: Path, godot: str, output: Path, ticket_path: Path | None = None, *,
               private: PrivateStartupInputs | None = None, missing: list[str] | None = None,
               ordinary: bool = False) -> dict:
    source = root / PROOF
    if os.path.lexists(source):
        raise ValueError(f"staging root already contains {PROOF}; use a clean release checkout")
    with TemporaryDirectory(prefix=".startup-ota-", dir=output.parent) as temp:
        plain_path = Path(temp) / "plain.pck"
        export_godot(root, godot, plain_path, ordinary=ordinary)
        plain_sha = sha256(plain_path)
        plain = read_pack(plain_path)
        runtime_identity(plain)
        if ordinary and not is_plain_seed(plain):
            raise ValueError("ordinary OTA export did not clear the private startup seed pin")
        status = {"status": "omitted", "reason": "ticket_missing"}
        if missing:
            status = {"status": "omitted", "reason": "private_inputs_missing", "missing_inputs": missing}
        selected = plain_path
        selected_sha = plain_sha
        if private is not None or (ticket_path is not None and os.path.lexists(ticket_path)):
            stage = "prepare_private_proof" if private is not None else "read_ticket"
            try:
                first_move_ms = None
                if private is not None:
                    ticket, first_move_ms = prepare_release_proof(root, godot, plain_path, private)
                else:
                    ticket = ticket_from_file(ticket_path)
                stage = "verify_ticket"
                raw = validate_ticket(ticket, plain)
                if sha256(plain_path) != plain_sha:
                    raise ValueError("plain OTA changed while preparing the proof")
                stage = "export_proof"
                variant = Path(temp) / "with-proof.pck"
                handle = source.open("xb")
                try:
                    with handle:
                        handle.write(raw)
                    export_godot(root, godot, variant, ordinary=ordinary)
                finally:
                    source.unlink(missing_ok=True)
                stage = "verify_final_ota"
                if private is not None and ticket["previous"] != official_identity(private.previous_feed, private.previous_pack):
                    raise ValueError("the previous release changed during final export")
                if private is not None and "earlier" in ticket and ticket["earlier"] != official_identity(*earlier_inputs(private)):
                    raise ValueError("the additional release changed during final export")
                variant_sha = sha256(variant)
                verify_included(plain, read_pack(variant), raw)
                if variant_sha != sha256(variant):
                    raise ValueError("final PCK changed during verification")
                status = {"status": "included", **summary(ticket, raw)}
                if first_move_ms is not None:
                    status["unseeded_headless_first_move_ms"] = first_move_ms
                selected = variant
                selected_sha = variant_sha
            except (ValueError, OSError, subprocess.SubprocessError) as error:
                if isinstance(error, subprocess.TimeoutExpired):
                    reason = "exact candidate verification timed out"
                elif isinstance(error, subprocess.CalledProcessError):
                    reason = f"Godot export failed with exit code {error.returncode}"
                elif isinstance(error, OSError):
                    reason = error.strerror or "startup proof input or artifact is unavailable"
                else:
                    reason = str(error)
                status = {"status": "rejected", "stage": stage, "reason": reason}
        if selected == plain_path and sha256(plain_path) != plain_sha:
            raise ValueError("plain OTA changed before it could be exported")
        status["plain_pck_sha256"] = plain_sha
        status["pck_bytes"] = selected.stat().st_size
        status["pck_sha256"] = selected_sha
        os.replace(selected, output)
    return status


def verify_ota(args) -> dict:
    ticket = ticket_from_file(args.ticket)
    plain = read_pack(args.plain)
    raw = validate_ticket(ticket, plain)
    if ticket["previous"] != official_identity(args.previous_feed, args.previous_pack):
        raise ValueError("ticket previous release does not match the supplied official PCK")
    earlier_paths = earlier_inputs(args)
    if "earlier" in ticket and (not earlier_paths or ticket["earlier"] != official_identity(*earlier_paths)):
        raise ValueError("ticket additional release does not match the supplied official PCK")
    if ticket.get("scope") == "installed_seed":
        verify_previous_seed(ticket, read_pack(args.previous_pack))
    verify_included(plain, read_pack(args.pack), raw)
    return {"status": "verified", **summary(ticket, raw), "pck_bytes": args.pack.stat().st_size,
            "pck_sha256": sha256(args.pack)}


def release_ota(args) -> dict:
    root = args.root.resolve()
    output = args.output.resolve()
    destinations = [output]
    if args.status is not None:
        status = args.status.resolve()
        if status == output:
            raise ValueError("OTA output and verification receipt need separate paths")
        destinations.append(status)
    paths = {name: getattr(args, name) for name in (
        "previous_feed", "previous_pack", "previous_install", "source523_pack", "base_pack",
    )}
    earlier_paths = earlier_inputs(args)
    if earlier_paths and not args.prove_item_templates:
        raise ValueError("an earlier release requires --prove-item-templates")
    if earlier_paths:
        paths.update(earlier_feed=earlier_paths[0], earlier_pack=earlier_paths[1])
    missing = []
    for name, path in paths.items():
        if ((name == "previous_install" and args.prove_item_templates)
                or (name == "base_pack" and not args.prove_item_templates)):
            if path is not None:
                raise ValueError("choose either installed startup data or native item template verification")
            continue
        if path is None or not path.exists():
            missing.append(name)
            continue
        path = paths[name] = path.resolve()
        if path.is_relative_to(root):
            raise ValueError("keep private startup inputs outside the export checkout")
        if any(target.is_relative_to(path) for target in destinations):
            raise ValueError("keep OTA output and receipts outside private startup inputs")
    if not args.source:
        missing.append("source")
    paths.setdefault("earlier_feed", None)
    paths.setdefault("earlier_pack", None)
    inputs = None if missing else PrivateStartupInputs(**paths, source=args.source, timeout=args.timeout)
    return export_ota(root, args.godot, output, private=inputs, missing=missing, ordinary=True)


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    prepare = sub.add_parser("prepare")
    for name in ("previous-feed", "previous-pack", "candidate-pack", "previous-cache", "candidate-cache", "output"):
        prepare.add_argument("--" + name, type=Path, required=True)
    for name in ("previous-source", "candidate-source", "engine"):
        prepare.add_argument("--" + name, required=True)
    prepare.add_argument("--native-item-templates-only", action="store_true",
                         help="Require and compare only the independently built native item templates.")
    installed = sub.add_parser("prepare-installed", help="Prove reuse of installed seed entries in an exact ordinary OTA.")
    for name in ("previous-feed", "previous-pack", "previous-install", "candidate-pack", "source523-pack", "output"):
        installed.add_argument("--" + name, type=Path, required=True)
    installed.add_argument("--source", required=True, help="Verified original selection key from the previous pin.")
    installed.add_argument("--godot", default="godot")
    installed.add_argument("--timeout", type=int, default=1200)
    templates = sub.add_parser("prepare-item-templates", help="Verify the native item cache from isolated release boots.")
    for name in ("previous-feed", "previous-pack", "candidate-pack", "base-pack", "source523-pack", "output"):
        templates.add_argument("--" + name, type=Path, required=True)
    templates.add_argument("--source", required=True, help="Verified original selection key.")
    templates.add_argument("--godot", default="godot")
    templates.add_argument("--timeout", type=int, default=1200)
    verify = sub.add_parser("verify")
    for name in ("ticket", "plain", "pack", "previous-feed", "previous-pack"):
        verify.add_argument("--" + name, type=Path, required=True)
    export = sub.add_parser("export")
    release = sub.add_parser("release", help="Export an OTA and prepare a fresh proof when private inputs are supplied.")
    for exporter in (export, release):
        exporter.add_argument("--root", type=Path, default=ROOT)
        exporter.add_argument("--godot", default="godot")
        exporter.add_argument("--output", type=Path, required=True)
        exporter.add_argument("--status", type=Path)
    export.add_argument("--ticket", type=Path)
    for name in ("previous-feed", "previous-pack", "previous-install", "source523-pack", "base-pack"):
        release.add_argument("--" + name, type=Path)
    for command in (templates, release, verify):
        command.add_argument("--earlier-feed", type=Path, help="Official feed for one additional older OTA.")
        command.add_argument("--earlier-pack", type=Path, help="Exact PCK for the additional older OTA.")
    release.add_argument("--source", help="Verified original selection key.")
    release.add_argument("--prove-item-templates", action="store_true",
                         help="Verify native item templates instead of reusing an installed startup seed.")
    release.add_argument("--timeout", type=int, default=1200)
    args = parser.parse_args(argv)
    try:
        if args.command == "prepare":
            result = make_ticket(args)
        elif args.command == "prepare-installed":
            result = make_installed_ticket(args)
        elif args.command == "prepare-item-templates":
            result = make_template_ticket(args)
        elif args.command == "verify":
            result = verify_ota(args)
        elif args.command == "release":
            result = release_ota(args)
        else:
            root = args.root.resolve()
            ticket = (args.ticket or root / DEFAULT_TICKET).resolve()
            if ticket.is_relative_to(root) and ticket != root / DEFAULT_TICKET:
                raise ValueError("keep an explicit ticket outside the project or use the excluded default path")
            result = export_ota(root, args.godot, args.output.resolve(), ticket)
        if args.command in {"export", "release"} and args.status:
            args.status.write_bytes(encode(result) + b"\n")
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"startup OTA: {error}\n")
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
