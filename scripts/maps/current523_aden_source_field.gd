extends "res://scripts/maps/source_field.gd"
class_name Current523AdenSourceField
## Original M S32 bytes supply the cells; this is an OWN movement interpretation.
## Filename placement, projection and the allowlist are unverified for native M.
## Inherited DDA/A* algorithms call this field's rules, never A3 attribute rules.
const RAW = preload("res://scripts/maps/current523_aden_pack.gd")
const REVIEW = preload("res://scripts/maps/current523_aden_review.gd")
const INFERRED = preload("res://scripts/maps/current523_aden_inferred_placement.gd")
const RAW_CACHE_LIMIT: int = 48
const OWN_PROFILE: String = "CURRENT523_S32_OWN_ALLOWLIST_V1"
## Client rule (LineageM 1.10.22.0 static analysis, movement edge test RVA
## 0x01CC95C0): an S32 attribute word rejects movement when bit0 is set; a
## diagonal step is rejected only when both orthogonal sides reject
## ((r0||r1)&&(r2||r3)). The words are cell edges (s32_edge_walk.gd); with
## `edge_rule` off they are applied per TWILIGHT cell (one S32 word pair).
const CLIENT_PROFILE: String = "CURRENT523_S32_CLIENT_ATTR_BIT0_V1"
const CLIENT_RULE: String = "client523_attr_bit0"
const OWN_RULE: String = "own_allowlist"
const EDGE = preload("res://scripts/maps/s32_edge_walk.gd")
const SMALL_PROPS = preload("res://scripts/maps/aden_small_props523.gd")
const TOWER_WALLS = preload("res://scripts/maps/tower_walls523.gd")
## Off restores the per-cell grid and its V2 obstacle pass for fields read
## afterwards (revert switch; reset_navigation_cache() for an open field).
static var edge_rule: bool = true
const OWN_LAYOUT_REVISION: int = 5230001
const DEFAULT_ALLOWED_RAW_WORDS: Array[int] = [0, 4, 8, 12, 32]
var loaded: bool = false
var problem: String = ""
var source_bounds := Rect2i()
var source_origins: Dictionary = {}
var unplaced_members: Array[String] = []
var inferred_placements: Dictionary = {}
var policy: Dictionary = {}
var _raw = RAW.new()
var _source_chunks: Dictionary = {}
var _raw_cache: Dictionary = {}
var _raw_recent: Array[String] = []
var _raw_failures: Dictionary = {}
var _last_raw_origin: Vector2i
var _last_raw_chunk: Dictionary = {}
var _route_verdict_chunks: Dictionary[String, RouteVerdictChunk] = {}
var _allowed_words: Dictionary = {}
var _use_allowlist: bool = true
var _raw_reads: int = 0

func uses_original_gameplay_rules() -> bool: return false

func configure_current523(raw_root: String, interpretation: Dictionary = {}) -> bool:
	close()
	problem = ""
	if not _configure_policy(interpretation): return false
	if not _raw.load_pack(raw_root): return _fail(_raw.problem)
	var minimum := Vector2i(2147483647, 2147483647)
	var maximum := Vector2i(-2147483647, -2147483647)
	for member: String in _raw.source_members():
		var candidate: Variant = REVIEW.candidate_origin(member)
		if candidate==null: candidate=_inferred_origin(member,_raw.source_metadata(member))
		if candidate == null:
			unplaced_members.append(member)
			continue
		var origin: Vector2i = candidate
		if _source_chunks.has(origin): return _fail("Duplicate candidate source origin")
		source_origins[member] = origin
		_source_chunks[origin] = member
		minimum = minimum.min(origin)
		maximum = maximum.max(origin + Vector2i(64, 64))
	if source_origins.size() != 676+inferred_placements.size() or unplaced_members.size() != 1-inferred_placements.size():
		return _fail("Expected unchanged Aden chunks and explicit optional inferred member")
	source_bounds = Rect2i(minimum, maximum - minimum)
	if not coordinates.configure([minimum.x, minimum.y], [source_bounds.size.x, source_bounds.size.y], policy.coordinate_mapping):
		return _fail("Invalid own source coordinate mapping")
	width = source_bounds.size.x
	height = source_bounds.size.y
	bounds = coordinates.canvas_bounds()
	# Compatibility state only; no legacy grids, doors, actors or geography load.
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, 1, 1)
	astar.update()
	definition = {"map_id":str(policy.get("map_id", "current523_aden")), "source_map_id":4, "source_land_id":4, "source_sha256":RAW.INVENTORY_SHA256, "origin":[minimum.x,minimum.y], "dimensions":[width,height], "layout_revision":OWN_LAYOUT_REVISION, "navigation":{"profile":str(policy.get("profile",OWN_PROFILE))}, "native_m_rules_verified":false}
	data = {"map_id":str(policy.get("map_id", "current523_aden")), "source_land_id":4, "map_name":"아덴 523 · 원본 S32 / 자체 통행", "short_name":"M 원본 · 자체 통행 해석",
		"layout_revision":OWN_LAYOUT_REVISION, "navigation_profile":str(policy.get("profile",OWN_PROFILE)), "spawn_position":[], "bounds":[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y],
		"collision":[], "regions":[], "water":[], "roads":[], "surfaces":[], "npc_spawn":[], "monster_spawn":[], "portal":[],
		"navigation":{"profile":str(policy.get("profile",OWN_PROFILE))}, "camera":{"zoom":1.0,"offset":[0,-32],"follow_speed":8.0},
		"streaming":{"monster_sleep_distance":1600}, "native_m_rules_verified":false}
	loaded = true
	if interpretation.has("spawn_source"):
		var spawn: Variant = interpretation.spawn_source
		if not _integer_pair(spawn): return _fail("Invalid own source spawn")
		var point: Vector2 = coordinates.to_world(Vector2(float(spawn[0]),float(spawn[1])))
		if not walkable(point): return _fail("Requested source spawn is denied by own S32 policy")
		data.spawn_position = [point.x,point.y]
	set_meta("current523_source_field",true)
	return true

func _configure_policy(value: Dictionary) -> bool:
	_allowed_words.clear()
	policy = value.duplicate(true)
	# Resource first: without an explicit own allowlist or mask the client rule applies.
	var explicit_own: bool = value.has("allowed_raw_words") or value.has("allowed_mask") or value.has("must_mask") or value.has("forbidden_mask")
	var rule: Variant = value.get("attribute_rule", OWN_RULE if explicit_own else CLIENT_RULE)
	if not rule in [CLIENT_RULE, OWN_RULE]: return _fail("Unknown S32 attribute rule")
	policy["attribute_rule"] = rule
	policy["profile"] = CLIENT_PROFILE if rule == CLIENT_RULE else OWN_PROFILE
	policy["native_m_rules_verified"] = false
	var inference: Variant=value.get(INFERRED.OPTION,true)
	if not inference is bool: return _fail("Invalid inferred Aden placement choice")
	policy[INFERRED.OPTION]=inference
	# Exact zero is explicitly mapped here; absent/corrupt cells never reach it.
	# These are local choices, not a claim that PC viewer flags are M rules.
	var words: Variant = value.get("allowed_raw_words", DEFAULT_ALLOWED_RAW_WORDS.duplicate())
	_use_allowlist = words != null
	if _use_allowlist:
		if not words is Array: return _fail("allowed_raw_words must be an array or null for mask-only policy")
		for word: Variant in words:
			if not RAW._uint(word,65534): return _fail("Invalid allowed raw u16 word")
			_allowed_words[int(word)] = true
	policy["allowed_raw_words"] = words
	for key: String in ["allowed_mask", "must_mask", "forbidden_mask"]:
		var mask: Variant = value.get(key, 65535 if key == "allowed_mask" else 0)
		if not RAW._uint(mask,65535): return _fail("Invalid own u16 mask: " + key)
		policy[key] = int(mask)
	if (int(policy.must_mask) & int(policy.forbidden_mask)) != 0 or (int(policy.must_mask) & ~int(policy.allowed_mask)) != 0:
		return _fail("Contradictory own attribute masks")
	var mapping: Variant = value.get("coordinate_mapping", {})
	if not mapping is Dictionary: return _fail("Invalid own coordinate mapping")
	policy["coordinate_mapping"] = mapping.duplicate(true)
	policy.coordinate_mapping["basis_x"] = mapping.get("basis_x", [24,-12])
	policy.coordinate_mapping["basis_y"] = mapping.get("basis_y", [24,12])
	policy.coordinate_mapping["translation"] = mapping.get("translation", [0,768])
	var limit: Variant = value.get("path_search_limit",8192)
	if not RAW._uint(limit,65536) or int(limit)<1: return _fail("Invalid own path search limit")
	policy["path_search_limit"] = int(limit)
	return true

func _inferred_origin(member: String, metadata: Dictionary) -> Variant:
	var origin: Variant=INFERRED.candidate(member,metadata,bool(policy.get(INFERRED.OPTION,true)))
	if origin!=null: inferred_placements[member]=INFERRED.record()
	return origin

func _integer_pair(value: Variant) -> bool:
	if not value is Array or value.size() != 2: return false
	for component: Variant in value:
		if not (component is int or component is float) or not is_finite(float(component)) or floorf(float(component)) != float(component) or absf(float(component))>2147480000: return false
	return true

func _fail(message: String) -> bool:
	problem = message
	loaded = false
	return false

func registered_source_members() -> Array: return _raw.source_members() if loaded else []
func unplaced_source_members() -> Array[String]: return unplaced_members.duplicate() if loaded else []
func source_chunk_origins() -> Dictionary: return source_origins.duplicate() if loaded else {}
func source_metadata(member: String) -> Dictionary: return _raw.source_metadata(member) if loaded else {}

func _source_origin(source: Vector2i) -> Vector2i:
	return Vector2i(floori(float(source.x)/64.0)*64,floori(float(source.y)/64.0)*64)

func _source_chunk(origin: Vector2i) -> Dictionary:
	if not loaded: return {}
	# Collision and A* often consult many cells in a single chunk. The last
	# successful read is already newest in the LRU, so leave the queue alone.
	if origin == _last_raw_origin and not _last_raw_chunk.is_empty(): return _last_raw_chunk
	var member: String = _source_chunks.get(origin, "")
	if member.is_empty(): return {}
	if _raw_cache.has(member):
		_raw_recent.erase(member)
		_raw_recent.append(member)
		_last_raw_origin = origin
		_last_raw_chunk = _raw_cache[member]
		return _last_raw_chunk
	if _raw_failures.has(member): return {}
	var row: Dictionary = _take_renderer_collision(member)
	if row.is_empty():
		row = _raw.read_member(member)
		_raw_reads += 1
	if row.is_empty():
		_raw_failures[member] = _raw.problem
		problem = _raw.problem
		return {}
	row = _small_obstacle_navigation(row, origin)
	if origin == BONFIRE_ORIGIN: row = _bonfire_navigation(row,member)
	if not _closed_cells.is_empty(): row = _closed_navigation(row,origin)
	if _raw_recent.size() >= RAW_CACHE_LIMIT:
		var retired: String = _raw_recent.pop_front()
		_raw_cache.erase(retired)
		_route_verdict_chunks.erase(retired)
	_raw_cache[member] = row
	_raw_recent.append(member)
	_last_raw_origin = origin
	_last_raw_chunk = row
	return row

## Source cells a standing siege gate closes (scripts/siege523/castle_war.gd).
## Only the walk byte's OPEN bit is cleared on this field's own copy: nobody
## walks through, while rays (ranged hits on the gate) still pass over the floor.
var _closed_cells: Dictionary = {}
func set_closed_cells(cells: Array) -> void:
	var next: Dictionary = {}
	for cell: Vector2i in cells: next[cell] = true
	if next == _closed_cells: return
	_closed_cells = next
	reset_navigation_cache()

func _closed_navigation(row: Dictionary, origin: Vector2i) -> Dictionary:
	if not row.get("walk_bits") is PackedByteArray: return row
	var bits: PackedByteArray = PackedByteArray()
	for cell: Vector2i in _closed_cells:
		if _source_origin(cell) != origin: continue
		if bits.is_empty(): bits = (row.walk_bits as PackedByteArray).duplicate()
		bits[(cell.y-origin.y)*64+cell.x-origin.x] &= ~EDGE.OPEN
	if bits.is_empty(): return row
	var result: Dictionary = row.duplicate()
	result["walk_bits"] = bits
	return result

## TWILIGHT ground-prop exception. One installed Aden tail placement of
## sprite 764 (NpcClass 108, orcish bonfire). Its four blocked half tiles
## form a separate island. Never infer passability from size or sprite ID.
## Both readers already verify the entire source member including its tail.
## Keep the original sections for the renderer, diagnostics and value_at.
const BONFIRE_ORIGIN := Vector2i(33856, 32000)
const BONFIRE_MEMBER := "Map/Aden/80117ff4.s32"
const BONFIRE_SHA := "c096e10eaf01cf623a122ece873214c4e1f35e1549c62758a92236ca7c56d92b"

func _bonfire_navigation(row: Dictionary, member: String) -> Dictionary:
	# The edge rule leaves its four edges out as any other small obstacle.
	if row.has("walk_bits"): return row
	if member != BONFIRE_MEMBER or row.get("source_sha256") != BONFIRE_SHA \
			or definition.get("source_land_id") != 4 or policy.get("attribute_rule") != CLIENT_RULE:
		return row
	var attrs: PackedByteArray = row.sections.attributes
	var floor_refs: PackedByteArray = row.sections.floor
	if attrs.size() != 16384 or floor_refs.size() != 32768: return row
	const CENTER := 38 * 64 + 22
	const PAIRS := {CENTER - 1: 0x00050004, CENTER: 0x00050005, CENTER + 64: 0x00040005}
	for cell: int in PAIRS:
		if attrs.decode_u32(cell * 4) != PAIRS[cell] or floor_refs.decode_u32(cell * 8) >> 8 != 813 \
				or floor_refs.decode_u32(cell * 8 + 4) >> 8 != 813:
			return row
	# Keep cells the small-obstacle rule already freed in this chunk.
	var nav: PackedByteArray = (row.get("walk_attributes", attrs) as PackedByteArray).duplicate()
	for cell: int in PAIRS:
		nav.encode_u32(cell * 4, attrs.decode_u32(cell * 4) & ~0x00010001)
	var result := row.duplicate()
	result["walk_attributes"] = nav
	return result

## TWILIGHT small-obstacle pass. NOT an original rule: the client rejects every
## bit0 half tile. User decisions 2026-12-20 ("맵에 작은 장애물들은 충돌 무시하자",
## then "추천대로") and 2026-12-21 (V2, "추천대로": A + B + C, 4-tile cap). A
## documented, user-approved terrain-shape rule; it never infers passability
## from a sprite ID, an S32 object footprint or a map name (the bonfire rule
## above stays as its own reviewed exception).
## V2: an isolated blocked component becomes passable. Component: blocked cells
## (bit0 in either half, or a missing floor) joined through all 8 neighbours,
## the same contact that seals a diagonal step. It qualifies when it
## - touches no missing chunk or map edge (walls, cliffs, water and buildings
##   are larger groups, or reach the edge);
## - has at most 16 blocked half tiles (4 tiles) over at most 16 cells;
## - has real floor and known attributes in every cell;
## - encloses no open cell (no pocket can become newly reachable).
## Every 8-neighbour of such a component is open by definition, and that ring
## is one 4-connected region, so freeing it only shortens routes.
## Components crossing a chunk border read the neighbour chunk's verified
## original bytes (a fresh read, or the original sections of a row already
## held: never its walk_attributes), so a chunk's grid is the same whatever
## was loaded before it.
## Fixed spots (NPC spawns, portals, siege points) are not consulted: their
## tables load independently of chunk reads. value_at, raw_pair and the
## renderer keep the original bytes.
const SMALL_OBSTACLE_RULE := "TWILIGHT_ISOLATED_OBSTACLE_PASS_V2"
const SMALL_OBSTACLE_MAX_HALVES := 16
const SMALL_OBSTACLE_MAX_CELLS := 16
## Off restores the original grid for fields read afterwards (revert switch).
static var small_obstacle_pass: bool = true

## Local cell indices (y*64+x) of this chunk that belong to a qualifying
## component. `neighbour` (optional) maps a chunk offset Vector2i(-1..1,-1..1)
## to that chunk's {"attributes","floor"} sections, or {} when it is missing.
static func small_obstacle_cells(attrs: PackedByteArray, floor_refs: PackedByteArray, neighbour: Callable = Callable()) -> PackedInt32Array:
	var scan := ObstacleScan.new()
	return scan.run(attrs, floor_refs, neighbour)

class ObstacleScan extends RefCounted:
	const N8: Array[Vector2i] = [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1),Vector2i(1,1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(-1,-1)]
	const N4: Array[Vector2i] = [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]
	var attrs: PackedByteArray
	var floors: PackedByteArray
	var neighbour: Callable
	var others: Dictionary = {}
	## 0 open, 1 blocked (bit0 in either half or a missing floor).
	var state := PackedByteArray()

	func run(a: PackedByteArray, f: PackedByteArray, n: Callable) -> PackedInt32Array:
		var out := PackedInt32Array()
		if a.size() != 16384 or f.size() != 32768: return out
		attrs = a; floors = f; neighbour = n
		state.resize(4096)
		for i: int in 4096:
			state[i] = 1 if (attrs.decode_u32(i*4) & 0x00010001) != 0 or floors.decode_u32(i*8) == 4294967295 or floors.decode_u32(i*8+4) == 4294967295 else 0
		# One scan-line labelling pass (8-connected) over this chunk; only
		# small groups get the detailed checks below.
		var label := PackedInt32Array(); label.resize(4096)
		var parent := PackedInt32Array(); parent.resize(4097)
		var count: int = 0
		for i: int in 4096:
			if state[i] == 0: continue
			var x: int = i & 63
			var y: int = i >> 6
			var l: int = 0
			if x > 0 and state[i-1] != 0: l = _find(parent, label[i-1])
			if y > 0:
				# Up-left, up, up-right: unrolled, no per-cell allocation.
				for k: int in 3:
					var dx: int = k - 1
					if (x == 0 and dx < 0) or (x == 63 and dx > 0): continue
					var j: int = i - 64 + dx
					if state[j] == 0: continue
					var r: int = _find(parent, label[j])
					if l == 0: l = r
					elif r != l:
						var low: int = mini(l, r)
						parent[maxi(l, r)] = low
						l = low
			if l == 0:
				count += 1
				parent[count] = count
				l = count
			label[i] = l
		var size := PackedInt32Array(); size.resize(count + 1)
		var halves := PackedInt32Array(); halves.resize(count + 1)
		var edge := PackedByteArray(); edge.resize(count + 1)
		var first := PackedInt32Array(); first.resize(count + 1); first.fill(-1)
		var chain := PackedInt32Array(); chain.resize(4096)
		for i: int in 4096:
			if label[i] == 0: continue
			var r: int = _find(parent, label[i])
			label[i] = r
			size[r] += 1
			var pair: int = attrs.decode_u32(i*4)
			halves[r] += (pair & 1) + ((pair >> 16) & 1)
			var x: int = i & 63
			var y: int = i >> 6
			if x == 0 or y == 0 or x == 63 or y == 63: edge[r] = 1
			chain[i] = first[r]
			first[r] = i
		for r: int in range(1, count + 1):
			if first[r] < 0 or size[r] > SMALL_OBSTACLE_MAX_CELLS or halves[r] > SMALL_OBSTACLE_MAX_HALVES: continue
			var members: Array[Vector2i] = []
			var seen: Dictionary = {}
			var i: int = first[r]
			while i >= 0:
				var c := Vector2i(i & 63, i >> 6)
				members.append(c); seen[c] = true
				i = chain[i]
			if edge[r] == 1 and not _extend_across(members, seen): continue
			if not _qualifies(members, seen): continue
			for c: Vector2i in members:
				if c.x >= 0 and c.y >= 0 and c.x < 64 and c.y < 64: out.append(c.y*64 + c.x)
		out.sort()
		return out

	static func _find(parent: PackedInt32Array, l: int) -> int:
		var root: int = l
		while parent[root] != root: root = parent[root]
		while parent[l] != root:
			var up: int = parent[l]
			parent[l] = root
			l = up
		return root

	## Follow a group that reaches the chunk edge into the neighbour chunks
	## (their verified original bytes). False when it touches a missing chunk
	## or grows past the cap.
	func _extend_across(members: Array[Vector2i], seen: Dictionary) -> bool:
		var head: int = 0
		while head < members.size():
			var at: Vector2i = members[head]; head += 1
			for d: Vector2i in N8:
				var next: Vector2i = at + d
				if seen.has(next): continue
				var s: int = _state(next)
				if s == 0: continue
				if s < 0: return false
				seen[next] = true
				members.append(next)
				if members.size() > SMALL_OBSTACLE_MAX_CELLS: return false
		return true

	## -1 missing chunk, 0 open, 1 blocked.
	func _state(c: Vector2i) -> int:
		if c.x >= 0 and c.y >= 0 and c.x < 64 and c.y < 64:
			return state[c.y*64+c.x]
		var w: Array = _words(c)
		if w.is_empty(): return -1
		return 1 if ((int(w[0]) | int(w[1])) & 1) != 0 or int(w[2]) == 4294967295 or int(w[3]) == 4294967295 else 0

	## [first word, second word, first floor, second floor], [] if missing.
	func _words(c: Vector2i) -> Array:
		var a: PackedByteArray = attrs
		var f: PackedByteArray = floors
		var local: Vector2i = c
		if c.x < 0 or c.y < 0 or c.x > 63 or c.y > 63:
			var offset := Vector2i(floori(c.x / 64.0), floori(c.y / 64.0))
			if not others.has(offset):
				var row: Variant = neighbour.call(offset) if neighbour.is_valid() else {}
				others[offset] = row if row is Dictionary else {}
			var other: Dictionary = others[offset]
			if other.is_empty() or not other.get("attributes") is PackedByteArray or not other.get("floor") is PackedByteArray \
					or (other.attributes as PackedByteArray).size() != 16384 or (other.floor as PackedByteArray).size() != 32768: return []
			a = other.attributes; f = other.floor
			local = c - offset * 64
		var i: int = local.y*64 + local.x
		return [a.decode_u16(i*4), a.decode_u16(i*4+2), f.decode_u32(i*8), f.decode_u32(i*8+4)]

	func _qualifies(members: Array[Vector2i], seen: Dictionary) -> bool:
		var halves: int = 0
		var low := Vector2i(2147483647, 2147483647)
		var high := Vector2i(-2147483647, -2147483647)
		for c: Vector2i in members:
			var w: Array = _words(c)
			if w.is_empty() or int(w[0]) == 65535 or int(w[1]) == 65535 or int(w[2]) == 4294967295 or int(w[3]) == 4294967295: return false
			halves += (int(w[0]) & 1) + (int(w[1]) & 1)
			low = low.min(c); high = high.max(c)
		if halves > SMALL_OBSTACLE_MAX_HALVES: return false
		# No enclosed open cell: flood the box one cell around the component
		# from its rim through open cells (4-connected, as walking moves).
		low -= Vector2i.ONE; high += Vector2i.ONE
		var reached: Dictionary = {}
		var stack: Array[Vector2i] = []
		for y: int in range(low.y, high.y + 1):
			for x: int in range(low.x, high.x + 1):
				var p := Vector2i(x, y)
				if (x == low.x or x == high.x or y == low.y or y == high.y) and not seen.has(p) and _state(p) == 0:
					reached[p] = true; stack.append(p)
		while not stack.is_empty():
			var at: Vector2i = stack.pop_back()
			for d: Vector2i in N4:
				var p: Vector2i = at + d
				if p.x < low.x or p.y < low.y or p.x > high.x or p.y > high.y or reached.has(p) or seen.has(p): continue
				if _state(p) != 0: continue
				reached[p] = true; stack.append(p)
		for y: int in range(low.y + 1, high.y):
			for x: int in range(low.x + 1, high.x):
				var p := Vector2i(x, y)
				if not seen.has(p) and not reached.has(p) and _state(p) == 0: return false
		return true

## This chunk's freed local cells, reading neighbour chunks' verified original
## bytes (never another chunk's walk grid).
func small_obstacle_local_cells(origin: Vector2i, attrs: PackedByteArray, floor_refs: PackedByteArray) -> PackedInt32Array:
	return small_obstacle_cells(attrs, floor_refs, _neighbour_reader(origin))

func _neighbour_reader(origin: Vector2i) -> Callable:
	return func(offset: Vector2i) -> Dictionary:
		var member: String = _source_chunks.get(origin + offset * 64, "")
		if member.is_empty(): return {}
		# A cached row's "sections" are the same verified original bytes as a
		# fresh read (walk changes live only in walk_attributes), so using them
		# never makes the result depend on load order.
		var cached: Dictionary = _raw_cache.get(member, {})
		if not cached.is_empty(): return cached.sections
		var other: Dictionary = _raw.read_member(member)
		_raw_reads += 1
		return other.get("sections", {}) if not other.is_empty() else {}

func small_obstacle_active() -> bool:
	return loaded and (edge_rule or small_obstacle_pass) and policy.get("attribute_rule") == CLIENT_RULE

## Names the grid the switches ask for (part of every cache and job key).
static func walk_rule() -> String:
	if not edge_rule: return SMALL_OBSTACLE_RULE
	return EDGE.RULE if small_obstacle_pass else EDGE.RULE + "_ALL_EDGES"

## The bytes a chunk's grid depends on, named for a worker job: its own and
## its 8 neighbours' members with their pinned SHA-256 (catalog metadata).
## "key" ties a worker result to exactly these inputs and this rule.
func small_obstacle_inputs(member: String) -> Dictionary:
	if not small_obstacle_active() or not source_origins.has(member): return {}
	var origin: Vector2i = source_origins[member]
	var neighbours: Dictionary = {}
	var rule: String = walk_rule()
	var parts: PackedStringArray = [rule, member, str(_raw.source_metadata(member).get("sha256", ""))]
	for dy: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			if dx == 0 and dy == 0: continue
			var other: String = _source_chunks.get(origin + Vector2i(dx, dy) * 64, "")
			var sha: String = str(_raw.source_metadata(other).get("sha256", "")) if not other.is_empty() else ""
			if not other.is_empty(): neighbours[Vector2i(dx, dy)] = {"member": other, "sha256": sha}
			parts.append("%d,%d:%s:%s" % [dx, dy, other, sha])
	return {"key": "|".join(parts), "neighbours": neighbours, "rule": rule, "props": small_props(member), "walls": tower_walls(member)}

## The listed props of a chunk (EDGE.build's `props`).
func small_props(member: String) -> PackedInt32Array:
	return SMALL_PROPS.corners(member, str(_raw.source_metadata(member).get("sha256", "")))

## The listed short walls of a chunk (EDGE.build's `walls`).
func tower_walls(member: String) -> PackedInt32Array:
	return TOWER_WALLS.corners(member, str(_raw.source_metadata(member).get("sha256", "")))

## Worker-thread form of small_obstacle_local_cells. Reads only immutable
## inputs: the verified sections of the chunk, the neighbour members and
## SHA-256 named by small_obstacle_inputs, and `sources`' worker-safe
## read_member_job (which never writes the reader). It touches no field,
## cache or scene state. Same ObstacleScan, so the same cells.
static func small_obstacle_job(sources: Object, sections: Dictionary, inputs: Dictionary) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var reads: Array[int] = [0]
	var neighbours: Dictionary = inputs.get("neighbours", {})
	var reader := func(offset: Vector2i) -> Dictionary:
		var named: Dictionary = neighbours.get(offset, {})
		if named.is_empty(): return {}
		reads[0] += 1
		var other: Dictionary = sources.call("read_member_job", str(named.member))
		if other.has("_problem") or other.get("source_sha256") != named.sha256: return {}
		return other.get("sections", {})
	var rule: String = str(inputs.get("rule", SMALL_OBSTACLE_RULE))
	if rule != SMALL_OBSTACLE_RULE:
		var built: Dictionary = EDGE.build(sections.get("attributes", PackedByteArray()), sections.get("floor", PackedByteArray()), reader, rule == EDGE.RULE, inputs.get("props", PackedInt32Array()), inputs.get("walls", PackedInt32Array()))
		return {"rule": rule, "key": str(inputs.get("key", "")), "cells": PackedInt32Array(), "bits": built.get("bits", PackedByteArray()),
			"worker_usec": Time.get_ticks_usec() - started, "neighbour_reads": reads[0]}
	var cells: PackedInt32Array = small_obstacle_cells(sections.get("attributes", PackedByteArray()), sections.get("floor", PackedByteArray()), reader)
	return {"rule": SMALL_OBSTACLE_RULE, "key": str(inputs.get("key", "")), "cells": cells,
		"worker_usec": Time.get_ticks_usec() - started, "neighbour_reads": reads[0]}

## Chunk origins within `radius` chunks of a source cell, nearest first, that
## this field can read. Used to prepare the arrival under the loading cover.
func navigation_chunk_origins_near(source_cell: Vector2i, radius: int = 1) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not loaded: return out
	var center: Vector2i = _source_origin(source_cell)
	for ring: int in range(radius + 1):
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring: continue
				var origin: Vector2i = center + Vector2i(dx, dy) * 64
				if _source_chunks.has(origin): out.append(origin)
	return out

## Reads (or takes from the renderer mailbox) one chunk's navigation row,
## exactly as the first navigation query would. True when it is held.
func prepare_navigation_chunk(origin: Vector2i) -> bool:
	return not _source_chunk(origin).is_empty()

## Main-thread cost counters (tests and diagnostics).
var small_obstacle_metrics: Dictionary = {"worker_results": 0, "main_computes": 0, "main_usec": 0, "main_max_usec": 0, "apply_usec": 0, "cache_hits": 0, "main_origins": []}

## Freed cells by small_obstacle_inputs key: the key names the rule, the chunk
## and its 8 neighbours with their pinned SHA-256, so an entry is valid for
## exactly those bytes in any field of this session. It lets a chunk that the
## 48-chunk navigation LRU dropped (or a revisit after travel) skip the rule.
## Written and read only on the main thread (worker jobs never touch it).
## Entries are small (cells + ~1 KB key); the oldest goes past the cap.
const SMALL_OBSTACLE_CACHE_LIMIT: int = 512
static var _small_obstacle_cache: Dictionary = {}
static var _small_obstacle_cache_order: Array[String] = []

## Holds the freed cells (V2) or the 4 KB walk bytes (edge rule) of a chunk.
static func _small_obstacle_cache_put(key: String, cells: Variant) -> void:
	if key.is_empty() or _small_obstacle_cache.has(key): return
	while _small_obstacle_cache_order.size() >= SMALL_OBSTACLE_CACHE_LIMIT:
		_small_obstacle_cache.erase(_small_obstacle_cache_order.pop_front())
	_small_obstacle_cache[key] = cells
	_small_obstacle_cache_order.append(key)

## {"entries","limit","bytes"}: bytes counts keys (UTF-8) and cells (4 each).
static func small_obstacle_cache_metrics() -> Dictionary:
	var bytes: int = 0
	for key: String in _small_obstacle_cache:
		var held: Variant = _small_obstacle_cache[key]
		bytes += key.to_utf8_buffer().size() + (held.size() if held is PackedByteArray else held.size() * 4)
	return {"entries": _small_obstacle_cache.size(), "limit": SMALL_OBSTACLE_CACHE_LIMIT, "bytes": bytes}

static func clear_small_obstacle_cache() -> void:
	_small_obstacle_cache.clear()
	_small_obstacle_cache_order.clear()

func _small_obstacle_navigation(row: Dictionary, origin: Vector2i) -> Dictionary:
	if edge_rule and policy.get("attribute_rule") == CLIENT_RULE: return _edge_navigation(row, origin)
	if not small_obstacle_pass or policy.get("attribute_rule") != CLIENT_RULE: return row
	var sections: Variant = row.get("sections")
	if not sections is Dictionary: return row
	var attrs: Variant = sections.get("attributes")
	var floor_refs: Variant = sections.get("floor")
	if not attrs is PackedByteArray or not floor_refs is PackedByteArray: return row
	var started: int = Time.get_ticks_usec()
	var cells: PackedInt32Array
	var done: Variant = row.get("small_obstacle_job")
	var member: String = _source_chunks.get(origin, "")
	var key: String = str(small_obstacle_inputs(member).get("key", "")) if not member.is_empty() else ""
	if done is Dictionary and done.get("rule") == SMALL_OBSTACLE_RULE and done.get("cells") is PackedInt32Array \
			and not key.is_empty() and done.get("key") == key:
		# The renderer's worker already ran the rule on exactly these bytes.
		cells = done.cells
		small_obstacle_metrics.worker_results += 1
		_small_obstacle_cache_put(key, cells)
	elif not key.is_empty() and _small_obstacle_cache.has(key):
		cells = _small_obstacle_cache[key]
		small_obstacle_metrics.cache_hits += 1
	else:
		cells = small_obstacle_local_cells(origin, attrs, floor_refs)
		var spent: int = Time.get_ticks_usec() - started
		small_obstacle_metrics.main_computes += 1
		small_obstacle_metrics.main_usec += spent
		small_obstacle_metrics.main_max_usec = maxi(int(small_obstacle_metrics.main_max_usec), spent)
		if (small_obstacle_metrics.main_origins as Array).size() < 64: small_obstacle_metrics.main_origins.append(origin)
		_small_obstacle_cache_put(key, cells)
		started = Time.get_ticks_usec()
	if row.has("small_obstacle_job"):
		row = row.duplicate()
		row.erase("small_obstacle_job")
	if cells.is_empty(): return row
	var nav: PackedByteArray = (attrs as PackedByteArray).duplicate()
	for cell: int in cells:
		nav.encode_u32(cell * 4, nav.decode_u32(cell * 4) & ~0x00010001)
	var result := row.duplicate()
	result["walk_attributes"] = nav
	result["small_obstacle_cells"] = cells.size()
	small_obstacle_metrics.apply_usec += Time.get_ticks_usec() - started
	return result

## Adds this chunk's walk bytes (s32_edge_walk.gd) to its row: from the
## renderer's worker, the session cache, or computed here from the same bytes.
func _edge_navigation(row: Dictionary, origin: Vector2i) -> Dictionary:
	var sections: Variant = row.get("sections")
	if not sections is Dictionary or not sections.get("attributes") is PackedByteArray or not sections.get("floor") is PackedByteArray: return row
	var started: int = Time.get_ticks_usec()
	var bits: Variant = null
	var done: Variant = row.get("small_obstacle_job")
	var member: String = _source_chunks.get(origin, "")
	var inputs: Dictionary = small_obstacle_inputs(member) if not member.is_empty() else {}
	var key: String = str(inputs.get("key", ""))
	if done is Dictionary and done.get("bits") is PackedByteArray and done.bits.size() == 4096 and not key.is_empty() and done.get("key") == key:
		bits = done.bits
		small_obstacle_metrics.worker_results += 1
		_small_obstacle_cache_put(key, bits)
	elif not key.is_empty() and _small_obstacle_cache.has(key):
		bits = _small_obstacle_cache[key]
		small_obstacle_metrics.cache_hits += 1
	else:
		bits = EDGE.build(sections.attributes, sections.floor, _neighbour_reader(origin), small_obstacle_pass, inputs.get("props", PackedInt32Array()), inputs.get("walls", PackedInt32Array())).get("bits")
		var spent: int = Time.get_ticks_usec() - started
		small_obstacle_metrics.main_computes += 1
		small_obstacle_metrics.main_usec += spent
		small_obstacle_metrics.main_max_usec = maxi(int(small_obstacle_metrics.main_max_usec), spent)
		if (small_obstacle_metrics.main_origins as Array).size() < 64: small_obstacle_metrics.main_origins.append(origin)
		if bits != null: _small_obstacle_cache_put(key, bits)
		started = Time.get_ticks_usec()
	var result: Dictionary = row.duplicate()
	result.erase("small_obstacle_job")
	if bits != null: result["walk_bits"] = bits
	small_obstacle_metrics.apply_usec += Time.get_ticks_usec() - started
	return result

## This cell's walk byte (EDGE.*), -1 where the edge rule does not apply.
func _cell_bits(cell: Vector2i) -> int:
	if not loaded or not in_bounds(cell): return -1
	var source: Vector2i = coordinates.origin+cell
	var origin: Vector2i = _source_origin(source)
	var bits: Variant = _source_chunk(origin).get("walk_bits")
	return bits[(source.y-origin.y)*64+source.x-origin.x] if bits != null else -1

## Drop every navigation verdict derived from cached chunks (used when the
## small-obstacle switch changes on an open field, e.g. by a test or revert).
func reset_navigation_cache() -> void:
	_hunt_field_epoch += 1
	_hunt_complete_component = {}
	_raw_cache.clear()
	_raw_recent.clear()
	_route_verdict_chunks.clear()
	_last_raw_chunk = {}
	_last_raw_origin = Vector2i(2147483647, 2147483647)

## Generic 523 may take fully verified floor/attribute bytes from a completed
## renderer job. Review/Aden and other sources keep their original read path.
func _take_renderer_collision(_member: String) -> Dictionary: return {}

func _allows_word(word: int) -> bool:
	if policy.get("attribute_rule") == CLIENT_RULE: return (word & 1) == 0
	if word == 65535 or (_use_allowlist and not _allowed_words.has(word)): return false
	return (word & ~int(policy.allowed_mask)) == 0 and (word & int(policy.must_mask)) == int(policy.must_mask) and (word & int(policy.forbidden_mask)) == 0

func _pair_status(attributes: PackedByteArray, floor_refs: PackedByteArray, index: int) -> String:
	if floor_refs.decode_u32(index*4) == 4294967295 or floor_refs.decode_u32((index+1)*4) == 4294967295: return "floor_sentinel"
	var first: int = attributes.decode_u16(index*2)
	var second: int = attributes.decode_u16((index+1)*2)
	if first == 65535 or second == 65535: return "unknown_attribute"
	return "allowed" if _allows_word(first) and _allows_word(second) else "policy_blocked"

func source_cell_info(source: Vector2i) -> Dictionary:
	var result: Dictionary = {"source_cell":source, "member":"", "source_sha256":"", "local_cell":Vector2i(-1,-1), "raw_pair":[], "floor_pair":[], "status":"not_configured", "walkable":false, "own_profile":str(policy.get("profile",OWN_PROFILE)), "native_m_rules_verified":false}
	if not loaded: return result
	if not source_bounds.has_point(source): result.status = "outside_source_bounds"; return result
	var origin: Vector2i = _source_origin(source)
	if not _source_chunks.has(origin): result.status = "unregistered_chunk"; return result
	result.member = _source_chunks[origin]
	if inferred_placements.has(result.member): result["inferred_placement"]=inferred_placements[result.member].duplicate(true)
	result.local_cell = source-origin
	var row: Dictionary = _source_chunk(origin)
	if row.is_empty(): result.status = "source_integrity_failure"; return result
	var index: int = (source.y-origin.y)*128+(source.x-origin.x)*2
	var attributes: PackedByteArray = row.sections.attributes
	var floor_refs: PackedByteArray = row.sections.floor
	result.source_sha256 = row.get("source_sha256", "")
	result.raw_pair = [attributes.decode_u16(index*2),attributes.decode_u16((index+1)*2)]
	result.floor_pair = [floor_refs.decode_u32(index*4),floor_refs.decode_u32((index+1)*4)]
	result.status = _pair_status(attributes,floor_refs,index)
	if row.has("walk_attributes"):
		result.status = _pair_status(row.walk_attributes,floor_refs,index)
	if row.has("walk_bits"):
		var bits: int = row.walk_bits[index >> 1]
		result.status = "allowed" if bits & EDGE.OPEN else ("policy_blocked" if bits & EDGE.FLOOR else "floor_sentinel")
	result.walkable = result.status == "allowed"
	return result

func _cell_allowed(cell: Vector2i) -> bool:
	if not loaded or not in_bounds(cell): return false
	var source: Vector2i = coordinates.origin+cell
	var origin: Vector2i = _source_origin(source)
	var row: Dictionary = _source_chunk(origin)
	if row.is_empty(): return false
	var bits: Variant = row.get("walk_bits")
	if bits != null: return (bits[(source.y-origin.y)*64+source.x-origin.x] & EDGE.OPEN) != 0
	var index: int = (source.y-origin.y)*128+(source.x-origin.x)*2
	var attrs: PackedByteArray = row.get("walk_attributes",row.sections.attributes)
	var floor_refs: PackedByteArray = row.sections.floor
	if policy.get("attribute_rule") != CLIENT_RULE:
		return _pair_status(attrs,floor_refs,index) == "allowed"
	# Same guards as the diagnostic path. Both attribute words must have
	# bit 0 clear; 0xffff already fails that test.
	if (attrs.decode_u16(index*2) | attrs.decode_u16(index*2+2)) & 1: return false
	return floor_refs.decode_u32(index*4) != 4294967295 and floor_refs.decode_u32(index*4+4) != 4294967295

func value_at(cell: Vector2i, mask: bool = false) -> int:
	if mask: return 1 if _cell_allowed(cell) else 0
	if not loaded or not in_bounds(cell): return 0
	var source: Vector2i = coordinates.origin+cell
	var origin: Vector2i = _source_origin(source)
	var row: Dictionary = _source_chunk(origin)
	if row.is_empty(): return 0
	return row.sections.attributes.decode_u16(((source.y-origin.y)*128+(source.x-origin.x)*2)*2)

func walkable(point: Vector2) -> bool:
	return loaded and point.is_finite() and _cell_allowed(world_to_cell(point))

## Nearest own-clear source cell centre around `point`, searched ring by ring
## (Chebyshev radius in source cells). Used to put an actor that ended on a
## blocked or unsupported cell (old save, knockback, landing error) back on
## the map instead of closing the 523 session. `accept` may veto a candidate
## (the renderer's painted-coverage check).
func nearest_clear_point(point: Vector2, radius_cells: int = 24, accept: Callable = Callable()) -> Dictionary:
	if not loaded or not point.is_finite(): return {"ok":false,"reason":"source_field_unavailable"}
	var center: Vector2i = world_to_cell(point)+coordinates.origin
	for ring: int in range(maxi(0,radius_cells)+1):
		for y: int in range(center.y-ring,center.y+ring+1):
			for x: int in range(center.x-ring,center.x+ring+1):
				if maxi(absi(x-center.x),absi(y-center.y))!=ring: continue
				var position: Vector2 = coordinates.to_world(Vector2(x,y))
				if not point_clear(position,4.0): continue
				if accept.is_valid() and not bool(accept.call(position)): continue
				return {"ok":true,"position":position,"source_cell":Vector2i(x,y),"ring":ring}
	return {"ok":false,"reason":"no_clear_cell_within_%d" % radius_cells}

func can_step(cell: Vector2i, heading: int) -> bool:
	if heading<0 or heading>=8: return false
	var offset: Vector2i = DIRECTIONS[heading]
	var bits: int = _cell_bits(cell)
	if bits >= 0:
		# Own edges first: they need no other cell.
		var mask_x: int = 0 if offset.x == 0 else (EDGE.UP_X if offset.x > 0 else EDGE.DOWN_X)
		var mask_y: int = 0 if offset.y == 0 else (EDGE.DOWN_Y if offset.y > 0 else EDGE.UP_Y)
		var by_x: bool = (bits & mask_x) == 0
		var by_y: bool = (bits & mask_y) == 0
		if not (bits & EDGE.OPEN) or not (by_x or by_y): return false
		var to: int = _cell_bits(cell+offset)
		if to < 0 or not (to & EDGE.OPEN): return false
		if offset.x == 0 or offset.y == 0: return by_x and by_y
		if by_x and (maxi(_cell_bits(cell+Vector2i(offset.x,0)), 0) & (EDGE.OPEN | mask_y)) == EDGE.OPEN: return true
		return by_y and (maxi(_cell_bits(cell+Vector2i(0,offset.y)), 0) & (EDGE.OPEN | mask_x)) == EDGE.OPEN
	if not _cell_allowed(cell): return false
	if not _cell_allowed(cell+offset): return false
	if offset.x != 0 and offset.y != 0:
		if policy.get("attribute_rule") == CLIENT_RULE:
			return _cell_allowed(cell+Vector2i(offset.x,0)) or _cell_allowed(cell+Vector2i(0,offset.y))
		return _cell_allowed(cell+Vector2i(offset.x,0)) and _cell_allowed(cell+Vector2i(0,offset.y))
	return true

## Only the immutable 523 terrain query opts in. Keep one verdict per visited
## cell for this A* call, not a reusable path or a cross-frame collision cache.
## Manual DDA, live collisions, endpoint checks and non-523 fields are unchanged.
func _new_path_navigator() -> OriginalSourceNavigation:
	var navigator := Source523Search.new()
	navigator.source = self
	navigator.diagonal_any = policy.get("attribute_rule") == CLIENT_RULE
	return navigator

func _route_verdict_chunk(origin: Vector2i) -> RouteVerdictChunk:
	var row: Dictionary = _source_chunk(origin)
	if row.is_empty(): return null
	var member: String = _source_chunks[origin]
	var existing: RouteVerdictChunk = _route_verdict_chunks.get(member)
	if existing != null: return existing
	var chunk := RouteVerdictChunk.new()
	chunk.attributes = row.get("walk_attributes",row.sections.attributes)
	chunk.floor_refs = row.sections.floor
	chunk.bits = row.get("walk_bits",PackedByteArray())
	chunk.verdicts.resize(4096)
	_route_verdict_chunks[member] = chunk
	return chunk

# Lazy, byte-sized tri-state: unknown, blocked, open. No eager tile scan,
# unpacking or new I/O. Projection belongs to the caller, not cached bytes.
class RouteVerdictChunk extends RefCounted:
	var attributes: PackedByteArray
	var floor_refs: PackedByteArray
	var bits: PackedByteArray
	var verdicts := PackedByteArray()
	var decoded: int = 0

	func decode(index: int) -> bool:
		var open: bool = (bits[index] & EDGE.OPEN) != 0 if not bits.is_empty() else ((attributes.decode_u16(index*4) | attributes.decode_u16(index*4+2)) & 1) == 0 \
			and floor_refs.decode_u32(index*8) != 4294967295 and floor_refs.decode_u32(index*8+4) != 4294967295
		verdicts[index] = 2 if open else 1
		decoded += 1
		return open

class Source523Search extends OriginalSourceNavigation:
	const MAX_VERDICTS: int = 32768
	var source: RefCounted
	var diagonal_any: bool = false
	var verdicts: Dictionary = {}

	func _allowed(cell: Vector2i) -> bool:
		var cached: int = int(verdicts.get(cell, -1))
		if cached >= 0: return cached != 0
		var allowed: bool = source._cell_allowed(cell)
		if verdicts.size() < MAX_VERDICTS: verdicts[cell] = int(allowed)
		return allowed

	func can_step(cell: Vector2i, heading: int) -> bool:
		# Same endpoint and diagonal rules as Current523AdenSourceField.can_step.
		if heading < 0 or heading >= 8 or not _allowed(cell): return false
		if source._cell_bits(cell) >= 0: return source.can_step(cell, heading)
		var offset: Vector2i = DIRECTIONS[heading]
		if not _allowed(cell + offset): return false
		if offset.x == 0 or offset.y == 0: return true
		var sideways: bool = _allowed(cell + Vector2i(offset.x, 0))
		if diagonal_any:
			return sideways or _allowed(cell + Vector2i(0, offset.y))
		return sideways and _allowed(cell + Vector2i(0, offset.y))

# Used only by the verified generic field with the native attribute rule.
# Keep A* heap/ties, endpoints and the same at-least-one diagonal side.
class Verified523Search extends OriginalSourceNavigation:
	var source: RefCounted
	var grid_size := Vector2i.ZERO
	var origin_offset := Vector2i.ZERO
	var last_cell_origin := Vector2i.ZERO
	var last_chunk: RouteVerdictChunk
	var last_from := Vector2i(-1,-1)
	var last_from_open: bool = false
	var last_from_bits: int = -1

	func can_step(cell: Vector2i, heading: int) -> bool:
		if heading < 0 or heading >= 8: return false
		if cell != last_from:
			last_from = cell
			last_from_open = _allowed(cell)
			last_from_bits = _bits(cell) if last_from_open else -1
		if not last_from_open: return false
		var offset: Vector2i = DIRECTIONS[heading]
		if last_from_bits >= 0:
			# EDGE.step_open, own edges first: they need no other cell.
			var mask_x: int = 0 if offset.x == 0 else (EDGE.UP_X if offset.x > 0 else EDGE.DOWN_X)
			var mask_y: int = 0 if offset.y == 0 else (EDGE.DOWN_Y if offset.y > 0 else EDGE.UP_Y)
			var by_x: bool = (last_from_bits & mask_x) == 0
			var by_y: bool = (last_from_bits & mask_y) == 0
			if offset.x == 0 or offset.y == 0: return by_x and by_y and (_bits(cell + offset) & EDGE.OPEN) != 0
			if not (by_x or by_y) or not (_bits(cell + offset) & EDGE.OPEN): return false
			if by_x and (_bits(cell + Vector2i(offset.x, 0)) & (EDGE.OPEN | mask_y)) == EDGE.OPEN: return true
			return by_y and (_bits(cell + Vector2i(0, offset.y)) & (EDGE.OPEN | mask_x)) == EDGE.OPEN
		if not _allowed(cell + offset): return false
		return offset.x == 0 or offset.y == 0 \
			or _allowed(cell + Vector2i(offset.x, 0)) or _allowed(cell + Vector2i(0, offset.y))

	## Walk byte of a cell: 0 outside, -1 without the edge rule.
	func _bits(cell: Vector2i) -> int:
		if cell.x < 0 or cell.y < 0 or cell.x >= grid_size.x or cell.y >= grid_size.y: return 0
		var local: Vector2i = cell - last_cell_origin
		if last_chunk == null or local.x < 0 or local.x >= 64 or local.y < 0 or local.y >= 64:
			var point: Vector2i = cell + origin_offset
			var origin := Vector2i(point.x & -64, point.y & -64)
			var chunk: RouteVerdictChunk = source._route_verdict_chunk(origin)
			if chunk == null: return 0
			last_chunk = chunk
			last_cell_origin = origin - origin_offset
			local = point - origin
		return last_chunk.bits[local.y*64 + local.x] if not last_chunk.bits.is_empty() else -1

	func _allowed(cell: Vector2i) -> bool:
		if cell.x < 0 or cell.y < 0 or cell.x >= grid_size.x or cell.y >= grid_size.y: return false
		var local: Vector2i = cell - last_cell_origin
		if last_chunk == null or local.x < 0 or local.x >= 64 or local.y < 0 or local.y >= 64:
			var point: Vector2i = cell + origin_offset
			var origin := Vector2i(point.x & -64, point.y & -64)
			var chunk: RouteVerdictChunk = source._route_verdict_chunk(origin)
			if chunk == null: return false
			last_chunk = chunk
			last_cell_origin = origin - origin_offset
			local = point - origin
		var index: int = local.y*64 + local.x
		var stored: int = last_chunk.verdicts[index]
		return stored == 2 if stored != 0 else last_chunk.decode(index)

func line_clear(from: Vector2, to: Vector2) -> bool:
	return loaded and super.line_clear(from,to)

## Ray rule of the original client (01C0E470 callers, rayAllow40=1): a half
## tile with bit0 set still lets a ray through when it also has 0x40. Rays
## only: walking keeps rejecting every bit0 half tile (allow40 false).
static func _ray_word_open(word: int) -> bool: return (word & 1) == 0 or (word & 0x40) != 0

func _ray_cell_allowed(cell: Vector2i) -> bool:
	var bits: int = _cell_bits(cell)
	if bits >= 0: return (bits & EDGE.FLOOR) != 0
	if _cell_allowed(cell): return true
	if not loaded or policy.get("attribute_rule") != CLIENT_RULE or not in_bounds(cell): return false
	var source: Vector2i = coordinates.origin+cell
	var row: Dictionary = _source_chunk(_source_origin(source))
	if row.is_empty(): return false
	var origin: Vector2i = _source_origin(source)
	var index: int = (source.y-origin.y)*128+(source.x-origin.x)*2
	var attrs: PackedByteArray = row.get("walk_attributes",row.sections.attributes)
	var floor_refs: PackedByteArray = row.sections.floor
	if floor_refs.decode_u32(index*4) == 4294967295 or floor_refs.decode_u32(index*4+4) == 4294967295: return false
	return _ray_word_open(attrs.decode_u16(index*2)) and _ray_word_open(attrs.decode_u16(index*2+2))

func _ray_can_step(cell: Vector2i, heading: int) -> bool:
	if heading<0 or heading>=8 or not _ray_cell_allowed(cell): return false
	var offset: Vector2i = DIRECTIONS[heading]
	if not _ray_cell_allowed(cell+offset): return false
	if _cell_bits(cell) >= 0:
		if offset.x == 0 or offset.y == 0: return _ray_edge_open(cell, offset)
		var by_x := Vector2i(offset.x, 0)
		var by_y := Vector2i(0, offset.y)
		return (_ray_edge_open(cell, by_x) and _ray_cell_allowed(cell+by_x) and _ray_edge_open(cell+by_x, by_y)) \
			or (_ray_edge_open(cell, by_y) and _ray_cell_allowed(cell+by_y) and _ray_edge_open(cell+by_y, by_x))
	if offset.x != 0 and offset.y != 0:
		return _ray_cell_allowed(cell+Vector2i(offset.x,0)) or _ray_cell_allowed(cell+Vector2i(0,offset.y))
	return true

## A ray crosses one straight edge (0x40 edges stop walking only).
func _ray_edge_open(cell: Vector2i, offset: Vector2i) -> bool:
	# The lower edges are the upper edges of the cell beyond them.
	var owner: Vector2i = cell if offset.x > 0 or offset.y < 0 else cell + offset
	return (_cell_bits(owner) & (EDGE.RAY_UP_X if offset.x != 0 else EDGE.RAY_UP_Y)) == 0

var _ray_line: bool = false
func _line_can_step(cell: Vector2i, heading: int) -> bool:
	return _ray_can_step(cell,heading) if _ray_line else can_step(cell,heading)

## Straight ray (projectiles, spell flights). Same DDA as line_clear.
func ray_clear(from: Vector2, to: Vector2) -> bool:
	if not loaded or policy.get("attribute_rule") != CLIENT_RULE: return line_clear(from,to)
	if not from.is_finite() or not to.is_finite(): return false
	var a: Array = coordinates.grid_components(from)
	var b: Array = coordinates.grid_components(to)
	var start: Vector2i = coordinates.world_to_cell(from,a)
	var goal: Vector2i = coordinates.world_to_cell(to,b)
	if not _ray_cell_allowed(start) or not _ray_cell_allowed(goal): return false
	_ray_line = true
	var clear: bool = _line_between_validated_cells(a,b,start,goal)
	_ray_line = false
	return clear

func path(from: Vector2, to: Vector2) -> PackedVector2Array:
	# Validate exact endpoints only once. Unlike generic source fields, 523
	# never snaps a blocked click or start to some other nearest cell.
	if not loaded or not from.is_finite() or not to.is_finite(): return PackedVector2Array()
	var from_grid: Array = coordinates.grid_components(from)
	var to_grid: Array = coordinates.grid_components(to)
	var start: Vector2i = coordinates.world_to_cell(from,from_grid)
	var goal: Vector2i = coordinates.world_to_cell(to,to_grid)
	if not _cell_allowed(start) or (goal != start and not _cell_allowed(goal)): return PackedVector2Array()
	# The 523 line_clear wrapper only added the endpoint checks already done.
	# DDA and its edge rules are unchanged, including fractional coordinates.
	if _line_between_validated_cells(from_grid,to_grid,start,goal): return PackedVector2Array([to])
	return _route_between_validated_cells(from,to,start,goal)

const HUNT_SEARCH_BUDGET_USEC: int = 4000
const HUNT_SEARCH_MAX_POPS: int = 512
## A caller that need not hurry may lower the time of its own slices; it puts
## this back right after the call.
var hunt_search_budget_usec: int = HUNT_SEARCH_BUDGET_USEC
const HUNT_COMPONENT_MAX_CELLS: int = 4096
var _hunt_field_epoch: int = 0
var _hunt_complete_component: Dictionary[Vector2i, Vector3i] = {}

func static_pursuit_epoch() -> int: return 0

## Automatic target acquisition only. A pending slice is not a failed path.
## Exact endpoints, direct DDA, cap and waypoints match the synchronous path.
func hunt_path_step(from: Vector2,to: Vector2,work: Dictionary = {}) -> Dictionary:
	var deadline: int = Time.get_ticks_usec() + hunt_search_budget_usec
	if not loaded or not from.is_finite() or not to.is_finite(): return {"pending":false,"path":PackedVector2Array()}
	var from_grid: Array = coordinates.grid_components(from)
	var to_grid: Array = coordinates.grid_components(to)
	var start: Vector2i = coordinates.world_to_cell(from,from_grid)
	var goal: Vector2i = coordinates.world_to_cell(to,to_grid)
	if _hunt_complete_component.has(start) and not _hunt_complete_component.has(goal) \
		and static_pursuit_epoch() != 0 and policy.get("attribute_rule") == CLIENT_RULE:
		return {"pending":false,"path":PackedVector2Array(),"known_disconnected":true}
	if not _cell_allowed(start) or (goal != start and not _cell_allowed(goal)): return {"pending":false,"path":PackedVector2Array()}
	var limit: int = _path_node_limit()
	var nav: OriginalSourceNavigation
	var search: OriginalSourceNavigation.PathSearch
	if not work.is_empty() and work.field_id == get_instance_id() and work.epoch == _hunt_field_epoch and work.limit == limit and work.search.start == start and work.search.goal == goal:
		nav = work.nav
		search = work.search
	else:
		if _line_between_validated_cells(from_grid,to_grid,start,goal): return {"pending":false,"path":PackedVector2Array([to])}
		nav = _new_path_navigator()
		nav.loaded = true
		nav.coordinates.configure(Vector2i(width,height),Vector2i.ZERO,Transform2D.IDENTITY)
		search = nav.begin_search(start,goal,limit)
		work = {"nav":nav,"search":search,"field_id":get_instance_id(),"epoch":_hunt_field_epoch,"limit":limit}
	if not nav.advance_search(search,deadline,HUNT_SEARCH_MAX_POPS):
		return {"pending":true,"work":work}
	# On verified 523 terrain the DDA and A* share the same bidirectional
	# edges. An empty result with an exhausted frontier below the node cap
	# proves that the visited cells form a complete component. Keep only
	# one small component; reaching the cap gives no such proof.
	if nav is Verified523Search and search.result.is_empty() and not search.visited.is_empty() \
		and search.visited.size() < search.max_nodes and search.visited.size() <= HUNT_COMPONENT_MAX_CELLS:
		_hunt_complete_component = search.visited
	return {"pending":false,"path":_finish_cell_path(from,to,search.result)}

func navigation_search_limit() -> int: return int(policy.get("path_search_limit",8192))

## A village (is_safe: the original TerritoriesVillage rectangles) reads as
## "safe" for the HUD ("· 안전 지역"), minimap and region UI, as the safety
## rule itself already does; elsewhere neutral.
func region_at(point: Vector2) -> Dictionary:
	if point.is_finite() and is_safe(point):
		return {"id":"current523_village", "name":"아덴", "type":"safe", "color":"738e81", "native_m_rules_verified":true}
	return {"id":"current523_own_neutral", "name":"아덴 523 · 지역 의미 미확정", "type":"neutral", "color":"738e81", "native_m_rules_verified":false}

## Original villages are safe zones: a point is safe when its absolute source
## cell lies inside an original `TerritoriesVillage` rectangle of this field's
## own Land (definition.source_land_id: 4 for Aden, the Land of every other
## current523_source_field) with IsVillage (inclusive StartX..EndX,
## StartY..EndY, the same convention as current523_start_village.in_village).
## Land 4 has 18 such rows (e.g. 1367 기란 마을). Without the original
## definitions, or on a Land without village rows, nothing is safe, as before. Consumers: no player damage there (world._resolve_player_hit),
## no AI-user PvP (ai_user_service.pvp_allowed), monster aggro/spawn and the
## death-penalty exemption.
const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
var _village_rects: Array[Rect2i] = []
var _village_key: String = "-"

func _villages() -> Array[Rect2i]:
	var land: int = int(definition.get("source_land_id", -1))
	var verified: String = SOURCE_ROWS.verified_key()
	var key: String = verified + "|" + str(land)
	if key == _village_key: return _village_rects
	_village_key = key
	_village_rects = []
	if verified.is_empty() or land < 0: return _village_rects
	for row: Dictionary in SOURCE_ROWS.related("TerritoriesVillage", "LandID", land):
		if row.get("IsVillage") != true or int(row.get("LandID", -1)) != land: continue
		var start := Vector2i(int(row.StartX), int(row.StartY))
		var end := Vector2i(int(row.EndX), int(row.EndY))
		if end.x < start.x or end.y < start.y: continue
		_village_rects.append(Rect2i(start, end - start + Vector2i.ONE))
	return _village_rects

## User decision 2026-12-25: the hunting ground 장로밭 (Territories 763) and the
## spot of the field bosses 카스파 일당 (20131) are no village ground although
## the Land 4 box of village 1711 "[글루디오] 마법사의 연구실" covers them, which
## kept every monster of both away. The rest of that box stays safe.
const HUNTING_GROUND_LAND: int = 4
const HUNTING_GROUND := Rect2i(32896, 32743, 68, 103) # x 32896..32963, y 32743..32845

func is_safe(point: Vector2) -> bool:
	if not loaded or not point.is_finite(): return false
	var source: Vector2i = coordinates.origin + world_to_cell(point)
	if HUNTING_GROUND.has_point(source) and int(definition.get("source_land_id", -1)) == HUNTING_GROUND_LAND: return false
	for rect: Rect2i in _villages():
		if rect.has_point(source): return true
	return false

func build_physics(parent: Node2D) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = "Current523SourceMotionGuard"
	body.collision_layer = 4
	body.collision_mask = 0
	parent.add_child(body)
	return body

func random_landing(random: RandomNumberGenerator, near: Vector2, min_distance: float = 160.0, max_distance: float = INF) -> Vector2:
	if not loaded: return Vector2.INF
	var origins: Array = _source_chunks.keys()
	if origins.is_empty(): return Vector2.INF
	# A near ring (AI user wander 80-460 px, spawns ~1 km) is sampled inside
	# the ring itself. Picking any of the thousands of Aden chunks almost never
	# landed in it, and each miss read and cached a far raw chunk: 1500 misses
	# per call, 0.1-1.6 s each, and a full LRU flush of the chunks the actors
	# around the player use (phone: 4-19 s physics steps, 2026-12-08).
	var ring: bool = near.is_finite() and max_distance < maxf(bounds.size.x, bounds.size.y) * 0.5
	var low: float = maxf(0.0, min_distance)
	for attempt: int in range(1500):
		var cell: Vector2i
		if ring:
			var radius: float = sqrt(random.randf_range(low * low, max_distance * max_distance))
			cell = world_to_cell(near + Vector2.from_angle(random.randf_range(0.0, TAU)) * radius)
			if not in_bounds(cell) or not _source_chunks.has(_source_origin(coordinates.origin + cell)): continue
		else:
			var origin: Vector2i = origins[random.randi_range(0,origins.size()-1)]
			cell = origin-coordinates.origin+Vector2i(random.randi_range(0,63),random.randi_range(0,63))
		var point: Vector2 = cell_to_world(cell)
		# Distance first: it needs no raw chunk read.
		var distance: float = point.distance_to(near)
		if distance < min_distance or distance > max_distance: continue
		if _cell_allowed(cell): return point
	return Vector2.INF

func overview_texture() -> ImageTexture:
	if overview != null: return overview
	var image := Image.create(128,64,false,Image.FORMAT_RGBA8)
	if loaded:
		for y: int in range(64):
			for x: int in range(128):
				var cell := Vector2i(int((x+0.5)*width/128.0),int((y+0.5)*height/64.0))
				if _cell_allowed(cell): image.set_pixel(x,y,Color("576e5b"))
	overview = ImageTexture.create_from_image(image)
	return overview

func cache_metrics() -> Dictionary:
	return {"raw_reads":_raw_reads, "cached_chunks":_raw_cache.size(), "cache_limit":RAW_CACHE_LIMIT, "failed_chunks":_raw_failures.size(), "placed_chunks":source_origins.size(), "unplaced_members":unplaced_members.size(), "native_m_rules_verified":false}

func close() -> void:
	_hunt_field_epoch += 1
	_hunt_complete_component = {}
	loaded = false
	if has_meta("current523_source_field"): remove_meta("current523_source_field")
	_raw = RAW.new()
	_raw_cache.clear()
	_route_verdict_chunks.clear()
	_raw_recent.clear()
	_raw_failures.clear()
	_last_raw_chunk = {}
	_source_chunks.clear()
	source_origins.clear()
	unplaced_members.clear()
	inferred_placements.clear()
	_allowed_words.clear()
	_raw_reads = 0
	source_bounds = Rect2i()
	width = 0
	height = 0
	bounds = Rect2()
	coordinates.valid = false
	policy.clear()
	data = {}
	definition.clear()
	overview = null
	# These inherited stores are never populated by the current523 field.
	packs.clear()
	nav_cache.clear()
	nav_used.clear()
	chunk_table.clear()
