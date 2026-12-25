#!/usr/bin/env python3
"""A startup seed that keeps a published one and adds only what changed.

A new seed repeats about 1 GB of which most is the installed seed again. This
takes the archives of a full new seed (prepare_private_startup.py) and of the
published base seed and writes a seed made of

  * the base archives, byte for byte (phones that have them keep them), and
  * one change archive (more when it passes the archive size limit) with the
    entries that are new or have other bytes than in the base.

An entry whose bytes are the base's and whose producer key alone changed is
not repeated: the sealed proof maps the base's key to the current one
(tools/android/published_startup.py selection_proof). In the seed a later
archive replaces an earlier one's entry of the same name.

The result is checked as a whole: base and changes together must hold every
entry of the new seed with its size and SHA-256. Over WARN_ZIP or WARN_BYTES
the report says that it is time for a new base.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_startup_bakes as seeds  # noqa: E402

PIN = "source523_seed.json"
REPORT = "startup_delta.json"
WARN_ZIP = 50_000_000
WARN_BYTES = 400_000_000


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_seed(folder):
    """(pin, [(path, archive row, {name: meta})]) of a seed folder, every byte
    of its archives checked against the pin."""
    pin = json.loads((folder / PIN).read_text(encoding="utf-8"))
    require(pin.get("schema") == seeds.BUILD_SCHEMA and seeds.HEX.fullmatch(str(pin.get("source"))) and pin.get("archives"),
            f"{folder.name}: not a startup seed")
    shards = []
    for number, row in enumerate(pin["archives"], 1):
        path = folder / f"twilight523-startup-{number:02d}.zip"
        require(path.is_file() and path.stat().st_size == row["archive_bytes"], f"{path.name}: size differs from the seed's pin")
        with path.open("rb") as stream:
            require(hashlib.file_digest(stream, "sha256").hexdigest() == row["archive_sha256"], f"{path.name}: SHA-256 differs from the seed's pin")
        with zipfile.ZipFile(path) as archive:
            raw = archive.read(seeds.INDEX)
        require(hashlib.sha256(raw).hexdigest() == row["index_sha256"], f"{path.name}: index differs from the seed's pin")
        shards.append((path, row, json.loads(raw)["files"]))
    return pin, shards


def merged(shards):
    """name -> meta, a later archive's entry over an earlier one's."""
    return {name: meta for _, _, files in shards for name, meta in files.items()}


def same_bytes(a, b):
    return (a["bytes"], a["sha256"]) == (b["bytes"], b["sha256"])


def extract(shards, names, folder):
    """The named entries as build_startup_bakes entries, in name order."""
    entries = {}
    for path, _, files in shards:
        with zipfile.ZipFile(path) as archive:
            for name in sorted(names & files.keys()):
                meta = files[name]
                length = meta.get("stored_bytes", meta["bytes"])
                target = folder / (name + ".bin")
                with target.open("wb") as sink:
                    for number in range((length + seeds.CHUNK - 1) // seeds.CHUNK):
                        sink.write(archive.read(f"data/{name}/{number}"))
                entries[name] = (meta, target)
    require(entries.keys() == names, "a changed entry is not in the new seed")
    return dict(sorted(entries.items()))


def build(base, new, output, limit=seeds.BUILD_ARCHIVE_LIMIT):
    require(not output.exists(), "use a new output folder")
    base_pin, base_shards = read_seed(base)
    new_pin, new_shards = read_seed(new)
    require(base_pin["source"] == new_pin["source"], "the two seeds were made from different originals: a new base is needed")
    old, wanted = merged(base_shards), merged(new_shards)
    changed = {name for name, meta in wanted.items() if name not in old or not same_bytes(old[name], meta)}
    require(changed, "nothing changed: seal with the base seed")
    output.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix="startup-delta-", dir=output.parent) as work:
        work = Path(work)
        bundle, loose = work / "seed", work / "loose"
        packed = work / "packed"
        for folder in (bundle, loose, packed):
            folder.mkdir()
        rows = seeds.write_shards(packed, extract(new_shards, changed, loose), limit)
        archives = [row for _, row, _ in base_shards] + rows
        require(len(archives) <= seeds.MAX_BUILD_ARCHIVES, "too many archives: a new base is needed")
        for number, (path, _, _) in enumerate(base_shards, 1):
            shutil.copyfile(path, bundle / f"twilight523-startup-{number:02d}.zip")
        for number in range(1, len(rows) + 1):
            (packed / f"twilight523-startup-{number:02d}.zip").rename(bundle / f"twilight523-startup-{len(base_shards) + number:02d}.zip")
        (bundle / PIN).write_text(json.dumps({"schema": seeds.BUILD_SCHEMA, "source": new_pin["source"], "archives": archives},
                                             separators=(",", ":")) + "\n")
        _, result = read_seed(bundle)
        together = merged(result)
        require(all(name in together and same_bytes(together[name], meta) for name, meta in wanted.items()),
                "base and changes together are not the new seed")
        zipped, raw = sum(row["archive_bytes"] for row in rows), sum(wanted[name]["bytes"] for name in changed)
        report = {
            "schema": "twilight.current523.startup-delta.v1",
            "base_indexes": [row["index_sha256"] for _, row, _ in base_shards],
            "change_archives": [f"twilight523-startup-{len(base_shards) + n:02d}.zip" for n in range(1, len(rows) + 1)],
            "change_indexes": [row["index_sha256"] for row in rows],
            "entries": len(wanted), "changed": sorted(changed),
            "key_only": sorted(name for name in wanted.keys() - changed if old[name]["key"] != wanted[name]["key"]),
            "gone": sorted(old.keys() - wanted.keys()),
            "change_zip_bytes": zipped, "change_bytes": raw,
            "new_base_advised": zipped > WARN_ZIP or raw > WARN_BYTES,
        }
        (bundle / REPORT).write_text(json.dumps(report, indent=1) + "\n")
        bundle.rename(output)
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--base", type=Path, required=True, help="folder of the published base seed")
    parser.add_argument("--new", type=Path, required=True, help="folder of the full new seed")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        report = build(args.base.resolve(), args.new.resolve(), args.output.resolve())
    except (KeyError, OSError, ValueError, zipfile.BadZipFile) as error:
        parser.exit(1, f"startup delta failed: {error}\n")
    print("STARTUP_DELTA", json.dumps({**{k: v for k, v in report.items() if k not in ("key_only", "schema")}, "key_only": len(report["key_only"])}))
    if report["new_base_advised"]:
        print("::warning title=Startup delta::the changes are large; make the next full seed the new base")


if __name__ == "__main__":
    main()
