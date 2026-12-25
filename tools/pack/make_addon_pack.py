#!/usr/bin/env python3
"""Make an incremental add-on pack for an installed TWILIGHT game pack.

An add-on carries only what a later release needs on top of one game pack:
original members picked from the published original/game ZIPs (nothing is
regenerated or edited), actors cooked after the base pack (--cooked-zip, a
Twm cook-actors release made from the base pack's own bank), add-on sections, or a regenerated startup/prebaked
seed folder whose producer key changed with the game code. It installs through
the app's existing add-on path in one pick and extracts into the same root as
the game pack (user://source523), so the runtime reads both as one tree.

The add-on descriptor (source523/source523_addon.json) names:
  addon_id         SHA-256 of the canonical descriptor without this field
  requires_pack_id the game pack it extends; the installer refuses any other
  members          [[path, bytes, sha256], ...]  (all members, all parts)
  sections         optional descriptor sections (same rules as the pack's)
  startup          optional startup/prebaked index SHA-256s it adds
  needs            optional: the earlier add-on this one only adds to (--needs):
                   {"name", "startup": its seed indexes, "full": the ZIP that
                   installs without it}. An app that knows the field refuses
                   the add-on where that one is not installed; older apps
                   ignore it.

A member that the base pack already holds is allowed only with identical
bytes (pass --base-zip to check), so an add-on never silently replaces an
original. Output is deterministic and written to a new directory outside
the repository.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import sys
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_game_pack as game  # noqa: E402

ADDON_SCHEMA = "twilight-game-addon-v2"
FILE_NAME = "twilight523-addon-{id8}-{part}of{parts}.zip"
FULL_NAME = re.compile(r"twilight523-addon-[a-z0-9-]{1,64}\.zip")


def zip_sources(paths):
    """Every member of the given original/game/add-on parts -> Member source."""
    found = {}
    for path in paths:
        with zipfile.ZipFile(path) as archive:
            index = game._part_index(archive, path.name)
            for row in index["members"]:
                name, size = row[0], int(row[1])
                game.require(game.safe_relative(name), f"{path.name}: unsafe {name!r}")
                found.setdefault(name, (size, ("zip", path, game.PREFIX + name)))
    return found


def base_members(paths):
    """[path] -> (bytes, sha256) of the base game pack (part indexes only)."""
    rows, pack_id = {}, None
    for path in paths:
        with zipfile.ZipFile(path) as archive:
            index = game._part_index(archive, path.name)
            game.require(index.get("game") is True, f"{path.name}: not a game pack part")
            pack_id = pack_id or index["pack_id"]
            game.require(index["pack_id"] == pack_id, f"{path.name}: other game pack")
            for name, size, digest in index["members"]:
                rows[name] = (int(size), digest)
    return pack_id, rows


def directory_members(root: Path, prefix: str):
    found = []
    for path in sorted(p for p in root.rglob("*") if p.is_file()):
        game.require(not path.is_symlink(), f"symlink: {path}")
        name = prefix + path.relative_to(root).as_posix()
        found.append(game.Member(name, "addon", path.stat().st_size, ("bytes", path.read_bytes())))
    return found


def decoded_scene(name, row, raw):
    """One decoded record: `row` is [source .csb member, its SHA-256], `raw` that member's bytes."""
    sys.path.insert(0, str(game.REPO / "tools/ui"))
    import read_source_csb as csb  # Needed (and checked out) only for a list with scenes.
    game.require(game.safe_relative(name) and name.startswith("ui_icons/extra_scenes/") and name.endswith(".json"), f"decoded scene {name!r}")
    game.require(hashlib.sha256(raw).hexdigest() == row[1], f"{row[0]}: other bytes than the list names")
    record = csb.Reader(raw).parse()
    game.require(record["_decode_blockers"] == [], f"{row[0]}: {record['_decode_blockers'][:2]}")
    return json.dumps(record, ensure_ascii=False, separators=(",", ":")).encode("utf-8")


def decoded_scenes(rows, sources):
    """{output member: [source .csb member, its SHA-256]} -> decoded records.

    For an original UI scene no installed manifest holds: the add-on carries
    the record tools/ui/read_source_csb.py decodes from the published original,
    the same record the UI packs keep per scene. It is made here because
    decoded originals may not be written inside the checkout. A record with
    anything the decoder does not know is refused.
    """
    members = []
    for name, row in sorted(rows.items()):
        game.require(isinstance(row, list) and len(row) == 2 and row[0] in sources, f"{name}: source not in --from-zip")
        size, (kind, path, stored) = sources[row[0]]
        game.require(kind == "zip" and size < 64 << 20, f"{name}: source")
        with zipfile.ZipFile(path) as archive:
            data = decoded_scene(name, row, archive.read(stored))
        members.append(game.Member(name, "addon", len(data), ("bytes", data)))
    return members


def section_from_zip(spec: str):
    """SECTION=ROOT=ZIP: one section of a published add-on ZIP, moved under ROOT.

    The section's files keep their bytes; only the folder they extract to
    changes (a pack can then keep its own copy of the section in its own
    folder). The section entry keeps its other fields (for example
    settings_frames_sha256); its manifest is checked again after measuring.
    """
    section, root, path = (spec.split("=", 2) + ["", ""])[:3]
    path = Path(path)
    game.require(section in game.SECTIONS and game.safe_relative(root) and "/" not in root and path.is_file(),
                 f"--section-from-zip {spec!r}: SECTION=ROOT=ZIP")
    with zipfile.ZipFile(path) as archive:
        descriptor = json.loads(archive.read(game.PREFIX + game.ADDON_DESCRIPTOR))
        entry = (descriptor.get("sections") or {}).get(section)
        game.require(isinstance(entry, dict) and game.safe_relative(entry.get("root")), f"{path.name}: no section {section}")
        prefix = game.PREFIX + entry["root"] + "/"
        members = []
        for info in archive.infolist():
            if info.is_dir() or not info.filename.startswith(prefix):
                continue
            relative = info.filename[len(prefix):]
            game.require(game.safe_relative(relative), f"{path.name}: unsafe {info.filename!r}")
            members.append(game.Member(f"{root}/{relative}", "addon", info.file_size, ("zip", path, info.filename)))
    game.require(members, f"{path.name}: section {section} has no files")
    moved = dict(entry, root=root, manifest=f"{root}/{game.SECTIONS[section]}")
    return section, moved, members


def base_descriptor(paths):
    """The base game pack's descriptor (its first part carries it)."""
    for path in paths:
        with zipfile.ZipFile(path) as archive:
            if game.PREFIX + game.DESCRIPTOR in archive.namelist():
                return json.loads(archive.read(game.PREFIX + game.DESCRIPTOR))
    raise game.PackError("no base part carries the pack descriptor")


def new_cooked_members(paths, record_path, base_paths, base):
    """Actors of one later cook that the base pack does not have.

    The phone reads cooked/<format>/actors/<file> by name, so a file the base
    pack already has is never replaced: the same bytes are left out (a sprite
    cooked as npc and effect may have one of the two already), other bytes are
    refused. Returns the new members and the names left out. The cook must
    be complete, without failures, and made from the base pack's bank: a
    cooked entry is looked up by that bank's manifest SHA-256 and would never
    be found otherwise. The effect index and cook record of a cook release
    describe that release only and are left out.
    """
    record = json.loads(record_path.read_text(encoding="utf-8"))
    wanted = {row["file"]: row["sha256"] for row in record.get("parts") or []}
    game.require(wanted and {p.name for p in paths} == set(wanted), "--cooked-zip: every part of the cook record, and no other")
    bank = base_descriptor(base_paths)["bank"]["manifest_sha256"]
    game.require(record.get("bank_manifest_sha256") == bank, "the cook was made from another bank than the base pack's")
    totals = record.get("totals") or {}
    checked = record.get("verification") or {}
    game.require(totals.get("bundles", 0) > 0 and totals.get("failed_bundles") == 0 and totals.get("failed_entries") == 0
                 and checked.get("entries", 0) > 0 and checked.get("failed") == 0, "the cook record has failures or no verified entry")
    members, same = [], []
    for path in sorted(paths):
        game.require(game.sha256_file(path) == wanted[path.name], f"{path.name}: differs from the cook record")
        with zipfile.ZipFile(path) as archive:
            index = game._part_index(archive, path.name)
            game.require(index.get("cooked") is True and index["pack_id"] == record.get("cooked_id")
                         and index.get("format") == record.get("format"), f"{path.name}: cooked identity")
            for m in game._zip_members(archive, path, index, "addon", path.name):
                folder, _, name = m.name.rpartition("/")
                if name in ("cooked_manifest.json", "effect_index.bin"):
                    continue
                game.require(folder.count("/") == 2 and folder.startswith("cooked/") and folder.endswith("/actors")
                             and name.endswith(".twca"), f"{path.name}: {m.name} is not a cooked actor")
                if m.name in base:
                    data = archive.read(game.PREFIX + m.name)
                    game.require(base[m.name] == (len(data), hashlib.sha256(data).hexdigest()),
                                 f"{m.name} is already in the base pack with other bytes")
                    same.append(m.name)
                    continue
                members.append(m)
    game.require(members, "the cook has no actor the base pack lacks")
    return members, sorted(same)


def needed_addon(spec, requires, full):
    """NAME=REPORT: the earlier add-on, by its addon_pack_report.json."""
    name, _, path = spec.partition("=")
    game.require(re.fullmatch(r"a[0-9]{1,3}", name) is not None and Path(path).is_file(), f"--needs {spec!r}: aN=addon_pack_report.json")
    report = json.loads(Path(path).read_text(encoding="utf-8"))
    startup = report.get("startup")
    game.require(report.get("requires_pack_id") == requires, f"--needs {name}: made for another game pack")
    game.require(isinstance(startup, list) and startup and all(game.is_sha(s) for s in startup), f"--needs {name}: its report names no seed")
    game.require(FULL_NAME.fullmatch(full or "") is not None, "--needs also needs --full-file, the ZIP for phones without that add-on")
    return {"name": name, "startup": startup, "full": full}


def build(args) -> dict:
    requires = args.requires
    base = {}
    if args.base_zip:
        base_id, base = base_members(args.base_zip)
        game.require(requires in (None, base_id), "--requires differs from --base-zip")
        requires = base_id
    game.require(game.is_sha(requires), "--requires (or --base-zip) must name the base game pack id")
    needs = needed_addon(args.needs, requires, args.full_file) if args.needs else None
    members = []
    cooked_same = []
    if args.members:
        wanted = json.loads(args.members.read_text(encoding="utf-8"))
        names = wanted.get("members") if isinstance(wanted, dict) else None
        game.require(isinstance(names, list) and names, "--members needs {\"members\": [...]}")
        sources = zip_sources(args.from_zip)
        missing = [n for n in names if n not in sources]
        game.require(not missing, f"{len(missing)} members not in --from-zip, e.g. {missing[:3]}")
        for name in sorted(set(names)):
            size, source = sources[name]
            members.append(game.Member(name, "addon", size, source))
        members += decoded_scenes(wanted.get("decoded_scenes") or {}, sources)
    if args.cooked_zip:
        game.require(args.cooked_record and args.base_zip, "--cooked-zip needs --cooked-record and --base-zip")
    cooks = [(args.cooked_zip, args.cooked_record)] if args.cooked_zip else []
    for folder in args.cooked_dir:
        game.require(args.base_zip, "--cooked-dir needs --base-zip")
        record = folder / "cooked_manifest.json"
        game.require(record.is_file(), f"{folder}: no cooked_manifest.json")
        cooks.append((sorted(folder.glob("*.zip")), record))
    for paths, record in cooks:
        cooked_new, same = new_cooked_members(paths, record, args.base_zip, base)
        members += cooked_new
        cooked_same += same
    startup = []
    for folder in args.startup_dir:
        raw = (folder / game.STARTUP_INDEX).read_bytes()
        index_sha = hashlib.sha256(raw).hexdigest()
        parsed = json.loads(raw.decode("utf-8"))
        game.require(parsed.get("schema") == game.STARTUP_SCHEMA and isinstance(parsed.get("files"), dict), f"{folder}: startup index")
        expected = {game.STARTUP_INDEX} | {k + ".bin" for k in parsed["files"]}
        present = {p.name for p in folder.iterdir() if p.is_file()}
        game.require(present == expected, f"{folder}: files differ from its index")
        members += directory_members(folder, f"startup_bakes/{index_sha}/")
        startup.append(index_sha)
    if args.startup_zip:
        shards, indexes = game.startup_members(args.startup_zip)
        members += shards
        startup += [row["index_sha256"] for row in indexes]
    sections = {}
    if args.sections:
        sections = json.loads(args.sections.read_text(encoding="utf-8"))
        game.require(isinstance(sections, dict), "--sections must be a JSON object")
        for section, entry in sections.items():
            game.require(section in game.SECTIONS and isinstance(entry, dict) and game.safe_relative(entry.get("root"))
                         and game.is_sha(entry.get("manifest_sha256"))
                         and entry.get("manifest") == f"{entry['root']}/{game.SECTIONS[section]}", f"section {section}")
    for spec in args.section_from_zip:
        section, entry, moved = section_from_zip(spec)
        game.require(section not in sections, f"section {section} given twice")
        sections[section] = entry
        members += moved
    game.require(members, "an add-on needs at least one member")
    names = [m.name for m in members]
    game.require(len(names) == len(set(names)), "duplicate member names")
    members.sort(key=lambda m: m.name)
    opened = {}
    try:
        game.measure(members, opened)
        for m in members:
            if m.group == "addon" and m.name.startswith("startup_bakes/"):
                m.group = "startup"
        game.startup_check(members)
        for section, entry in sections.items():
            row = next((m for m in members if m.name == entry["manifest"]), None)
            game.require(row is not None and row.sha256 == entry["manifest_sha256"], f"{section} manifest differs")
        replaced = []
        for m in members:
            if m.name in base:
                game.require(base[m.name] == (m.size, m.sha256), f"{m.name} would replace a different base member")
                replaced.append(m.name)
        game.require(len(replaced) < len(members), "every member is already in the base pack")
        parts = game.plan_parts(members, args.part_bytes, args.part_entries)
        descriptor = {"schema": ADDON_SCHEMA, "cumulative_version": 523, "requires_pack_id": requires,
                      "members": [[m.name, m.size, m.sha256] for m in members], "parts": len(parts)}
        if sections:
            descriptor["sections"] = sections
        if startup:
            descriptor["startup"] = startup
        if needs:
            game.require(not set(needs["startup"]) & set(startup), "the add-on carries a seed of the add-on it needs")
            descriptor["needs"] = needs
        descriptor["addon_id"] = hashlib.sha256(game.canonical(descriptor)).hexdigest()
        descriptor_bytes = json.dumps(descriptor, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
        game.require(len(descriptor_bytes) < 16 << 20, "add-on descriptor over 16 MB")
        out = args.output
        out.mkdir(mode=0o700)
        written = []
        for number, chunk in enumerate(parts, 1):
            name = FILE_NAME.format(id8=descriptor["addon_id"][:8], part=number, parts=len(parts))
            index = {"schema": game.PART_SCHEMA, "pack_id": descriptor["addon_id"], "part": number, "parts": len(parts),
                     "addon": True, "game": True, "members": [[m.name, m.size, m.sha256] for m in chunk]}
            with zipfile.ZipFile(out / name, "x", zipfile.ZIP_STORED, allowZip64=False) as archive:
                archive.writestr(game.zip_entry(game.PREFIX + game.PART_INDEX, True), game.canonical(index))
                archive.writestr(game.zip_entry(game.PREFIX + game.ADDON_DESCRIPTOR, True), descriptor_bytes)
                for m in chunk:
                    with archive.open(game.zip_entry(game.PREFIX + m.name, game.deflated(m)), "w") as target:
                        for block in m.chunks(opened):
                            target.write(block)
            written.append({"file": name, "members": len(chunk), "bytes": (out / name).stat().st_size,
                            "sha256": game.sha256_file(out / name)})
    finally:
        for archive in opened.values():
            archive.close()
    report = {"addon_id": descriptor["addon_id"], "requires_pack_id": requires, "members": len(members),
              "bytes": sum(m.size for m in members), "parts": written, "startup": startup,
              **({"needs": needs} if needs else {}), "sections": sorted(sections), "same_as_base": len(replaced),
              "cooked": sorted(m.name for m in members if m.name.startswith("cooked/")),
              "cooked_same_as_base": cooked_same,
              "decoded_scenes": {m.name: [m.size, m.sha256] for m in members if m.name.startswith("ui_icons/extra_scenes/")}}
    (out / "addon_pack_report.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n")
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--requires", help="base game pack id (64 hex)")
    parser.add_argument("--base-zip", type=Path, action="append", default=[], help="base game pack part (index is read)")
    parser.add_argument("--from-zip", type=Path, action="append", default=[], help="published ZIP to pick members from")
    parser.add_argument("--members", type=Path, help="{\"members\": [...], \"decoded_scenes\": {...}} to pick from --from-zip")
    parser.add_argument("--cooked-zip", type=Path, action="append", default=[],
                        help="part of a later cook-actors release whose new actors are added")
    parser.add_argument("--cooked-record", type=Path, help="that release's cooked_manifest.json")
    parser.add_argument("--cooked-dir", type=Path, action="append", default=[],
                        help="one cook-actors release (its ZIPs and cooked_manifest.json); may be given for several cooks")
    parser.add_argument("--startup-dir", type=Path, action="append", default=[],
                        help="regenerated startup/prebaked folder (startup_bakes.json + <name>.bin)")
    parser.add_argument("--startup-zip", type=Path, action="append", default=[],
                        help="regenerated startup shard ZIP (startup_bakes.json + data/<name>/<n>)")
    parser.add_argument("--sections", type=Path, help="descriptor sections JSON the add-on supplies")
    parser.add_argument("--section-from-zip", action="append", default=[],
                        help="SECTION=ROOT=ZIP: carry a published add-on's section under its own folder ROOT")
    parser.add_argument("--needs", help="aN=addon_pack_report.json of the earlier add-on this one only adds to")
    parser.add_argument("--full-file", help="with --needs: name of the ZIP that installs without that add-on")
    parser.add_argument("--part-bytes", type=int, default=game.MAX_PART_BYTES)
    parser.add_argument("--part-entries", type=int, default=game.MAX_PART_ENTRIES)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(argv)
    out = args.output.resolve()
    if out == game.REPO or game.REPO in out.parents:
        parser.error("--output must be outside the repository")
    if out.exists():
        parser.error("--output must be a new directory")
    try:
        print(json.dumps(build(args), ensure_ascii=False, indent=1))
    except game.PackError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
