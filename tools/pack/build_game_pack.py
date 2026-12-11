#!/usr/bin/env python3
"""Build the TWILIGHT game pack: one set of ZIP parts the player picks once.

The game pack replaces the separate downloads a fresh install needed before
(original pack parts, the UI / world-links / smelt add-ons, the cooked actor
parts, the combat feedback sidecar and the startup seed shards). It is made
only from those already published, pinned inputs; nothing is regenerated,
renamed inside a section or invented:

* original sections keep their manifest bytes, so every manifest SHA-256 pin,
  the startup source key, the cooked bank pin and every producer key stay
  the same. A used-set file (from the missing-resource gate) may leave out
  members the game never opens; section manifests and the tables ZIP are
  always kept;
* add-on sections become descriptor sections (same roots and manifests);
* cooked actor members keep their paths (cooked/<FORMAT_TAG>/...);
* the combat feedback files go where the sidecar installer put them
  (cooked-feedback/<ARCHIVE_SHA>/<name>);
* each startup shard becomes the folder its installer wrote
  (startup_bakes/<index sha>/startup_bakes.json + <name>.bin).

Every input ZIP is checked against the pins the game code holds (read from
the repository's scripts) before anything is written. Every member row in a
part index carries [path, bytes, sha256]; the descriptor's `game_pack` block
holds one digest per group, and the installer recomputes those digests from
the extracted bytes. Output is deterministic: the same inputs and options
give byte-identical parts.

Output goes to a new private directory outside the repository; nothing is
uploaded.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import sys
import zipfile
import zlib

PACK_SCHEMA = "twilight-client523-resource-pack-v1"
PART_SCHEMA = "twilight-client523-resource-pack-part-v1"
GAME_SCHEMA = "twilight-game-pack-v1"
# Files of an extracted pack that are not pack members: the installer writes
# them (pack and add-on descriptors, part indexes). A used set may name them.
GENERATED_FILES = {"source523_pack.json", "source523_addons.json", "source523_part.json", "installed_parts.json"}
ADDON_SCHEMA = "twilight-client523-resource-addon-v1"
PREFIX = "source523/"
PART_INDEX = "source523_part.json"
DESCRIPTOR = "source523_pack.json"
ADDON_DESCRIPTOR = "source523_addon.json"
STARTUP_INDEX = "startup_bakes.json"
STARTUP_SCHEMA = "twilight.current523.startup-bakes.v1"
STARTUP_CHUNK = 1024 * 1024
DATE = (2026, 1, 1, 0, 0, 0)
MAX_PART_BYTES = 1_900_000_000
MAX_PART_ENTRIES = 60_000
DEFLATE_LEVEL = 6
DESCRIPTOR_RESERVE = 4 << 20
TEXT_SUFFIXES = {".json", ".jsonl", ".txt", ".cfg", ".csv", ".xml", ".plist", ".spr"}
SECTIONS = {"bank": "manifest.json", "images": "manifest.json", "maps": "source523.json",
            "tiles": "tilepack523.json", "ui": "original_ui.json", "ui_icons": "icon-selection.json",
            "world_links": "manifest.json", "world_map": "contract.json", "equipment_smelt": "smelt.json",
            "equipment523": "rules.json", "lobby": "original_ui.json",
            "guardian523": "UI/UI_Resource/Atlas_Z_Fx_Seet_Skilltree_EnchantActive.png"}
ADDON_SECTIONS = ("world_links", "ui", "world_map", "equipment_smelt")
# Group order is part order: small originals and add-ons first, cooked last.
GROUPS = ("original", "addon", "startup", "feedback", "cooked")
FILE_NAME = "twilight523-game-{id8}-{part}of{parts}.zip"
REPO = Path(__file__).resolve().parents[2]


class PackError(Exception):
    pass


def require(condition, message):
    if not condition:
        raise PackError(message)


def is_sha(value) -> bool:
    return isinstance(value, str) and len(value) == 64 and all(c in "0123456789abcdef" for c in value)


def safe_relative(value) -> bool:
    if not isinstance(value, str) or not value or len(value) > 1024:
        return False
    if "\\" in value or ":" in value or value.startswith("/"):
        return False
    return all(part not in ("", ".", "..") for part in value.split("/"))


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


# --- Pins held by the game code ------------------------------------------------

def _gd_const(text: str, name: str) -> str:
    match = re.search(r'^const %s\s*(?::\s*\w+\s*)?:?=\s*"([^"]*)"' % re.escape(name), text, re.M)
    require(match is not None, f"constant {name} not found")
    return match.group(1)


def code_pins(repo: Path = REPO) -> dict:
    """The cooked, feedback and tables pins of the checked-out game code."""
    cooked = (repo / "scripts/boot/cooked_actor_pins.gd").read_text(encoding="utf-8")
    parts = {}
    block = re.search(r"^const PARTS := \{(.*?)^\}", cooked, re.M | re.S)
    if block:
        for sha, part, total, name in re.findall(r'"([0-9a-f]{64})":\s*\[(\d+),\s*(\d+),\s*"([^"]+)"\]', block.group(1)):
            parts[sha] = [int(part), int(total), name]
    addon_packs = {}
    block = re.search(r"^const ADDON_PACKS := \{(.*?)^\}", cooked, re.M | re.S)
    if block:
        for cooked_id, body in re.findall(r'"([0-9a-f]{64})":\s*\{(.*?)\}', block.group(1), re.S):
            for sha, part, total, name in re.findall(r'"([0-9a-f]{64})":\s*\[(\d+),\s*(\d+),\s*"([^"]+)"\]', body):
                addon_packs.setdefault(cooked_id, {})[sha] = [int(part), int(total), name]
    feedback = (repo / "scripts/boot/cooked_feedback_supplement.gd").read_text(encoding="utf-8")
    files = {}
    block = re.search(r"^const FILES := \{(.*?)^\}", feedback, re.M | re.S)
    require(block is not None, "feedback FILES not found")
    for name, size, sha in re.findall(r'"([^"]+)":\s*\[(\d+),\s*"([0-9a-f]{64})"\]', block.group(1)):
        files[name] = [int(size), sha]
    pack = (repo / "scripts/boot/source523_pack.gd").read_text(encoding="utf-8")
    store = repo / "scripts/equipment523/pack_store.gd"
    equipment = store.read_text(encoding="utf-8") if store.is_file() else ""
    fmt = (repo / "scripts/resources/cooked_actor_format.gd").read_text(encoding="utf-8")
    lobby_path = repo / "scripts/characters/lobby_pack_installer.gd"
    lobby = lobby_path.read_text(encoding="utf-8") if lobby_path.is_file() else ""
    guardian_path = repo / "data/growth/guardian_media.json"
    guardian = json.loads(guardian_path.read_text(encoding="utf-8")) if guardian_path.is_file() else {}
    return {
        "tables_sha256": _gd_const(pack, "TABLES_SHA"),
        "world_links_sha256": _gd_const(pack, "WORLD_LINKS_SHA"),
        "cooked_id": _gd_const(cooked, "COOKED_ID"),
        "cooked_dir": _gd_const(cooked, "COOKED_DIR"),
        "cooked_bank_sha256": _gd_const(cooked, "SOURCE_BANK_MANIFEST_SHA256"),
        "cooked_parts": parts,
        "cooked_addon_packs": addon_packs,
        "cooked_format_tag": _gd_const(fmt, "FORMAT_TAG"),
        "feedback_dir": _gd_const(feedback, "DIR"),
        "feedback_archive_sha256": _gd_const(feedback, "ARCHIVE_SHA"),
        "feedback_pack_id": _gd_const(feedback, "PACK_ID"),
        "feedback_files": files,
        "equipment_rules_sha256": _gd_const(equipment, "GAME_PACK_RULES_SHA256") if equipment else "",
        "equipment_effects_sha256": _gd_const(equipment, "GAME_PACK_EFFECTS_SHA256") if equipment else "",
        "lobby_archive_sha256": _gd_const(lobby, "ARCHIVE_SHA") if lobby else "",
        "lobby_manifest_sha256": _gd_const(lobby, "MANIFEST_SHA") if lobby else "",
        "guardian": guardian,
    }


# --- Members -------------------------------------------------------------------

class Member:
    """One file of the game pack: where its bytes come from and what they are."""

    __slots__ = ("name", "group", "size", "source", "sha256", "packed")

    def __init__(self, name: str, group: str, size: int, source: tuple):
        require(safe_relative(name), f"unsafe member name: {name!r}")
        self.name, self.group, self.size, self.source = name, group, size, source
        self.sha256 = ""
        self.packed = -1

    def chunks(self, opened: dict):
        kind = self.source[0]
        if kind in ("zip", "concat") and self.source[1] not in opened:
            # Opened once per input: reading a central directory per member
            # is quadratic on 60,000-entry parts.
            opened[self.source[1]] = zipfile.ZipFile(self.source[1])
        if kind == "bytes":
            yield self.source[1]
        elif kind == "zip":
            archive = opened[self.source[1]]
            with archive.open(self.source[2]) as handle:
                for block in iter(lambda: handle.read(1 << 20), b""):
                    yield block
        elif kind == "concat":
            archive = opened[self.source[1]]
            for name in self.source[2]:
                yield archive.read(name)
        else:
            raise PackError(f"unknown source {kind}")


# Startup seeds are uncompressed var_to_bytes records; deflate keeps the
# published 523.1187 shards at 104 MB instead of 963 MB stored.
DEFLATED_GROUPS = {"startup"}
# Groups whose identical files are sent once and copied at install.
DEDUPED_GROUPS = {"original", "addon"}


def deflated(member: "Member") -> bool:
    return member.group in DEFLATED_GROUPS or PurePosixPath(member.name).suffix.lower() in TEXT_SUFFIXES


def measure(members, opened):
    """SHA-256, size and packed size of every member, in one read each."""
    for member in members:
        digest = hashlib.sha256()
        compressor = zlib.compressobj(DEFLATE_LEVEL, zlib.DEFLATED, -15) if deflated(member) else None
        size = packed = 0
        for block in member.chunks(opened):
            digest.update(block)
            size += len(block)
            if compressor is not None:
                packed += len(compressor.compress(block))
        if compressor is not None:
            packed += len(compressor.flush())
        else:
            packed = size
        require(size == member.size, f"{member.name}: {size} bytes, index says {member.size}")
        member.sha256, member.packed = digest.hexdigest(), packed


def _read_json(archive: zipfile.ZipFile, name: str, limit: int = 64 << 20):
    info = archive.getinfo(name)
    require(info.file_size <= limit, f"{name} too large")
    return json.loads(archive.read(name).decode("utf-8"))


def _part_index(archive: zipfile.ZipFile, label: str) -> dict:
    require(PREFIX + PART_INDEX in archive.namelist(), f"{label}: no {PART_INDEX}")
    index = _read_json(archive, PREFIX + PART_INDEX)
    require(isinstance(index, dict) and index.get("schema") == PART_SCHEMA and is_sha(index.get("pack_id"))
            and isinstance(index.get("members"), list), f"{label}: part index schema")
    return index


def _zip_members(archive: zipfile.ZipFile, path: Path, index: dict, group: str, label: str, rename=None):
    names = set(archive.namelist())
    found = []
    for row in index["members"]:
        require(isinstance(row, list) and len(row) == 2 and safe_relative(row[0]) and isinstance(row[1], int),
                f"{label}: member row {row!r}")
        stored = PREFIX + row[0]
        require(stored in names and archive.getinfo(stored).file_size == row[1], f"{label}: {row[0]} differs from its index")
        found.append(Member(rename(row[0]) if rename else row[0], group, row[1], ("zip", path, stored)))
    return found


def original_members(paths, pins):
    """Descriptor and members of the published original pack parts."""
    require(paths, "--pack-zip is required")
    seen, descriptor, pack_id, total = {}, None, None, None
    members = []
    for path in paths:
        with zipfile.ZipFile(path) as archive:
            index = _part_index(archive, path.name)
            require(index.get("addon") is not True and index.get("cooked") is not True, f"{path.name}: not an original part")
            pack_id = pack_id or index["pack_id"]
            total = total or int(index["parts"])
            require(index["pack_id"] == pack_id and int(index["parts"]) == total, f"{path.name}: other pack")
            number = int(index["part"])
            require(1 <= number <= total and number not in seen, f"{path.name}: part {number} repeated")
            seen[number] = path.name
            if number == 1:
                require(PREFIX + DESCRIPTOR in archive.namelist(), "part 1 has no descriptor")
                descriptor = _read_json(archive, PREFIX + DESCRIPTOR, 1 << 20)
            members.extend(_zip_members(archive, path, index, "original", path.name))
    require(sorted(seen) == list(range(1, total + 1)), f"original parts missing: have {sorted(seen)} of {total}")
    require(isinstance(descriptor, dict) and descriptor.get("schema") == PACK_SCHEMA
            and descriptor.get("cumulative_version") == 523 and descriptor.get("pack_id") == pack_id,
            "original descriptor differs from its parts")
    require(descriptor.get("tables", {}).get("sha256") == pins["tables_sha256"], "tables pin differs from the game code")
    return descriptor, members


def addon_members(paths, pins):
    sections, members = {}, []
    for path in paths:
        with zipfile.ZipFile(path) as archive:
            index = _part_index(archive, path.name)
            require(index.get("addon") is True, f"{path.name}: not an add-on")
            addon = _read_json(archive, PREFIX + ADDON_DESCRIPTOR, 256 << 10)
            require(addon.get("schema") == ADDON_SCHEMA and addon.get("addon_id") == index["pack_id"]
                    and isinstance(addon.get("sections"), dict) and addon["sections"], f"{path.name}: add-on descriptor")
            for section, entry in addon["sections"].items():
                require(section in ADDON_SECTIONS and section not in sections, f"{path.name}: section {section}")
                require(isinstance(entry, dict) and safe_relative(entry.get("root")) and is_sha(entry.get("manifest_sha256"))
                        and entry.get("manifest") == f"{entry['root']}/{SECTIONS[section]}", f"{path.name}: {section} entry")
                if section == "world_links":
                    require(entry["manifest_sha256"] == pins["world_links_sha256"], "world-links pin differs from the game code")
                sections[section] = entry
            members.extend(_zip_members(archive, path, index, "addon", path.name))
    return sections, members


def cooked_members(paths, pins):
    """The pinned main cooked pack plus every pinned cooked add-on pack."""
    if not paths:
        return []
    require(pins["cooked_parts"], "this game code pins no cooked parts")
    packs = {pins["cooked_id"]: pins["cooked_parts"]}
    packs.update(pins.get("cooked_addon_packs", {}))
    seen, members = {cooked_id: set() for cooked_id in packs}, []
    for path in paths:
        sha = sha256_file(path)
        owner = next((cooked_id for cooked_id, parts in packs.items() if sha in parts), None)
        require(owner is not None, f"{path.name}: SHA-256 {sha[:12]} is not pinned in cooked_actor_pins.gd")
        pin = packs[owner][sha]
        with zipfile.ZipFile(path) as archive:
            index = _part_index(archive, path.name)
            require(index.get("cooked") is True and index["pack_id"] == owner
                    and int(index["part"]) == pin[0] and int(index["parts"]) == pin[1], f"{path.name}: cooked identity")
            members.extend(_zip_members(archive, path, index, "cooked", path.name))
        seen[owner].add(pin[0])
    for cooked_id, parts in packs.items():
        want = {pin[0] for pin in parts.values()}
        require(seen[cooked_id] == want, f"cooked {cooked_id[:8]} parts missing: have {sorted(seen[cooked_id])} of {sorted(want)}")
    # cooked/<FORMAT_TAG>/... plus the cook record cooked/cooked_manifest.json.
    root = pins["cooked_dir"] + "/"
    require(all(m.name.startswith(root) for m in members), f"cooked member outside {root}")
    return members


def feedback_members(path, pins):
    if path is None:
        return []
    require(sha256_file(path) == pins["feedback_archive_sha256"], "feedback archive differs from its pin")
    folder = pins["feedback_dir"] + "/" + pins["feedback_archive_sha256"] + "/"
    with zipfile.ZipFile(path) as archive:
        index = _part_index(archive, path.name)
        require(index["pack_id"] == pins["feedback_pack_id"], "feedback pack id differs")
        # An add-on cook of effect sprites also writes its partial
        # effects/effect_index.bin; only the pinned overlay files are carried.
        index = dict(index, members=[row for row in index["members"]
                                     if not (isinstance(row, list) and row and row[0] == "cooked/v2/effects/effect_index.bin")])
        members = _zip_members(archive, path, index, "feedback", path.name,
                               rename=lambda name: folder + PurePosixPath(name).name)
    require(sorted(m.name[len(folder):] for m in members) == sorted(pins["feedback_files"]), "feedback file set differs")
    for member in members:
        size, _ = pins["feedback_files"][member.name[len(folder):]]
        require(member.size == size, f"{member.name}: size differs from its pin")
    return members


def equipment_members(rules, effects, pins):
    """The equipment five-systems rules and effects built from the original
    523 tables (tools/equipment/build_five_systems.py / build_five_effects.py),
    accepted only with the bytes the game code pins."""
    if rules is None:
        require(effects is None, "--equipment-effects needs --equipment-rules")
        return [], None
    raw = rules.read_bytes()
    require(is_sha(pins["equipment_rules_sha256"]), "this game code pins no equipment rules")
    require(hashlib.sha256(raw).hexdigest() == pins["equipment_rules_sha256"], "equipment rules differ from pack_store.gd")
    members = [Member("equipment523/rules.json", "addon", len(raw), ("bytes", raw))]
    if effects is not None:
        data = effects.read_bytes()
        require(hashlib.sha256(data).hexdigest() == pins["equipment_effects_sha256"], "equipment effects differ from pack_store.gd")
        members.append(Member("equipment523/effects.json", "addon", len(data), ("bytes", data)))
    section = {"root": "equipment523", "manifest": "equipment523/rules.json", "manifest_sha256": hashlib.sha256(raw).hexdigest()}
    return members, section


def lobby_members(path, pins):
    """The original lobby Spine pack (TWILIGHT_original_Spine_lobby_applied_
    20261112.zip, the three published parts joined) as the lobby section, each
    member byte for byte. lobby_pack_installer.gd pins the archive."""
    if path is None:
        return [], None
    require(is_sha(pins["lobby_archive_sha256"]), "this game code pins no lobby pack")
    require(sha256_file(path) == pins["lobby_archive_sha256"], "lobby archive differs from lobby_pack_installer.gd")
    members = []
    with zipfile.ZipFile(path) as archive:
        for info in archive.infolist():
            if info.is_dir():
                continue
            members.append(Member("lobby/" + info.filename, "addon", info.file_size, ("zip", path, info.filename)))
    section = {"root": "lobby", "manifest": "lobby/original_ui.json", "manifest_sha256": pins["lobby_manifest_sha256"]}
    require(any(m.name == section["manifest"] for m in members), "lobby archive has no original_ui.json")
    return members, section


def guardian_members(path, pins):
    """The guardian glow atlas (plist and page) taken from the original
    UI128.dat container, pinned by data/growth/guardian_media.json."""
    if path is None:
        return [], None
    index = pins["guardian"]
    require(isinstance(index.get("members"), dict) and index.get("page") in index["members"], "this game code pins no guardian media")
    require(sha256_file(path) == index.get("container_sha256"), "UI128.dat differs from guardian_media.json")
    members = []
    with zipfile.ZipFile(path) as container:
        for name, spec in sorted(index["members"].items()):
            data = container.read(name)
            require(len(data) == spec["bytes"] and hashlib.sha256(data).hexdigest() == spec["sha256"], f"{name} differs from guardian_media.json")
            members.append(Member("guardian523/" + name, "addon", len(data), ("bytes", data)))
    page = index["members"][index["page"]]
    section = {"root": "guardian523", "manifest": "guardian523/" + index["page"], "manifest_sha256": page["sha256"]}
    return members, section


def startup_members(paths):
    """Each published shard becomes exactly the folder its installer wrote."""
    members, indexes = [], []
    for path in paths:
        with zipfile.ZipFile(path) as archive:
            raw = archive.read(STARTUP_INDEX)
            index_sha = hashlib.sha256(raw).hexdigest()
            parsed = json.loads(raw.decode("utf-8"))
            require(parsed.get("schema") == STARTUP_SCHEMA and isinstance(parsed.get("files"), dict) and parsed["files"],
                    f"{path.name}: startup index schema")
            folder = f"startup_bakes/{index_sha}/"
            members.append(Member(folder + STARTUP_INDEX, "startup", len(raw), ("bytes", raw)))
            names = set(archive.namelist())
            for key in sorted(parsed["files"]):
                meta = parsed["files"][key]
                require(re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", key) is not None and len(key) <= 180, f"startup name {key}")
                length = int(meta.get("stored_bytes", meta.get("bytes", -1)))
                count = (length + STARTUP_CHUNK - 1) // STARTUP_CHUNK
                chunks = [f"data/{key}/{n}" for n in range(count)]
                require(all(c in names for c in chunks), f"{path.name}: {key} chunks missing")
                members.append(Member(folder + key + ".bin", "startup", length, ("concat", path, chunks)))
            indexes.append({"file": path.name, "index_sha256": index_sha, "entries": len(parsed["files"])})
    return members, indexes


def startup_check(members):
    """Every startup .bin must match its index's stored digest."""
    by_folder = {}
    for m in members:
        if m.group == "startup":
            by_folder.setdefault(m.name.rsplit("/", 1)[0], []).append(m)
    for folder, rows in by_folder.items():
        index = next(m for m in rows if m.name.endswith("/" + STARTUP_INDEX))
        files = json.loads(index.source[1].decode("utf-8"))["files"]
        for m in rows:
            if m is index:
                continue
            meta = files[PurePosixPath(m.name).stem]
            require(m.sha256 == meta.get("stored_sha256", meta.get("sha256")), f"{m.name}: stored digest differs")


def used_filter(members, used_path, descriptor):
    """Leave out original members the used set does not name. Manifests,
    the tables ZIP and every non-original group are always kept."""
    if used_path is None:
        return members, {"applied": False}
    used = json.loads(Path(used_path).read_text(encoding="utf-8"))
    rows = used.get("members") if isinstance(used, dict) else None
    require(isinstance(rows, list), "--used-set needs {\"members\": [...]}")
    # Rows are paths, or {member_path, size, sha256, ...} from the missing gate.
    expected = {}
    for row in rows:
        if isinstance(row, str):
            expected[row] = None
        else:
            require(isinstance(row, dict) and safe_relative(row.get("member_path")), f"used-set row {row!r}")
            pin = (row.get("size"), row.get("sha256"))
            require(pin[0] is None or isinstance(pin[0], int), f"used-set size of {row['member_path']}")
            require(pin[1] is None or is_sha(pin[1]), f"used-set sha256 of {row['member_path']}")
            expected[row["member_path"]] = pin
    # The extracted pack's own descriptor files are written by the installer
    # (this builder makes the game pack descriptor); they are no members.
    generated = sorted(n for n in expected if n in GENERATED_FILES)
    for name in generated:
        expected.pop(name)
    keep = set(expected)
    keep.add(descriptor["tables"]["path"])
    for section in SECTIONS:
        if isinstance(descriptor.get(section), dict):
            keep.add(descriptor[section]["manifest"])
    kept, omitted, omitted_bytes = [], [], 0
    for m in members:
        if m.group != "original" or m.name in keep:
            kept.append(m)
        else:
            omitted.append(m.name)
            omitted_bytes += m.size
    known = {m.name for m in members}
    unknown = sorted(n for n in keep if n not in known)
    require(not unknown, f"used set names {len(unknown)} members the pack lacks, e.g. {unknown[:3]}")
    for m in kept:
        pin = expected.get(m.name)
        if pin and pin[0] is not None:
            require(m.size == pin[0], f"{m.name}: {m.size} bytes, used set says {pin[0]}")
    return kept, {"applied": True, "schema": used.get("schema", ""), "expected": expected,
                  "used_set_sha256": sha256_file(Path(used_path)), "generated_skipped": generated, "omitted": len(omitted),
                  "omitted_bytes": omitted_bytes, "omitted_listing_sha256": hashlib.sha256("\n".join(sorted(omitted)).encode()).hexdigest()}


def group_digest(members) -> str:
    """Order-free digest of a group: sorted "path\\0bytes\\0sha256\\n" rows.
    The installer recomputes it from the extracted files."""
    digest = hashlib.sha256()
    for m in sorted(members, key=lambda m: m.name):
        digest.update(f"{m.name}\0{m.size}\0{m.sha256}\n".encode())
    return digest.hexdigest()


def _cost(m) -> int:
    """Bytes a member occupies in a part: data plus local/central headers and
    its row in the part index."""
    return m.packed + 128 + len(m.name.encode()) * 3 + 100


def _greedy(members, cap, max_entries):
    parts, current, size = [], [], 0
    for m in members:
        cost = _cost(m)
        if current and (size + cost > cap or len(current) + 3 >= max_entries):
            parts.append(current)
            current, size = [], 0
        current.append(m)
        size += cost
    if current:
        parts.append(current)
    return parts


def plan_parts(members, max_bytes, max_entries):
    """Fewest parts under both limits (bytes and entries), filled evenly.

    Members are placed largest first, each into the part with the fewest bytes
    that still has room for it (bytes and entries), so big and small files mix
    and no part ends up small because of the entry limit. Within a part the
    members keep the (group, path) order. Deterministic: ties go to the lower
    part number and equal sizes are ordered by path. The installer sorts the
    cooked rows itself, so they need not be contiguous across parts."""
    limit = max_bytes - DESCRIPTOR_RESERVE
    entries = max_entries - 3
    for m in members:
        require(_cost(m) < limit, f"member larger than a part: {m.name}")
    if not members:
        return []
    total = sum(_cost(m) for m in members)
    count = max(-(-total // limit), -(-len(members) // entries))
    order = sorted(members, key=lambda m: (-_cost(m), m.name))
    rank = {id(m): n for n, m in enumerate(members)}
    while True:
        sizes, counts, parts = [0] * count, [0] * count, [[] for _ in range(count)]
        placed = True
        for m in order:
            cost = _cost(m)
            best = None
            for n in range(count):
                if sizes[n] + cost <= limit and counts[n] < entries and (best is None or sizes[n] < sizes[best]):
                    best = n
            if best is None:
                placed = False
                break
            sizes[best] += cost
            counts[best] += 1
            parts[best].append(m)
        if placed:
            return [sorted(p, key=lambda m: rank[id(m)]) for p in parts]
        count += 1


def zip_entry(name: str, compress: bool = False) -> zipfile.ZipInfo:
    info = zipfile.ZipInfo(name, DATE)
    info.compress_type = zipfile.ZIP_DEFLATED if compress else zipfile.ZIP_STORED
    info.external_attr = 0o600 << 16
    info.create_system = 3
    return info


def canonical(value) -> bytes:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()


def write_part(path: Path, index: dict, chunk, opened, descriptor_bytes=None):
    with zipfile.ZipFile(path, "x", zipfile.ZIP_STORED, allowZip64=False, compresslevel=DEFLATE_LEVEL) as archive:
        archive.writestr(zip_entry(PREFIX + PART_INDEX, True), canonical(index))
        if descriptor_bytes is not None:
            archive.writestr(zip_entry(PREFIX + DESCRIPTOR), descriptor_bytes)
        for m in chunk:
            digest = hashlib.sha256()
            with archive.open(zip_entry(PREFIX + m.name, deflated(m)), "w") as target:
                for block in m.chunks(opened):
                    digest.update(block)
                    target.write(block)
            require(digest.hexdigest() == m.sha256, f"{m.name} changed while packing")


def build(args) -> dict:
    pins = code_pins(args.repo)
    descriptor, members = original_members(args.pack_zip, pins)
    sections, extra = addon_members(args.addon_zip, pins)
    for section, entry in sections.items():
        if section in descriptor:
            require(descriptor[section] == entry, f"add-on {section} differs from the pack's own section")
            extra = [m for m in extra if not m.name.startswith(entry["root"] + "/")]
        else:
            descriptor[section] = entry
    require(descriptor.get("bank", {}).get("manifest_sha256") == pins["cooked_bank_sha256"] or not args.cooked_zip,
            "cooked actors were made from another bank")
    members += extra
    equipment, equipment_section = equipment_members(args.equipment_rules, args.equipment_effects, pins)
    if equipment_section is not None:
        require("equipment523" not in descriptor, "the original pack already has an equipment523 section")
        descriptor["equipment523"] = equipment_section
        members += equipment
    for found, section in (lobby_members(args.lobby_zip, pins), guardian_members(args.guardian_ui128, pins)):
        if section is not None:
            key = section["root"]
            require(key not in descriptor, f"the original pack already has a {key} section")
            descriptor[key] = section
            members += found
    members += cooked_members(args.cooked_zip, pins)
    members += feedback_members(args.feedback_zip, pins)
    startup, startup_indexes = startup_members(args.startup_zip)
    members += startup
    members, used = used_filter(members, args.used_set, descriptor)
    names = [m.name for m in members]
    require(len(names) == len(set(names)), "duplicate member names across inputs")
    members.sort(key=lambda m: (GROUPS.index(m.group), m.name))
    opened = {}
    try:
        measure(members, opened)
        startup_check(members)
        for m in members:
            pin = used.get("expected", {}).get(m.name)
            if pin and pin[1] is not None:
                require(m.sha256 == pin[1], f"{m.name}: SHA-256 differs from the used set")
        used.pop("expected", None)
        for section, file_name in SECTIONS.items():
            entry = descriptor.get(section)
            if isinstance(entry, dict):
                row = next((m for m in members if m.name == entry["manifest"]), None)
                require(row is not None and row.sha256 == entry["manifest_sha256"], f"{section} manifest differs from its pin")
        tables = next((m for m in members if m.name == descriptor["tables"]["path"]), None)
        require(tables is not None and tables.sha256 == pins["tables_sha256"], "tables ZIP differs from its pin")
        groups = {}
        for group in GROUPS:
            rows = [m for m in members if m.group == group]
            if rows:
                groups[group] = {"members": len(rows), "bytes": sum(m.size for m in rows), "digest": group_digest(rows)}
        game = {"schema": GAME_SCHEMA, "groups": groups}
        if "cooked" in groups:
            game["cooked"] = {"cooked_id": pins["cooked_id"], "root": pins["cooked_dir"] + "/" + pins["cooked_format_tag"]}
        if "feedback" in groups:
            game["feedback"] = {"folder": pins["feedback_dir"] + "/" + pins["feedback_archive_sha256"]}
        if startup_indexes:
            game["startup"] = [row["index_sha256"] for row in startup_indexes]
        # Identical bytes travel once: a later original/add-on member with the
        # same SHA-256 and size as an earlier one is not stored again; the part
        # that carries the first one lists it as a copy and the installer
        # writes a real file there (read speed before storage). Cooked,
        # feedback and startup members keep their own entries (digest pins).
        first, copies = {}, {}
        for m in members:
            if m.group not in DEDUPED_GROUPS:
                continue
            key = (m.sha256, m.size)
            if key in first:
                copies.setdefault(first[key].name, []).append(m.name)
            else:
                first[key] = m
        copied = {name for names in copies.values() for name in names}
        stored = [m for m in members if m.name not in copied]
        parts = plan_parts(stored, args.part_bytes, args.part_entries)
        descriptor = {k: v for k, v in descriptor.items() if k not in ("pack_id", "members", "bytes", "parts", "member_listing_sha256")}
        descriptor["game_pack"] = game
        descriptor["members"] = len(members)
        descriptor["bytes"] = sum(m.size for m in members)
        descriptor["parts"] = len(parts)
        descriptor["member_listing_sha256"] = group_digest(members)
        descriptor["pack_id"] = hashlib.sha256(canonical(descriptor)).hexdigest()
        descriptor_bytes = json.dumps(descriptor, ensure_ascii=False, indent=1, sort_keys=True).encode() + b"\n"
        out = args.output
        out.mkdir(mode=0o700)
        written = []
        for number, chunk in enumerate(parts, 1):
            name = FILE_NAME.format(id8=descriptor["pack_id"][:8], part=number, parts=len(parts))
            index = {"schema": PART_SCHEMA, "pack_id": descriptor["pack_id"], "part": number, "parts": len(parts),
                     "game": True, "members": [[m.name, m.size, m.sha256] for m in chunk]}
            part_copies = [[target, m.name] for m in chunk for target in copies.get(m.name, [])]
            if part_copies:
                index["copies"] = part_copies
            write_part(out / name, index, chunk, opened, descriptor_bytes if number == 1 else None)
            size = (out / name).stat().st_size
            require(size < 2**31, f"{name} reached 2 GiB")
            written.append({"file": name, "members": len(chunk), "bytes": size, "sha256": sha256_file(out / name)})
    finally:
        for archive in opened.values():
            archive.close()
    report = {"pack_id": descriptor["pack_id"], "members": descriptor["members"], "bytes": descriptor["bytes"],
              "copies": {"files": len(copied), "bytes": sum(m.size for m in members if m.name in copied)},
              "parts": written, "groups": groups, "startup_indexes": startup_indexes, "used_set": used,
              "sections": {k: v.get("manifest_sha256") for k, v in descriptor.items() if isinstance(v, dict) and k in SECTIONS},
              "pins": {"cooked_members_digest": groups.get("cooked", {}).get("digest", ""),
                       "feedback_members_digest": groups.get("feedback", {}).get("digest", "")}}
    (out / "game_pack_report.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n")
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--pack-zip", type=Path, action="append", default=[], help="original pack part (all parts)")
    parser.add_argument("--addon-zip", type=Path, action="append", default=[], help="published add-on ZIP")
    parser.add_argument("--cooked-zip", type=Path, action="append", default=[], help="pinned cooked actor part (all parts)")
    parser.add_argument("--feedback-zip", type=Path, help="pinned combat feedback sidecar ZIP")
    parser.add_argument("--startup-zip", type=Path, action="append", default=[], help="startup seed shard")
    parser.add_argument("--equipment-rules", type=Path, help="five-systems rules.json built from the original tables")
    parser.add_argument("--equipment-effects", type=Path, help="five-systems effects.json built on those rules")
    parser.add_argument("--lobby-zip", type=Path, help="original lobby Spine archive (the three published parts joined)")
    parser.add_argument("--guardian-ui128", type=Path, help="original Client/Data/UI128.dat for the guardian glow atlas")
    parser.add_argument("--used-set", type=Path, help="used original members {\"members\": [...]} from the missing gate")
    parser.add_argument("--part-bytes", type=int, default=MAX_PART_BYTES)
    parser.add_argument("--part-entries", type=int, default=MAX_PART_ENTRIES)
    parser.add_argument("--repo", type=Path, default=REPO, help="game code checkout whose pins are used")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(argv)
    out = args.output.resolve()
    if out == REPO or REPO in out.parents:
        parser.error("--output must be outside the repository")
    if out.exists():
        parser.error("--output must be a new directory")
    if not 0 < args.part_bytes < 2**31 or not 4 <= args.part_entries <= 65_000:
        parser.error("parts must stay below 2 GiB and 65,535 entries")
    try:
        print(json.dumps(build(args), ensure_ascii=False, indent=1))
    except PackError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
