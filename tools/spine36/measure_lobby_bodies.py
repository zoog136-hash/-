#!/usr/bin/env python3
"""BODIES of scripts/characters/lobby_body_bounds.gd: where the character stands.

usage: measure_lobby_bodies.py <unpacked lobby pack>   (needs numpy and Pillow)

Draws the normal pieces of the clip the lobby loops ("idle", else the first) at
nine moments and keeps the pixels that are solid in at least 60 % of them.
Columns with under 15 % and rows with under 5 % of the fullest one hold only a
blade, a handle or a chain and do not count. The top is TOP for every body.
Prints numbers only; no picture is written.
"""
import hashlib
import json
import os
import sys

import numpy as np
from PIL import Image

STEP = 4
LEFT, UPPER, RIGHT, LOWER = -3000, -3000, 5000, 3000
WIDTH, HEIGHT = (RIGHT - LEFT) // STEP, (LOWER - UPPER) // STEP
TOP = -650
MOMENTS = 9


def draw(canvas, corners, uvs, page, opacity):
    p = (corners - np.array([LEFT, UPPER])) / STEP
    x0, y0 = np.maximum(np.floor(p.min(0)).astype(int), 0)
    x1, y1 = np.minimum(np.ceil(p.max(0)).astype(int), [WIDTH, HEIGHT])
    (ax, ay), (bx, by), (cx, cy) = p
    area = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
    if x1 <= x0 or y1 <= y0 or abs(area) < 1e-9:
        return
    y, x = np.mgrid[y0:y1, x0:x1] + 0.5
    u = ((by - cy) * (x - cx) + (cx - bx) * (y - cy)) / area
    v = ((cy - ay) * (x - cx) + (ax - cx) * (y - cy)) / area
    w = 1 - u - v
    height, width = page.shape
    s = np.clip(((u * uvs[0, 0] + v * uvs[1, 0] + w * uvs[2, 0]) * width).astype(int), 0, width - 1)
    t = np.clip(((u * uvs[0, 1] + v * uvs[1, 1] + w * uvs[2, 1]) * height).astype(int), 0, height - 1)
    alpha = page[t, s] * opacity * ((u >= 0) & (v >= 0) & (w >= 0))
    part = canvas[y0:y1, x0:x1]
    part[...] = alpha + part * (1 - alpha)


def core(counts, share):
    kept = np.where(counts >= counts.max() * share)[0]
    return int(kept.min()) * STEP, int(kept.max() + 1) * STEP


def measure(root, path, entry):
    with open(os.path.join(root, entry['mesh_bake']['path'])) as stream:
        data = json.load(stream)
    pages = {name: np.asarray(Image.open(os.path.join(root, 'originals', name)).convert('RGBA'))[..., 3] / 255.0
             for name in data['source']['pages']}
    clip = 'idle' if 'idle' in data['clips'] else next(iter(data['clips']))
    frames = data['clips'][clip]['frames']
    solid = np.zeros((HEIGHT, WIDTH))
    for moment in range(MOMENTS):
        canvas = np.zeros((HEIGHT, WIDTH))
        for piece in frames[min(len(frames) - 1, int(len(frames) * (moment + 0.5) / MOMENTS))]['batches']:
            if piece['blend'] != 'normal' or piece['color'][3] <= 0:
                continue
            shape = data.get('geometries', {}).get(piece.get('geometry')) or piece
            points = np.array(piece['positions']).reshape(-1, 2)
            uvs = np.array(shape['uvs']).reshape(-1, 2)
            for triangle in np.array(shape['indices']).reshape(-1, 3):
                draw(canvas, points[triangle], uvs[triangle], pages[shape['page']], piece['color'][3])
        solid += canvas > 0.9
    steady = solid >= MOMENTS * 0.6
    left, right = core(steady.sum(0), 0.15)
    bottom = core(steady.sum(1), 0.05)[1]
    return [left + LEFT, TOP, right + LEFT, bottom + UPPER]


def main():
    root = sys.argv[1]
    with open(os.path.join(root, 'original_ui.json')) as stream:
        spines = json.load(stream)['lobby_spines']
    for path in sorted(spines):
        with open(os.path.join(root, 'originals', path), 'rb') as stream:
            digest = hashlib.sha256(stream.read()).hexdigest()
        print('\t"%s": %s, # %s' % (digest, measure(root, path, spines[path]), os.path.basename(path)[:-5]), flush=True)


if __name__ == '__main__':
    main()
