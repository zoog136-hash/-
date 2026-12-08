#!/usr/bin/env python3
"""Writes a scene-scope index for source_complete_ui_scope.gd.

The index names byte ranges of the installed complete 523 UI pack
(complete_pack/original_ui.json): each selected scene and atlas record with
its sha256, plus every original file those scenes draw from (the CSB, its
atlas plist/png pairs, loose textures, particle plists and their textures).

  python3 -I tools/ui/build_scene_scope_index.py <complete_pack dir> <out.json> <member.csb>...
"""
import hashlib
import json
import os
import re
import sys


def value_span(raw, section_start, member):
    """(offset, length) of `member`'s value inside the top-level section."""
    key = json.dumps(member, ensure_ascii=False).encode() + b":"
    at = raw.find(key, section_start)
    if at < 0:
        raise SystemExit("member not in section: " + member)
    start = at + len(key)
    decoder = json.JSONDecoder()
    _, end = decoder.raw_decode(raw[start:start + 64 * 1024 * 1024].decode("utf-8"))
    length = len(raw[start:start + 64 * 1024 * 1024].decode("utf-8")[:end].encode("utf-8"))
    return start, length


def walk(node, out):
    if isinstance(node, dict):
        for key in ("fileNameData", "fileData", "textureFile", "plistFile", "fontResource"):
            data = node.get(key)
            if isinstance(data, dict) and data.get("path"):
                out.append((data.get("path"), data.get("plistFile", ""), data.get("resourceType", 0)))
        for value in node.values():
            walk(value, out)
    elif isinstance(node, list):
        for value in node:
            walk(value, out)


def main():
    root, out_path, members = sys.argv[1], sys.argv[2], sys.argv[3:]
    manifest_path = os.path.join(root, "original_ui.json")
    raw = open(manifest_path, "rb").read()
    manifest = json.loads(raw)
    scenes_at = raw.find(b'"scenes":{')
    atlases_at = raw.find(b'"atlases":{')
    index = {"manifest_bytes": len(raw),
             "source_manifest_sha256": hashlib.sha256(raw).hexdigest(),
             "scenes": {}, "atlases": {}, "files": {}}
    wanted = set()
    atlases = set()
    for member in members:
        scene = manifest["scenes"][member]
        if scene.get("_decode_blockers"):
            raise SystemExit("decode blockers: " + member)
        start, length = value_span(raw, scenes_at, member)
        index["scenes"][member] = [start, length, hashlib.sha256(raw[start:start + length]).hexdigest()]
        wanted.add(member)
        refs = []
        walk(scene, refs)
        for texture in scene.get("textures", []):
            refs.append(("", texture, 1))
        for path, plist, kind in refs:
            if plist:
                atlases.add("UI/" + plist)
            if path and not plist:
                wanted.add("UI/" + path)
    for atlas in sorted(atlases):
        start, length = value_span(raw, atlases_at, atlas)
        index["atlases"][atlas] = [start, length, hashlib.sha256(raw[start:start + length]).hexdigest()]
        wanted.add(atlas)
        wanted.add(atlas[:-len(".plist")] + ".png")
    for member in sorted(wanted):
        if member.endswith(".plist") and member not in atlases:
            text = open(os.path.join(root, "originals", member), encoding="utf-8-sig").read()
            found = re.search(r"<key>textureFileName</key>\s*<string>([^<]+)</string>", text)
            if found:
                wanted.add(os.path.dirname(member) + "/" + found.group(1))
    for member in sorted(wanted):
        entry = manifest["files"].get(member)
        path = os.path.join(root, "originals", member)
        if entry is None or not os.path.exists(path):
            raise SystemExit("file not installed: " + member)
        data = open(path, "rb").read()
        if hashlib.sha256(data).hexdigest() != entry["sha256"] or len(data) != entry["bytes"]:
            raise SystemExit("file identity mismatch: " + member)
        index["files"][member] = {"sha256": entry["sha256"], "bytes": entry["bytes"]}
    with open(out_path, "w", encoding="utf-8") as out:
        json.dump(index, out, ensure_ascii=False, indent=1, sort_keys=True)
        out.write("\n")


if __name__ == "__main__":
    main()
