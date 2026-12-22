extends SceneTree
## Original 523 bodies stand on their own cell (user 2026-12-21: "이미지 위치와
## 실제위치가 달라"). An original frame's offsets start at the upper left corner
## of the cell's 48x24 box, as the floor tiles do; the node stands on the cell
## centre. Without arguments: every sprite the preview makes carries that
## offset once, node positions stay the foot point. With
## --twilight-cooked-actors=<cooked root>: the standing bodies of a kind
## (--cooked-kind=, --cooked-step=N reads every Nth file) are centred on the
## cell in every direction. With --source523-pack=<root> as well: the drawn
## player, monsters and town NPCs of actual Main against their foot points.
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const COORDINATES = preload("res://scripts/maps/source_coordinates.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_ACTOR_CELL_ORIGIN_FAIL ", label)

func argument(name: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(name + "="): return value.trim_prefix(name + "=")
	return fallback

func run() -> void:
	# The floor tiles of a cell start at the same corner.
	var coordinates := COORDINATES.new()
	coordinates.configure([32256, 31936], [2048, 2112], {"translation":[0, 768]})
	var centre: Vector2 = coordinates.to_world(Vector2(32841, 32842))
	check(coordinates.half_tile_position(Vector2i(32841, 32842), 0, 0) - centre == PREVIEW.CELL_ORIGIN, "a cell's floor tiles start at the body's origin")
	drawn_once()
	var cooked: String = argument("--twilight-cooked-actors", "")
	if not cooked.is_empty(): standing(cooked)
	var ran: bool = false
	if not argument("--source523-pack", "").is_empty(): ran = await actual_main()
	print("ORIGINAL_ACTOR_CELL_ORIGIN_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "drawn bodies against foot points on actual Main")))
	quit(0 if failures.is_empty() else 1)

## A cooked state of one 48x24 picture at offset 0 covers exactly its cell.
func drawn_once() -> void:
	var preview: Node2D = PREVIEW.new()
	root.add_child(preview)
	preview.position = Vector2(500, 300)
	var actor := STORE.CookedActor.new()
	actor.index = {"states":[PackedInt32Array([0, 0, 0, 0, 0, -1, 0, 0])], "images":PackedInt32Array([0, 0, 0, 48, 24]), "colors":PackedFloat32Array([1, 1, 1, 1])}
	var page := PlaceholderTexture2D.new()
	page.size = Vector2(48, 24)
	actor.textures = [page]
	var sprites: Array[Sprite2D] = []
	check(STORE.apply_state(preview, sprites, actor, 0) and sprites.size() == 1, "a cooked state is shown")
	if sprites.size() == 1:
		check(PREVIEW.sprite_world_bounds(sprites[0]) == Rect2(476, 288, 48, 24), "a cell-sized picture covers the cell around the foot point %s" % str(PREVIEW.sprite_world_bounds(sprites[0])))
		check(sprites[0].position == Vector2.ZERO and preview.position == Vector2(500, 300), "node positions keep their meaning")
	var plain: Node2D = PREVIEW.new()
	plain.cell_origin = Vector2.ZERO
	root.add_child(plain)
	var flat: Array[Sprite2D] = []
	check(STORE.apply_state(plain, flat, actor, 0) and PREVIEW.sprite_world_bounds(flat[0]) == Rect2(0, 0, 48, 24), "a host that lays pictures out itself keeps them unshifted")
	plain.free()
	preview.free()

func standing(folder: String) -> void:
	var step: int = int(argument("--cooked-step", "6"))
	for kind: String in argument("--cooked-kind", "class,transform,npc").split(","):
		var centres: Array[Array] = [[], [], [], [], [], [], [], []]
		var index: int = -1
		var path: String = folder.path_join(FORMAT.FORMAT_TAG).path_join("actors")
		for name: String in DirAccess.get_files_at(path):
			if not name.begins_with(kind + "_"): continue
			index += 1
			if index % (1 if kind == "class" else step) != 0: continue
			var read: Dictionary = FORMAT.read_index(FileAccess.open(path.path_join(name), FileAccess.READ))
			if not bool(read.ok) or read.index.entries.is_empty(): continue
			var entry: Dictionary = read.index.entries[0]
			var track: Dictionary = entry.get("tracks", {}).get("idle", {})
			for direction: int in track.get("directions", []).size():
				var items: PackedInt32Array = read.index.states[STORE.state_for(entry, "idle", direction, 0, 0.0, false)]
				# Shadow first, then the body (both MIX, z 0).
				if items.size() < 16 or items[3] != 0 or items[11] != 0 or items[12] > 0: continue
				centres[direction].append(items[9] + read.index.images[items[8] * 5 + 3] * 0.5 + PREVIEW.CELL_ORIGIN.x)
		var medians: Array = []
		for values: Array in centres:
			values.sort()
			medians.append(values[values.size() / 2] if not values.is_empty() else INF)
		evidence["standing_" + kind] = {"bodies":centres[0].size(), "centre_x_by_direction":medians}
		var all: Array = []
		for values: Array in centres: all.append_array(values)
		all.sort()
		var middle: float = all[all.size() / 2] if not all.is_empty() else INF
		evidence["standing_" + kind]["centre_x"] = middle
		# Unshifted they stood 24 px off, in every direction.
		check(absf(middle) <= 2.0 and medians.all(func(value: float) -> bool: return absf(value) <= 6.0), "standing %s bodies are centred on their cell (%.1f, by direction %s)" % [kind, middle, str(medians)])

func actual_main() -> bool:
	preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
	preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	root.size = Vector2i(2000, 897)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for i: int in 30: await process_frame
	if not QA.enter_game(world, "요정"): return false
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000.0
	# A hunting field: the start village has no monsters.
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand", "NoSpell"]
	await world.content523_enter_land_loading(4, [34247, 32932, 34253, 32938], waive, {})
	for i: int in 240: await process_frame
	var rows: Array = []
	var player_box: Rect2 = world.player.original_source_preview.displayed_body_bounds()
	check(player_box.has_area(), "the player's body is drawn")
	rows.append(["player", player_box.get_center() - world.player.global_position, player_box.end.y - world.player.global_position.y])
	for node: Node in world.monsters_root.get_children():
		if not node is TwilightMonster or node.source_m_view == null or not node.source_m_view.has_method("displayed_body_bounds"): continue
		var box: Rect2 = node.source_m_view.displayed_body_bounds()
		if box.has_area() and str(node.motion.state) == "idle": rows.append([node.monster_name, box.get_center() - node.global_position, box.end.y - node.global_position.y])
	# A tap on the drawn body still selects it.
	const PICK = preload("res://scripts/input/displayed_body_pick.gd")
	var picked: int = 0
	var bodies: int = 0
	for node: Node in world.monsters_root.get_children():
		if not node is TwilightMonster or node.source_m_view == null or not node.source_m_view.has_method("displayed_body_bounds"): continue
		var area: Rect2 = node.source_m_view.displayed_body_bounds()
		if not area.has_area() or not node.is_visible_in_tree(): continue
		bodies += 1
		var hit: bool = false
		for x: int in range(1, 8):
			for y: int in range(1, 8): hit = hit or PICK.actor(node, node.get_viewport().get_canvas_transform() * (area.position + area.size * Vector2(x, y) / 8.0)) == PICK.HIT
		if hit: picked += 1
	evidence["picked"] = [picked, bodies]
	check(bodies > 0 and picked == bodies, "a tap on the drawn body selects it (%d of %d)" % [picked, bodies])
	var xs: Array = rows.map(func(row: Array) -> float: return row[1].x)
	xs.sort()
	evidence["main"] = {"bodies":rows.size(), "centre_x_median":xs[xs.size() / 2], "sample":rows.slice(0, 8).map(func(row: Array) -> String: return str(row))}
	check(absf(xs[xs.size() / 2]) <= 6.0, "drawn bodies stand on their foot points (median x %.1f of %d)" % [xs[xs.size() / 2], xs.size()])
	world.queue_free()
	await process_frame
	return true
