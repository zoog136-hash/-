extends SceneTree
## Every learned active skill can be put on AUTO by pulling its quick slot
## down (user 2026-12-11: "액티브스킬을 눌러서 사용가능하고 내려서 자동사용되도록해").
## Locally designed attack/heal skills (파이어 볼, 콘 오브 콜드 ...) are cast by
## the AUTO combat passes on a real field monster under the original
## readiness (MP, cooldown, area target). An ON/OFF skill (트리플 애로우) is
## switched by the pull with the same cast as a tap; its slot shows its real
## state (no bow: stays OFF). Teleport/detect/stealth stay manual, and so do
## 매직 미러 and 도펠겡어 킹 (user 2026-12-25), whose materials AUTO would spend.
##   godot --headless --path . --script res://tests/quickslot_auto_active_skills_main_test.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("QUICKSLOT_AUTO_ACTIVE_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var ran: bool = not SOURCE.not_installed()
	if ran: await _runtime()
	print("QUICKSLOT_AUTO_ACTIVE_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "AUTO pull of active skills on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _learn(w: Node) -> void:
	var catalog = w.original_skills.catalog
	for record: Dictionary in catalog.class_records(): catalog.learned[str(record.id)] = maxi(1, int(catalog.learned.get(str(record.id), 0)))
	catalog.revision += 1
	w._rebuild_skill_record_index()

func _field(w: Node) -> bool:
	var by_rect: Dictionary = {}
	for slot: Dictionary in w.field_population.slots:
		var region: Dictionary = slot.region
		if not region.get("source_rect") is Rect2i or str(region.get("mode","")) == "boss": continue
		var rect: Rect2i = region.source_rect
		if rect.get_area() > 6000: continue
		by_rect[rect] = int(by_rect.get(rect,0)) + 1
	var busiest: Rect2i
	for rect: Rect2i in by_rect:
		if int(by_rect[rect]) > int(by_rect.get(busiest,0)): busiest = rect
	var cell: Vector2i = busiest.get_center() - w.field_map.coordinates.origin
	for r: int in range(0, 12):
		for dx: int in range(-r, r + 1):
			for dy: int in [-r, r]:
				var p: Vector2 = w.field_map.cell_to_world(cell + Vector2i(dx, dy))
				if w.field_map.walkable(p) and w.field_map.point_clear(p, 4.0) and not w.field_map.is_safe(p):
					w.player.global_position = p; w.player.clear_click_path(); w.combat_generation += 1
					return true
	return false

func _runtime() -> void:
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w)
	for i: int in 1500:
		if bool(w.get("current523_aden_play_active")): break
		await process_frame
	w.level = 90
	# The HP this level really has: every level-up gives 45 (_check_level_up).
	w.max_hp += 45 * 89
	w.hp = w.max_hp
	# ON/OFF skill: the pull switches it with the tap's cast; no bow keeps it OFF.
	if check(QA.enter_game(w, "요정"), "요정 entry"):
		for i: int in 10: await process_frame
		_learn(w)
		w._on_quickslot_assignment_requested(0, "skill", "트리플 애로우")
		check(w._quickslot_registration_error("skill_auto", "트리플 애로우").is_empty(), "트리플 애로우 accepts AUTO registration")
		check(w._quickslot_toggle_state(w._skill_record("트리플 애로우")) == 0, "트리플 애로우 starts OFF")
		w._on_quickslot_edit_requested("auto_on", 0, -1)
		for i: int in 10: await process_frame
		check(w._quickslot_toggle_state(w._skill_record("트리플 애로우")) == 0 and w.quickslots[0].get("auto") == false and w.effective_quickslots()[0].get("auto") == false,
			"without its weapon the pull keeps the original refusal and the slot shows OFF")
		evidence["triple_arrow_message"] = w.hud.message_label.text
		for name: String in ["텔레포트", "디텍션"]:
			check(not w._quickslot_registration_error("skill", name).is_empty() or not w._quickslot_auto_allowed({"kind":"skill","id":name}), name + " stays manual")
		for name: String in ["매직 미러", "도펠겡어 킹"]:
			check(not w._quickslot_auto_allowed({"kind":"skill","id":name}), name + " is cast by hand only")
	# AUTO local attack skills cast on a real field monster.
	if not check(QA.enter_game(w, "마법사"), "마법사 entry"): return
	for i: int in 10: await process_frame
	_learn(w)
	w.mp = 9999; w.max_mp = 9999
	for index: int in 2:
		var name: String = ["파이어 볼", "콘 오브 콜드"][index]
		w._on_quickslot_assignment_requested(index, "skill", name)
		w._on_quickslot_edit_requested("auto_on", index, -1)
		check(w.quickslots[index].get("auto") == true, name + " slot is on AUTO")
	if not check(_field(w), "standing in a field territory"): return
	var target: Node = null
	for frame: int in 900:
		w.hp = w._effective_max_hp()
		for mob: Node in w.monsters_root.get_children():
			if mob is TwilightMonster and not mob.dead and not mob.has_method("ai_user_id") and not str(mob.get_script().resource_path).contains("ai_user"): target = mob; break
		if target != null: break
		await process_frame
	if not check(target != null, "a field monster"): return
	var mp_before: int = w.mp
	var casts: int = 0
	for frame: int in 600:
		w.hp = w._effective_max_hp()
		if not is_instance_valid(target) or target.dead: break
		if frame % 20 == 0: w.player.global_position = target.global_position + Vector2(24, 0)
		if w.selected_monster != target: w._select_monster(target)
		if w._run_auto_combat_quickslots() or w._run_auto_area_quickslots(): casts += 1
		await process_frame
	evidence["casts"] = casts
	evidence["mp_used"] = mp_before - w.mp
	check(casts > 0 and mp_before > w.mp, "AUTO casts the local area skills with their MP cost (%d casts)" % casts)
	check(not w.death_recovery.blocked(), "the 마법사 lived through it")
	await _older_save(w)
	await _older_multi_shot(w)
	await _switches(w)
	w.queue_free()
	await process_frame

## A save file that still holds AUTO on the two hand-only skills, one of them on
## another class's slots: read back, only their mark is gone, also in the next file.
func _older_save(w: Node) -> void:
	if not check(QA.enter_game(w, "신성검사"), "신성검사 entry"): return
	for i: int in 10: await process_frame
	w.set_process(false)
	var catalog = w.original_skills.catalog
	_learn(w)
	catalog.learned[str(catalog.record_for("도펠겡어 킹").id)] = 1
	var slot: Callable = func(name: String, auto: bool) -> Dictionary: return {"kind":"skill", "id":name, "skill_id":str(catalog.record_for(name).id), "auto":auto}
	for job: String in ["신성검사", "암흑기사"]: w.ui_preferences.edited_quickslots[job] = true
	for i: int in w.quickslots.size(): w.quickslots[i] = {}
	w.quickslots[2] = slot.call("매직 미러", true)
	w.quickslots[3] = slot.call("세인트 스턴", true)
	catalog.class_slots["암흑기사"] = [slot.call("도펠겡어 킹", true)]
	check(w._save_game(true) == OK, "the older save is written")
	var file: Dictionary = _saved(w)
	check(file.quickslots[2].auto == true and file.original_skill_state.class_slots["암흑기사"][0].auto == true, "with both on AUTO")
	w.quickslots[2] = {}
	await w._load_game(true)
	check(w.job_class == "신성검사" and w.quickslots[2] == slot.call("매직 미러", false) and w.quickslots[3] == slot.call("세인트 스턴", true), "read back, 매직 미러 keeps its slot without AUTO, 세인트 스턴 its AUTO: %s" % [w.quickslots.slice(2, 4)])
	w._on_job_class_selected("암흑기사")
	check(w.quickslots[0] == slot.call("도펠겡어 킹", false), "and 도펠겡어 킹 on the 암흑기사's: %s" % w.quickslots[0])
	check(w._save_game(true) == OK and _saved(w).quickslots[0] == slot.call("도펠겡어 킹", false), "the next save too")

## 멀티 샷 was an attack without 정제석. A save from before its switch that has it
## on AUTO reads as ON and is told once, any other one as OFF; from then on it is
## the player's state that the file keeps.
const CARRIED := "멀티 샷이 정제석을 쓰는 방식으로 바뀌었습니다. 퀵슬롯에서 끌 수 있습니다."
func _older_multi_shot(w: Node) -> void:
	if not check(QA.enter_game(w, "총사"), "총사 entry"): return
	for i: int in 10: await process_frame
	w.set_process(false)
	_learn(w)
	var service = w.original_skills
	var catalog = service.catalog
	var id: String = str(catalog.record_for("멀티 샷").id)
	var record: Dictionary = w._skill_record("멀티 샷")
	var slot: Callable = func(auto: bool) -> Dictionary: return {"kind":"skill", "id":"멀티 샷", "skill_id":id, "auto":auto}
	# What the next frames in play show after a load.
	var told: Callable = func() -> int:
		var count: int = 0
		for i: int in 3:
			w.hud.message_label.text = ""
			service.original_procs.tick(0.0)
			count += int(w.hud.message_label.text == CARRIED)
		return count
	# `mine`: slot index -> AUTO on the class in play; `kept`: slots of a class.
	var older: Callable = func(job: String, mine: Dictionary, kept: Dictionary) -> void:
		w._on_job_class_selected(job)
		_learn(w)
		catalog.learned[id] = 1
		w.ui_preferences.edited_quickslots[job] = true
		for i: int in w.quickslots.size(): w.quickslots[i] = {}
		for i: int in mine: w.quickslots[i] = slot.call(mine[i])
		catalog.class_slots.clear()
		for other: String in kept: catalog.class_slots[other] = [{}, slot.call(kept[other])]
		service.toggles.erase(id)
		check(w._save_game(true) == OK and not _saved(w).original_combat_state.toggles.has(id), "an older save names no state")
	var last: int = w.quickslots.size() - 1
	for case: Array in [
			["on AUTO", "총사", {1:true}, {}, true],
			["on AUTO on the last page", "총사", {1:false, last:true}, {}, true],
			["on a slot, not on AUTO", "총사", {1:false}, {}, false],
			["on no slot", "총사", {}, {}, false],
			["on AUTO in an older copy of these slots", "총사", {1:false}, {"총사":true}, false],
			["on AUTO on the slots of another class", "마법사", {}, {"총사":true, "요정":false}, true],
			["on no AUTO of another class", "마법사", {}, {"총사":false}, false]]:
		older.call(case[1], case[2], case[3])
		await w._load_game(true)
		check(w.job_class == case[1] and w._quickslot_toggle_state(record) == int(case[4]), "멀티 샷 %s: %s" % [case[0], "ON" if case[4] else "OFF"])
		check(told.call() == int(case[4]), "%s: told %s" % [case[0], "once" if case[4] else "nothing"])
		if case[4]: check(_saved(w).original_combat_state.toggles.get(id) == true, "%s: what was told is saved by itself" % case[0])
		for i: int in case[2]: check(str(w.quickslots[i].get("skill_id", "")) == id and w.effective_quickslots()[i].auto == case[4], "%s: slot %d stays and shows it" % [case[0], i])
		check(w._save_game(true) == OK and _saved(w).original_combat_state.toggles.get(id) == case[4], "%s: the next save names it" % case[0])
		await w._load_game(true)
		check(w._quickslot_toggle_state(record) == int(case[4]) and told.call() == 0, "%s: the same again, in silence" % case[0])
	# Switched OFF by the player: OFF, though another slot still has its old mark.
	older.call("총사", {1:true, last:true}, {})
	await w._load_game(true)
	var ground: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(w, [Vector2(w.tile_size, 0)])
	if not check(ground.is_finite(), "outside the town, where no skill is switched on"): return
	w.player.global_position = ground
	for on: bool in [false, true, false]:
		w.skill_global_cooldown = 0
		w._on_quickslot_edit_requested("auto_on" if on else "auto_off", 1, -1)
		check(w._quickslot_toggle_state(record) == int(on), "pulled %s: %s" % ["ON" if on else "OFF", w.hud.message_label.text])
		check(w._save_game(true) == OK and _saved(w).quickslots[last].auto == true, "saved, the other slot as it was")
		await w._load_game(true)
		check(w._quickslot_toggle_state(record) == int(on) and w.effective_quickslots()[last].auto == on and told.call() == 0, "read back as the player left it, in silence: %s, %s, %s" % [on, service.toggles.get(id), w.effective_quickslots()[last]])
	# Learned with the switch: OFF, also when put on a slot as AUTO.
	service.toggles.erase(id)
	for i: int in w.quickslots.size(): w.quickslots[i] = {}
	catalog.class_slots.clear()
	w._on_quickslot_assignment_requested(2, "skill_auto", "멀티 샷")
	check(w.quickslots[2].auto == false, "a slot takes the state, not a mark: %s" % w.quickslots[2])
	check(w._save_game(true) == OK, "saved")
	await w._load_game(true)
	check(w._quickslot_toggle_state(record) == 0 and told.call() == 0, "newly learned it stays OFF")
	# Not learned: no state is written.
	older.call("총사", {}, {"마법사":true})
	catalog.learned.erase(id)
	catalog.revision += 1
	check(w._save_game(true) == OK, "saved without the skill")
	await w._load_game(true)
	check(not service.toggles.has(id) and told.call() == 0, "a character without the skill has no state")

## 샌드 스톰 and 슈퍼 소닉 are ON and 세라핌 OFF until the player switches them:
## in a save older than the switch, after a class change, and once switched it is
## the player's state that the file keeps.
func _switches(w: Node) -> void:
	var service = w.original_skills
	var catalog = service.catalog
	var ids: Dictionary = {}
	for name: String in ["샌드 스톰", "슈퍼 소닉", "세라핌"]: ids[name] = str(catalog.record_for(name).id)
	var states: Callable = func() -> Array: return ids.values().map(func(id: String) -> bool: return service.original_procs.is_on(id))
	var enter: Callable = func(job: String) -> void:
		w._on_job_class_selected(job)
		_learn(w)
		w._update_hud()
	enter.call("마검사")
	for id: String in ids.values(): service.toggles.erase(id)
	check(w.job_class == "마검사" and w._save_game(true) == OK, "a save from before the switch")
	var kept: Dictionary = _saved(w).original_combat_state.toggles
	check(not ids.values().any(func(id: String) -> bool: return kept.has(id)), "names none of the three")
	await w._load_game(true)
	check(states.call() == [true, true, false], "it reads as 샌드 스톰 ON, 슈퍼 소닉 ON, 세라핌 OFF: %s" % [states.call()])
	enter.call("신성검사")
	w._on_quickslot_assignment_requested(0, "skill", "세라핌")
	check(w.effective_quickslots()[0].get("auto") == false, "세라핌 newly learned shows OFF on its slot")
	var ground: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(w, [Vector2(w.tile_size, 0)])
	if not check(ground.is_finite(), "outside the town, where no skill is switched on"): return
	w.player.global_position = ground
	w.skill_global_cooldown = 0
	w._on_quickslot_edit_requested("auto_on", 0, -1)
	check(states.call() == [true, true, true] and w.effective_quickslots()[0].auto == true, "the pull turns it ON: %s" % w.hud.message_label.text)
	enter.call("마검사")
	w._on_quickslot_assignment_requested(0, "skill", "샌드 스톰")
	check(w.effective_quickslots()[0].auto == true, "샌드 스톰 shows ON")
	w.skill_global_cooldown = 0
	w._on_quickslot_edit_requested("auto_off", 0, -1)
	check(states.call() == [false, true, true], "샌드 스톰 pulled OFF, the others stay: %s" % [states.call()])
	check(w._save_game(true) == OK, "saved")
	await w._load_game(true)
	check(states.call() == [false, true, true] and w.effective_quickslots()[0].auto == false, "read back as the player left them: %s" % [states.call()])
	enter.call("신성검사")
	check(states.call() == [false, true, true], "and through a class change")

func _saved(w: Node) -> Dictionary:
	if w.background_save_pending(): w._finish_background_save(true)
	return JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
