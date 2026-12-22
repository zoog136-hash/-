extends SceneTree
## TWILIGHT_ISOLATED_OBSTACLE_PASS_V2 on the installed 523 pack (user decisions
## 2026-12-20 and 2026-12-21). Run with --source523-pack=<pack>. Per Land:
## - every freed cell belongs to an isolated blocked component (8-connected,
##   touching no missing chunk or edge) of at most 16 cells and 16 blocked half
##   tiles, found independently across chunk borders on the original bytes: no
##   cell of a large structure (wall, building, cliff, water) is freed;
## - the open ring of every freed component is already one 4-connected region,
##   and a global count of open components (client step rule) neither falls nor
##   merges two original components: no sealed area becomes reachable;
## - a chunk whose components cross a border gets the same grid whatever was
##   loaded before it;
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
var _catalog: RefCounted
var _pin: String = ""

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok and failures.size() < 40: failures.append(what)
	if not ok: print("SMALL_OBSTACLE_PASS_FAIL ", what)

func argument(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

func _initialize() -> void:
	# V2 is the grid behind the revert switch; s32_edge_walk_test.gd has the
	# rule in use.
	FIELD.edge_rule = false
	var pack: String = argument("--source523-pack=")
	if pack.is_empty():
		# CI has no private pack: reported as skipped.
		print("SMALL_OBSTACLE_PASS_RESULT ", JSON.stringify({"result":"SKIPPED","skipped":true,"skip_reason":"needs --source523-pack","checks":0,"failures":[]}))
		quit(0)
		return
	if pack.is_empty(): _finish(); return
	var root: String = pack.path_join("maps")
	var pin: String = FileAccess.get_sha256(root.path_join(PACK.MANIFEST_NAME))
	var catalog = PACK.new()
	_catalog = catalog
	_pin = pin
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
		compact.append("%s:%d/%d c%s>%s m%s r%d/%.1fms n%d" % [land, e.islands, e.freed_cells, e.get("open_components_before","-"), e.get("open_components_after","-"), e.get("merged","-"), e.rule_ms_total, e.rule_ms_max, e.neighbour_reads])
	print("SMALL_OBSTACLE_PASS_LANDS_OK ", " ".join(compact))
	print("SMALL_OBSTACLE_PASS_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"lands":report,"rule":FIELD.SMALL_OBSTACLE_RULE}))
	quit(0 if failures.is_empty() else 1)

var attrs := PackedByteArray()
var floor_refs := PackedByteArray()
func _put(x: int, y: int, first: int, second: int) -> void:
	attrs.encode_u16((y*64+x)*4, first); attrs.encode_u16((y*64+x)*4+2, second)

func _clear_chunk() -> void:
	attrs.fill(0)
	floor_refs.fill(0)

func _cells() -> PackedInt32Array: return FIELD.small_obstacle_cells(attrs, floor_refs)

## The detector on synthetic chunks.
func _unit_shape() -> void:
	attrs.resize(16384)
	floor_refs.resize(32768)
	var put := Callable(self, "_put")
	put.call(10,10,0,1); put.call(11,10,1,1); put.call(11,11,1,0)
	check(_cells() == PackedInt32Array([650,651,715]), "lone single-tile island is found")
	put.call(13,10,1,0)
	check(_cells().size() == 4, "a blocked cell two cells away is its own isolated component")
	put.call(12,10,1,1)
	check(_cells().size() == 5, "touching cells join one component (2 tiles)")
	_clear_chunk()
	for y: int in range(20,24):
		for x: int in range(20,24): put.call(x,y,1,1)
	check(_cells().size() == 0, "32 half tiles (8 tiles) stay blocked")
	_clear_chunk()
	for y: int in range(20,24):
		for x: int in range(20,22): put.call(x,y,1,1)
	check(_cells().size() == 8, "16 half tiles (4 tiles) are freed")
	_clear_chunk()
	for x: int in range(30,33): put.call(x,30,1,1); put.call(x,32,1,1)
	put.call(30,31,1,1); put.call(32,31,1,1)
	check(_cells().is_empty(), "a ring around an open cell stays blocked")
	_clear_chunk()
	put.call(40,40,1,1); floor_refs.encode_u32((40*64+41)*8, 4294967295)
	check(_cells().is_empty(), "missing floor joins and keeps the component")
	_clear_chunk()
	put.call(40,40,1,65535)
	check(_cells().is_empty(), "unknown attribute words stay blocked")
	_clear_chunk()
	put.call(0,5,1,1)
	check(_cells().is_empty(), "a component on the chunk edge with no neighbour stays blocked")
	var open_chunk := {"attributes": PackedByteArray(), "floor": PackedByteArray()}
	open_chunk.attributes.resize(16384); open_chunk.floor.resize(32768)
	check(FIELD.small_obstacle_cells(attrs, floor_refs, func(_o: Vector2i) -> Dictionary: return open_chunk).size() == 1, "an open neighbour chunk frees it")
	var wall_chunk := {"attributes": PackedByteArray(), "floor": PackedByteArray()}
	wall_chunk.attributes.resize(16384); wall_chunk.floor.resize(32768)
	for y: int in 64: wall_chunk.attributes.encode_u32((y*64+63)*4, 0x00010001)
	check(FIELD.small_obstacle_cells(attrs, floor_refs, func(_o: Vector2i) -> Dictionary: return wall_chunk).is_empty(), "a wall across the border keeps it")
	_clear_chunk()
	for x: int in range(5,60): put.call(x,62,1,1); put.call(x,63,1,1)
	var asked: Array = []
	FIELD.small_obstacle_cells(attrs, floor_refs, func(o: Vector2i) -> Dictionary: asked.append(o); return open_chunk)
	check(asked.is_empty(), "a wall along the border never reads a neighbour")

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
	var rule_usec: int = 0
	var rule_max: int = 0
	var neighbour_reads: int = 0
	for member: String in field.source_origins:
		var origin: Vector2i = field.source_origins[member]
		var row: Dictionary = field._source_chunk(origin)
		if row.is_empty(): continue
		var raw: Dictionary = field._raw.read_member(member)
		check(raw.sections.attributes == row.sections.attributes, "diagnostic bytes stay original: " + member)
		var nav: PackedByteArray = row.get("walk_attributes", row.sections.attributes)
		var reads_before: int = field._raw_reads
		var t0: int = Time.get_ticks_usec()
		var expected: PackedInt32Array = field.small_obstacle_local_cells(origin, raw.sections.attributes, raw.sections.floor)
		var spent: int = Time.get_ticks_usec() - t0
		rule_usec += spent; rule_max = maxi(rule_max, spent)
		neighbour_reads += field._raw_reads - reads_before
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
	var freed_set: Dictionary = {}
	for c: Vector2i in freed: freed_set[c] = true
	var navigator = field._new_path_navigator()
	var mismatched: int = 0
	var islands: int = 0
	var tiles: Dictionary = {}
	var done: Dictionary = {}
	var border_chunks: Dictionary = {}
	for source: Vector2i in freed:
		var cell: Vector2i = source - field.coordinates.origin
		for h: int in 8:
			if navigator.can_step(cell, h) != field.can_step(cell, h): mismatched += 1
		if done.has(source): continue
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
			if component.size() > 16: large = true
		check(not large, "freed cell is not part of a large structure or the edge: %s" % source)
		if large: continue
		var halves: int = 0
		var chunks: Dictionary = {}
		for c: Vector2i in component:
			halves += _halves(field, c)
			done[c] = true
			chunks[field._source_origin(c)] = true
			check(freed_set.has(c), "the whole component is freed: %s" % c)
		check(halves <= 16, "at most 16 blocked half tiles: %s" % source)
		if chunks.size() > 1 or component.any(func(c: Vector2i) -> bool: return (c.x & 63) in [0,63] or (c.y & 63) in [0,63]):
			for o: Vector2i in chunks: border_chunks[o] = true
		islands += 1
		var t: String = str((halves + 3) / 4)
		tiles[t] = int(tiles.get(t, 0)) + 1
		var ring: Array[Vector2i] = []
		for c: Vector2i in component:
			for d: Vector2i in N8:
				var p: Vector2i = c + d
				if component.has(p) or ring.has(p): continue
				check(_raw_state(field, p, cache) == 0, "every neighbour of a freed component is open: %s" % p)
				ring.append(p)
		# The open ring is one 4-connected region: no two areas join.
		var reached: Array[Vector2i] = [ring[0]]
		var k: int = 0
		while k < reached.size():
			var at: Vector2i = reached[k]; k += 1
			for d: Vector2i in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
				if ring.has(at + d) and not reached.has(at + d): reached.append(at + d)
		check(reached.size() == ring.size(), "open ring is already connected: %s" % source)
	# Load order: a fresh field reads a border chunk's neighbours first.
	var order_checked: int = 0
	for origin: Vector2i in border_chunks:
		if order_checked >= 6: break
		var first: Dictionary = field._source_chunk(origin)
		var other = FIELD.new()
		if not other.configure_verified_catalog(_catalog, _pin, land): break
		for dy: int in [-1,0,1]:
			for dx: int in [-1,0,1]:
				if dx != 0 or dy != 0: other._source_chunk(origin + Vector2i(dx,dy)*64)
		var second: Dictionary = other._source_chunk(origin)
		check(first.get("walk_attributes", first.sections.attributes) == second.get("walk_attributes", second.sections.attributes), "border chunk grid is independent of load order: %s" % origin)
		other.close()
		order_checked += 1
	check(mismatched == 0, "navigator agrees with can_step at freed cells (%d)" % mismatched)
	var entry: Dictionary = {"islands":islands, "freed_cells":freed.size(), "by_tiles":tiles, "chunks":field.source_origins.size(), "border_chunks":border_chunks.size(), "order_checked":order_checked, "rule_ms_total":rule_usec/1000, "rule_ms_max":rule_max/1000.0, "neighbour_reads":neighbour_reads, "ms":Time.get_ticks_msec()-started}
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
	check(snap.get("ok", false) and int(snap.get("ring", 99)) <= 3 and field.walkable(snap.position), "a saved position on a freed cell snaps to a nearby open cell: %s" % source)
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
