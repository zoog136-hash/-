#!/usr/bin/env python3
"""Build optional static 523 startup data against the exact Android export."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory

from build_startup_bakes import HEX, REQUIRED, build_release

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "android"))
from startup_ota import digest, read_pack

SEED_MEMBER = "prepared_startup/source523_seed.json"
SEED_ENV = "TWILIGHT_PRIVATE_STARTUP_SEED_PIN"
STATIC_INDEX_MODELS = {"skill_card523_index", "trade523_market_index"}
REQUIRED_AT_BOOT = REQUIRED | {
    "shop_skill_book_contracts523", "source523_shop_input", "source_dungeon_candidate",
    "source523_consumable_territories", "source523_craft_input_ids", "source523_town_npc_regions",
    "sp2_manifest_actors", "sp2_manifest_members", "sp2_manifest_top",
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


def preparation_scope(options):
    # The production readers independently check these hashes. Require that
    # both map domains were actually compiled before delivering a seed.
    return REQUIRED_AT_BOOT | STATIC_INDEX_MODELS | {
        "current523_source_pack_" + options["source_manifest_sha256"][:16],
        "current523_tile_pack_" + options["tile_manifest_sha256"][:16],
    }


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
        launch = {**env, "XDG_DATA_HOME": str(profile / "data"),
                  "XDG_CONFIG_HOME": str(profile / "config"), "XDG_CACHE_HOME": str(profile / "cache"),
                  "TWILIGHT_ENTRY_OPTIONS": str(settings), "TWILIGHT_ENTRY_RESULT": str(receipt),
                  "TWILIGHT_FULLSTARTUP_CONDITION": "first", "TWILIGHT_BAKE_DISK_REQUIRED": "1",
                  "TWILIGHT_BUILD_PREPARED_STARTUP": "1"}
        log = work / "startup.log"
        with log.open("w") as stream:
            status = subprocess.run([godot, "--headless", "--main-pack", runtime,
                                     "--script", ROOT / "tools/boot/benchmark_full_startup.gd", "--",
                                     f"--source523-pack={source}"], cwd=work, env=launch, timeout=timeout,
                                    stdout=stream, stderr=subprocess.STDOUT)
        result = json.loads(receipt.read_bytes()) if receipt.is_file() else {}
        if status.returncode or not result.get("ok") or re.search(r"^\s*(?:SCRIPT )?ERROR:", log.read_text(), re.M):
            raise ValueError(f"compiled startup did not pass: {result.get('failures', [])}")
        source_key = result.get("startup_source_key", "")
        caches = list(profile.glob("data/godot/app_userdata/*/current523_bake"))
        if not HEX.fullmatch(source_key) or len(caches) != 1:
            raise ValueError("startup produced neither a verified source selection nor a unique cache")
        bundle = work / "bundle"
        summary = build_release(caches[0], bundle, source_key, required=preparation_scope(options),
                                compact_godot=godot if compact else None, timeout=timeout)
        pin = bundle / "source523_seed.json"
        selected = {**env, SEED_ENV: str(pin)}
        android = export(godot, "Android", work / "pinned.pck", selected, timeout)
        ota = export(godot, "AndroidUpdatePack", work / "update.pck", selected, timeout)
        verify_seed_exports(compiled, android, ota, pin.read_bytes())
        # Only static verified outputs leave the isolated test profile.
        bundle.rename(output)
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--source523-pack", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--timeout", type=int, default=1200)
    parser.add_argument("--compact", action="store_true", help="Store larger verified bakes in seekable Zstandard blocks")
    args = parser.parse_args()
    try:
        summary = prepare(args.godot.resolve(), args.source523_pack.resolve(), args.output.resolve(), args.timeout, args.compact)
    except (KeyError, OSError, ValueError, subprocess.SubprocessError) as error:
        parser.exit(1, f"private startup preparation failed: {error}\n")
    print(json.dumps(summary, sort_keys=True))


if __name__ == "__main__":
    main()
