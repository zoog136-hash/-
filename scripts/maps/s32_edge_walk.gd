extends RefCounted
## S32 attributes read as cell EDGES. The two words of a cell are its upper
## left edge (towards y-1) and its upper right edge (towards x+1); bit0 stops
## a step across that edge, 0x40 still lets a ray through. The lower two edges
## of a cell belong to the cells below it.
## Basis: the client function noted in current523_aden_source_field.gd
## (CLIENT_RULE) is a movement edge test whose diagonal is refused when both
## two-edge ways round are. On the 523 bytes all 11,585 lone four-edge
## obstacles of Aden close around exactly one cell, blocked lines end loose at
## 0.5% of their vertices (11-16% in any other reading), and over all 619 map
## assets 11,163 separate areas become 1,099 with no open cell lost
## (2026-12-22). The binary itself was not read again: an inference.
##
## build() gives one byte per cell, from immutable bytes only, so it runs on a
## worker. Obstacles of at most MAX_GROUP_EDGES connected edges (trees, posts,
## crates; user decision "맵에 작은 장애물들은 충돌 무시하자") are left out of it.
## A freed group touches no other blocked edge, so it only opens the spot it
## stands on.
## Listed props of Aden (aden_small_props523.gd) are left out up to
## MAX_PROP_EDGES; build() gets one corner of each as `props`. Listed short
## walls of two towers (tower_walls523.gd, `walls`) are never left out.
const RULE := "TWILIGHT_S32_EDGE_WALK_V5"
const MAX_GROUP_EDGES: int = 16
const MAX_PROP_EDGES: int = 74
const OPEN: int = 1
const UP_Y: int = 2      ## step to (0,-1) refused
const UP_X: int = 4      ## step to (1,0) refused
const DOWN_Y: int = 8    ## step to (0,1) refused
const DOWN_X: int = 16   ## step to (-1,0) refused
const RAY_UP_Y: int = 32
const RAY_UP_X: int = 64
const FLOOR: int = 128
const MISSING: int = 4294967295
const SIDE: int = 65

## `neighbour` maps a chunk offset (-1..1, -1..1) to that chunk's
## {"attributes","floor"} sections, {} when it is missing.
## {"bits": PackedByteArray(4096), "freed": edges of this chunk left out}.
static func build(attributes: PackedByteArray, floor_refs: PackedByteArray, neighbour: Callable, free_small: bool, props: PackedInt32Array = PackedInt32Array(), walls: PackedInt32Array = PackedInt32Array()) -> Dictionary:
	if attributes.size() != 16384 or floor_refs.size() != 32768: return {}
	var scan := Scan.new()
	return scan.run(attributes, floor_refs, neighbour, free_small, props, walls)

class Scan extends RefCounted:
	var attrs: PackedByteArray
	var floors: PackedByteArray
	var neighbour: Callable
	var others: Dictionary = {}

	func run(a: PackedByteArray, f: PackedByteArray, n: Callable, free_small: bool, props: PackedInt32Array, walls: PackedInt32Array) -> Dictionary:
		attrs = a; floors = f; neighbour = n
		# Edges of the closed 64x64 square: up_y[y*64+x] for rows 0..64 (row 64
		# is the chunk below), up_x[y*65+x+1] for columns -1..63 (-1 is left).
		# 0 open, 1 blocked, 3 blocked but a ray passes.
		var up_y := PackedByteArray(); up_y.resize(65 * 64)
		var up_x := PackedByteArray(); up_x.resize(64 * SIDE)
		var ground := PackedByteArray(); ground.resize(4096)
		var words: PackedInt32Array = a.to_int32_array()
		var floor_words: PackedInt32Array = f.to_int32_array()
		for i: int in 4096:
			var pair: int = words[i]
			if pair & 1: up_y[i] = 3 if pair & 0x40 else 1
			if pair & 0x10000: up_x[(i >> 6) * SIDE + (i & 63) + 1] = 3 if pair & 0x400000 else 1
			# to_int32_array is signed: the missing-floor sentinel reads -1.
			if floor_words[i * 2] != -1 and floor_words[i * 2 + 1] != -1: ground[i] = 1
		var below: Dictionary = _other(Vector2i(0, 1))
		var left: Dictionary = _other(Vector2i(-1, 0))
		for k: int in 64:
			var word: int = (below.attributes as PackedByteArray).decode_u16(k * 4) if not below.is_empty() else 1
			if word & 1: up_y[4096 + k] = 3 if word & 0x40 else 1
			word = (left.attributes as PackedByteArray).decode_u16((k * 64 + 63) * 4 + 2) if not left.is_empty() else 1
			if word & 1: up_x[k * SIDE] = 3 if word & 0x40 else 1
		var freed: int = _free_groups(up_y, up_x, words, props, walls) if free_small else 0
		var bits := PackedByteArray(); bits.resize(4096)
		for i: int in 4096:
			if ground[i] == 0: continue
			var x: int = i & 63
			var y: int = i >> 6
			var value: int = FLOOR
			var e: int = up_y[i]
			if e: value |= UP_Y if e == 3 else UP_Y | RAY_UP_Y
			e = up_x[y * SIDE + x + 1]
			if e: value |= UP_X if e == 3 else UP_X | RAY_UP_X
			if up_y[i + 64]: value |= DOWN_Y
			if up_x[y * SIDE + x]: value |= DOWN_X
			# Open: some neighbour with ground can be stepped to. The inside of
			# a wall, a building or water has none. Neighbour chunks are only
			# read when no cell of this chunk already answers.
			if (y > 0 and not (value & UP_Y) and ground[i - 64]) or (x < 63 and not (value & UP_X) and ground[i + 1]) \
				or (y < 63 and not (value & DOWN_Y) and ground[i + 64]) or (x > 0 and not (value & DOWN_X) and ground[i - 1]): value |= OPEN
			elif (y == 0 and not (value & UP_Y) and _ground(x, -1)) or (x == 63 and not (value & UP_X) and _ground(64, y)) \
				or (y == 63 and not (value & DOWN_Y) and _ground(x, 64)) or (x == 0 and not (value & DOWN_X) and _ground(-1, y)): value |= OPEN
			bits[i] = value
		return {"bits": bits, "freed": freed}

	func _other(offset: Vector2i) -> Dictionary:
		if not others.has(offset):
			var row: Variant = neighbour.call(offset) if neighbour.is_valid() else {}
			var good: bool = row is Dictionary and row.get("attributes") is PackedByteArray and row.get("floor") is PackedByteArray \
				and (row.attributes as PackedByteArray).size() == 16384 and (row.floor as PackedByteArray).size() == 32768
			others[offset] = row if good else {}
		return others[offset]

	func _ground(x: int, y: int) -> int:
		var offset := Vector2i(x >> 6, y >> 6)
		var row: Dictionary = _other(offset)
		if row.is_empty(): return 0
		var i: int = (y & 63) * 64 + (x & 63)
		return int((row.floor as PackedByteArray).decode_u32(i * 8) != MISSING and (row.floor as PackedByteArray).decode_u32(i * 8 + 4) != MISSING)

	## Clears every small connected group of blocked edges. Edges meet at cell
	## corners; corner (x,y) is the upper corner of cell (x,y).
	func _free_groups(up_y: PackedByteArray, up_x: PackedByteArray, words: PackedInt32Array, props: PackedInt32Array, walls: PackedInt32Array) -> int:
		var parent := PackedInt32Array(); parent.resize(SIDE * SIDE)
		var count := PackedInt32Array(); count.resize(SIDE * SIDE)
		for i: int in parent.size(): parent[i] = i
		for i: int in up_y.size():
			if up_y[i] == 0: continue
			var v: int = (i >> 6) * SIDE + (i & 63)
			_join(parent, v, v + 1)
		for i: int in up_x.size():
			if up_x[i] == 0: continue
			_join(parent, i, i + SIDE)
		for i: int in up_y.size():
			if up_y[i]: count[_find(parent, (i >> 6) * SIDE + (i & 63))] += 1
			# 0xffff is an unknown attribute, never a small obstacle.
			if i < 4096 and (words[i] & 0xffff) == 0xffff: count[_find(parent, (i >> 6) * SIDE + (i & 63))] += 8192
		for i: int in up_x.size():
			if up_x[i]: count[_find(parent, i)] += 1
			if i % SIDE > 0 and ((words[(i / SIDE) * 64 + i % SIDE - 1] >> 16) & 0xffff) == 0xffff: count[_find(parent, i)] += 8192
		# Groups on the border may go on in the neighbour chunks.
		var verdict: Dictionary[int, bool] = {}
		for k: int in SIDE:
			for v: int in [k, 64 * SIDE + k, k * SIDE, k * SIDE + 64]:
				var r: int = _find(parent, v)
				if count[r] == 0 or count[r] > MAX_GROUP_EDGES or verdict.has(r): continue
				verdict[r] = _small_across(Vector2i(v % SIDE, v / SIDE))
		# A listed prop needs no search: the list knows the whole group. Its
		# count is written down to the cap, so the loops below leave it out.
		for v: int in props:
			if v < 0 or v >= SIDE * SIDE: continue
			var r: int = _find(parent, v)
			if count[r] == 0 or count[r] > MAX_PROP_EDGES: continue
			count[r] = mini(count[r], MAX_GROUP_EDGES)
			verdict[r] = true
		# A listed wall stays, however short.
		for v: int in walls:
			if v >= 0 and v < SIDE * SIDE: verdict[_find(parent, v)] = false
		var freed: int = 0
		for i: int in up_y.size():
			if up_y[i] == 0: continue
			var r: int = _find(parent, (i >> 6) * SIDE + (i & 63))
			if count[r] > MAX_GROUP_EDGES or not verdict.get(r, true): continue
			up_y[i] = 0
			if i < 4096: freed += 1
		for i: int in up_x.size():
			if up_x[i] == 0: continue
			var r: int = _find(parent, i)
			if count[r] > MAX_GROUP_EDGES or not verdict.get(r, true): continue
			up_x[i] = 0
			if i % SIDE > 0: freed += 1
		return freed

	static func _find(parent: PackedInt32Array, v: int) -> int:
		while parent[v] != v: v = parent[v]
		return v

	static func _join(parent: PackedInt32Array, a: int, b: int) -> void:
		while parent[a] != a:
			parent[a] = parent[parent[a]]
			a = parent[a]
		while parent[b] != b:
			parent[b] = parent[parent[b]]
			b = parent[b]
		if a < b: parent[b] = a
		elif b < a: parent[a] = b

	## Attribute word of a cell of this chunk or a neighbour; -1 when missing.
	func _word(cell: Vector2i, half: int) -> int:
		var offset := Vector2i(cell.x >> 6, cell.y >> 6)
		var bytes: PackedByteArray = attrs
		if offset != Vector2i.ZERO:
			var row: Dictionary = _other(offset)
			if row.is_empty(): return -1
			bytes = row.attributes
		return bytes.decode_u16(((cell.y & 63) * 64 + (cell.x & 63)) * 4 + half * 2)

	## Follows one group from a corner through every chunk it reaches. False
	## when it is larger than the cap, unknown, or meets a missing chunk.
	func _small_across(from: Vector2i) -> bool:
		var corners: Array[Vector2i] = [from]
		var seen: Dictionary[Vector2i, bool] = {from: true}
		var edges: Dictionary[Vector3i, bool] = {}
		var head: int = 0
		while head < corners.size():
			var at: Vector2i = corners[head]; head += 1
			# [cell, half, the other corner]
			for edge: Array in [[at, 0, at + Vector2i(1, 0)], [at + Vector2i(-1, 0), 0, at + Vector2i(-1, 0)],
					[at + Vector2i(-1, 0), 1, at + Vector2i(0, 1)], [at + Vector2i(-1, -1), 1, at + Vector2i(0, -1)]]:
				var word: int = _word(edge[0], edge[1])
				if word < 0 or word == 65535: return false
				if not (word & 1): continue
				edges[Vector3i(edge[0].x, edge[0].y, edge[1])] = true
				if edges.size() > MAX_GROUP_EDGES: return false
				if not seen.has(edge[2]):
					seen[edge[2]] = true
					corners.append(edge[2])
		return true
