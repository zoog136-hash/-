extends SceneTree
## Original villages are safe zones on the 523 Aden field. A point is safe when
## its Land 4 source cell lies inside an original `TerritoriesVillage` row with
## IsVillage. Before, current523_aden_source_field.is_safe() answered false
## everywhere, so AI users could kill the player standing at a town NPC
## (clan_merchant_purchase_main_test: the death popup then took every touch).
##   godot --headless --path . --script res://tests/aden_village_safe_zone_main_test.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const COORD = preload("res://scripts/maps/world_coordinates.gd")
## Original Giran village TerritoriesVillage 1367 (Land 4, X 33332..33548,
## Y 32630..32900) and its restart Location 473 (33441, 32813).
const GIRAN := {"ID":1367,"StartX":33332,"StartY":32630,"EndX":33548,"EndY":32900}
const GIRAN_RESTART := Vector2(33441, 32813)
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ADEN_VILLAGE_SAFE_ZONE_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var ran: bool = not SOURCE.not_installed()
	if ran: await _runtime()
	print("ADEN_VILLAGE_SAFE_ZONE_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "original villages on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _runtime() -> void:
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w)
	for i: int in 1500:
		if bool(w.get("current523_aden_play_active")): break
		await process_frame
	check(bool(w.get("current523_aden_play_active")), "523 play mode active: " + str(w.get("current523_aden_play_problem")))
	if not check(QA.enter_game(w), "actual Main entry"): return
	w.save_timer = -100000
	var field: Object = w.field_map
	if not check(field != null and field.has_method("_villages") and str(w.active_map_id) == "aden_world", "the player is on the 523 Aden field (%s)" % str(w.active_map_id)): return
	var villages: Array = field._villages()
	evidence["villages"] = villages.size()
	check(villages.size() == 18, "the 18 original Land 4 IsVillage rows are read (%d)" % villages.size())
	var at: Callable = func(source: Vector2) -> Vector2: return field.coordinates.to_world(source)
	# Inside / just outside the Giran village rectangle (inclusive bounds).
	check(field.is_safe(at.call(GIRAN_RESTART)), "the Giran restart point (Location 473) is safe")
	check(field.is_safe(at.call(Vector2(GIRAN.StartX, 32700))) and field.is_safe(at.call(Vector2(GIRAN.EndX, 32700))), "the village's first and last columns are safe")
	check(not field.is_safe(at.call(Vector2(GIRAN.StartX - 1, 32700))) and not field.is_safe(at.call(Vector2(GIRAN.EndX + 1, 32700))), "the columns just outside the village are not safe")
	# The HUD reads the region type: "· 안전 지역" inside a village
	# (world.gd region update), the field name outside.
	check(str(field.region_at(at.call(GIRAN_RESTART)).get("type")) == "safe", "the village region reads as safe for the HUD")
	check(str(field.region_at(at.call(Vector2(GIRAN.StartX - 1, 32700))).get("type")) == "neutral", "just outside the village the region is neutral")
	# Every placed town NPC inside a village stands in a safe zone (린 the
	# 혈맹상인 included: an AI user killed the player beside it before).
	for i: int in 600:
		if not (field.data.get("npc_spawn", []) as Array).is_empty(): break
		await process_frame
	var spawns: Array = field.data.get("npc_spawn", [])
	var in_village: Array = []
	for npc: Variant in spawns:
		if not npc is Dictionary or not (npc as Dictionary).has("position"): continue
		var p: Vector2 = COORD.array_vector(npc.position)
		var cell: Vector2i = field.coordinates.origin + field.world_to_cell(p)
		if villages.any(func(r: Rect2i) -> bool: return r.has_point(cell)):
			in_village.append([str(npc.get("name", "")), field.is_safe(p)])
	evidence["npcs"] = {"placed":spawns.size(), "in_village":in_village.size()}
	check(not in_village.is_empty(), "town NPCs are placed inside the original villages (%d of %d)" % [in_village.size(), spawns.size()])
	check(in_village.all(func(s: Array) -> bool: return s[1]), "every town NPC inside a village stands in a safe zone (%s)" % str(in_village.filter(func(s: Array) -> bool: return not s[1])))
	# A monster's hit does not reach the player in a village, and does outside.
	# (No monster spawns inside a village, so the attacker is placed here.)
	var attacker: TwilightMonster = w.MONSTER_SCENE.instantiate()
	w.monsters_root.add_child(attacker)
	attacker.setup({"name":"대상","hp":100,"atk":1,"speed":0,"drop":[]},w.player,w,null)
	attacker.set_physics_process(false)
	if true:
		w.player.global_position = at.call(GIRAN_RESTART)
		attacker.global_position = w.player.global_position
		var village_landed: int = 0
		for i: int in 40:
			w.hp = 5000
			if w._resolve_player_hit(attacker, 50, "melee") or int(w.hp) < 5000: village_landed += 1
		check(village_landed == 0, "no hit lands inside the village (%d of 40)" % village_landed)
		var outside: Vector2 = at.call(Vector2(GIRAN.StartX - 40, 32700))
		check(not field.is_safe(outside), "a field point outside the village is not safe")
		w.player.global_position = outside
		attacker.global_position = outside
		var outside_landed: int = 0
		for i: int in 40:
			w.hp = 5000
			w._resolve_player_hit(attacker, 50, "melee")
			if int(w.hp) < 5000: outside_landed += 1
		evidence["hits"] = {"village":village_landed, "outside":outside_landed}
		check(outside_landed > 0, "hits still land outside the village (%d of 40)" % outside_landed)
		# AI-user PvP: refused in the village, allowed outside it.
		check(not w.ai_users.pvp_allowed(at.call(GIRAN_RESTART), at.call(GIRAN_RESTART)), "AI users cannot fight the player in the village")
		check(w.ai_users.pvp_allowed(outside, outside), "AI users can still fight outside villages")
	attacker.queue_free()
	w.queue_free()
	await process_frame
