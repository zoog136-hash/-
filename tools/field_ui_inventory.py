#!/usr/bin/env python3
"""Report the union of installed UI members and field UI controllers offline.

Input is the user's local, hash-verified UI manifest. Output is private evidence,
never a game resource. A project reference, visible flag or callback is not a
successful press. Each TSV counts a different unit; do not sum their lengths.
"""
import argparse
import csv
import hashlib
import json
import re
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UI = ROOT / "scripts/ui"
GROUPS = {
    "Main", "MainFloating", "Map", "Mission", "Change", "CardChange",
    "SkillCard", "ToolTip", "MysteryCard", "ItemBook", "Dungeon_Trial", "Overhead",
}
FLOATING = re.compile(
    "Inventory|Item|Skill|Status|Buff|Quick|Char|Ability|Equip|Teleport|Memory|"
    "Dungeon|NpcNavigation|SummonQuick|Fx_(Memory|BookMark)"
)
TOP = re.compile("Map|ToolTip|FloatingUi|QuickSlot|Main|HUD|Mission|MysteryCard|Change|SkillCard|ItemBook")
OWNERS = re.compile(
    "source_main_(acquisition|auto_message|awakening|blessing|boss_|box_probability|buff_info|card_|character_|change_|collection_|combat_|dissolve_|dungeon_|doll_|"
    "fusion_|holy_|hud|inventory_|item_book|item_tooltip|joystick|level_up|map_|memory_|menu_|"
    "mystery_card|option_awakening|orim_|primary_stats|quick|skill_|stat_|"
    "status_board|system_message|target_bindings|teleport|trial_dungeon|vitals|wallet|world_map)"
)
WIDGETS = {"Button", "CheckBox", "ListView", "ScrollView", "PageView", "TextField", "Slider"}


def group(name):
    if not name.startswith("UI/"):
        return ""
    parts = name.split("/")
    if parts[1] in GROUPS:
        return parts[1]
    if name.startswith("UI/CsbFile/MainMenu/"):
        return "menu"
    if parts[1] == "FloatingUi" and FLOATING.match(parts[-1]):
        return "floating"
    if len(parts) == 2 and TOP.match(parts[-1]):
        return "root"
    return ""


def walk(node, path=""):
    options = node["options"]
    widget = options.get("nodeOptions", options.get("widgetOptions", options))
    label = widget.get("name", "")
    path = f"{path}/{label}" if path else label
    yield node, widget, path
    for child in node.get("children", []):
        yield from walk(child, path)


def inspect(pack, output):
    def report(name, header, rows):
        with (output / (name + ".tsv")).open("x", encoding="utf-8", newline="") as stream:
            writer = csv.writer(stream, delimiter="\t")
            writer.writerow(header.split())
            writer.writerows(rows)
        print(name, len(rows))

    scenes, layouts = pack["scenes"], pack["layout_sources"]
    known = set(scenes) | set(layouts)
    references = defaultdict(set)
    callbacks = defaultdict(set)
    for file in sorted(UI.rglob("*.gd")):
        code = file.read_text(encoding="utf-8")
        src = file.relative_to(ROOT).as_posix()
        for member in re.findall(r"UI/[A-Za-z0-9_./]+[.]csb", code):
            references[member].add(src)
        if not OWNERS.match(file.name):
            continue
        for no, line in enumerate(code.splitlines(), 1):
            for target, method in re.findall(r'Callable\(\s*([\w.]+)\s*,\s*"([^"]+)"', line.split("#")[0]):
                callbacks[src, target, method].add(no)

    members, controls, links = [], [], []
    for member in sorted(known | references.keys()):
        family = group(member)
        if not family:
            continue
        # Layout contains the unpruned original; scene is the admitted scope.
        offsets = {}
        active = set()
        for layer in (scenes, layouts):
            if member in layer:
                for node, widget, path in walk(layer[member]["nodeTree"]):
                    offset = node["_offset"]
                    offsets[offset] = node, widget, path
                    if layer is scenes:
                        active.add(offset)
        count = 0
        for offset, (node, widget, path) in sorted(offsets.items()):
            kind = node["classname"]
            if kind == "ProjectNode":
                target = node["options"].get("fileName", "")
                if not target.startswith("UI/"):
                    target = "UI/" + target
                links.append((member, offset, target, target in known))
            if kind in WIDGETS or widget.get("touchEnabled"):
                controls.append((family, member, offset, kind, path, widget.get("visible"),
                                 widget.get("touchEnabled"), offset in active))
                count += 1
        members.append((family, member, member in scenes, member in layouts,
                        count, ",".join(sorted(references[member]))))

    report("members", "family member scene layout controls references", members)
    report("controls", "family member offset class path default_visible default_touch in_scene", controls)
    report("projects", "member offset target present", links)
    report("callbacks", "path owner method lines", [
        (src, target, method, ",".join(map(str, sorted(lines))))
        for (src, target, method), lines in sorted(callbacks.items())
    ])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("sha256", help="expected SHA-256 of the selected UI manifest")
    parser.add_argument("output", type=Path, help="new directory outside the repository")
    args = parser.parse_args()
    if args.output.resolve().is_relative_to(ROOT):
        parser.error("keep reports outside the checkout")
    payload = args.manifest.read_bytes()
    if hashlib.sha256(payload).hexdigest() != args.sha256:
        parser.error("manifest digest mismatch")
    manifest = json.loads(payload)
    del payload
    args.output.mkdir(parents=True, exist_ok=False)
    inspect(manifest, args.output)
