extends "res://tests/original_proc_main_base.gd"
## Original one-shot pictures of world events on actual Main: teleport leave and
## arrive (TeleportEffect by level), a weapon block, the touched ground, the
## grave, standing up again, 턴 언데드's instant death, 데스 리퍼's drain and a
## doubled potion. Each is asked through the game's own event.
const PICTURES = preload("res://scripts/animation/event_pictures523.gd")
const PREWARM = preload("res://scripts/animation/effect_prewarm523.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
var seen: Dictionary = {}

func job() -> String: return "기사"
func marker() -> String: return "EVENT_PICTURES523"

func cases() -> void:
	var kept: Array = [EFFECT.raw_effects_in_play, COOKED.COMPOSITOR.screen_copy_available]
	if COOKED.available():
		EFFECT.raw_effects_in_play = false
		COOKED.COMPOSITOR.screen_copy_available = false
		COOKED.reset_for_tests()
	else: original_domains()
	await prewarm()
	await teleports()
	await touches()
	block()
	await skill_pictures()
	await buff_pictures()
	flights()
	await criticals_and_cards()
	await death()
	EFFECT.raw_effects_in_play = kept[0]
	COOKED.COMPOSITOR.screen_copy_available = kept[1]

func pictures() -> Array:
	return world.player.get_children().filter(func(node: Node) -> bool: return node is PREVIEW and node._is_overlay and not node.is_queued_for_deletion())

## {sprite: position} of the pictures `act` adds (deferred ones included).
func asked(act: Callable) -> Dictionary:
	var before: Array = pictures()
	act.call()
	var out: Dictionary = {}
	for i: int in 2:
		for node: Node2D in pictures():
			if not before.has(node): out[int(node._record.source_sprite_id)] = node.global_position
		await process_frame
	return out

## The loading screen of a map entry reads these pictures ahead.
func prewarm() -> void:
	check(COOKED.available() == PREWARM.last.has("usec"), "actual Main's map entry prepared the first effects: %s" % [PREWARM.last])
	if not COOKED.available(): return
	PREWARM.prepare(world)
	var state: Dictionary = PREWARM.last
	for name: String in state:
		if name != "usec": check(state[name] == "prepared", "%s is prepared: %s" % [name, state[name]])
	check(state.size() >= 16 and not PREWARM._waiting.is_empty(), "each picture waits for its pages")
	for i: int in 600:
		PREWARM.pump()
		if PREWARM._waiting.is_empty(): break
		await process_frame
	check(PREWARM._waiting.is_empty(), "a worker reads them one by one")
	var before: int = int(COOKED._counters.get("page_demand_read", 0))
	await asked(func() -> void: PICTURES.touch_ground(world, world.player.global_position))
	world._play_original_combat_result("block", world.player.global_position, true)
	check(int(COOKED._counters.get("page_demand_read", 0)) == before, "the first touch and block read nothing in their frame")

func teleports() -> void:
	world.level = 90
	var row: Dictionary = PICTURES.teleport_row(90)
	check([int(row.LeaveEffectSpriteID), int(row.EnterEffectSpriteID)] == [15877, 15884] and int(PICTURES.teleport_row(155).EnterEffectSpriteID) == 15887, "the row of the character's level")
	var from: Vector2 = world.player.global_position
	var to: Vector2 = from + Vector2(world.tile_size * 2, 0)
	var shown: Dictionary = await asked(func() -> void: world.consumable_service._teleport_player(to))
	check(shown.keys().has(15877) and shown[15877].is_equal_approx(from), "leaving shows where the character stood: %s" % [shown])
	check(shown.keys().has(15884) and shown[15884].is_equal_approx(to), "arriving shows where it lands")
	world.player.global_position = from

func touches() -> void:
	var point: Vector2 = world.player.global_position + Vector2(100, 40)
	var result: Array = [{}]
	var shown: Dictionary = await asked(func() -> void: result[0] = world.world_interactions.play_click_effect(point))
	check(result[0].kind == "original_touch_selector" and shown.get(13758, Vector2.INF).is_equal_approx(point), "the touched ground shows the original selector: %s" % [shown])

func block() -> void:
	check(world._play_original_combat_result("block", world.player.global_position + Vector2(0, -112), true), "the Block picture: " + str(world.player.original_source_preview.source_effect_status.get("reason", "")))

func skill_pictures() -> void:
	var undead: Dictionary = catalog.record_for("턴 언데드")
	var shown: Dictionary = await asked(func() -> void: skills.show_bonus_picture(undead, "SideEffectSpriteID", world.player.global_position))
	check(shown.has(8987), "턴 언데드's failure that makes it stronger: %s" % [shown])
	shown = await asked(func() -> void: skills.show_bonus_picture(catalog.record_for("데스 리퍼"), "KillNPCDrainEffectSpriteID", world.player.global_position))
	check(shown.has(21743), "데스 리퍼's drain: %s" % [shown])
	shown = await asked(func() -> void: skills.show_table_picture("BuffChainingEffect", 21, "EffectSpriteId", 0))
	check(shown.has(19173), "a doubled potion: %s" % [shown])

## Pictures a buff's own Bonus names, through the game events that reach them.
func buff_pictures() -> void:
	var procs: RefCounted = skills.original_procs
	for row: Array in [["다크 소울", "KillNPCDrainEffectSpriteID", 8909], ["다크 소울", "KillPCDrainEffectSpriteID", 8909], ["데스 리퍼", "KillPCDrainEffectSpriteID", 21815]]:
		var drained: Dictionary = await asked(func() -> void: procs.show_drain(str(catalog.record_for(row[0]).id), row[1]))
		check(drained.has(row[2]), "%s %s: %s" % [row[0], row[1], drained])
	var kept: Dictionary = world.active_skill_buffs.duplicate()
	var status: RefCounted = skills.status_pictures
	var smoke: Dictionary = {"skill_id":str(catalog.record_for("카므플라주").id), "remaining":20.0, "skill_stats":{}}
	status.clear()
	world.active_skill_buffs["카므플라주"] = smoke
	var shown: Dictionary = await asked(func() -> void: status.tick(0.1))
	check(not shown.has(6082), "a buff already running at a map entry shows no start")
	shown = await asked(func() -> void:
		world.active_skill_buffs.erase("카므플라주")
		status.tick(0.1))
	check(shown.has(6082), "카므플라주's end: %s" % [shown])
	shown = await asked(func() -> void:
		world.active_skill_buffs["카므플라주"] = smoke
		status.tick(0.1))
	check(shown.has(6082), "카므플라주's start: %s" % [shown])
	world.active_skill_buffs.erase("카므플라주")
	status.clear()
	shown = await asked(func() -> void: world.patch523_npc_spells.emit_effect(world.player, {"ID":0, "OnBuffRemovedEffectSpriteID":29090}, "OnBuffRemovedEffectSpriteID", world.player.global_position))
	check(shown.has(29090), "피지컬가드 breaking: %s" % [shown])
	var target: TwilightMonster = spawn(Vector2(world.tile_size, 0))
	var job_before: String = world.job_class
	world.job_class = "마법사"
	world.active_skill_buffs["매직 마스터"] = {"skill_id":str(catalog.record_for("매직 마스터").id), "remaining":20.0, "skill_stats":{}, "reference_magic_normal":true}
	var magic: bool = world._current_attack_kind() == "magic"
	shown = await asked(func() -> void: skills._show_attack_effect(target, {"by_spell":false}, {}))
	check(shown.has(18951) == magic, "매직 마스터 shows its picture for a staff attack only: %s" % [shown])
	shown = await asked(func() -> void: skills.show_bonus_picture({"id":world.active_skill_buffs["매직 마스터"].skill_id}, "AttackEffectSpriteID", target.global_position))
	check(shown.has(18951), "매직 마스터's normal attack: %s" % [shown])
	world.job_class = job_before
	world.active_skill_buffs = kept

## Pictures the pack holds only as a repeating flight still play once.
func flights() -> void:
	if not COOKED.available(): return
	var preview: Node2D = world.player.original_source_preview
	for sprite: int in [66, 2349, 2989, 20878, 23131, 23322, 24537, 25334, 26079, 27073, 27308, 28661, 28663]:
		var view: Node2D = preview._make_selected_current_source_effect(EFFECT.select_table_effect("SpriteGroupData", {"ID":sprite, "SpriteID":sprite}, "SpriteID", preview._reference_request_context), 0)
		if not check(view != null, "flight %d is drawn: %s" % [sprite, preview.source_effect_status.get("reason", "")]): continue
		check(view._playback_tracks.idle.loop == false, "flight %d plays once" % sprite)
		view.free()

## Elemental criticals by channel, and a card's skill awakening by deck and grade.
func criticals_and_cards() -> void:
	var combat: GDScript = preload("res://scripts/equipment523/combat.gd")
	var random := RandomNumberGenerator.new()
	var struck: Array = []
	check(combat.elemental_extra([{"equipment523_element_flat_water":10}], {}, random, 2.0, 0.0, 100.0, struck) == 20 and struck == ["water"], "a critical names its channel")
	struck.clear()
	check(combat.elemental_extra([{"equipment523_element_flat_water":10}], {}, random, 2.0, 0.0, 0.0, struck) == 10 and struck.is_empty(), "an ordinary hit names none")
	var sprites: Dictionary = {"fire":23543, "water":23545, "earth":23539, "wind":23541}
	for channel: String in combat.CHANNELS:
		var shown: Dictionary = await asked(func() -> void: PICTURES.elemental_critical(world, channel, world.player.global_position))
		check(shown.has(sprites[channel]), "%s critical: %s" % [channel, shown])
	for card: Array in [[1, 3, 16309], [2, 4, 16601], [1, 5, 16605], [2, 32, 16794], [1, 52, 24759], [98, 3, 24718], [98, 4, 24720], [98, 52, 26709]]:
		var shown: Dictionary = await asked(func() -> void: PICTURES.skill_awakening(world, {"BuffCardDeckID":card[0], "GradeID":card[1]}))
		check(shown.has(card[2]) or not COOKED.available() or world.player.original_source_preview.source_effect_status.get("reason") == "current523_item_effect_cooked_overlay_missing", "deck %d grade %d awakening: %s" % [card[0], card[1], shown])
		evidence["awaken_%d_%d" % [card[0], card[1]]] = shown.keys()
	check(PICTURES.awaken_row({"BuffCardDeckID":1, "GradeID":1}).is_empty(), "a grade without skill awakening has no picture")

func death() -> void:
	skills.status_pictures.lie_dead()
	var graves: Array = pictures().filter(func(node: Node) -> bool: return int(node._record.source_sprite_id) == 16065)
	check(graves.size() == 1, "the grave stands while the character is dead")
	skills.status_pictures.tick(0.1)
	check(pictures().all(func(node: Node) -> bool: return int(node._record.source_sprite_id) != 16065), "and goes when it is up again")
	var shown: Dictionary = await asked(func() -> void: PICTURES.revive(world))
	check(shown.has(227), "standing up again: %s" % [shown])
