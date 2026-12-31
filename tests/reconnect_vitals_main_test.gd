extends SceneTree
## Reconnecting took HP and MP away (user 2026-12-31). A saved buff that is not
## a skill of its own, as every "(발동)" proc buff, is dropped while the save is
## read; that cut HP and MP to the maximum known then, before the cards, the
## collections and the equipment were back (35284 -> 5717 HP here).
## Actual Main: a level 88 elf whose maximum is far above the base saves and is
## opened again by a new Main, through the paused Loading start and in place.
## `-- --vitals-keep` leaves the saved game and `-- --vitals-open` only opens it
## (a real new process).
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const CLASSES = preload("res://scripts/characters/class_catalog.gd")
const PROC := "시험 스킬 (발동)"
const POTION := "시험 최대치 물약"
var world: Node
var character: String = ""
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RECONNECT_VITALS_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func disk() -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string(ACCOUNT.DEFAULT_PATH))
func vitals() -> Array: return [world.hp, world.mp]
func highest() -> Array: return [world._effective_max_hp(), world._effective_max_mp()]

func open(loading: bool = false) -> void:
	var store: RefCounted = ACCOUNT.new()
	check(store.open().get("ok", false) and store.select_character(character).get("ok", false), "the character is selected")
	# The Loading screen pauses the tree and World then loads over many frames.
	var overlay := Node.new()
	if loading:
		overlay.add_to_group("twilight_loading")
		overlay.process_mode = Node.PROCESS_MODE_ALWAYS
		root.add_child(overlay)
		paused = true
	world = load("res://Main.tscn").instantiate()
	world.set_process(false)
	root.add_child(world)
	current_scene = world
	if loading:
		var until: int = Time.get_ticks_msec() + 180000
		while not world._boot_loading_finished and Time.get_ticks_msec() < until: await process_frame
		check(world._boot_loading_finished, "the paused start finishes")
		paused = false
		overlay.free()
	world.set_process(false)
	world.player.set_physics_process(false)
	world.save_timer = -1000000.0
	if PRESENCE.definitions(): await QA.wait_for_aden_source(self, world)
	await frames()

func leave() -> void:
	world._finish_background_save(true)
	current_scene = null
	world.queue_free()
	world = null
	await frames(6)
	ACCOUNT.session.clear()

## Saves with a proc buff worn, then opens the save again.
func again(label: String, loading: bool = false) -> void:
	world.active_skill_buffs[PROC] = {"remaining": 30.0, "skill_id": "", "skill_stats": {}, "stealth": false, "break_on_damage": false}
	check(world._save_game_durable(true) == OK, label + ": saved")
	world._finish_background_save(true)
	check(disk().active_skill_buffs.has(PROC), label + ": the save holds the proc buff")
	await leave()
	await open(loading)

func strong() -> void:
	world.level = 88
	world.exp_need = world.EXP_PROGRESSION.table_requirement(88)
	world.max_hp = 4217
	world.max_mp = 852
	world.card_draw_fusion.grant_full_collection_for_playtest(10)
	world.card_collections.restore_from_owned()
	world._invalidate_equipment_static()
	for category: String in ["변신", "성물"]:
		var best: Dictionary = {}
		for row: Dictionary in world.catalog_db.get(category, []):
			if float(row.get("hpFlat", 0)) + float(row.get("hpPct", 0)) * 10000.0 > float(best.get("hpFlat", 0)) + float(best.get("hpPct", 0)) * 10000.0: best = row
		if not best.is_empty(): world._equip_catalog(category, best)
	world.active_item_buffs[POTION] = {"remaining": 1500.0, "duration": 1800.0, "hp_flat": 500, "mp_flat": 200, "group": "reconnect_vitals_test"}
	world._update_hud()
	await frames()
	world.hp = world._effective_max_hp()
	world.mp = world._effective_max_mp()

func run() -> void:
	var ran: bool = PRESENCE.definitions()
	if ran: await play()
	if is_instance_valid(world): await leave()
	print("RECONNECT_VITALS_RESULT ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, ran, "cards and collections on actual Main")))
	quit(0 if failures.is_empty() else 1)

## 블레스드 아머 is one row of 마법사, 요정 and 신성검사 whose first class is
## 마법사: an elf lost it on every reconnect.
func shared_buff(full: Array) -> void:
	var skills: Object = world.original_skills
	var shared: Dictionary = {}
	for row: Dictionary in skills.catalog.records:
		if str(row.name) == "블레스드 아머" and (row.get("classes", []) as Array).has("요정"): shared = row
	if not check(not shared.is_empty() and shared["class"] != "요정", "블레스드 아머 is shared and not named after the elf: %s" % [shared.get("classes", [])]): return
	skills.catalog.learned[str(shared.id)] = 1
	skills.apply_buff(skills.catalog.resolve(shared))
	if not check(world.active_skill_buffs.has("블레스드 아머"), "블레스드 아머 is worn"): return
	var left: float = float(world.active_skill_buffs["블레스드 아머"].remaining)
	world.hp = full[0]
	world.mp = full[1]
	check(world._save_game_durable(true) == OK, "saved with 블레스드 아머")
	await leave()
	await open()
	var kept: Dictionary = world.active_skill_buffs.get("블레스드 아머", {})
	check(not kept.is_empty() and float(kept.remaining) <= left and float(kept.remaining) > left - 30.0, "블레스드 아머 goes on after a reconnect: %s of %s s" % [kept.get("remaining"), left])
	check(vitals() == full, "with it HP and MP stay: %s of %s" % [vitals(), full])
	# Another class's own skill still goes.
	for row: Dictionary in skills_of(["기사"]):
		world.active_skill_buffs[str(row.name)] = {"remaining": 30.0, "skill_id": str(row.id), "skill_stats": {}}
		check(world._prune_active_skill_buffs_for_current_job() and not world.active_skill_buffs.has(str(row.name)), "a 기사 skill is no elf's: %s" % row.name)
		break

func skills_of(classes: Array) -> Array:
	return world.original_skills.catalog.records.filter(func(row: Dictionary) -> bool: return row.get("classes", [row.get("class")]) == classes and not world._is_passive_skill(row))

## Both are filled to the maximum with everything worn.
func level_up() -> void:
	var level: int = world.level
	world.hp = 100
	world.mp = 100
	world.experience = world.exp_need
	world._check_level_up()
	check(world.level == level + 1 and vitals() == highest() and world.mp > world.max_mp + 500, "a level up fills HP and MP to the worn maximum: %s of %s, base MP %d" % [vitals(), highest(), world.max_mp])
	world.level = level
	world.experience = 0
	world.exp_need = world.EXP_PROGRESSION.table_requirement(level)
	world.max_hp -= 45
	world.max_mp -= 9
	world.attack_power -= 2
	world.defense -= 1
	world._invalidate_equipment_static()

func play() -> void:
	if "--vitals-open" in OS.get_cmdline_user_args():
		var saved: Dictionary = disk()
		character = str(saved.character_account.selected)
		await open(true)
		evidence["new_process"] = {"saved": [int(saved.hp), int(saved.mp)], "opened": vitals(), "maximum": highest()}
		check(vitals() == [int(saved.hp), int(saved.mp)] and vitals() == highest(), "a new process opens with the saved HP and MP: %s" % evidence.new_process)
		return
	if not check(not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "isolated user directory"): return
	var classes: RefCounted = CLASSES.new()
	var store: RefCounted = ACCOUNT.new()
	if not check(classes.configure() and store.open().get("ok", false), "the account opens"): return
	var made: Dictionary = store.create_character("접속요정", 2, 2, classes)
	var other: Dictionary = store.create_character("다른기사", 1, 1, classes)
	if not check(made.get("ok", false) and other.get("ok", false), "two characters"): return
	character = str(made.id)
	await open()
	await strong()
	var full: Array = vitals()
	check(world.job_class == "요정" and full[0] > world.max_hp + 5000 and full[1] > world.max_mp + 500, "the maximum is far above the base: %s" % [full])
	if "--vitals-keep" in OS.get_cmdline_user_args():
		world.active_skill_buffs[PROC] = {"remaining": 30.0, "skill_id": "", "skill_stats": {}, "stealth": false, "break_on_damage": false}
		check(world._save_game_durable(true) == OK, "saved for a new process")
		return
	await again("full")
	evidence["full"] = {"saved": full, "opened": vitals(), "maximum": highest()}
	check(vitals() == full and highest() == full, "full stays full: %s" % evidence.full)
	await again("Loading", true)
	check(vitals() == full, "also through the paused Loading start: %s of %s" % [vitals(), full])
	# 불러오기 in the running game.
	world.active_skill_buffs[PROC] = {"remaining": 30.0, "skill_id": "", "skill_stats": {}, "stealth": false, "break_on_damage": false}
	check(world._save_game_durable(true) == OK, "saved in place")
	world.hp = 10
	world.mp = 10
	world._load_game(true)
	await QA.wait_for_aden_source(self, world)
	await frames()
	check(vitals() == full, "a load in the running game: %s of %s" % [vitals(), full])
	# A partly empty character is not healed.
	world.hp = full[0] - 2345
	world.mp = 777
	await again("hurt")
	check(vitals() == [full[0] - 2345, 777], "a hurt character keeps the saved numbers: %s" % [vitals()])
	# The other character in between.
	world.hp = full[0]
	world.mp = full[1]
	check(world._save_game_durable(true) == OK, "saved before the other character")
	var elf: String = character
	await leave()
	character = str(other.id)
	await open()
	check(world.job_class == "기사" and vitals()[0] <= highest()[0], "the other character has its own: %s" % [vitals()])
	check(world._save_game_durable(true) == OK, "the other character saves")
	await leave()
	character = elf
	await open()
	check(vitals() == full, "back on the first character: %s of %s" % [vitals(), full])
	await shared_buff(full)
	level_up()
	world.hp = full[0]
	world.mp = full[1]
	# A buff that ran out while the game was closed takes its part with it.
	world.active_item_buffs[POTION]["source_buff_delete_at"] = Time.get_unix_time_from_system() + 0.5
	check(world._save_game_durable(true) == OK, "saved with a buff about to end")
	await leave()
	await create_timer(0.8).timeout
	await open()
	evidence["buff_ended"] = {"saved": full, "opened": vitals(), "maximum": highest()}
	check(not world.active_item_buffs.has(POTION) and highest()[0] < full[0] and highest()[1] < full[1] and vitals() == highest(), "only what the ended buff gave is gone: %s" % evidence.buff_ended)
	# The dead stay dead.
	world.hp = 0
	world.death_recovery.begin_death("reconnect")
	await again("dead")
	check(world.hp == 0 and world.death_recovery.blocked(), "a dead character opens dead: HP %d" % world.hp)
