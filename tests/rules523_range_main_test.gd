extends "res://tests/original_proc_main_base.gd"
## The worn 변신's original attack-range cap (BonusType 642 MaxAttackRange) on
## actual Main: every card and class row gives its own original value, a weapon
## reaches no further than the cap, 변신 무관 passives (8912) lift it, a saved
## form is capped after a restart, and AUTO and the attack button walk to the
## capped distance and hit there.
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const POSITIONS = preload("res://tests/active_source_test_positions.gd")
const AMMO = preload("res://scripts/loot/patch523_ammo.gd")
const BASE = preload("res://scripts/lineagem_base508.gd")
const CARDS = preload("res://scripts/card_draw_fusion.gd")
## Original ItemClass: 오크족 창, 사냥꾼의 라이플, 오크족 활, 대검.
const SPEAR := 329
const RIFLE := 96364
const BOW := 331
const GREAT_SWORD := 250
const CHAIN_SWORD := 113462
const SCYTHE := 185764
const RUNE_SWORD := 290812
## Original BuffCard: 버그베어 1, 해골 창병 3, 오크 궁수 (none), 해방된 할파스 (3, 다크엘프 2), 신화변신.
const BUGBEAR := 52
const SKELETON_SPEAR := 72
const ORC_ARCHER := 66
const HALPAS := 24504
const MYTH := 11152
var ground: Vector2

func job() -> String: return "기사"
func marker() -> String: return "RULES523_RANGE"

func run() -> void:
	if PRESENCE.absent(self, "RULES523_RANGE_RESULT", "original forms and weapons on actual Main"): return
	await enter()
	original_values()
	worn_weapons()
	forms()
	passives()
	only_on_change()
	await walks_and_hits()
	await saved_form()
	print("RULES523_RANGE_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	world.queue_free()
	for i: int in 4: await process_frame
	quit(0 if failures.is_empty() else 1)

func enter() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	for i: int in 6: await process_frame
	check(QA.enter_game(world, "기사"), "character ready")
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000.0
	world.background_transactions_enabled = false
	world.field_population.set_process(false)
	world.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	skills = world.original_skills
	catalog = skills.catalog

## The cap the original rows give one BuffClass, 0 without a row.
func original_cap(buff_id: int) -> int:
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff_id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if int(bonus.BonusTypeID) == 642: return int(bonus.Value)
	return 0

func card(id: int) -> Dictionary:
	for row: Dictionary in world.catalog_db["변신"]:
		if int(row.get("source_card_id", 0)) == id: return row
	return {}

## A form through the card window's own path.
func transform(id: int) -> void:
	if id == 0:
		world._equip_catalog("변신", {})
		return
	var record: Dictionary = card(id)
	world.card_draw_fusion.owned["변신"][CARDS.card_id(record)] = true
	world._equip_catalog("변신", record)
	check(int(world.equipped_catalog["변신"].get("source_card_id", 0)) == id, "form %d worn" % id)

func be(name: String, weapon_id: int, learned: Array = [], gender: int = 1) -> void:
	world.job_class = name
	world.level = 90
	world.source_gender_id = gender
	world._sync_card_class_variant()
	catalog.learned.clear()
	for skill: String in learned: catalog.learned[str(catalog.record_for(skill).id)] = 1
	world.active_skill_buffs.clear()
	hold(weapon_id)

## The weapon as a physical original item, worn by the normal equip path.
func hold(id: int) -> void:
	world.inventory = {}
	world.item_instances = {}
	world.equipped_items = world._empty_equipment_slots()
	var staged: Dictionary = INVENTORY.stage(world, [{"item_class_id":id, "amount":1, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok", false), "weapon %d granted: %s" % [id, staged.get("reason", "")]): return
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	for uid: String in world.item_instances: world._equip_or_acquire_item(world.item_instances[uid].record, false, uid)
	if (world.equipped_items["weapon"] as Dictionary).is_empty():
		# Class or level of this one item: worn directly, the range rule is the same.
		for uid: String in world.item_instances:
			world.equipped_items["weapon"] = world.item_instances[uid].record.duplicate(true)
			world.equipped_items["weapon"]["instance_id"] = uid
	world._invalidate_equipment_static()

func reach() -> int: return world._current_attack_range_cells()

func original_values() -> void:
	var counts: Dictionary = {}
	var limit: Variant = world.get("transform_range_limit")
	if not check(limit != null, "the form's attack-range cap is read"): return
	var saved: Array = [BASE.character_class_id, BASE.character_gender_id]
	for record: Dictionary in world.catalog_db["변신"]:
		var raw: Dictionary = SOURCE.row("BuffCard", int(record.source_card_id))
		var rows: Array = [{"ClassID":0, "Gender":0, "BuffClassID":raw.BuffClassID}]
		if raw.ClassifiedByClass == true: rows.append_array(SOURCE.related("BuffCardByClass", "BuffCardID", int(raw.ID)))
		for row: Dictionary in rows:
			BASE.set_character_context(int(row.ClassID), int(row.Gender))
			var wanted: int = original_cap(int(row.BuffClassID))
			var got: int = limit.of_record(BASE.canonical(record))
			var key: String = "%s:%d" % ["card" if int(row.ClassID) == 0 else "class_row", wanted]
			counts[key] = int(counts.get(key, 0)) + 1
			if got != wanted: check(false, "%s %s: %d, original %d" % [record.name, [row.ClassID, row.Gender], got, wanted])
	BASE.set_character_context(saved[0], saved[1])
	evidence["original_caps"] = counts
	check(int(counts.get("card:1", 0)) > 100 and int(counts.get("class_row:2", 0)) > 0 and int(counts.get("class_row:3", 0)) > 0, "cards and class rows with a cap: %s" % counts)

## Evidence only: the reach of a normally worn weapon without a form next to
## its original WeaponType.AttackRange. The base range is not this check's rule.
func worn_weapons() -> void:
	transform(0)
	var rows: Array = []
	for row: Array in [["기사", SPEAR, 4], ["기사", GREAT_SWORD, 7], ["투사", CHAIN_SWORD, 11], ["사신", SCYTHE, 84], ["마검사", RUNE_SWORD, 102], ["요정", BOW, 3], ["총사", RIFLE, 34]]:
		be(row[0], row[1])
		rows.append([row[0], str(world.equipped_items["weapon"].get("name", "")), reach(), int(SOURCE.row("WeaponType", row[2]).AttackRange)])
	evidence["reach_without_form_and_original"] = rows
	var local: int = 0
	var native: int = 0
	for item: Variant in world.catalog_db.get("아이템", []):
		if not item is Dictionary or str(item.get("slot", "")) != "weapon": continue
		if AMMO.weapon_type(item).is_empty(): local += 1
		else: native += 1
	evidence["catalog_weapons"] = {"original_range":native, "local_range":local}

func forms() -> void:
	var table: Array = []
	for row: Array in [
		# class, weapon, card, gender, original cap (0: none, or a shooting weapon)
		["기사", SPEAR, BUGBEAR, 1, 1], ["기사", SPEAR, SKELETON_SPEAR, 1, 3], ["기사", GREAT_SWORD, BUGBEAR, 1, 1], ["기사", SPEAR, HALPAS, 1, 3],
		["투사", CHAIN_SWORD, BUGBEAR, 1, 1], ["투사", CHAIN_SWORD, SKELETON_SPEAR, 1, 3], ["사신", SCYTHE, BUGBEAR, 1, 1], ["사신", SCYTHE, SKELETON_SPEAR, 1, 3], ["사신", SCYTHE, HALPAS, 1, 3],
		# 해방된 할파스: the 다크엘프 row says 2, the card itself 3.
		["다크엘프", SCYTHE, HALPAS, 1, 2], ["다크엘프", SCYTHE, HALPAS, 2, 2],
		# 신화변신: only the class rows of 사신, 뇌신 and 마검사 have a cap.
		["뇌신", SPEAR, MYTH, 1, 2], ["기사", SPEAR, MYTH, 1, 0], ["마검사", RUNE_SWORD, BUGBEAR, 1, 1],
		# Shooting weapons keep their range, with or without a row.
		["요정", BOW, ORC_ARCHER, 1, 0], ["요정", BOW, HALPAS, 1, 0], ["총사", RIFLE, HALPAS, 1, 0]]:
		transform(0)
		be(row[0], row[1], [], row[3])
		var before: int = reach()
		transform(row[2])
		var wanted: int = before if row[4] == 0 else mini(before, row[4])
		table.append([row[0], str(world.equipped_items["weapon"].get("name", "")), str(card(row[2]).name), before, reach()])
		check(reach() == wanted, "%s item %d as %s: %d -> %d, original cap %d" % [row[0], row[1], card(row[2]).name, before, reach(), row[4]])
		check(int(world._character_stats_snapshot().weapon_range_cells) == reach(), "the character window shows it")
	evidence["forms"] = table

## 변신 무관 (IgnoreMaxAttackRange 8912).
func passives() -> void:
	for row: Array in [["마검사", RUNE_SWORD, ["룬 마스터리"], 102, true], ["마검사", SPEAR, ["룬 마스터리"], 4, false], # its buff names the rune sword
		["투사", CHAIN_SWORD, ["체인소드 마스터리"], 11, false], ["투사", CHAIN_SWORD, ["체인소드 마스터리", "체인소드 마스터리 (임팩트)"], 11, true],
		["기사", SPEAR, ["소드 마스터리"], 4, false], ["기사", GREAT_SWORD, ["소드 마스터리"], 7, true], ["다크엘프", SCYTHE, ["어쌔신"], 84, true], ["신성검사", GREAT_SWORD, ["인카네이션"], 7, true],
		["요정", SPEAR, ["소울 오브 프레임"], 4, false]]: # only its 지구라트 spell 80148 has the row, not the learned 339
		transform(0)
		be(row[0], row[1], row[2])
		var before: int = reach()
		transform(BUGBEAR)
		var limit: Variant = world.get("transform_range_limit")
		if limit == null: return
		check(limit.lifted(row[3]) == row[4] and reach() == (before if row[4] else mini(before, 1)), "%s %s item %d as 버그베어: %d -> %d, lifted %s" % [row[0], row[2], row[1], before, reach(), limit.lifted(row[3])])
	transform(0)
	be("다크엘프", SPEAR, ["어쌔신"])
	world.equipped_items["weapon"] = {"name":"검증 크로우", "slot":"weapon", "type":"크로우"}
	world._invalidate_equipment_static()
	transform(BUGBEAR)
	check(reach() == 2, "어쌔신 as 버그베어 with a claw: %d, original 2" % reach())
	catalog.learned.clear()
	check(reach() == 1, "forgotten: %d" % reach())

func only_on_change() -> void:
	transform(0)
	be("기사", SPEAR)
	var limit: Variant = world.get("transform_range_limit")
	if limit == null: return
	reach()
	var plain: int = Time.get_ticks_usec()
	for i: int in 1000: reach()
	evidence["usec_per_read_without_form"] = float(Time.get_ticks_usec() - plain) / 1000.0
	transform(BUGBEAR)
	reach()
	var before: Array = [limit.cap_reads, limit.passive_reads]
	var started: int = Time.get_ticks_usec()
	for i: int in 1000: reach()
	evidence["usec_per_read"] = float(Time.get_ticks_usec() - started) / 1000.0
	check([limit.cap_reads, limit.passive_reads] == before, "1000 reads read no card or skill again")
	transform(SKELETON_SPEAR)
	check(limit.cap() == 3 and limit.cap_reads > before[0], "a new card is read")

## `cap`: the most cells the form may strike from.
func walk(weapon_id: int, form: int, cap: int, button: bool) -> void:
	for child: Node in world.monsters_root.get_children(): child.free()
	transform(0)
	be("기사", weapon_id)
	var wanted: int = mini(reach(), cap)
	transform(form)
	var label: String = "%s with item %d as %s" % ["attack button" if button else "AUTO", weapon_id, card(form).name]
	var player: TwilightPlayer = world.player
	player.set_auto_enabled(false)
	world._clear_combat_actions()
	player.clear_click_path()
	player.global_position = ground
	var foe: TwilightMonster = spawn(Vector2(world.tile_size * 4, 0))
	world.selected_monster = null
	world.auto_target = null
	world.auto_target_failed_paths.clear()
	world.auto_target_next_search_ms = 0
	world.auto_attack_timer = 0.0
	player.set_physics_process(true)
	world.set_process(true)
	await physics_frame
	if button:
		world.world_interactions.select_monster(foe)
		world._attack()
	else: player.set_auto_enabled(true)
	var landed: int = world.player_attacks_landed
	var struck: Array[int] = []
	var seen: Dictionary = {}
	var began: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 15000 and world.player_attacks_landed < landed + (1 if button else 3):
		world.hp = world._effective_max_hp()
		await process_frame
		if not world.pending_attack.is_empty() and bool(world.pending_attack.get("normal", false)) and not is_same(world.pending_attack, seen):
			seen = world.pending_attack
			struck.append(world._weapon_cell_distance(foe))
	player.set_auto_enabled(false)
	world.world_interactions.clear_selection()
	world.set_process(false)
	player.set_physics_process(false)
	evidence[label] = {"struck_at":struck, "landed":world.player_attacks_landed - landed, "seconds":(Time.get_ticks_msec() - began) / 1000.0}
	check(world.player_attacks_landed > landed, label + " walks up and hits")
	check(not struck.is_empty() and struck.max() <= wanted and struck[0] == wanted, "%s strikes from %d cells: %s" % [label, wanted, struck])

func walks_and_hits() -> void:
	ground = POSITIONS.combat(world, [Vector2(world.tile_size * 2, 0), Vector2(world.tile_size * 4, 0)])
	if not check(ground.is_finite(), "open ground"): return
	for button: bool in [false, true]:
		await walk(SPEAR, BUGBEAR, 1, button)
		await walk(SPEAR, SKELETON_SPEAR, 3, button)

## A save from before the cap: the worn card is only its identity.
func saved_form() -> void:
	transform(0)
	be("기사", SPEAR)
	transform(BUGBEAR)
	check(world._save_game_durable(true) == OK, "saved")
	var path: String = world.save_path()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var worn: Dictionary = data.equipped_catalog["변신"]
	var old: Dictionary = {}
	for key: String in ["name", "source", "sourceId", "source_card_id", "source_snapshot", "grade"]:
		if worn.has(key): old[key] = worn[key]
	data.equipped_catalog["변신"] = old
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	root.remove_child(world)
	world.free()
	await process_frame
	await enter()
	check(str(world.equipped_catalog["변신"].get("name", "")) == str(old.get("name", "?")) and reach() == 1, "an older save's form is capped at once: %s, %d cells" % [world.equipped_catalog["변신"].get("name", ""), reach()])
