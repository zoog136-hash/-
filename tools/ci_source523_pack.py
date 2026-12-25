#!/usr/bin/env python3
"""Unpack the published original 523 pack for the optional CI run, never commit it.

Input: the release ZIPs of one pack (twilight523-resources-<n>of<N>.zip) and
its add-on ZIPs (twilight523-addon-*.zip). Output: the extracted pack directory
that `--source523-pack=<dir>` expects (source523_pack.json at its root), with
the add-on sections merged into source523_addons.json as the phone installer
does (Source523Pack.record_addon_sections).

Fail-closed checks before anything is used:
* every ZIP passes its CRC check; every member stays inside the output folder;
* all parts carry one pack ID and parts 1..N are present exactly once;
* each member listed by a part index is extracted with the listed size, and
  the listing of all parts reproduces the descriptor's member count, byte
  total and member_listing_sha256 (no missing, extra or truncated member);
* add-ons are checked the same way against their own descriptor;
* only the add-ons named in tools/ci_source523_addons.json are installed (the
  same list the game pack build uses), each must be present, and no add-on
  may overlap a file the pack or an earlier add-on installed;
* the UI scenes a game add-on carries decoded (`decoded_scenes` of the newest
  tools/pack/addon_aNN_members.json) are decoded here from the same original
  .csb, checked against the SHA-256 in that list. The game add-ons themselves
  are not installed: their pictures are already in the resource parts, and
  their startup seed and cooked actors fit only the game pack.
The game's readers then verify their own SHA-256 pins (tables, manifests).

Only counts, sizes, pack/add-on IDs and manifest pins are printed. Pack bytes
and member names never go to the log or to an artifact.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import sys
import zipfile

PREFIX = 'source523/'
PART_INDEX = 'source523_part.json'
DESCRIPTOR = 'source523_pack.json'
ADDON_DESCRIPTOR = 'source523_addon.json'
ADDONS = 'source523_addons.json'
PACK_SCHEMA = 'twilight-client523-resource-pack-v1'
PART_SCHEMA = 'twilight-client523-resource-pack-part-v1'
ADDON_SCHEMA = 'twilight-client523-resource-addon-v1'
PART_NAME = re.compile(r'^twilight523-resources-(\d+)of(\d+)\.zip$')
ADDON_NAME = re.compile(r'^twilight523-addon-[a-z0-9-]+\.zip$')
ADDON_LIST = Path(__file__).with_name('ci_source523_addons.json')
PACK_TOOLS = Path(__file__).with_name('pack')
MEMBER_LIST = re.compile(r'^addon_a(\d+)_members\.json$')


class PackError(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise PackError(message)


def safe_member(name: str) -> str:
    require(name.startswith(PREFIX), 'member outside the pack prefix')
    relative = name[len(PREFIX):]
    path = PurePosixPath(relative)
    require(relative and not path.is_absolute() and '..' not in path.parts and '\\' not in relative,
            'unsafe member path')
    return relative


def listing_sha(members) -> str:
    digest = hashlib.sha256()
    for name, size in members:
        digest.update(f'{name}\0{size}\n'.encode())
    return digest.hexdigest()


def extract(archive: zipfile.ZipFile, output: Path, members, skip=()) -> int:
    """Extract listed members (index order); returns bytes written."""
    written = 0
    infos = {info.filename: info for info in archive.infolist()}
    for name, size in members:
        info = infos.get(PREFIX + name)
        require(info is not None and not info.is_dir(), 'listed member missing from its part')
        safe_member(PREFIX + name)
        require(info.file_size == size, 'member size differs from its part index')
        target = output / name
        require(not target.exists(), 'member listed twice')
        target.parent.mkdir(parents=True, exist_ok=True)
        with archive.open(info) as source, target.open('wb') as sink:
            shutil.copyfileobj(source, sink, 1 << 20)
        require(target.stat().st_size == size, 'extracted size differs')
        written += size
    extra = sorted(set(infos) - {PREFIX + n for n, _ in members} - {PREFIX + s for s in skip}
                   - {n for n, i in infos.items() if i.is_dir()})
    require(not extra, f'{len(extra)} unlisted members in a part')
    return written


def open_checked(path: Path) -> zipfile.ZipFile:
    archive = zipfile.ZipFile(path)
    for info in archive.infolist():
        safe_member(info.filename) if info.filename != PREFIX else None
    bad = archive.testzip()
    require(bad is None, f'{path.name}: ZIP CRC check failed')
    return archive


def load_addon_list(path: Path = ADDON_LIST) -> list:
    names = json.loads(path.read_text()).get('addons')
    require(isinstance(names, list) and names and len(set(names)) == len(names)
            and all(isinstance(n, str) and ADDON_NAME.match(n) for n in names), f'{path.name}: bad add-on list')
    return names


def load_scene_list(folder: Path = PACK_TOOLS) -> dict:
    """decoded_scenes of the newest game add-on list (each list holds all of the one before)."""
    lists = [(int(match.group(1)), path) for path in folder.iterdir() if (match := MEMBER_LIST.match(path.name))]
    return json.loads(max(lists)[1].read_text()).get('decoded_scenes') or {} if lists else {}


def decode_scenes(output: Path, scenes: dict) -> None:
    if not scenes:
        return
    sys.path.insert(0, str(PACK_TOOLS))
    from make_addon_pack import decoded_scene  # the function the game add-on is built with
    for name, row in sorted(scenes.items()):
        safe_member(PREFIX + name)
        safe_member(PREFIX + row[0])
        source, target = output / row[0], output / name
        require(source.is_file(), 'the original of a decoded scene is not in the pack')
        require(not target.exists(), 'a decoded scene is already installed')
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(decoded_scene(name, row, source.read_bytes()))


def prepare(zips: Path, output: Path, allowed_addons: list | None = None, scenes: dict | None = None) -> dict:
    require(not output.exists() or not any(output.iterdir()), 'output must be new or empty')
    output.mkdir(parents=True, exist_ok=True)
    parts = {}
    addons = []
    for path in sorted(zips.iterdir()):
        match = PART_NAME.match(path.name)
        if match:
            parts[int(match.group(1))] = (int(match.group(2)), path)
        elif ADDON_NAME.match(path.name):
            require(allowed_addons is None or path.name in allowed_addons,
                    f'{path.name}: add-on not in {ADDON_LIST.name}')
            addons.append(path)
        else:
            raise PackError(f'unexpected release file {path.name}')
    require(parts, 'no resource parts')
    if allowed_addons is not None:
        missing = sorted(set(allowed_addons) - {p.name for p in addons})
        require(not missing, f'listed add-ons missing from the release: {", ".join(missing)}')
        addons.sort(key=lambda p: allowed_addons.index(p.name))
    owner = {}  # member -> the ZIP that installed it, to name overlaps
    counts = {total for total, _ in parts.values()}
    require(len(counts) == 1 and sorted(parts) == list(range(1, counts.pop() + 1)), 'resource parts incomplete')
    pack_id = None
    descriptor = None
    listed = []
    written = 0
    for number in sorted(parts):
        total, path = parts[number]
        with open_checked(path) as archive:
            index = json.loads(archive.read(PREFIX + PART_INDEX))
            require(index.get('schema') == PART_SCHEMA and index.get('part') == number and index.get('parts') == total,
                    f'part {number}: index does not match its file name')
            require(pack_id in (None, index.get('pack_id')), 'parts belong to different packs')
            pack_id = index.get('pack_id')
            members = [(str(name), int(size)) for name, size in index['members']]
            skip = [PART_INDEX]
            if number == 1:
                descriptor_bytes = archive.read(PREFIX + DESCRIPTOR)
                descriptor = json.loads(descriptor_bytes)
                (output / DESCRIPTOR).write_bytes(descriptor_bytes)
                skip.append(DESCRIPTOR)
            written += extract(archive, output, members, skip)
            listed += members
            owner.update((name, 'the resource pack') for name, _ in members)
        path.unlink()  # free runner disk as soon as a part is extracted
    require(descriptor is not None, 'part 1 carries no descriptor')
    require(descriptor.get('schema') == PACK_SCHEMA and descriptor.get('cumulative_version') == 523, 'descriptor schema')
    require(descriptor.get('pack_id') == pack_id, 'descriptor pack ID differs from the parts')
    basis = {k: v for k, v in descriptor.items() if k != 'pack_id'}
    require(hashlib.sha256(json.dumps(basis, sort_keys=True, separators=(',', ':')).encode()).hexdigest() == pack_id,
            'descriptor content does not reproduce its pack ID')
    require(descriptor.get('parts') == len(parts) and descriptor.get('members') == len(listed)
            and descriptor.get('bytes') == written and descriptor.get('member_listing_sha256') == listing_sha(listed),
            'parts do not reproduce the descriptor member listing')
    merged = {}
    addon_ids = []
    for path in addons:
        with open_checked(path) as archive:
            index = json.loads(archive.read(PREFIX + PART_INDEX))
            addon = json.loads(archive.read(PREFIX + ADDON_DESCRIPTOR))
            require(addon.get('schema') == ADDON_SCHEMA and addon.get('cumulative_version') == 523, f'{path.name}: add-on schema')
            require(index.get('addon') is True and index.get('pack_id') == addon.get('addon_id'), f'{path.name}: add-on index')
            members = [(str(name), int(size)) for name, size in index['members']]
            require(addon.get('members') == len(members) and addon.get('member_listing_sha256') == listing_sha(members),
                    f'{path.name}: add-on member listing')
            basis = {k: v for k, v in addon.items() if k != 'addon_id'}
            require(hashlib.sha256(json.dumps(basis, sort_keys=True, separators=(',', ':')).encode()).hexdigest() == addon['addon_id'],
                    f'{path.name}: add-on ID')
            # Member names stay out of the log; count and source are enough
            # to tell which two ZIPs collide.
            clash = [name for name, _ in members if (output / name).exists()]
            require(not clash, f'{path.name}: {len(clash)} of {len(members)} files overlap files installed by '
                    + ', '.join(sorted({owner.get(n, 'an unknown source') for n in clash})))
            owner.update((name, path.name) for name, _ in members)
            written += extract(archive, output, members, [PART_INDEX, ADDON_DESCRIPTOR])
            merged.update(addon['sections'])
            addon_ids.append(addon['addon_id'])
        path.unlink()
    if merged:
        (output / ADDONS).write_text(json.dumps(merged, indent='\t', sort_keys=True))
    decode_scenes(output, scenes or {})
    sections = {k: v.get('manifest_sha256') for k, v in descriptor.items() if isinstance(v, dict) and 'manifest_sha256' in v}
    return {'pack_id': pack_id, 'parts': len(parts), 'members': len(listed), 'bytes': written,
            'tables_sha256': descriptor.get('tables', {}).get('sha256'), 'sections': sections,
            'addons': addon_ids, 'decoded_scenes': len(scenes or {}), 'addon_sections': {k: v.get('manifest_sha256') for k, v in merged.items()}}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--zips', type=Path, required=True, help='folder holding only the release ZIPs')
    parser.add_argument('--output', type=Path, required=True, help='new folder for the extracted pack')
    parser.add_argument('--addon-list', type=Path, default=ADDON_LIST, help='JSON naming the add-ons to install')
    args = parser.parse_args()
    report = prepare(args.zips.resolve(), args.output.resolve(), load_addon_list(args.addon_list), load_scene_list())
    print('SOURCE523_PACK_READY', json.dumps(report, sort_keys=True), flush=True)


if __name__ == '__main__':
    main()
