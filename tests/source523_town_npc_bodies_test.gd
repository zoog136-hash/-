extends SceneTree
## Original 523 town NPC bodies: only town npc_spawn records get a body, a
## missing sprite or bank leaves the NPC without one (recorded, nothing drawn),
## bodies stream by distance, never join monsters_root, and the controller
## creates/clears the layer with the source field.
const BODIES = preload("res://scripts/npc/source523_town_npc_bodies.gd")
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const RENDERER = preload("res://scripts/maps/source_renderer.gd")
const ORIGINAL_FIELD = preload("res://scripts/maps/source_field.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const OVERHEAD = preload("res://scripts/ui/original_ui/source_overhead.gd")
const BANK = preload("res://scripts/resources/current523_source_bank.gd")
const PROFILE = preload("res://tests/pack_profile.gd")
var checks: int = 0
var failures: Array[String] = []

class FakeField extends RefCounted:
	var data: Dictionary = {"npc_spawn": []}

class FakeWorld extends Node2D:
	var player: Node2D = Node2D.new()
	var monsters_root: Node2D = Node2D.new()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok and failures.size() < 20: failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# The no-bank part below needs no installed bank selection. With
	# --source523-pack the autoload wrote one this launch: move exactly that
	# aside (restored byte-identical) and check the installed bank at the end.
	var aside: Dictionary = PROFILE.set_aside([BANK.SETTINGS])
	check(aside.ok and not BANK.options().get("ok", false), "the no-bank part runs without an installed bank selection")
	check(TOWN.is_placed_portal({"source523_sprite_id":16046,"source523_actions":["teleport"]}),"the fire dungeon portal has its own action")
	check(TOWN.is_placed_portal({"source523_sprite_id":16052,"source523_actions":["teleport"]}),"the tower portal has its own action")
	check(not TOWN.is_placed_portal({"source523_sprite_id":8168,"source523_actions":["teleport"]}),"the original character teleporter retains its menu")
	check(not TOWN.is_placed_portal({"source523_sprite_id":16052,"source523_actions":[]}),"the portal visual alone grants no travel action")
	var world := FakeWorld.new()
	root.add_child(world)
	world.add_child(world.player)
	world.add_child(world.monsters_root)
	var field := FakeField.new()
	field.data.npc_spawn = [
		{"id": "m523npc:1", "name": "[잡화상인] 세린", "position": [100.0, 100.0], "source523_sprite_id": 0, "source523_direction_id": 5},
		{"id": "m523npc:2", "name": "[창고지기] 원", "position": [160.0, 100.0], "source523_sprite_id": 13374, "source523_direction_id": 4},
		{"id": "m523npc:3", "name": "far", "position": [90000.0, 100.0], "source523_sprite_id": 13374},
		{"id": "old_npc", "name": "TWILIGHT", "position": [120.0, 100.0], "role": "shop"}]
	var bodies: Node2D = BODIES.new()
	world.add_child(bodies)
	bodies.configure(world, field)
	check(bodies.records.size() == 3, "only original town npc_spawn records")
	check(bodies.y_sort_enabled and bodies.name == "Current523TownNpcs", "Y-sorted body layer")
	world.player.global_position = Vector2(110, 100)
	bodies._scan()
	check(bodies._queue == [0, 1], "the nearest candidates keep their original distance order")
	# The streaming attempt can consume its queue position before it is ready.
	bodies._queue.clear()
	bodies._scan()
	check(bodies._queue == [0, 1], "stationary player still retries unfinished body admission")
	for frame: int in 6: await process_frame
	var metrics: Dictionary = bodies.metrics()
	check(bodies.missing.get("m523npc:1") == "earth_object_sprite_missing", "sprite 0 -> no body, recorded")
	# The test profile has no installed current523 source bank: nothing is drawn.
	check(bodies.bodies.is_empty() and bodies.missing.has("m523npc:2"), "no bank -> no body, recorded")
	check(not bodies.missing.has("m523npc:3") and not bodies.bodies.has("m523npc:3"), "far NPC is not loaded")
	bodies._scan()
	check(bodies._queue.is_empty() and bodies._settled_scan_position == world.player.global_position,
		"only finished work settles an unchanged position")
	check(world.monsters_root.get_child_count() == 0, "bodies never join monsters_root")
	check(int(metrics.records) == 3 and int(metrics.bodies) == 0, "metrics report records/bodies")
	var images: int = 0
	for node: Node in bodies.find_children("*", "Sprite2D", true, false): images += 1
	check(images == 0, "no substitute image is created")
	var renderer := RENDERER.new()
	world.add_child(renderer)
	renderer.player = world.player
	renderer.source = ORIGINAL_FIELD.new()
	var original_npc: Dictionary = field.data.npc_spawn[1].duplicate()
	original_npc["source523_earth_object_class_id"] = 2
	var portal := {"id":"portal", "name":"포털", "position":original_npc.position}
	var placed := {"id":"placed", "name":"이동", "position":original_npc.position,
		"source523_earth_object_class_id":3, "source523_sprite_id":16044, "source523_actions":["teleport"]}
	renderer.source.data = {"npc_spawn":[original_npc,placed],"portal":[portal]}
	bodies.name_coverage_changed.connect(renderer.set_town_name_coverage)
	renderer._refresh_markers()
	var marker: Node2D = renderer.source_markers["npc_spawn:m523npc:2"]
	check(marker.is_visible_in_tree(), "an unavailable body leaves the original name visible")
	# Name stack (UIOverhead slot 4: JobName 7 under Name 8; TWILIGHT 해석).
	var split: Dictionary = BODIES.split_title("[무기 방어구 상인] 이름")
	check(split.title == "[무기 방어구 상인]" and split.name == "이름" and BODIES.split_title("이름").title == "", "\"[title] name\" splits into the job card and the name card")
	var marker_name: Label = marker.get_node_or_null("NpcName") as Label
	check(marker_name != null and marker_name.get_theme_color("font_color") == BODIES.NPC_NAME_COLOR, "the map name uses the NpcName card colour")
	if marker_name != null:
		var job: Label = marker_name.get_node_or_null("NpcJobName") as Label
		var bottom: float = marker_name.position.y + marker_name.size.y
		var head_gap: float = BODIES.FALLBACK_HEAD - bottom
		check(head_gap > 0.0, "the name card sits over the fallback head (%s)" % bottom)
		if job != null:
			check(is_equal_approx(job.position.y, OVERHEAD.name_step()) and job.text.begins_with("["), "the job title is one card under the name")
	var holder := Node2D.new()
	var body_name := Label.new()
	body_name.name = "NpcName"
	body_name.text = original_npc.name
	holder.add_child(body_name)
	bodies.add_child(holder)
	bodies._register_body("m523npc:2",holder)
	check(body_name.is_visible_in_tree() and not marker.is_visible_in_tree(), "the body name replaces the duplicate map title")
	renderer.set_npc_names_visible(false)
	bodies.set_npc_names_visible(false)
	check(holder.is_visible_in_tree() and not body_name.is_visible_in_tree() and not marker.is_visible_in_tree(),
		"turning NPC names off hides both labels but leaves the body")
	check(renderer.source_markers["portal:portal"].is_visible_in_tree()
		and renderer.source_markers["npc_spawn:placed"].is_visible_in_tree(),
		"the NPC preference leaves both ordinary and exact placed portal titles visible")
	renderer.set_npc_names_visible(true)
	bodies.set_npc_names_visible(true)
	check(body_name.is_visible_in_tree() and not marker.is_visible_in_tree(), "showing names again restores only the body label")
	renderer._refresh_markers()
	check(not marker.is_visible_in_tree(), "ordinary map streaming does not re-show the duplicate title")
	bodies.missing.erase("m523npc:2")
	world.player.global_position = Vector2(100000, 5000)
	bodies._scan()
	check(not bodies.bodies.has("m523npc:2") and bodies.released == 1, "far body is released")
	check(marker.is_visible_in_tree(), "releasing the body restores its map title")
	renderer.set_npc_names_visible(false)
	check(not marker.is_visible_in_tree(), "the marker-only fallback follows the same name preference")
	renderer.set_npc_names_visible(true)
	check(marker.is_visible_in_tree(), "the marker restores without remounting the field")
	world.player.global_position = Vector2(89990, 100)
	bodies._scan()
	check(bodies._queue == [2], "a new position immediately queues the now-near NPC")
	bodies.configure(world, null)
	check(bodies.records.is_empty() and bodies.bodies.is_empty() and bodies._record_positions.is_empty()
		and not bodies._settled_scan_position.is_finite(), "field change clears bodies and the placement cache")
	# Placement rows keep the original facing for the body.
	var source: String = FileAccess.get_file_as_string("res://scripts/npc/source523_town_npc_inputs.gd")
	check(source.contains("\"source523_direction_id\": int(spawn.get(\"DirectionID\""), "original DirectionID kept on placement")
	var controller: String = FileAccess.get_file_as_string("res://scripts/maps/current523_aden_play_controller.gd")
	check(controller.contains("TOWN_NPC_BODIES.new()") and controller.contains("_town_npc_bodies.configure(world,field)") and controller.contains("_town_npc_bodies.queue_free()"), "controller owns the body layer")
	check(TOWN.is_town_npc_id("m523npc:7") and not TOWN.is_town_npc_id("old_npc"), "town id prefix")
	# TWILIGHT approximations (user 2026-11-16): event/clan/hideout/fishing NPCs
	# and KR world 1 server-set NPCs are placed and marked; test rows stay out.
	check(TOWN.APPROX_NAME_TAGS.has("[이벤트]") and TOWN.APPROX_CATEGORIES.has("AgitMerchant") and not TOWN.EXCLUDED_NAME_TAGS.has("[이벤트]") and TOWN.EXCLUDED_NAME_TAGS.has("[테스트]"), "approximation tag split")
	check(source.contains("\"twilight_approximation\": approximations") and BODIES.IDLE_ACTIONS[0] == 3 and BODIES.IDLE_ACTIONS.size() > 2, "approximations are recorded; idle falls back to other original actions")
	if DEF.row_count("ServerLimit") > 0:
		check(TOWN.local_server_set(762) and not TOWN.local_server_set(782) and not TOWN.local_server_set(274), "KR world 1 server sets only")
	if PROFILE.moved(aside):
		check(PROFILE.restore(aside), "pack-written bank selection restored byte-identical")
		await _installed_bank_body(world)
	world.queue_free()
	var result: Dictionary = {"checks": checks, "failures": failures}
	print("SOURCE523_TOWN_NPC_BODIES_RESULT " + JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)

## Pack mode only: with the installed original bank the same near NPC record
## (sprite 13374) gets its original body instead of a recorded miss.
func _installed_bank_body(world: FakeWorld) -> void:
	var field := FakeField.new()
	field.data.npc_spawn = [{"id": "m523npc:2", "name": "[창고지기] 원", "position": [160.0, 100.0], "source523_sprite_id": 13374, "source523_direction_id": 4}]
	var bodies: Node2D = BODIES.new()
	world.add_child(bodies)
	world.player.global_position = Vector2(110, 100)
	bodies.configure(world, field)
	check(BANK.options().get("ok", false), "installed bank selection is in use")
	for frame: int in 1200:
		if bodies.bodies.has("m523npc:2") or bodies.missing.has("m523npc:2"): break
		await process_frame
	check(bodies.bodies.has("m523npc:2") and not bodies.missing.has("m523npc:2"), "installed bank -> original body: " + str(bodies.missing.get("m523npc:2", "pending")))
	check(world.monsters_root.get_child_count() == 0, "an installed body never joins monsters_root")
	bodies.configure(world, null)
	bodies.queue_free()
