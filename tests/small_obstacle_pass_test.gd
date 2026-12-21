extends SceneTree
## TWILIGHT_SINGLE_TILE_ISLAND_PASS_V1 on the installed 523 pack (user decision
## 2026-12-20). Run with --source523-pack=<pack>. Checks, per Land:
## - every freed cell is one of a single-tile island (three cells, four blocked
##   half tiles) with no other blocked cell, missing chunk or edge within two
##   cells, found independently across chunk borders on the original bytes: no
##   cell of a large structure (wall, building, cliff, water) is freed;
## - the open ring of every freed island is already one 4-connected region, and
##   a global count of open components (client step rule) neither falls nor
##   merges two original components: no sealed area becomes reachable;
## - the diagnostic bytes (value_at, raw_pair) stay original, the A* verdict
##   chunk and the generic navigator agree with walkable();
## - with the switch off the original grid returns and nearest_clear_point
##   moves an actor left on a freed cell to an open neighbour (revert);
## - a 0x40 half tile stops walking but not a ray (rayAllow40=1).
const FIELD = preload("res://scripts/maps/current523_source_field.gd")
const PACK = preload("res://scripts/maps/current523_source_pack.gd")
## Land IDs: Aden, Talking Island, Gludio dungeon 1, Talking Island dungeon 1,
## Dragon Valley dungeon 1, Aden world siege area.
const LANDS: Array[int] = [4, 0, 807, 1, 30, 45194]
const GLOBAL_COMPONENT_LANDS: Array[int] = [4, 0, 807, 1, 30]
const N8: Array[Vector2i] = [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1),Vector2i(1,1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(-1,-1)]
var checks: int = 0
var failures: Array[String] = []
var report: Dictionary = {}

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok and failures.size() < 40: failures.append(what)
	if not ok: print("SMALL_OBSTACLE_PASS_FAIL ", what)

func argument(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

func _initialize() -> void:
	var pack: String = argument("--source523-pack=")
	check(not pack.is_empty(), "--source523-pack is required")
	if pack.is_empty(): _finish(); return
	var root: String = pack.path_join("maps")
	var pin: String = FileAccess.get_sha256(root.path_join(PACK.MANIFEST_NAME))
	var catalog = PACK.new()
	check(catalog.load_catalog(root, pin), "catalog loads: " + str(catalog.problem))
	if not catalog.catalog_loaded: _finish(); return
	_unit_shape()
	for land: int in LANDS:
		var field = FIELD.new()
		if not field.configure_verified_catalog(catalog, pin, land):
			check(false, "land %d opens: %s" % [land, field.problem])
			continue
		_land(field, land)
		field.close()
	_finish()

func _finish() -> void:
	var compact: PackedStringArray = []
	for land: String in report:
		var e: Dictionary = report[land]
		compact.append("%s:%d/%d c%s>%s m%s %dms" % [land, e.islands, e.freed_cells, e.get("open_components_before","-"), e.get("open_components_after","-"), e.get("merged","-"), e.ms])
	print("SMALL_OBSTACLE_PASS_LANDS_OK ", " ".join(compact))
	print("SMALL_OBSTACLE_PASS_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"lands":report,"rule":FIELD.SMALL_OBSTACLE_RULE}))
	quit(0 if failures.is_empty() else 1)

var attrs := PackedByteArray()
var floor_refs := PackedByteArray()
func _put(x: int, y: int, first: int, second: int) -> void:
	attrs.encode_u16((y*64+x)*4, first); attrs.encode_u16((y*64+x)*4+2, second)

## The detector on synthetic chunks: the shape alone, the shape next to a
## wall (distance 2), two islands two cells apart, and a chunk-border window.
func _unit_shape() -> void:
	attrs.resize(16384)
	floor_refs.resize(32768)
	var put := Callable(self, "_put")
	put.call(10,10,0,1); put.call(11,10,1,1); put.call(11,11,1,0)
	check(FIELD.small_obstacle_cells(attrs, floor_refs) == PackedInt32Array([650,651,715]), "lone single-tile island is found")
	put.call(13,10,1,0)
	check(FIELD.small_obstacle_cells(attrs, floor_refs).is_empty(), "a blocked cell two cells away keeps the island")
	put.call(13,10,0,0); put.call(8,13,1,0)
	check(not FIELD.small_obstacle_cells(attrs, floor_refs).is_empty(), "(x-2,y+3) is three cells away")
	put.call(8,13,0,0); put.call(12,12,0,1)
	check(FIELD.small_obstacle_cells(attrs, floor_refs).is_empty(), "diagonal contact makes a larger component")
	put.call(12,12,0,0); floor_refs.encode_u32((12*64+9)*8, 4294967295)
	check(FIELD.small_obstacle_cells(attrs, floor_refs).is_empty(), "missing floor nearby keeps the island")
	floor_refs.encode_u32((12*64+9)*8, 0); put.call(11,10,1,0)
	check(FIELD.small_obstacle_cells(attrs, floor_refs).is_empty(), "three half tiles are not the shape")
	put.call(11,10,1,1); put.call(1,1,0,1); put.call(2,1,1,1); put.call(2,2,1,0)
	check(FIELD.small_obstacle_cells(attrs, floor_refs).size() == 3, "an island whose window crosses the chunk border stays blocked")

func _raw_row(field, source: Vector2i) -> Dictionary:
	var origin: Vector2i = field._source_origin(source)
	return field._source_chunk(origin) if field._source_chunks.has(origin) else {}

## Original bytes: 0 open, 1 blocked (bit0 or missing floor), 2 no chunk.
func _raw_state(field, source: Vector2i, cache: Dictionary) -> int:
	var origin: Vector2i = field._source_origin(source)
	var row: Dictionary = cache.get(origin, {})
	if row.is_empty():
		row = _raw_row(field, source)
		cache[origin] = row
	if row.is_empty(): return 2
	var i: int = (source.y-origin.y)*64 + (source.x-origin.x)
	var a: PackedByteArray = row.sections.attributes
	var f: PackedByteArray = row.sections.floor
	if f.decode_u32(i*8) == 4294967295 or f.decode_u32(i*8+4) == 4294967295: return 1
	return 1 if ((a.decode_u16(i*4) | a.decode_u16(i*4+2)) & 1) != 0 else 0

func _halves(field, source: Vector2i) -> int:
	var origin: Vector2i = field._source_origin(source)
	var row: Dictionary = _raw_row(field, source)
	var i: int = (source.y-origin.y)*64 + (source.x-origin.x)
	return (row.sections.attributes.decode_u16(i*4) & 1) + (row.sections.attributes.decode_u16(i*4+2) & 1)

func _land(field, land: int) -> void:
	var cache: Dictionary = {}
	var freed: Array[Vector2i] = []
	var started: int = Time.get_ticks_msec()
	for member: String in field.source_origins:
		var origin: Vector2i = field.source_origins[member]
		var row: Dictionary = field._source_chunk(origin)
		if row.is_empty(): continue
		var raw: Dictionary = field._raw.read_member(member)
		check(raw.sections.attributes == row.sections.attributes, "diagnostic bytes stay original: " + member)
		var nav: PackedByteArray = row.get("walk_attributes", row.sections.attributes)
		var expected: PackedInt32Array = FIELD.small_obstacle_cells(raw.sections.attributes, raw.sections.floor)
		var verdict = field._route_verdict_chunk(origin)
		for i: int in 4096:
			var source: Vector2i = origin + Vector2i(i & 63, i >> 6)
			var before: bool = ((raw.sections.attributes.decode_u16(i*4) | raw.sections.attributes.decode_u16(i*4+2)) & 1) == 0
			var after: bool = ((nav.decode_u16(i*4) | nav.decode_u16(i*4+2)) & 1) == 0
			if before == after: continue
			check(after and not before, "only blocked cells change: %s" % source)
			check(expected.has(i) or (land == 4 and origin == FIELD.BONFIRE_ORIGIN), "change comes from the rule: %s" % source)
			if expected.has(i): freed.append(source)
			var cell: Vector2i = source - field.coordinates.origin
			check(field._cell_allowed(cell) and field.walkable(field.coordinates.to_world(Vector2(source))), "freed cell is walkable: %s" % source)
			check(verdict != null and verdict.decode(i), "A* verdict chunk sees the freed cell: %s" % source)
			check(field.source_cell_info(source).raw_pair == [raw.sections.attributes.decode_u16(i*4), raw.sections.attributes.decode_u16(i*4+2)], "raw_pair stays original: %s" % source)
		check(expected.size() == int(row.get("small_obstacle_cells", 0)), "row records its freed cells: " + member)
	var navigator = field._new_path_navigator()
	var mismatched: int = 0
	var islands: int = 0
	for source: Vector2i in freed:
		var cell: Vector2i = source - field.coordinates.origin
		for h: int in 8:
			if navigator.can_step(cell, h) != field.can_step(cell, h): mismatched += 1
		# Oracle on the original bytes, across chunk borders.
		var component: Array[Vector2i] = [source]
		var head: int = 0
		var large: bool = false
		while head < component.size() and not large:
			var at: Vector2i = component[head]; head += 1
			for d: Vector2i in N8:
				var next: Vector2i = at + d
				var state: int = _raw_state(field, next, cache)
				if state == 2: large = true
				elif state == 1 and not component.has(next): component.append(next)
			if component.size() > 3: large = true
		check(not large and component.size() == 3, "freed cell is not part of a large structure or the edge: %s" % source)
		if large: continue
		var h4: int = 0
		for c: Vector2i in component: h4 += _halves(field, c)
		check(h4 == 4, "four blocked half tiles: %s" % source)
		if source != component.min(): continue
		islands += 1
		var ring: Array[Vector2i] = []
		var near_blocked: bool = false
		for c: Vector2i in component:
			for dy: int in range(-2, 3):
				for dx: int in range(-2, 3):
					var p: Vector2i = c + Vector2i(dx, dy)
					if component.has(p): continue
					if _raw_state(field, p, cache) != 0: near_blocked = true
					if maxi(absi(dx), absi(dy)) == 1 and not ring.has(p): ring.append(p)
		check(not near_blocked, "no other blocked cell within two cells: %s" % source)
		# The open ring is one 4-connected region: no two areas join.
		var reached: Array[Vector2i] = [ring[0]]
		var k: int = 0
		while k < reached.size():
			var at: Vector2i = reached[k]; k += 1
			for d: Vector2i in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
				if ring.has(at + d) and not reached.has(at + d): reached.append(at + d)
		check(reached.size() == ring.size(), "open ring is already connected: %s" % source)
	check(mismatched == 0, "navigator agrees with can_step at freed cells (%d)" % mismatched)
	var entry: Dictionary = {"islands":islands, "freed_cells":freed.size(), "chunks":field.source_origins.size(), "ms":Time.get_ticks_msec()-started}
	if land in GLOBAL_COMPONENT_LANDS: entry.merge(_components(field, cache))
	entry.merge(_revert(field, freed))
	entry.merge(_ray(field, cache))
	report[str(land)] = entry
	print("SMALL_OBSTACLE_PASS_LAND ", land, " ", JSON.stringify(entry))

## Open components under the client step rule (straight: target open;
## diagonal: target and one side open), original grid versus pass grid.
func _components(field, cache: Dictionary) -> Dictionary:
	var w: int = field.width
	var h: int = field.height
	var old_open := PackedByteArray(); old_open.resize(w*h)
	var new_open := PackedByteArray(); new_open.resize(w*h)
	for member: String in field.source_origins:
		var origin: Vector2i = field.source_origins[member]
		for i: int in 4096:
			var source: Vector2i = origin + Vector2i(i & 63, i >> 6)
			var cell: Vector2i = source - field.coordinates.origin
			if cell.x < 0 or cell.y < 0 or cell.x >= w or cell.y >= h: continue
			old_open[cell.y*w+cell.x] = 1 if _raw_state(field, source, cache) == 0 else 0
			new_open[cell.y*w+cell.x] = 1 if field._cell_allowed(cell) else 0
	var old_label: PackedInt32Array = _label(old_open, w, h)
	var new_label: PackedInt32Array = _label(new_open, w, h)
	var old_count: int = 0
	var new_count: int = 0
	for v: int in old_label: old_count = maxi(old_count, v)
	for v: int in new_label: new_count = maxi(new_count, v)
	var owner := PackedInt32Array(); owner.resize(new_count + 1)
	var merged: int = 0
	for i: int in w*h:
		if old_open[i] == 0: continue
		var n: int = new_label[i]
		if owner[n] == 0: owner[n] = old_label[i]
		elif owner[n] != old_label[i]: merged += 1
	check(merged == 0, "no two original open components merge (%d)" % merged)
	check(new_count == old_count, "open component count is unchanged (%d -> %d)" % [old_count, new_count])
	return {"open_components_before":old_count, "open_components_after":new_count, "merged":merged}

func _label(open: PackedByteArray, w: int, h: int) -> PackedInt32Array:
	var label := PackedInt32Array(); label.resize(w*h)
	var next: int = 0
	var stack := PackedInt32Array()
	for start: int in w*h:
		if open[start] == 0 or label[start] != 0: continue
		next += 1
		label[start] = next
		stack.clear(); stack.append(start)
		while not stack.is_empty():
			var at: int = stack[stack.size()-1]
			stack.remove_at(stack.size()-1)
			var x: int = at % w
			var y: int = at / w
			for d: Vector2i in N8:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h: continue
				var j: int = ny*w + nx
				if open[j] == 0 or label[j] != 0: continue
				if d.x != 0 and d.y != 0 and open[y*w+nx] == 0 and open[ny*w+x] == 0: continue
				label[j] = next
				stack.append(j)
	return label

func _revert(field, freed: Array[Vector2i]) -> Dictionary:
	if freed.is_empty(): return {"revert_checked":false}
	var source: Vector2i = freed[freed.size()/2]
	var point: Vector2 = field.coordinates.to_world(Vector2(source))
	check(field.walkable(point), "freed cell is open with the pass")
	FIELD.small_obstacle_pass = false
	field.reset_navigation_cache()
	var blocked: bool = not field.walkable(point)
	var snap: Dictionary = field.nearest_clear_point(point, 24)
	check(blocked, "switch off restores the original block: %s" % source)
	check(snap.get("ok", false) and int(snap.get("ring", 99)) == 1 and field.walkable(snap.position), "a saved position on a freed cell snaps to an open neighbour: %s" % source)
	FIELD.small_obstacle_pass = true
	field.reset_navigation_cache()
	check(field.walkable(point), "switch on frees it again")
	return {"revert_checked":true, "revert_cell":[source.x, source.y], "revert_snap_ring":int(snap.get("ring", -1))}

## A 0x40 half tile between two open cells on a row: walking stops, a ray passes.
func _ray(field, cache: Dictionary) -> Dictionary:
	for member: String in field.source_origins:
		var origin: Vector2i = field.source_origins[member]
		var row: Dictionary = field._source_chunk(origin)
		if row.is_empty(): continue
		var a: PackedByteArray = row.get("walk_attributes", row.sections.attributes)
		for i: int in 4096:
			var x: int = i & 63
			if x < 1 or x > 62: continue
			var first: int = a.decode_u16(i*4)
			var second: int = a.decode_u16(i*4+2)
			if ((first | second) & 1) == 0: continue
			if not (((first & 1) == 0 or (first & 0x40) != 0) and ((second & 1) == 0 or (second & 0x40) != 0)): continue
			var source: Vector2i = origin + Vector2i(x, i >> 6)
			var cell: Vector2i = source - field.coordinates.origin
			if not field._cell_allowed(cell + Vector2i.LEFT) or not field._cell_allowed(cell + Vector2i.RIGHT): continue
			var from: Vector2 = field.coordinates.to_world(Vector2(source + Vector2i.LEFT))
			var to: Vector2 = field.coordinates.to_world(Vector2(source + Vector2i.RIGHT))
			check(not field.line_clear(from, to), "walking line stops at a 0x40 cell: %s" % source)
			check(field.ray_clear(from, to), "a ray passes a 0x40 cell: %s" % source)
			check(not field.walkable(field.coordinates.to_world(Vector2(source))), "a 0x40 cell is still not walkable: %s" % source)
			return {"ray_cell":[source.x, source.y], "ray_words":[first, second]}
	return {"ray_cell":[]}
