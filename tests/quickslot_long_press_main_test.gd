extends "res://tests/original_proc_main_base.gd"
## A long press on a quick slot, one after another on the same slot: an ordinary
## skill, 라그나로크 (let go to charge), 매지컬 샷 (charges while held) and a refused
## 매지컬 샷. Their hold states must not be taken for each other: no script error,
## no cast that was not asked for, also with a second finger, after the finger
## left the slot and when the app goes to the back.
const GUNNER = preload("res://scripts/skills/gunner_spells523.gd")
const RAGNAROK = "라그나로크"
const PLAIN = "썬더 스턴"
var current_job: String = "뇌신"
var held: String = "창"
var errors := ScriptErrors.new()
var at: Vector2
var place: Vector2
const CHARGING := 18004 # 차징 샷

class ScriptErrors extends Logger:
	var lines: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, error_type: int, _traces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT: lines.append("%s:%d %s" % [file, line, rationale if not rationale.is_empty() else code])

func job() -> String: return current_job
func marker() -> String: return "QUICKSLOT_LONG_PRESS"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held, "attackRangeCells":10}

func cases() -> void:
	OS.add_logger(errors)
	place = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(150, 0)], 25)
	if not check(place.is_finite(), "a place outside the towns"): return
	# Each kind right after each other one.
	for name: String in [PLAIN, RAGNAROK, "매지컬 샷", "거절된 매지컬 샷", RAGNAROK, "매지컬 샷", PLAIN, "거절된 매지컬 샷", PLAIN]:
		for way: String in ["let go", "second finger", "off the slot", "app to the back"]: await long_press(name, way)
	await stage_picture()
	await stage_scene()
	for way: String in ["let go", "off the slot", "app to the back"]: await plate_guard(way)
	await charge_time("골든 플레이트", "광전사", "도끼")
	await charge_time(RAGNAROK, "뇌신", "창")
	OS.remove_logger(errors)

## 다크 디멘션 can be pressed once more to go back (89262, IconID 89002): the slot
## shows that picture, without the reuse beneath it, until the way back is gone.
func stage_picture() -> void:
	const NAME := "다크 디멘션"
	const BACK := 89262
	const VIEW := preload("res://scripts/ui/original_ui/source_main_quickslot_view.gd")
	current_job = "암흑기사"
	held = "한손검"
	world.player.global_position = place
	prepare([NAME])
	catalog.revision += 1
	world.pending_attack.clear()
	world.player.cancel_attack()
	var record: Dictionary = catalog.record_for(NAME)
	var id: String = str(record.id)
	var visible: int = 2
	world.quickslots[world.hud.quickslot_index(visible)] = {"kind":"skill", "id":NAME, "skill_id":id}
	world._publish_player_quickslot_hud()
	for frame: int in 4: await process_frame
	var view: RefCounted = world.hud.original_main_ui_controller._quickslot_view
	if not check(view != null and view.is_open(), "the original quick slots are open"): return
	var slot: Node2D = view._hits[visible].native_slot_scene
	var picture := func() -> Texture2D: return slot.source_nodes[VIEW.ICON].get_meta("source_sprite").texture
	var shade := func() -> bool: return slot.source_nodes[VIEW.Bindings.COOLDOWN_SHADE].visible
	var own: Texture2D = picture.call()
	view._stage_visuals[BACK] = view._bindings.stage_visual(BACK)
	var back: Texture2D = preload("res://scripts/ui/original_ui/source_asset_pixels.gd").consume_owner_result(view._stage_visuals[BACK]).get("texture")
	if not check(own != null and back != null and own != back, "both pictures are there"): return
	var skill: Dictionary = catalog.resolve(catalog.by_id[id])
	world.skill_cooldowns[str(record.name)] = 30.0
	view.refresh()
	check(picture.call() == own and shade.call(), "without a stage the slot shows the skill and its reuse")
	skills._leave_mark(skill, place)
	view.refresh()
	check(picture.call() == own, "the picture waits for the way back to be ready")
	skills.stages[id].warm = 0.0
	view.refresh()
	check(picture.call() == back and not shade.call() and not slot.source_nodes[VIEW.Bindings.COOLDOWN].visible, "an open stage shows its own picture and no reuse")
	view.refresh()
	check(picture.call() == back and view._hits[visible].native_slot_scene == slot, "the slot is not built again")
	skills.stages.clear()
	view.refresh()
	check(picture.call() == own and shade.call(), "and the skill's own again afterwards")
	world.skill_cooldowns.erase(str(record.name))

## 브레스 스턴's own icon is an animated scene: 체인 그랩 covers it, and the same
## scene goes on afterwards.
func stage_scene() -> void:
	const NAME := "브레스 스턴"
	const VIEW := preload("res://scripts/ui/original_ui/source_main_quickslot_view.gd")
	current_job = "투사"
	held = "격투"
	prepare([NAME])
	catalog.revision += 1
	world._invalidate_equipment_static()
	var id: String = str(catalog.record_for(NAME).id)
	world.quickslots[world.hud.quickslot_index(2)] = {"kind":"skill", "id":NAME, "skill_id":id}
	world._publish_player_quickslot_hud()
	for frame: int in 30: await process_frame
	var view: RefCounted = world.hud.original_main_ui_controller._quickslot_view
	var slot: Node2D = view._hits[2].native_slot_scene
	var icon: Node2D = slot.source_nodes[VIEW.ICON]
	var scene: Dictionary = slot.bound_source_scene(VIEW.ICON)
	if not check(scene.ok and scene.player.visible, "its icon is a scene"): return
	var took: Array = []
	for round: int in 3:
		skills._open_stage(catalog.resolve(catalog.by_id[id]), 66753, [], true, 5.0)
		skills.stages[id].warm = 0.0
		view.refresh()
		check(icon.visible and icon.get_meta("source_sprite").texture != null and not scene.player.visible and not scene.player.can_process(), "체인 그랩 covers it")
		skills.stages.clear()
		var before: int = Time.get_ticks_usec()
		view.refresh()
		took.append(Time.get_ticks_usec() - before)
		check(slot.bound_source_scene(VIEW.ICON).get("player") == scene.player and scene.player.visible and scene.player.can_process() and icon.visible and icon.get_meta("source_sprite").texture == null, "and the same scene goes on")
	evidence["the scene again, us"] = took

## A charge lasts FinalStepMaxStepTime after its step; the pick-up of a slot
## (2 s elsewhere) waits for it.
func charge_time(name: String, job_name: String, weapon_name: String) -> void:
	current_job = job_name
	held = weapon_name
	for entry: Array in [[2.4, true], [3.7, false]]:
		world.player.global_position = place
		prepare([name])
		catalog.revision += 1
		world._invalidate_equipment_static()
		world.pending_attack.clear()
		world.player.cancel_attack()
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0
		world.mp = 5000
		world.hp = world._effective_max_hp()
		var record: Dictionary = catalog.record_for(name)
		for item: String in catalog.resolve(record).get("items", {}): world.inventory[item] = 100000
		world.quickslots[world.hud.quickslot_index(2)] = {"kind":"skill", "id":name, "skill_id":str(record.id)}
		world._publish_player_quickslot_hud()
		for frame: int in 4: await process_frame
		var target: TwilightMonster = spawn(Vector2(40, 0))
		world.selected_monster = target
		var control: Control = world.hud.original_quickslot_control(2)
		at = control.get_global_transform_with_canvas() * (control.size * 0.5)
		check(is_equal_approx(skills.class_extras.charge_limit(str(record.id)), 3.5), name + ": 0.5 s and 3 s of its rows")
		touch(at, true)
		await rest(entry[0])
		var pointer: Node = world.hud.pointer_transfer
		check((pointer.mode == "pending") == entry[1] and (pointer.mode == "drag") != entry[1], "%s held %.1f s: %s" % [name, entry[0], pointer.mode])
		check(entry[1] or skills.class_extras.guard.is_empty(), name + ": no resistance once the slot is picked up")
		touch(at, false)
		await rest(0.05)
		var paid: bool = float(world.skill_cooldowns.get(name, 0)) > 0.0
		check(paid == entry[1], "%s held %.1f s: cast %s, %s" % [name, entry[0], paid, world.hud.message_label.text])
		if entry[1]: check(bool(world.pending_attack.get("original_skill", world.pending_attack.get("area_skill", {})).get("charged523", false)), name + ": charged")
		world.pending_attack.clear()
		world.player.cancel_attack()
		target.free()

## 골든 플레이트 held past its step gives stun and fear resistance (ChargeBonus 192,
## trigger 1) for as long as the finger rests on the slot.
func plate_guard(way: String) -> void:
	const NAME := "골든 플레이트"
	current_job = "광전사"
	held = "도끼"
	world.player.global_position = place
	prepare([NAME])
	catalog.revision += 1
	world._invalidate_equipment_static()
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.skill_cooldowns.clear()
	world.quickslots[world.hud.quickslot_index(2)] = {"kind":"skill", "id":NAME, "skill_id":str(catalog.record_for(NAME).id)}
	world._publish_player_quickslot_hud()
	for frame: int in 4: await process_frame
	var control: Control = world.hud.original_quickslot_control(2)
	at = control.get_global_transform_with_canvas() * (control.size * 0.5)
	var known: int = errors.lines.size()
	var stats := func() -> Array: return [world._stun_resistance_stat(), world._fear_resistance_stat()]
	var before: Array = stats.call()
	touch(at, true)
	await rest(0.25)
	check(stats.call() == before, way + ": no resistance before the charge is reached")
	await rest(0.6)
	check(stats.call() == before.map(func(value: int) -> int: return value + 10), way + ": +10 while it is held: %s, %s" % [before, stats.call()])
	# Not while letting go would cast nothing.
	world.skill_cooldowns[NAME] = 9.0
	check(stats.call() == before, way + ": none during the reuse")
	world.skill_cooldowns.clear()
	var mp: int = world.mp
	world.mp = 0
	check(stats.call() == before, way + ": none without MP")
	world.mp = mp
	held = "활" # WeaponGroup 241 is axe and spear
	world.equipped_items = {"weapon":weapon()}
	world._invalidate_equipment_static()
	check(not catalog.enabled(catalog.record_for(NAME)) and stats.call() == before, way + ": none with another weapon")
	held = "도끼"
	world.equipped_items = {"weapon":weapon()}
	world._invalidate_equipment_static()
	if way == "off the slot":
		var move := InputEventScreenDrag.new()
		move.position = at + Vector2(0, -160)
		move.relative = Vector2(0, -160)
		root.push_input(move, true)
	elif way == "app to the back": world.hud.pointer_transfer.cancel()
	if way == "let go": touch(at, false)
	await rest(0.05)
	check(stats.call() == before, way + ": gone with the press")
	touch(at, false)
	check(errors.lines.size() == known, "%s: no script error: %s" % [way, errors.lines.slice(known, known + 2)])
	world.pending_attack.clear()
	world.player.cancel_attack()

func magic() -> String: return GUNNER.skill_id(GUNNER.MAGIC)

func arrange(name: String) -> void:
	var gunner_case: bool = name.contains("매지컬 샷")
	current_job = "총사" if gunner_case else "뇌신"
	held = "라이플" if gunner_case else "창"
	world.player.global_position = place
	prepare([] if gunner_case else [RAGNAROK, PLAIN])
	if gunner_case:
		for spell: int in [GUNNER.MAGIC, GUNNER.STUN]: catalog.learned[GUNNER.skill_id(spell)] = 1
		catalog.learned[catalog.source523.record_for_spell(CHARGING)] = 1
		world._invalidate_equipment_static()
	catalog.revision += 1
	skills.gunner.drop_charge()
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.skill_global_cooldown = 0
	world.mp = 5000
	world.hp = world._effective_max_hp()
	for item: String in ["명예 코인", "마력의 돌"]: world.inventory[item] = 100000
	var id: String = magic() if gunner_case else str(catalog.record_for(name).id)
	for item: String in catalog.resolve(catalog.by_id[id]).get("items", {}): world.inventory[item] = 100000
	var visible: int = 2
	var slot: int = world.hud.quickslot_index(visible)
	world.quickslots[slot] = {"kind":"skill", "id":str(catalog.by_id[id].name), "skill_id":id}
	world._publish_player_quickslot_hud()
	for frame: int in 4: await process_frame
	var control: Control = world.hud.original_quickslot_control(visible)
	at = control.get_global_transform_with_canvas() * (control.size * 0.5)
	if name.begins_with("거절된"): return # nobody to shoot at
	var target: TwilightMonster = spawn(Vector2(150, 0))
	target.armor_class = 100
	target.monster_level = 90
	world.selected_monster = target

func touch(point: Vector2, down: bool, finger: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = point
	event.pressed = down
	root.push_input(event, true)

func rest(seconds: float) -> void:
	var before: int = Time.get_ticks_usec()
	var end: int = before + int(seconds * 1000000.0)
	while Time.get_ticks_usec() < end:
		await process_frame
		skills.tick((Time.get_ticks_usec() - before) / 1000000.0)
		before = Time.get_ticks_usec()

func long_press(name: String, way: String) -> void:
	await arrange(name)
	var label: String = "%s, %s" % [name, way]
	var known: int = errors.lines.size()
	var pointer: Node = world.hud.pointer_transfer
	touch(at, true)
	await rest(0.9)
	check(world.pending_attack.is_empty(), label + ": nothing is cast while it is held")
	check((not skills.gunner._charge.is_empty()) == (name == "매지컬 샷"), label + ": 매지컬 샷 alone charges")
	check((pointer.hint.visible and pointer.hint.text.contains("차징")) == (name == RAGNAROK), label + ": 라그나로크 alone shows its hint")
	match way:
		"second finger":
			var other: Vector2 = root.get_visible_rect().size * 0.5
			touch(other, true, 1)
			await rest(0.1)
			touch(other, false, 1)
		"off the slot":
			var move := InputEventScreenDrag.new()
			move.position = at + Vector2(0, -160)
			move.relative = Vector2(0, -160)
			root.push_input(move, true)
			await rest(0.1)
		"app to the back": pointer.notification(NOTIFICATION_APPLICATION_PAUSED)
	touch(at + Vector2(0, -160) if way == "off the slot" else at, false)
	await rest(0.1)
	var cast: Dictionary = world.pending_attack.get("original_skill", {})
	if way == "let go":
		check(cast.is_empty() == (name in [PLAIN, "거절된 매지컬 샷"]), "%s: cast %s, %s" % [label, cast.get("name", "none"), world.hud.message_label.text])
		if name == RAGNAROK: check(bool(cast.get("charged523", false)), label + ": charged")
	elif way == "off the slot": check(cast.is_empty(), label + ": no cast")
	check(pointer.pointer == -2 and skills.gunner._charge.is_empty() and not pointer.hint.visible, label + ": the press is over")
	check(errors.lines.size() == known, "%s: no script error: %s" % [label, errors.lines.slice(known, known + 2)])
	world.pending_attack.clear()
	world.player.cancel_attack()
	await rest(0.05)
