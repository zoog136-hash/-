#!/usr/bin/env python3
"""Package verified outputs of an isolated TWILIGHT startup. No source ZIPs or saves."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
import zipfile

SCHEMA = "twilight.current523.startup-bakes.v1"
BUILD_SCHEMA = "twilight.current523.startup-build.v1"
BAKE_SCHEMA = "twilight.current523.bake.v1"
INDEX = "startup_bakes.json"
CHUNK = 1024 * 1024
MAX_INDEX = 256 * 1024
MAX_PAYLOAD = 1536 * 1024 * 1024
MAX_FILES = 700
MAX_BUILD_ARCHIVES = 12
BUILD_ARCHIVE_LIMIT = 100_000_000
COMPACT_ENCODING = "godot-zstd.v1"
COMPACT_MIN_BYTES = 1024 * 1024
HEX = re.compile(r"[a-f0-9]{64}")
NAME = re.compile(r"(?:definitions_|disk_|current523_source_pack_|current523_tile_pack_|original_ui_(?:pack|loading|lobby)_)[a-zA-Z_0-9]+")
MODELS = {
    "source523_town_npc_regions",
    "card_collection523_projection", "card_slot_relic523_records", "item_book523_collections", "content523_models", "equipment_rules",
    "equipment_rules_catalog_records", "equipment_rules_cold", "equipment_rules_runtime",
    "expedition523_records", "monsterbook523_payload", "monsterbook523_stored_rows",
    "native_item_templates", "option_combat523_records", "player_original_profiles523", "protection523_original",
    "quest523_payload", "quest523_records", "quest_startup_rewards523", "relic_spell_levels", "shop_skill_book_contracts523",
    "source523_consumable_territories", "source523_craft_input_ids", "source523_image_pack",
    "skill_card523_index", "source523_shop_input", "source523_ticket_model", "source_dungeon_candidate", "trade523_market_index",
    "sp2_manifest_actors", "sp2_manifest_members", "sp2_manifest_top", "world_initial_item_weights",
    "skill_source_direct523", "unconfirmed523_item_contracts", "bag_substitute_index",
}
REQUIRED = {
    "native_item_templates", "equipment_rules", "equipment_rules_catalog_records",
    "equipment_rules_runtime", "source523_image_pack", "card_slot_relic523_records",
    "world_initial_item_weights", "player_original_profiles523", "quest_startup_rewards523",
}


def collect(cache, *, only=None, required=None):
    entries = {}
    for path in sorted(cache.glob("*.json")):
        name = path.stem
        if only is not None and name not in only:
            continue
        if name not in MODELS and not NAME.fullmatch(name):
            continue
        if path.is_symlink() or path.stat().st_size > 4096:
            raise ValueError(f"invalid bake pointer: {name}")
        meta = json.loads(path.read_bytes())
        key, digest, length = (meta.get(field) for field in ("key", "sha256", "bytes"))
        generation = meta.get("file", name + ".bin")
        if (meta.get("schema") != BAKE_SCHEMA or not isinstance(key, str) or not HEX.fullmatch(key)
                or not isinstance(digest, str) or not HEX.fullmatch(digest) or type(length) is not int or length <= 0
                or not isinstance(generation, str)
                or not re.fullmatch(re.escape(name) + r"(?:\.g[a-f0-9]{16})?\.bin", generation)):
            raise ValueError(f"invalid bake metadata: {name}")
        data = cache / generation
        if data.is_symlink() or not data.is_file() or data.stat().st_size != length:
            raise ValueError(f"incomplete bake: {name}")
        entries[name] = ({"key": key, "bytes": length, "sha256": digest}, data)
    if required is None:
        required = REQUIRED if only is None else only
    if not required.issubset(entries):
        raise ValueError(f"incomplete original startup: {', '.join(sorted(required - entries.keys()))}")
    if len(entries) > MAX_FILES or sum(meta["bytes"] for meta, _ in entries.values()) > MAX_PAYLOAD:
        raise ValueError("startup bakes exceed the installer limits")
    return entries


def write_archive(path, entries):
    manifest = json.dumps({"schema": SCHEMA, "files": {name: row[0] for name, row in entries.items()}},
                          sort_keys=True, separators=(",", ":")).encode()
    if len(manifest) > MAX_INDEX:
        raise ValueError("startup index exceeds the installer limit")
    with zipfile.ZipFile(path, "x", zipfile.ZIP_DEFLATED, compresslevel=3, allowZip64=False) as zip_file:
        index = zipfile.ZipInfo(INDEX)
        index.compress_type = zipfile.ZIP_DEFLATED
        zip_file.writestr(index, manifest)
        for name, (meta, source) in entries.items():
            sha = hashlib.sha256()
            length = 0
            with source.open("rb") as stream:
                for i, chunk in enumerate(iter(lambda: stream.read(CHUNK), b"")):
                    member = zipfile.ZipInfo(f"data/{name}/{i}")
                    member.compress_type = zipfile.ZIP_DEFLATED
                    zip_file.writestr(member, chunk, compresslevel=3)
                    sha.update(chunk)
                    length += len(chunk)
            if length != meta.get("stored_bytes", meta["bytes"]) or sha.hexdigest() != meta.get("stored_sha256", meta["sha256"]):
                raise ValueError(f"bake changed or damaged while packaging: {name}")
    with path.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    return {"archive_sha256": digest, "index_sha256": hashlib.sha256(manifest).hexdigest(),
            "archive_bytes": path.stat().st_size}


def check_crc(path):
    with zipfile.ZipFile(path) as zip_file:
        if zip_file.testzip() is not None:
            raise ValueError("packed startup archive failed CRC")


def build(cache, output):
    entries = collect(cache)
    output.mkdir(mode=0o700, parents=True)
    path = output / "twilight523-startup-bakes.zip"
    pin = write_archive(path, entries)
    check_crc(path)
    (output / "startup_bake_pin.json").write_text(json.dumps(pin, indent=2) + "\n")
    return {"files": len(entries), "uncompressed_bytes": sum(meta["bytes"] for meta, _ in entries.values()), **pin}


def write_shards(directory, entries, limit=BUILD_ARCHIVE_LIMIT):
    archives = []

    def write_group(group):
        if len(archives) >= MAX_BUILD_ARCHIVES:
            raise ValueError("prepared startup pack has too many archives")
        path = directory / f"twilight523-startup-{len(archives) + 1:02d}.zip"
        pin = write_archive(path, group)
        if pin["archive_bytes"] < limit:
            check_crc(path)
            archives.append(pin)
            return
        path.unlink()
        if len(group) == 1:
            raise ValueError(f"startup bake exceeds the archive size limit: {next(iter(group))}")
        # Try the total compressed length first, then split on whole records
        # near half the uncompressed size. Large models stay atomic.
        target = sum(meta["bytes"] for meta, _ in group.values()) // 2
        boundary = 0
        count = 0
        for _, (meta, _) in list(group.items())[:-1]:
            boundary += 1
            count += meta["bytes"]
            if count >= target:
                break
        members = list(group.items())
        write_group(dict(members[:boundary]))
        write_group(dict(members[boundary:]))

    write_group(entries)
    return archives


def compact_entries(entries, directory, godot, timeout):
    jobs = {name: {"path": str(path), **meta} for name, (meta, path) in entries.items()
            if meta["bytes"] >= COMPACT_MIN_BYTES}
    if not jobs:
        return entries
    directory.mkdir()
    (directory / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Startup bake compression"\n')
    inputs = directory / "jobs.json"
    inputs.write_text(json.dumps(jobs))
    runner = Path(__file__).with_name("compact_startup_bakes.gd")
    subprocess.run([godot, "--headless", "--path", directory, "--script", runner,
                    "--", str(inputs), str(directory)], check=True, timeout=timeout)
    packed = dict(entries)
    for name in jobs:
        target = directory / (name + ".bin")
        meta, _ = entries[name]
        length = target.stat().st_size
        if length >= meta["bytes"]:
            continue
        with target.open("rb") as stream:
            storage_sha = hashlib.file_digest(stream, "sha256").hexdigest()
        packed[name] = ({**meta, "encoding": COMPACT_ENCODING, "stored_bytes": length,
                         "stored_sha256": storage_sha}, target)
    return packed


def build_release(cache, output, source, *, required=None, compact_godot=None, timeout=1200):
    """Prepare an opt-in release pin and private archives. Never writes game assets."""
    if not HEX.fullmatch(source) or output.exists():
        raise ValueError("expected the verified production source key and a new private output path")
    entries = collect(cache, required=required)
    if not entries:
        raise ValueError("no supported startup bakes were produced")
    output.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with TemporaryDirectory(prefix="startup-seed-", dir=output.parent) as work:
        bundle = Path(work) / "release"
        bundle.mkdir(mode=0o700)
        if compact_godot is not None:
            entries = compact_entries(entries, Path(work) / "compact", compact_godot, timeout)
        archives = write_shards(bundle, entries)
        pin = {"schema": BUILD_SCHEMA, "source": source, "archives": archives}
        (bundle / "source523_seed.json").write_text(json.dumps(pin, separators=(",", ":")) + "\n")
        bundle.rename(output)
    return {"files": len(entries), "uncompressed_bytes": sum(meta["bytes"] for meta, _ in entries.values()),
            "installed_bytes": sum(meta.get("stored_bytes", meta["bytes"]) for meta, _ in entries.values()),
            "archive_bytes": sum(pin["archive_bytes"] for pin in archives), "archives": len(archives)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.resolve().is_relative_to(Path(__file__).resolve().parents[2]):
        parser.error("write the private package outside the game repository")
    print(json.dumps(build(args.cache.resolve(), args.output.resolve()), indent=2))


if __name__ == "__main__":
    main()
