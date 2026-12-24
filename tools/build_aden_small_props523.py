#!/usr/bin/env python3
"""Builds data/maps/aden_small_props523.json: which props of Aden, larger than the
16 edges s32_edge_walk.gd leaves out by itself, are walked through too.

User decision "맵에 작은 장애물들은 충돌 무시하자". A prop is a connected group of
17 to 32 blocked S32 edges whose largest touching S32 object has at most 150
parts. Every group that passes was looked at on the original map picture
(2026-12-24): huts, tents, stalls, towers, wall pieces, lava and pits stay
closed (KEEP_CLOSED). Aden only: in the towers walls are small objects too.

The file holds no original bytes: per map chunk the start of the SHA-256 it was
made from and, for each piece of a prop in it, one corner (y * 65 + x).

  python3 tools/build_aden_small_props523.py --maps <pack>/maps [--check]
"""
import argparse, base64, hashlib, json, pathlib, struct, sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "data/maps/aden_small_props523.json"
MIN_EDGES, MAX_EDGES, MAX_PARTS = 17, 32, 150
# One larger prop by name: the pumpkin carriage of 기란 village (74 edges).
OPEN_LARGE, MAX_LARGE = {(33426, 32811)}, 74
# First edge (smallest x, then y) of each group that stays closed.
KEEP_CLOSED = {
    (32479, 33674), (32595, 32654), (32602, 33245), (32616, 32665), (32617, 32688), (32880, 33431), (33021, 33197),
    (33506, 33280), (33508, 33296), (33532, 33274), (33552, 33147), (33557, 33147), (33558, 32327), (33582, 32316),
    (33586, 33198), (33608, 33320), (33614, 32354), (33619, 32237), (33641, 33424), (33650, 33251), (33654, 32288),
    (33693, 32317), (33713, 32307), (33734, 32326), (33761, 32161), (33877, 33203), (33897, 32231), (33912, 32286),
    (33919, 33332), (33921, 32783), (33926, 32795), (33930, 32253), (33932, 32809), (33991, 33102), (34013, 32654),
    (34028, 32240), (34077, 32259), (34090, 32420), (34196, 32390), (34221, 33462), (34230, 32331), (34262, 32282),
    (34267, 32244),
}


def read_chunk(path):
    data = path.read_bytes()
    stem = path.stem
    origin = ((int(stem[:4], 16) - 0x7E00) * 64, (int(stem[4:], 16) - 0x7E00) * 64)
    cursor = 32768
    cursor += 2 + struct.unpack_from("<H", data, cursor)[0] * 6
    words = struct.unpack_from("<8192H", data, cursor)
    cursor += 16384
    objects = []
    count = struct.unpack_from("<I", data, cursor)[0]
    cursor += 4
    for _ in range(count):
        parts = struct.unpack_from("<H", data, cursor + 2)[0]
        cursor += 4
        cells = {(origin[0] + data[cursor + i * 7] // 2, origin[1] + data[cursor + i * 7 + 1]) for i in range(parts)}
        objects.append((parts, cells))
        cursor += parts * 7
    return origin, words, objects, hashlib.sha256(data).hexdigest()


def corners(edge):
    x, y, half = edge
    return ((x, y), (x + 1, y)) if half == 0 else ((x + 1, y), (x + 1, y + 1))


def groups_of(edges):
    at = {}
    for edge in edges:
        for corner in corners(edge):
            at.setdefault(corner, []).append(edge)
    seen = set()
    for first in sorted(edges):
        if first in seen:
            continue
        seen.add(first)
        stack, group = [first], []
        while stack:
            edge = stack.pop()
            group.append(edge)
            for corner in corners(edge):
                for other in at[corner]:
                    if other not in seen:
                        seen.add(other)
                        stack.append(other)
        yield group


def chunks_of(edge):
    """Every chunk whose closed square holds this edge."""
    x, y, half = edge
    xs, ys = {x // 64 * 64}, {y // 64 * 64}
    if half == 0 and y % 64 == 0:
        ys.add(y - 64)
    if half == 1 and x % 64 == 63:
        xs.add(x + 1)
    return [(a, b) for a in xs for b in ys]


def chunk_rows(chunks, groups):
    """{file stem: [start of its SHA-256, corners]} for (stem, sha) by origin."""
    pieces = {}
    for group in groups:
        local = {}
        for edge in group:
            for origin in chunks_of(edge):
                if origin in chunks:
                    local.setdefault(origin, set()).add(edge)
        for origin, part in local.items():
            for piece in groups_of(part):
                x, y = min(corner for edge in piece for corner in corners(edge))
                pieces.setdefault(origin, []).append((y - origin[1]) * 65 + x - origin[0])
    return {chunks[o][0]: [chunks[o][1][:16], base64.b64encode(struct.pack("<%dH" % len(v), *sorted(v))).decode()] for o, v in pieces.items()}


def build(maps):
    chunks = {}
    for path in sorted((maps / "originals/Map/Aden").glob("*.s32")):
        origin, words, objects, sha = read_chunk(path)
        chunks[origin] = (path.stem, words, objects, sha)
    edges, unknown, largest = set(), set(), {}
    for origin, (_, words, objects, _) in chunks.items():
        for index, word in enumerate(words):
            if word & 1:
                edge = (origin[0] + (index // 2) % 64, origin[1] + index // 128, index % 2)
                edges.add(edge)
                if word == 0xFFFF:
                    unknown.add(edge)
        for parts, cells in objects:
            for cell in cells:
                largest[cell] = max(largest.get(cell, 0), parts)
    props, used, named = [], set(), set()
    for group in groups_of(edges):
        if min(group)[:2] in OPEN_LARGE and len(group) <= MAX_LARGE:
            named.add(min(group)[:2])
            props.append(group)
            continue
        if not MIN_EDGES <= len(group) <= MAX_EDGES or unknown.intersection(group):
            continue
        if max(largest.get(edge[:2], 0) for edge in group) > MAX_PARTS:
            continue
        first = min(group)[:2]
        if first in KEEP_CLOSED:
            used.add(first)
            continue
        props.append(group)
    if named != OPEN_LARGE:
        raise SystemExit("OPEN_LARGE names no group: %s" % sorted(OPEN_LARGE - named))
    if used != KEEP_CLOSED:
        raise SystemExit("KEEP_CLOSED names no group: %s" % sorted(KEEP_CLOSED - used))
    rows = chunk_rows({o: (c[0], c[3]) for o, c in chunks.items()}, props)
    return {"schema": 1, "rule": "TWILIGHT_ADEN_SMALL_PROPS_V1", "asset": "Map/Aden/", "props": len(props), "max_edges": MAX_LARGE, "chunks": dict(sorted(rows.items()))}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--maps", type=pathlib.Path, required=True)
    parser.add_argument("--check", action="store_true", help="compare with the committed file")
    args = parser.parse_args()
    value = build(args.maps)
    text = json.dumps(value, ensure_ascii=False, separators=(",", ":")) + "\n"
    if args.check:
        same = OUT.read_text(encoding="utf-8") == text
        print("ADEN_SMALL_PROPS", "same" if same else "DIFFERENT", value["props"])
        return 0 if same else 1
    OUT.write_text(text, encoding="utf-8")
    print("ADEN_SMALL_PROPS written", value["props"], "props in", len(value["chunks"]), "chunks,", len(text), "bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
