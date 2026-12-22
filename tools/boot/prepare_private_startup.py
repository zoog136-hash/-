#!/usr/bin/env python3
"""Build optional static 523 startup data against the exact Android export."""

import argparse
import errno
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import time

from build_startup_bakes import HEX, REQUIRED, build_release

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "android"))
from startup_ota import digest, read_pack

SEED_MEMBER = "prepared_startup/source523_seed.json"
SEED_ENV = "TWILIGHT_PRIVATE_STARTUP_SEED_PIN"
# item_book523_collections: built when the 장비 컬렉션 window first opens; the
# build opens the feature windows once (benchmark_full_startup.gd).
# The two definitions relation indexes of the item acquisition window
# (item_acquisition523.npc_places); the build prepares them as well.
# bag_substitute_index: read under the loading screen before drops
# (scripts/loot/bag_substitute_index.gd); the build stores it explicitly.
STATIC_INDEX_MODELS = {"skill_card523_index", "trade523_market_index", "item_book523_collections",
                       "bag_substitute_index",
                       "definitions_index_NpcSpawnPackNpcClassView_NpcClassID",
                       "definitions_index_NpcSpawnPackTerritory_NpcSpawnPackID"}
REQUIRED_AT_BOOT = REQUIRED | {
    "card_collection523_projection", "shop_skill_book_contracts523", "source523_shop_input", "source_dungeon_candidate",
    "source523_consumable_territories", "source523_craft_input_ids", "source523_town_npc_regions",
    "sp2_manifest_actors", "sp2_manifest_members", "sp2_manifest_top",
    # Skill catalog records after prepare_source_direct (skill_catalog.gd).
    "skill_source_direct523",
    # Unconfirmed-item contracts (unconfirmed523.configure at boot).
    "unconfirmed523_item_contracts",
}
WORLD_HITS = {
    "card_collection523_projection",
    "native_item_templates", "equipment_rules_runtime", "equipment_rules_catalog_records",
    "world_initial_item_weights", "player_original_profiles523",
}


def export(godot, preset, target, env, timeout):
    subprocess.run([godot, "--headless", "--path", ROOT, "--export-pack", preset, target],
                   env=env, timeout=timeout, check=True, stdout=subprocess.DEVNULL)
    return read_pack(target)


def make_options(source):
    descriptor = json.loads((source / "source523_pack.json").read_bytes())
    maps, tiles = descriptor["maps"], descriptor["tiles"]
    return {
        "enabled": True,
        "navigation_profile": "CURRENT523_GENERIC_S32_OWN_ALLOWLIST_V1",
        "native_land_id": descriptor.get("start_land_id", 4),
        "raw_root": str(source / maps["root"]),
        "tile_root": str(source / tiles["root"]),
        "source_manifest_sha256": maps["manifest_sha256"],
        "tile_manifest_sha256": tiles["manifest_sha256"],
    }


LOBBY_SCENE = "UI/CharacterSelectScene.csb"


def preparation_scope(options, ui_sha256=None, ui_lobby=False):
    # The production readers independently check these hashes. Require that
    # both map domains were actually compiled before delivering a seed.
    # With an original main UI selection, its loading scope (the only original
    # UI data the boot loading screen reads; no full-bake fallback) and the
    # full UI bake it is produced from are required as well. The account
    # lobby's scope is produced only from a UI pack whose manifest carries the
    # original character screens (ui51+, benchmark_full_startup.gd and the
    # HUD's rebuild check the same scene), so it is required only then.
    scope = REQUIRED_AT_BOOT | STATIC_INDEX_MODELS | {
        "current523_source_pack_" + options["source_manifest_sha256"][:16],
        "current523_tile_pack_" + options["tile_manifest_sha256"][:16],
    }
    if ui_sha256:
        scope |= {"original_ui_pack_" + ui_sha256[:16], "original_ui_loading_" + ui_sha256[:16]}
        if ui_lobby:
            scope.add("original_ui_lobby_" + ui_sha256[:16])
    return scope


def ui_has_lobby_scenes(source):
    """Whether the selected original UI manifest lists the original character screens."""
    descriptor = json.loads((source / "source523_pack.json").read_bytes())
    addons_path = source / "source523_addons.json"
    addons = json.loads(addons_path.read_bytes()) if addons_path.is_file() else {}
    ui = descriptor.get("ui", addons.get("ui") if isinstance(addons, dict) else None)
    if not isinstance(ui, dict):
        return False
    manifest = source / str(ui.get("manifest", str(ui.get("root", "ui")) + "/original_ui.json"))
    if not manifest.is_file():
        return False
    scenes = json.loads(manifest.read_bytes()).get("scenes", {})
    return isinstance(scenes, dict) and LOBBY_SCENE in scenes


def ui_selection_sha256(source):
    """The original main UI pin the game selects for this pack (source523_pack.gd selections())."""
    descriptor = json.loads((source / "source523_pack.json").read_bytes())
    addons_path = source / "source523_addons.json"
    addons = json.loads(addons_path.read_bytes()) if addons_path.is_file() else {}
    ui = descriptor.get("ui", addons.get("ui") if isinstance(addons, dict) else None)
    if not isinstance(ui, dict):
        return None
    sha = str(ui.get("manifest_sha256", "")).lower()
    if not HEX.fullmatch(sha):
        raise ValueError("invalid original UI selection pin")
    return sha


def producer_members(pack):
    # global_code_key enumerates every file in these trees, including compiled
    # scripts. The matched OTA needs the union of the shell and its overlay.
    return {name: value for name, value in pack.members.items() if name.startswith(("scripts/", "data/"))}


def verify_seed_exports(built, android, ota, pin):
    stamp = (len(pin), digest(pin))
    for candidate in (android, ota):
        if candidate.members.get(SEED_MEMBER) != stamp:
            raise ValueError("export did not include the exact startup seed pin")
    producers = producer_members(built)
    if producer_members(android) != producers or (producers | producer_members(ota)) != producers:
        raise ValueError("the APK or its OTA overlay changed the compiled seed producers")


def run_game(godot, pack, script, source, work, env, timeout):
    log = work / (script.stem + ".log")
    began = time.monotonic_ns()
    with log.open("w") as stream:
        status = subprocess.run([godot, "--headless", "--main-pack", pack, "--script", script, "--",
                                 f"--source523-pack={source}"], cwd=work, env=env, timeout=timeout,
                                stdout=stream, stderr=subprocess.STDOUT)
    elapsed_ms = (time.monotonic_ns() - began) // 1_000_000
    messages = log.read_text()
    if status.returncode or re.search(r"^\s*(?:SCRIPT )?ERROR:", messages, re.M):
        failures = re.findall(r"^(?:FULLSTARTUP|PRIVATE_STARTUP_INSTALL)_FAIL .*", messages, re.M)
        failures += re.findall(r"\bev=end stage=(\S+) ok=false\b", messages)
        raise ValueError(f"{script.stem} did not pass: {failures[:6]}")
    return messages, elapsed_ms


def installed_selection(source):
    """The seed must not replace the original pack or its add-on/cooked state."""
    selection = {}
    for name in ("source523_pack.json", "source523_addons.json", "installed_parts.json", "cooked_actors.json"):
        target = source / name
        if target.is_file():
            selection[name] = digest(target.read_bytes())
    return selection


def stage_selection(source, installed):
    def link_or_copy(path, target):
        try:
            os.link(path, target)
        except OSError as error:
            if error.errno != errno.EXDEV:
                raise
            shutil.copyfile(path, target)

    installed.mkdir(mode=0o700)
    for entry in source.iterdir():
        # Preserve path types: the map and image readers refuse symlinks.
        # The chooser adds only new files below startup_bakes and incoming.
        # Copy writable selection metadata rather than sharing its inode.
        if entry.name.startswith("incoming-"):
            continue
        if entry.is_symlink():
            raise ValueError("use extracted resources for the private installation check")
        if entry.is_dir():
            shutil.copytree(entry, installed / entry.name, symlinks=True, copy_function=link_or_copy)
        elif entry.is_file():
            shutil.copyfile(entry, installed / entry.name)


def verify_delivery(godot, runtime, source, work, bundle, launch, required, timeout):
    installed = work / "installed-source"
    stage_selection(source, installed)
    before = installed_selection(installed)
    install_receipt = work / "install.json"
    pin = json.loads((bundle / "source523_seed.json").read_bytes())
    archives = sorted(bundle.glob("twilight523-startup-*.zip"))
    verify_env = {**launch, "TWILIGHT_ENTRY_RESULT": str(install_receipt),
                  "TWILIGHT_PREPARED_ARCHIVES": json.dumps([str(path) for path in archives]),
                  "TWILIGHT_PREPARED_SOURCE_KEY": pin["source"]}
    run_game(godot, runtime, ROOT / "tools/boot/verify_private_startup_install.gd",
             installed, work, verify_env, timeout)
    result = json.loads(install_receipt.read_bytes())
    if (not result.get("ok") or result.get("archives") != len(pin["archives"])
            or not required.issubset(result.get("models", []))
            or installed_selection(installed) != before or installed_selection(source) != before):
        raise ValueError("actual resource installer did not preserve the selected pack and install all required models")

    # A different process with no device cache or save from preparation. The
    # installed seed is found through the packaged pin and normal selection.
    receipt = work / "verified_first_move.json"
    settings = work / "verify_options.json"
    settings.write_text(json.dumps(make_options(installed)))
    profile = work / "profile-after-install"
    restart = {**launch, "XDG_DATA_HOME": str(profile / "data"),
               "XDG_CONFIG_HOME": str(profile / "config"), "XDG_CACHE_HOME": str(profile / "cache"),
               "TWILIGHT_ENTRY_OPTIONS": str(settings), "TWILIGHT_ENTRY_RESULT": str(receipt),
               "TWILIGHT_FULLSTARTUP_MOVEMENT_PROBE": "1", "TWILIGHT_FULLSTARTUP_BAG_PROBE": "1"}
    messages, elapsed_ms = run_game(godot, runtime, ROOT / "tools/boot/benchmark_full_startup.gd",
                                    installed, work, restart, timeout)
    boot = json.loads(receipt.read_bytes())
    hits = set(re.findall(r"\bev=cache stage=(\S+)[^\n]*\bseed=true[^\n]*\bresult=hit\b", messages))
    if not boot.get("ok") or boot.get("startup_source_key") != pin["source"] or not WORLD_HITS.issubset(hits):
        raise ValueError(f"installed first launch did not use all core prepared models: {sorted(WORLD_HITS - hits)}")
    return {
        "installer_ms": result["elapsed_ms"], "installed_models": len(result["models"]),
        "first_move_ms": boot["phases_us"]["first_movement_engine_us"] // 1000,
        "first_bag_two_frames_ms": boot["phases_us"]["bag_two_frames_us"] // 1000,
        "original_bag": boot["bag_probe"]["original_inventory_route"], "smoke_process_ms": elapsed_ms,
        "verified_world_hits": sorted(WORLD_HITS), "scope": "desktop headless Godot, compiled Android PCK",
        "phases_us": {k: v for k, v in sorted(boot.get("phases_us", {}).items()) if isinstance(v, int)},
        "boot_stages_ms": boot_stage_ms(messages),
    }


def boot_stage_ms(messages):
    """Total ms per BOOT_PROGRESS stage (ev=end lines, scripts/boot/boot_progress_log.gd).
    Stage names and times only: tells a cold disk cache (loading_tables_check
    and per-table checks grow) from a code regression in the smoke record."""
    totals = {}
    for stage, ms in re.findall(r"\bev=end stage=(\S+)[^\n]*?\bms=(\d+)", messages):
        totals[stage] = totals.get(stage, 0) + int(ms)
    return dict(sorted(totals.items()))


def prepare(godot, source, output, timeout, compact=False):
    if output.is_relative_to(ROOT) or output.exists():
        raise ValueError("use a new private output directory outside the repository")
    if (source / "startup_bakes").exists():
        raise ValueError("use the unpacked original build inputs before installing startup bakes")
    output.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix="prepare-startup-", dir=output.parent) as directory:
        work = Path(directory)
        env = {name: value for name, value in os.environ.items() if not name.startswith("TWILIGHT_")}
        runtime = work / "runtime.pck"
        compiled = export(godot, "Android", runtime, env, timeout)
        options = make_options(source)
        settings = work / "options.json"
        settings.write_text(json.dumps(options))
        receipt = work / "startup.json"
        profile = work / "profile"
        launch = {**env, "TWILIGHT_FULLSTARTUP_CONDITION": "first", "TWILIGHT_BAKE_DISK_REQUIRED": "1"}
        build = {**launch, "XDG_DATA_HOME": str(profile / "data"),
                 "XDG_CONFIG_HOME": str(profile / "config"), "XDG_CACHE_HOME": str(profile / "cache"),
                 "TWILIGHT_ENTRY_OPTIONS": str(settings), "TWILIGHT_ENTRY_RESULT": str(receipt),
                 "TWILIGHT_BUILD_PREPARED_STARTUP": "1", "TWILIGHT_FULLSTARTUP_MOVEMENT_PROBE": "1"}
        unprepared_messages, _ = run_game(godot, runtime, ROOT / "tools/boot/benchmark_full_startup.gd", source, work, build, timeout)
        result = json.loads(receipt.read_bytes())
        source_key = result.get("startup_source_key", "")
        unprepared_movement_us = result.get("phases_us", {}).get("first_movement_engine_us", 0)
        caches = list(profile.glob("data/godot/app_userdata/*/current523_bake"))
        if not result.get("ok") or not HEX.fullmatch(source_key) or len(caches) != 1 or unprepared_movement_us <= 0:
            raise ValueError("startup requires a verified source, a unique cache and actual first movement")
        bundle = work / "bundle"
        ui_sha256 = ui_selection_sha256(source)
        required = preparation_scope(options, ui_sha256, bool(ui_sha256) and ui_has_lobby_scenes(source))
        summary = build_release(caches[0], bundle, source_key, required=required,
                                compact_godot=godot if compact else None, timeout=timeout)
        shutil.rmtree(profile)
        pin = bundle / "source523_seed.json"
        selected = {**env, SEED_ENV: str(pin)}
        android = export(godot, "Android", work / "pinned.pck", selected, timeout)
        ota = export(godot, "AndroidUpdatePack", work / "update.pck", selected, timeout)
        verify_seed_exports(compiled, android, ota, pin.read_bytes())
        installer = work / "profile-install"
        launch = {**launch, "XDG_DATA_HOME": str(installer / "data"),
                  "XDG_CONFIG_HOME": str(installer / "config"), "XDG_CACHE_HOME": str(installer / "cache")}
        summary["verification"] = verify_delivery(godot, work / "pinned.pck", source, work,
                                                  bundle, launch, required, timeout)
        summary["verification"]["unprepared_first_move_ms"] = unprepared_movement_us // 1000
        summary["verification"]["unprepared_phases_us"] = {k: v for k, v in sorted(result.get("phases_us", {}).items()) if isinstance(v, int)}
        summary["verification"]["unprepared_boot_stages_ms"] = boot_stage_ms(unprepared_messages)
        summary["exports"] = {}
        for existing, name in (("pinned.pck", "twilight-private-android.pck"),
                               ("update.pck", "twilight-private-update.pck")):
            path = work / existing
            with path.open("rb") as stream:
                summary["exports"][name] = {"bytes": path.stat().st_size,
                                            "sha256": hashlib.file_digest(stream, "sha256").hexdigest()}
            path.rename(bundle / name)
        (bundle / "verification.json").write_text(json.dumps(summary, sort_keys=True, indent=2) + "\n")
        bundle.rename(output)
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--source523-pack", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--timeout", type=int, default=1200)
    # Raw by default (2026-12-09 policy: read speed before storage). The game
    # pack deflates the seeds for transport (523.1187: 963 MB raw -> 104 MB in
    # the pack); on the device they stay in the form read without decoding.
    parser.add_argument("--compact", action=argparse.BooleanOptionalAction, default=False,
                        help="Store larger verified bakes in seekable Zstandard blocks on the device (zstd 963 -> 69 MB)")
    args = parser.parse_args()
    try:
        summary = prepare(args.godot.resolve(), args.source523_pack.resolve(), args.output.resolve(), args.timeout, args.compact)
    except (KeyError, OSError, ValueError, subprocess.SubprocessError) as error:
        parser.exit(1, f"private startup preparation failed: {error}\n")
    print(json.dumps(summary, sort_keys=True))


if __name__ == "__main__":
    main()
