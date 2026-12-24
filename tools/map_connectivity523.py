#!/usr/bin/env python3
"""Which original places of a Land hang together under the game's walk rule.

Same edges as scripts/maps/s32_edge_walk.gd (groups of at most 16 edges and the
listed props left out, listed tower walls kept). Straight steps only; the game's
diagonals need an open way round, so they join nothing more. Needs numpy, scipy.

  python3 tools/map_connectivity523.py --pack <pack root> --tables <source.zip> [--lands 22862,4] [--json out.json]

Per Land: the size of the largest area, and per kind of place (spawn, boss,
arrival by portal or teleport, portal cell) how many touch it. `apart` lists the
places with ground but none in the area of the arrivals, `no_ground` those
without any open cell. An arrival of the game code itself (map teleport boxes,
장면 전환) is not read here.
"""
import argparse, base64, collections, json, pathlib, struct, sys, zipfile

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from build_aden_small_props523 import corners, groups_of

ROOT = pathlib.Path(__file__).resolve().parents[1]


def listed(path):
    """{(chunk key, sha start): corner set}"""
    if not path.exists():
        return {}
    rows = json.loads(path.read_text(encoding="utf-8"))["chunks"]
    return {k: set(struct.unpack("<%dH" % (len(base64.b64decode(v[1])) // 2), base64.b64decode(v[1]))) for k, v in rows.items()}


def load(folder):
    out = {}
    for path in sorted(folder.glob("*.s32")):
        data, stem = path.read_bytes(), path.stem
        origin = ((int(stem[:4], 16) - 0x7E00) * 64, (int(stem[4:], 16) - 0x7E00) * 64)
        if not (0 < origin[0] < 60000 and 0 < origin[1] < 60000):
            continue
        cursor = 32770 + struct.unpack_from("<H", data, 32768)[0] * 6
        floor = np.frombuffer(data, "<u4", 8192, 0).reshape(64, 64, 2)
        words = np.frombuffer(data, "<u2", 8192, cursor).reshape(64, 64, 2)
        out[origin] = (stem, floor, words)
    return out


def areas(maps, asset, props, walls):
    chunks = load(maps / "originals/Map" / asset)
    if not chunks:
        return None
    xs, ys = [o[0] for o in chunks], [o[1] for o in chunks]
    x0, y0 = min(xs), min(ys)
    width, height = max(xs) + 64 - x0, max(ys) + 64 - y0
    ground = np.zeros((height, width), bool)
    edges, open_corners, wall_corners = set(), set(), set()
    for (ox, oy), (stem, floor, words) in chunks.items():
        ground[oy - y0:oy - y0 + 64, ox - x0:ox - x0 + 64] = (floor != 0xFFFFFFFF).all(-1)
        for y, x, half in np.argwhere(words & 1):
            edges.add((ox + int(x), oy + int(y), int(half)))
        if asset == "Aden":
            open_corners |= {(ox + v % 65, oy + v // 65) for v in props.get(stem, ())}
        wall_corners |= {(ox + v % 65, oy + v // 65) for v in walls.get(asset + "/" + stem, ())}
    up, right = np.zeros((height, width), bool), np.zeros((height, width), bool)
    for group in groups_of(edges):
        touched = {c for e in group for c in corners(e)}
        if (len(group) <= 16 and not touched & wall_corners) or (len(group) <= 74 and touched & open_corners):
            continue
        for x, y, half in group:
            (right if half else up)[y - y0, x - x0] = True
    index = np.arange(width * height).reshape(height, width)
    a = ground[1:] & ground[:-1] & ~up[1:]
    b = ground[:, :-1] & ground[:, 1:] & ~right[:, :-1]
    start = np.concatenate([index[1:][a], index[:, :-1][b]])
    end = np.concatenate([index[:-1][a], index[:, 1:][b]])
    _, label = connected_components(coo_matrix((np.ones(len(start), bool), (start, end)), (width * height,) * 2), directed=False)
    size = np.bincount(label)
    label = np.where(ground & (size[label].reshape(height, width) > 1), label.reshape(height, width), -1)
    return label, size, x0, y0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--pack", type=pathlib.Path, required=True)
    parser.add_argument("--tables", type=pathlib.Path, required=True)
    parser.add_argument("--lands", default="")
    parser.add_argument("--json", type=pathlib.Path)
    args = parser.parse_args()
    archive = zipfile.ZipFile(args.tables)
    names = {n.rsplit("/", 1)[-1].rsplit(".", 1)[0]: n for n in archive.namelist()}
    table = lambda t: json.loads(archive.read(names[t]).decode("utf-8-sig"))["rows"]
    territories = {r["ID"]: r for r in table("Territories")}
    bosses = {r["NpcClassID"] for r in table("UIBossNpcClass")}
    packs = collections.defaultdict(set)
    for row in table("NpcSpawnPackNpcClassView"):
        packs[row["NpcSpawnPackID"]].add(row["NpcClassID"])
    places = collections.defaultdict(set)

    def add(kind, territory):
        t = territories.get(territory)
        if t:
            box = (min(t["StartX"], t["EndX"]), min(t["StartY"], t["EndY"]), max(t["StartX"], t["EndX"]), max(t["StartY"], t["EndY"]))
            places[t["LandID"]].add((kind, territory) + box)
    for row in table("NpcSpawnPackTerritory"):
        add("boss" if packs[row["NpcSpawnPackID"]] & bosses else "spawn", row["TerritoriesID"])
    for row in table("LandTeleportTerritories"):
        add("arrival", row["TerritoryID"])
    for row in table("Portal"):
        add("arrival", row["TargetTerritoryID"])
        places[row["SourceLandID"]].add(("portal", row["ID"], row["SourceX"], row["SourceY"], row["SourceX"], row["SourceY"]))
    props, walls = listed(ROOT / "data/maps/aden_small_props523.json"), listed(ROOT / "data/maps/tower_walls523.json")
    wanted = {int(v) for v in args.lands.split(",") if v}
    cache, out = {}, {}
    for land in sorted(table("Land"), key=lambda r: r["ID"]):
        if (wanted and land["ID"] not in wanted) or not places[land["ID"]]:
            continue
        asset = str(land["AssetPath"]).strip("/")
        if asset not in cache:
            cache.clear()
            cache[asset] = areas(args.pack / "maps", asset, props, walls)
        if cache[asset] is None:
            out[land["ID"]] = {"name": land["Name"], "asset": asset, "missing": True}
            print(land["ID"], land["Name"], asset, "NO MAP FILES")
            continue
        label, size, x0, y0 = cache[asset]
        main_area = int(np.bincount(label[label >= 0]).argmax())
        found = {}
        for place in places[land["ID"]]:
            _, _, ax, ay, bx, by = place
            box = label[max(0, ay - y0):max(0, by - y0 + 1), max(0, ax - x0):max(0, bx - x0 + 1)]
            found[place] = {int(v) for v in np.unique(box) if v >= 0}
        arrivals = set().union(*[v for p, v in found.items() if p[0] == "arrival"]) or {main_area}
        count = collections.Counter(p[0] for p in found)
        row = {"name": land["Name"], "asset": asset, "largest": int(size[main_area]), "places": dict(count),
               "apart": sorted(list(p) for p, v in found.items() if v and not v & arrivals),
               "no_ground": sorted(list(p) for p, v in found.items() if not v)}
        out[land["ID"]] = row
        print(land["ID"], land["Name"], asset, row["largest"], row["places"], "apart", len(row["apart"]), "no_ground", len(row["no_ground"]))
    if args.json:
        args.json.write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
