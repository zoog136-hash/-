extends SceneTree
## A selected target that leaves the screen is let go (user 2026-12-23
## "시야에서 벗어났을때 선택 된거 해제 하라니까?"): the numbered marker, the list,
## the target name and the attack target go together, for a monster, a boss, an
## AI user and an NPC. Actual Main at the phone's 2000x897 and field zoom.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const TARGET = preload("res://scripts/ui/original_ui/source_main_target_bindings.gd")
const COORD = preload("res://scripts/maps/world_coordinates.gd")
const AI_SERVICE = preload("res://scripts/ai_users/ai_user_service.gd")
const FIELD_CAMERA = preload("res://scripts/maps/field_camera_scale.gd")
var world: TwilightWorld
var picks: Node
var home: Vector2
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DESELECT_OUT_OF_VIEW_FAIL ", label)
	return ok

## Lets the 0.2 s selection checks run (real frames; the world itself is still).
func settle(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until: await process_frame

func stand(at: Vector2) -> void:
	world.player.global_position = at
	world.player.camera.reset_smoothing()
	world.player.camera.force_update_scroll()
	await process_frame
	await process_frame

func spawn(kind: String, at: Vector2) -> TwilightMonster:
	if kind == "ai_user": return spawn_ai_user(at)
	var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":kind, "hp":90000, "lv":1, "mr":0, "ac":0, "boss":kind == "boss", "ai":{"aggressive":false}}, world.player, world, null)
	actor.is_boss = kind == "boss"
	if kind == "boss": actor.visual_height = 220.0
	actor.set_physics_process(false)
	actor.global_position = at
	return actor

## A real AI user of the roster, as AiUserService places one.
func spawn_ai_user(at: Vector2) -> TwilightMonster:
	var service: Variant = world.ai_users
	service.state.ensure_roster(1, 50, world.rng)
	var id: String = str(service.state.state.roster.keys()[0])
	var actor: TwilightMonster = AI_SERVICE.AI_SCENE.instantiate()
	world.monsters_root.add_child(actor)
	actor.configure(service, world, service.state.member(id), service.stats_for(service.state.member(id)))
	actor.set_physics_process(false)
	actor.global_position = at
	return actor

func cleared() -> bool:
	return picks.selections.is_empty() and world.selected_monster == null and world.auto_target == null \
		and picks.overlay.markers.is_empty() and not picks.panel.visible and not bool(TARGET.selected_name(world).visible)

func half_view() -> Vector2:
	return root.get_visible_rect().size / world.player.camera.zoom * 0.5

func run() -> void:
	root.size = Vector2i(2000, 897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	for i: int in 6: await process_frame
	if check(QA.enter_game(world, "기사"), "Main entered"):
		await QA.wait_for_aden_source(self, world)
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world.original_population.set_process(false)
		world._clear_monsters()
		await play()
	print("DESELECT_OUT_OF_VIEW_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, not PRESENCE.SOURCE.not_installed(), "the original field, its zoom and a town NPC")))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func play() -> void:
	picks = world.world_interactions
	home = world.player.global_position
	world.player.camera.zoom = Vector2.ONE * FIELD_CAMERA.DEFAULT_ZOOM
	await stand(home)
	var view: Vector2 = half_view()
	evidence["half_view_px"] = [roundi(view.x), roundi(view.y)]
	for kind: String in ["monster", "boss", "ai_user"]:
		var actor: TwilightMonster = spawn(kind, home + Vector2(120, 0))
		picks.select_monster(actor)
		await settle(0.5)
		check(picks.primary_monster() == actor and world.selected_monster == actor and world.auto_target == actor and bool(TARGET.selected_name(world).visible), kind + ": selected on screen stays")
		# Part of the body still shows at the left edge.
		await stand(actor.global_position + Vector2(view.x + 4.0, 0))
		await settle(0.6)
		check(picks.primary_monster() == actor, kind + ": a body at the edge stays selected")
		await stand(actor.global_position + Vector2(view.x + 200.0, 0))
		await settle(0.6)
		check(cleared(), kind + ": gone sideways, everything is let go")
		await stand(home)
		await settle(0.5)
		check(cleared(), kind + ": coming back does not select it again")
		# Below and above the screen as well.
		for away: Vector2 in [Vector2(0, view.y + 260.0), Vector2(0, -view.y - actor.visual_height - 60.0)]:
			picks.select_monster(actor)
			await stand(actor.global_position + away)
			await settle(0.6)
			check(cleared(), "%s: gone with the player at %s" % [kind, str(away)])
			await stand(home)
		# Out for less than two checks: no flicker.
		picks.select_monster(actor)
		await settle(0.25)
		picks.set_process(false)
		await stand(actor.global_position + Vector2(view.x + 200.0, 0))
		picks._release_out_of_view()
		await stand(home)
		picks.set_process(true)
		await settle(0.5)
		check(picks.primary_monster() == actor, kind + ": one short look away keeps it")
		picks.clear_selection()
		actor.free()
	await drawn_body(view)
	await not_seen_yet(view)
	await order(view)
	await npc(view)
	await automatic(view)
	await loose(view)
	await hud_places()

## The list of chosen targets lies under the left buttons, as tall as its rows
## (five at most); the field's log lines stay whole above the system message
## and leave; the region line names the region alone.
func hud_places() -> void:
	var actors: Array[TwilightMonster] = []
	var tall: Array[float] = []
	for i: int in 7:
		actors.append(spawn("row%d" % i, home + Vector2(60 + i * 20, 0)))
		picks.append_target(picks.monster_entry(actors[i]))
		await process_frame
		await process_frame
		tall.append(picks.panel.size.y)
	check(picks.panel.position.y >= 240.0 and tall[0] < tall[2] and tall[2] < tall[4] and is_equal_approx(tall[4], tall[6]), "the target list grows with its rows up to five: " + str(tall))
	check(picks.panel.position.y + tall[6] < 446.0, "and ends above the movement pad")
	picks.clear_selection()
	for actor: TwilightMonster in actors: actor.free()
	var log: RichTextLabel = world.hud.log_label
	for i: int in 6: world.hud.append_log("기록 %d" % i)
	await process_frame
	check(log.offset_bottom <= 560.0 and log.autowrap_mode == TextServer.AUTOWRAP_OFF, "the log lines end above the system message, one row each")
	check(not world.hud._log_rest.is_stopped(), "a new line restarts the rest time")
	world.hud._log_rest.timeout.emit()
	check(log.get_parsed_text().is_empty() and "기록 5" in str(world.hud.log_history[-1]), "old lines leave the field and stay in the history")
	var field: Variant = world.field_map
	world.field_map = CombatField.new()
	world.field_map.data = {"portal":[]}
	world.region_id = ""
	await world._update_field_triggers()
	check(world.hud.v20_map_name.text == "오크 부락", "the region line has no continent after the name: " + world.hud.v20_map_name.text)
	world.field_map = field
	world.region_id = ""

class CombatField extends PlayableField:
	func region_at(_point: Vector2) -> Dictionary: return {"id":"qa-combat", "name":"오크 부락", "type":"combat"}

## A stand-in for the drawn original body: 200 x 300 px above the foot.
class DrawnBody extends Node2D:
	func displayed_body_bounds() -> Rect2: return Rect2(global_position - Vector2(100, 300), Vector2(200, 300))

class LargeMonster extends TwilightMonster:
	var drawn: DrawnBody
	func overhead_body() -> Object: return drawn

## An original body larger than the nominal height: it stays while any of the
## drawn body shows (261 of 1842 original NPC bodies are taller than 92 px).
func drawn_body(view: Vector2) -> void:
	var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
	actor.set_script(LargeMonster)
	world.monsters_root.add_child(actor)
	actor.setup({"name":"large", "hp":90000, "lv":1, "mr":0, "ac":0, "boss":true, "ai":{"aggressive":false}}, world.player, world, null)
	actor.is_boss = true
	actor.set_physics_process(false)
	actor.drawn = DrawnBody.new()
	actor.add_child(actor.drawn)
	actor.global_position = home + Vector2(100, 0)
	picks.select_monster(actor)
	await settle(0.3)
	var camera: Vector2 = world.player.camera.get_screen_center_position() - world.player.global_position
	for away: Vector2 in [Vector2(0, -view.y - camera.y - actor.visual_height - 60.0), Vector2(view.x + 70.0, 0)]:
		await stand(actor.global_position + away)
		check(not picks._body_in_view(actor.global_position, actor.visual_height), "large: the nominal box is off screen at %s" % str(away))
		await settle(0.6)
		check(picks.primary_monster() == actor and bool(TARGET.selected_name(world).visible), "large: the drawn body still shows at %s" % str(away))
	await stand(actor.global_position + Vector2(view.x + 200.0, 0))
	await settle(0.6)
	check(cleared(), "large: gone with the whole drawn body")
	actor.free()
	await stand(home)

## The 대상 선택 button takes the nearest monster within 600 px, on screen or
## not. It stays until it has been seen once, then follows the same rule.
func not_seen_yet(view: Vector2) -> void:
	var actor: TwilightMonster = spawn("aside", home + Vector2(-view.x - 120.0, 0))
	# What the button does with the monster it found (the open test floor has
	# no route search of its own).
	world._select_monster(actor)
	await settle(0.8)
	check(picks.primary_monster() == actor and world.selected_monster == actor, "a target not seen yet stays")
	await stand(home + Vector2(-120, 0))
	await settle(0.3)
	check(picks.primary_monster() == actor, "it comes into view")
	await stand(home + Vector2(120, 0))
	await settle(0.6)
	check(cleared(), "once seen, it is let go off screen")
	actor.free()
	await stand(home)

## The first target leaves: the next in the order takes its place.
func order(view: Vector2) -> void:
	var far: TwilightMonster = spawn("far", home + Vector2(-view.x + 60.0, 0))
	var near: TwilightMonster = spawn("near", home + Vector2(100, 0))
	picks.append_target(picks.monster_entry(far))
	picks.append_target(picks.monster_entry(near))
	world.player.set_manual_click_path(PackedVector2Array([home + Vector2(400, 0)]), home + Vector2(400, 0))
	await stand(home + Vector2(240, 0))
	await settle(0.6)
	check(picks.selections.size() == 1 and picks.primary_monster() == near and world.selected_monster == near, "the next selected target follows")
	check(world.player.click_path.size() == 1, "the player's own walk goes on")
	world.player.clear_click_path()
	picks.clear_selection()
	far.free()
	near.free()
	await stand(home)

func npc(view: Vector2) -> void:
	var made: bool = world.field_map == null
	if made:
		world.field_map = PlayableField.new()
		world.field_map.data = {"npc_spawn":[]}
	var records: Array = world.field_map.data.get("npc_spawn", [])
	var record: Dictionary = {"id":"qa-out-of-view", "name":"시야 시험", "role":"talk", "position":[home.x + 100.0, home.y]}
	records.append(record)
	world.field_map.data["npc_spawn"] = records
	picks._npc_count = -1
	picks.append_target(picks.npc_entries()[-1])
	await settle(0.5)
	check(picks.primary_is_npc(), "npc: selected on screen stays")
	await stand(home + Vector2(-view.x - 200.0, 0))
	await settle(0.6)
	check(cleared(), "npc: gone, let go")
	records.erase(record)
	picks._npc_count = -1
	if made: world.field_map = null
	await stand(home)

## AUTO: the player's choice is let go; AUTO's own pursuit keeps its range
## setting, and its name shows only while it is on screen.
func automatic(view: Vector2) -> void:
	world.player.set_auto_enabled(true)
	var actor: TwilightMonster = spawn("auto", home + Vector2(100, 0))
	picks.select_monster(actor)
	await settle(0.3)
	check(picks.primary_monster() == actor, "AUTO: the chosen target stays on screen")
	await stand(home + Vector2(-view.x - 200.0, 0))
	await settle(0.6)
	check(cleared(), "AUTO: the chosen target is let go off screen")
	world.auto_target = actor
	world.selected_monster = actor
	await settle(0.6)
	check(world.auto_target == actor and world.selected_monster == actor, "AUTO: its own pursuit is not cut by the screen")
	check(not bool(TARGET.selected_name(world).visible), "AUTO: no name for a target off screen")
	await stand(home)
	check(bool(TARGET.selected_name(world).visible), "AUTO: the name shows once it is on screen")
	world.player.set_auto_enabled(false)
	world.selected_monster = null
	world.auto_target = null
	actor.free()

## A target taken by the attack button without a selection.
func loose(view: Vector2) -> void:
	var actor: TwilightMonster = spawn("struck", home + Vector2(100, 0))
	world.selected_monster = actor
	await settle(0.5)
	check(world.selected_monster == actor, "a struck target stays on screen")
	await stand(home + Vector2(-view.x - 200.0, 0))
	await settle(0.6)
	check(cleared(), "a struck target is let go off screen")
	actor.free()
	await stand(home)
