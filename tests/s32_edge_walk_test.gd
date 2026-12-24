extends SceneTree
## S32 attribute words are cell edges (scripts/maps/s32_edge_walk.gd; user
## 2026-12-22 "작은 충돌은 여전한데?"). Without a pack: synthetic chunks through
## the real field: a wall edge stops the step across it and nothing beside it,
## diagonals need one open way round, small obstacles are left out and larger
## ones are not, chunk borders, rays over 0x40, navigator and field agree, the
## revert switch. With --source523-pack=<root>, per Land (--lands=, default
## Talking Island, Gludio 2F, Aden): no cell the per-cell rule had open is
## closed, no area is split, a freed obstacle joins no two areas.
const FIELD = preload("res://scripts/maps/current523_source_field.gd")
const PACK = preload("res://scripts/maps/current523_source_pack.gd")
const EDGE = preload("res://scripts/maps/s32_edge_walk.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const D8: Array[Vector2i] = [Vector2i(0,-1),Vector2i(1,-1),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(-1,-1)]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

## Two chunks side by side, bytes from the test.
class Fixture extends FIELD:
	var rows: Dictionary = {}
	func _source_chunk(origin: Vector2i) -> Dictionary:
		var row: Dictionary = rows.get(origin, {})
		if row.is_empty() or row.has("walk_bits") or row.has("walk_attributes"): return row
		rows[origin] = _small_obstacle_navigation(row, origin)
		return rows[origin]
	func _neighbour_reader(origin: Vector2i) -> Callable:
		return func(offset: Vector2i) -> Dictionary: return rows.get(origin + offset * 64, {}).get("sections", {})

func _initialize() -> void:
	synthetic()
	border_and_unknown()
	var pack: String = argument("--source523-pack=", "")
	if not pack.is_empty(): lands(pack)
	print("S32_EDGE_WALK_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, not pack.is_empty(), "whole original Lands against the per-cell rule")))
	quit(0 if failures.is_empty() else 1)

func argument(prefix: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return fallback

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		if failures.size() < 40: failures.append(label)
		printerr("S32_EDGE_WALK_FAIL ", label)

func field_of(chunks: Array) -> Fixture:
	var field := Fixture.new()
	for x: int in chunks.size():
		var attributes := PackedByteArray(); attributes.resize(16384)
		var floors := PackedByteArray(); floors.resize(32768)
		for edge: Array in chunks[x]: attributes.encode_u16((edge[1] * 64 + edge[0]) * 4 + edge[2] * 2, edge[3] if edge.size() > 3 else 1)
		field.rows[Vector2i(x * 64, 0)] = {"sections": {"attributes": attributes, "floor": floors}}
	field.coordinates.configure([0, 0], [64 * chunks.size(), 64], {"translation": [0, 768]})
	for origin: Vector2i in field.rows: field._source_chunks[origin] = "chunk_%d" % origin.x
	field.width = 64 * chunks.size()
	field.height = 64
	field.loaded = true
	field.policy = {"attribute_rule": FIELD.CLIENT_RULE, "path_search_limit": 8192}
	return field

func step(field: Fixture, from: Vector2i, offset: Vector2i) -> bool: return field.can_step(from, FIELD.DIRECTIONS.find(offset))

## The four edges of one cell: its own two, and the upper edges of the two
## cells below it.
func box(x: int, y: int) -> Array: return [[x, y, 0], [x, y, 1], [x, y + 1, 0], [x - 1, y, 1]]

func synthetic() -> void:
	# A long wall along y=20: upper left edges of x 5..40, too long to pass.
	var wall: Array = []
	for x: int in range(5, 41): wall.append([x, 20, 0])
	var field: Fixture = field_of([wall])
	check(field.walkable(field.coordinates.to_world(Vector2(20, 20))) and field.walkable(field.coordinates.to_world(Vector2(20, 19))), "both sides of a wall edge are ground")
	check(not step(field, Vector2i(20, 20), Vector2i(0, -1)) and not step(field, Vector2i(20, 19), Vector2i(0, 1)), "the edge stops the step across it, both ways")
	check(step(field, Vector2i(20, 20), Vector2i(1, 0)) and step(field, Vector2i(20, 19), Vector2i(1, 0)), "walking along the wall is free on both sides")
	check(not step(field, Vector2i(20, 20), Vector2i(1, -1)) and not step(field, Vector2i(20, 20), Vector2i(-1, -1)), "a diagonal does not cut through the wall")
	check(step(field, Vector2i(41, 20), Vector2i(-1, 0)) and step(field, Vector2i(41, 20), Vector2i(0, -1)) and step(field, Vector2i(40, 20), Vector2i(1, -1)), "the wall ends where its edges end; the corner needs one open way round")
	check(not field.line_clear(field.coordinates.to_world(Vector2(20, 22)), field.coordinates.to_world(Vector2(20, 17))), "no sight or walk line through the wall")
	var route: PackedVector2Array = field.path(field.coordinates.to_world(Vector2(20, 20)), field.coordinates.to_world(Vector2(20, 19)))
	check(route.size() > 10, "the route goes round the wall (%d)" % route.size())
	var last: Vector2 = field.coordinates.to_world(Vector2(20, 20))
	var legal: bool = true
	for point: Vector2 in route:
		legal = legal and field.line_clear(last, point)
		last = point
	check(legal, "every leg of the route is a clear walk")

	# One cell, a 2x2 and a 5x5 obstacle (4, 8 and 20 edges).
	var shapes: Array = box(10, 10)
	for k: int in 2: shapes.append_array([[30 + k, 10, 0], [30 + k, 12, 0], [31, 10 + k, 1], [29, 10 + k, 1]])
	for k: int in 5: shapes.append_array([[45 + k, 30, 0], [45 + k, 35, 0], [49, 30 + k, 1], [44, 30 + k, 1]])
	field = field_of([shapes])
	check(step(field, Vector2i(10, 9), Vector2i(0, 1)) and step(field, Vector2i(10, 10), Vector2i(1, 0)), "a one-cell obstacle is walked through")
	check(step(field, Vector2i(29, 11), Vector2i(1, 0)) and step(field, Vector2i(31, 11), Vector2i(0, 1)), "a 2x2 obstacle is walked through")
	check(not step(field, Vector2i(44, 32), Vector2i(1, 0)) and field.path(field.coordinates.to_world(Vector2(40, 32)), field.coordinates.to_world(Vector2(47, 32))).is_empty(), "a 5x5 obstacle stays closed")
	# A listed prop of that size is left out, a larger group never.
	var floors := PackedByteArray(); floors.resize(32768)
	var listed := PackedByteArray(); listed.resize(16384)
	for edge: Array in shapes: listed.encode_u16((edge[1] * 64 + edge[0]) * 4 + edge[2] * 2, 1)
	var inner: int = 32 * 64 + 45
	var corner := PackedInt32Array([30 * 65 + 45])
	check((EDGE.build(listed, floors, Callable(), true).bits[inner] & EDGE.DOWN_X) != 0, "without the list the 5x5 obstacle keeps its edge")
	check((EDGE.build(listed, floors, Callable(), true, corner).bits[inner] & EDGE.DOWN_X) == 0, "a listed prop of 20 edges is left out")
	check(EDGE.build(listed, floors, Callable(), true, PackedInt32Array([5, 99999, -3])).bits == EDGE.build(listed, floors, Callable(), true).bits, "a corner without an edge changes nothing")
	check(EDGE.build(listed, floors, Callable(), false, corner).bits == EDGE.build(listed, floors, Callable(), false).bits, "with the pass off the list is not used")
	for x: int in range(50, 63):
		for y: int in range(30, 35): listed.encode_u16((y * 64 + x) * 4, 1)
	check((EDGE.build(listed, floors, Callable(), true, corner).bits[inner] & EDGE.DOWN_X) != 0, "a group of 85 edges stays closed even when it is listed")
	var free_everything: bool = FIELD.small_obstacle_pass
	FIELD.small_obstacle_pass = false
	field = field_of([box(10, 10)])
	check(not field.walkable(field.coordinates.to_world(Vector2(10, 10))) and field.walkable(field.coordinates.to_world(Vector2(10, 11))) and field.walkable(field.coordinates.to_world(Vector2(9, 10))), "with the pass off one box closes exactly its own cell")
	FIELD.small_obstacle_pass = free_everything
	FIELD.edge_rule = false
	field = field_of([wall])
	check(not field.walkable(field.coordinates.to_world(Vector2(20, 20))) and field.walkable(field.coordinates.to_world(Vector2(20, 19))), "the revert switch brings the per-cell grid back")
	FIELD.edge_rule = true

	# 0x40 edges stop walking, not a ray.
	var low: Array = []
	for x: int in range(5, 41): low.append([x, 20, 0, 0x41])
	field = field_of([low])
	var near: Vector2 = field.coordinates.to_world(Vector2(20, 22))
	var far: Vector2 = field.coordinates.to_world(Vector2(20, 17))
	check(not field.line_clear(near, far) and field.ray_clear(near, far) and field.ray_clear(far, near), "a low edge stops walking only")
	field = field_of([wall])
	check(not field.ray_clear(near, far) and not field.ray_clear(far, near), "a wall edge stops a ray, both ways")

## Random edges on two chunks: every step has the same answer both ways, from
## the field, from the route search and from an oracle on the words.
func border_and_unknown() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 523
	var chunks: Array = [[], []]
	for c: int in 2:
		for i: int in 1500: chunks[c].append([rng.randi_range(0, 63), rng.randi_range(0, 63), rng.randi_range(0, 1)])
	# A small box across the chunk border and one on the unknown attribute.
	var plain: Array = [[[63, 30, 0], [63, 31, 0], [62, 30, 1], [63, 30, 1], [20, 20, 0, 65535]], [[0, 40, 0], [0, 41, 0], [0, 40, 1]]]
	plain[0].append([63, 40, 1])
	var field: Fixture = field_of(plain)
	check(step(field, Vector2i(62, 30), Vector2i(1, 0)) and step(field, Vector2i(63, 30), Vector2i(1, 0)) and step(field, Vector2i(64, 30), Vector2i(-1, 0)), "a small obstacle on the border of its chunk is left out in both")
	check(step(field, Vector2i(63, 40), Vector2i(1, 0)) and step(field, Vector2i(64, 40), Vector2i(-1, 0)) and step(field, Vector2i(64, 40), Vector2i(0, 1)), "a small obstacle across the border is left out in both chunks")
	check(not step(field, Vector2i(20, 20), Vector2i(0, -1)), "an unknown attribute stays closed")
	var lone: Fixture = field_of([[[0, 5, 0], [63, 9, 1]]])
	check(not step(lone, Vector2i(0, 5), Vector2i(0, -1)), "an obstacle that reaches a missing chunk stays closed")

	FIELD.small_obstacle_pass = false
	field = field_of(chunks)
	var navigator: Variant = FIELD.Verified523Search.new()
	navigator.source = field
	navigator.grid_size = Vector2i(field.width, field.height)
	var blocked: Dictionary = {}
	for c: int in 2:
		for edge: Array in chunks[c]:
			var at := Vector2i(c * 64 + edge[0], edge[1])
			var over: Vector2i = at + (Vector2i(0, -1) if edge[2] == 0 else Vector2i(1, 0))
			blocked[[at, over]] = true; blocked[[over, at]] = true
	var wrong: int = 0; var one_way: int = 0; var differs: int = 0; var steps: int = 0
	for y: int in range(1, 63):
		for x: int in range(1, 127):
			var at := Vector2i(x, y)
			for offset: Vector2i in D8:
				var to: Vector2i = at + offset
				var expected: bool
				if offset.x == 0 or offset.y == 0: expected = not blocked.has([at, to])
				else:
					var a := Vector2i(to.x, at.y)
					var b := Vector2i(at.x, to.y)
					expected = not (blocked.has([at, a]) or blocked.has([a, to])) or not (blocked.has([at, b]) or blocked.has([b, to]))
				var got: bool = step(field, at, offset)
				steps += 1
				if got != expected: wrong += 1
				if got != navigator.can_step(at, FIELD.DIRECTIONS.find(offset)): differs += 1
				if got and not step(field, to, -offset): one_way += 1
	FIELD.small_obstacle_pass = true
	check(wrong == 0, "every step follows the client's edge test (%d of %d differ)" % [wrong, steps])
	check(one_way == 0, "every step can be taken back (%d cannot)" % one_way)
	check(differs == 0, "the route search and the field agree (%d differ)" % differs)
	var heading: int = FIELD.DIRECTIONS.find(Vector2i(1, 1))
	var started: int = Time.get_ticks_usec()
	for i: int in 50000: field.can_step(Vector2i(1 + i % 120, 1 + i % 60), heading)
	evidence["can_step_usec"] = (Time.get_ticks_usec() - started) / 50000.0
	started = Time.get_ticks_usec()
	for i: int in 50000: navigator.can_step(Vector2i(1 + i % 120, 1 + i % 60), heading)
	evidence["search_step_usec"] = (Time.get_ticks_usec() - started) / 50000.0
	FIELD.edge_rule = false
	field = field_of(chunks)
	started = Time.get_ticks_usec()
	for i: int in 50000: field.can_step(Vector2i(1 + i % 120, 1 + i % 60), heading)
	evidence["can_step_usec_per_cell_rule"] = (Time.get_ticks_usec() - started) / 50000.0
	FIELD.edge_rule = true

func lands(pack: String) -> void:
	var root: String = pack.path_join("maps")
	var pin: String = FileAccess.get_sha256(root.path_join(PACK.MANIFEST_NAME))
	var catalog = PACK.new()
	check(catalog.load_catalog(root, pin), "catalog loads: " + str(catalog.problem))
	if not catalog.catalog_loaded: return
	for land: String in argument("--lands=", "0,808,4").split(","):
		var field = FIELD.new()
		check(field.configure_verified_catalog(catalog, pin, int(land)), "land %s opens" % land)
		var sections: Dictionary = {}
		for member: String in field.source_origins:
			var raw: Dictionary = field._raw.read_member(member)
			if not raw.is_empty(): sections[field.source_origins[member]] = raw.sections
		var w: int = field.width
		var h: int = field.height
		var before := PackedByteArray(); before.resize(w * h)
		var all := PackedByteArray(); all.resize(w * h)
		var bits := PackedByteArray(); bits.resize(w * h)
		var listed_corners: int = 0
		for origin: Vector2i in sections:
			var reader := func(offset: Vector2i) -> Dictionary: return sections.get(origin + offset * 64, {})
			var a: PackedByteArray = sections[origin].attributes
			var f: PackedByteArray = sections[origin].floor
			var edges: PackedByteArray = EDGE.build(a, f, reader, false).bits
			var member: String = field._source_chunks[origin]
			var props: PackedInt32Array = field.small_props(member)
			listed_corners += props.size()
			var used: PackedByteArray = EDGE.build(a, f, reader, true, props).bits
			var at: Vector2i = origin - field.coordinates.origin
			for i: int in 4096:
				var j: int = (at.y + (i >> 6)) * w + at.x + (i & 63)
				before[j] = int((a.decode_u32(i * 4) & 0x00010001) == 0 and f.decode_u32(i * 8) != 4294967295 and f.decode_u32(i * 8 + 4) != 4294967295)
				all[j] = edges[i]
				bits[j] = used[i]
		var closed: int = 0
		for j: int in w * h:
			if before[j] and not (bits[j] & EDGE.OPEN): closed += 1
		# The per-cell rule never crossed a blocked edge: its areas are the
		# before cells joined by straight steps.
		var old_area: PackedInt32Array = areas(before, PackedByteArray(), w, h)
		var edge_area: PackedInt32Array = areas(PackedByteArray(), all, w, h)
		var new_area: PackedInt32Array = areas(PackedByteArray(), bits, w, h)
		var split: Dictionary = {}; var owner: Dictionary = {}; var joined: Dictionary = {}; var sizes: Dictionary = {}
		var old_count: Dictionary = {}; var new_count: Dictionary = {}; var edge_count: Dictionary = {}
		for j: int in w * h:
			if old_area[j]:
				old_count[old_area[j]] = true
				if owner.has(old_area[j]) and owner[old_area[j]] != new_area[j]: split[old_area[j]] = true
				owner[old_area[j]] = new_area[j]
			if new_area[j]: new_count[new_area[j]] = true
			if edge_area[j]:
				edge_count[edge_area[j]] = true
				sizes[edge_area[j]] = int(sizes.get(edge_area[j], 0)) + 1
		var home: Dictionary = {}
		for j: int in w * h:
			if edge_area[j] == 0: continue
			var into: int = new_area[j]
			if int(sizes[edge_area[j]]) > EDGE.MAX_GROUP_EDGES:
				if home.has(into) and home[into] != edge_area[j]: joined[into] = true
				home[into] = edge_area[j]
		check(closed == 0, "land %s: no open cell is closed (%d)" % [land, closed])
		check(split.is_empty(), "land %s: no area is split (%d)" % [land, split.size()])
		check(joined.is_empty(), "land %s: a freed obstacle joins no two areas (%d)" % [land, joined.size()])
		check((listed_corners > 1000) == (land == "4"), "land %s: listed props only on Aden (%d)" % [land, listed_corners])
		evidence["land_" + land] = {"areas_per_cell_rule": old_count.size(), "areas_edges": edge_count.size(), "areas_used": new_count.size()}
		field.close()

## Labels of the areas joined by straight steps, 0 where closed. `open` cells
## with every edge between them open, or the walk bytes `bits`.
func areas(open: PackedByteArray, bits: PackedByteArray, w: int, h: int) -> PackedInt32Array:
	var label := PackedInt32Array(); label.resize(w * h)
	var stack := PackedInt32Array()
	var next: int = 0
	var by_bits: bool = open.is_empty()
	for start: int in w * h:
		if label[start] or not (bits[start] & 1 if by_bits else open[start]): continue
		next += 1
		label[start] = next
		stack.append(start)
		while not stack.is_empty():
			var j: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			var x: int = j % w
			var value: int = bits[j] if by_bits else 0
			for k: int in 4:
				if value & (2 << k): continue
				var to: int
				match k:
					0:
						if j < w: continue
						to = j - w
					1:
						if x == w - 1: continue
						to = j + 1
					2:
						if j >= w * (h - 1): continue
						to = j + w
					_:
						if x == 0: continue
						to = j - 1
				if label[to] or not (bits[to] & 1 if by_bits else open[to]): continue
				label[to] = next
				stack.append(to)
	return label
