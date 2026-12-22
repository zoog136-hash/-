extends SceneTree
## The first hit after a change uses the new values. Fighting keeps some
## answers between hits (worn final blow rows, skill projections, worn stat
## rows), so after hits that filled them this test changes something the way
## the game does (gear off and on, one enhancement, a bless, relic, doll,
## transformation, a learned skill, a buff, class, save and load), takes one
## normal hit, one skill hit and one kill event, then goes back to the same
## start, throws every kept answer away and repeats them with the same seed.
## Both must agree on every value and on the random sequence. Actual Main with
## original items; without the pack only the class and skill parts run.
const QA = preload("res://tests/qa_class_selection.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const FINAL = preload("res://scripts/crafting/patch523_final_blow.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SCROLL: int = 137
## 226328: an original rune with a base final blow (3 % / 10 %).
const RUNE: int = 226328
var checks: int = 0
var failures: Array[String] = []
var done: Array[String] = []
var world: Node
var target: TwilightMonster
var skill: Dictionary = {}
var last_probe: Array = []

func _initialize() -> void: call_deferred("run")

func check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures.append(label)
		printerr("COMBAT_FIRST_HIT_FAIL: " + label)
	return value

func frames(count: int = 3) -> void:
	for _i: int in count: await process_frame

func forget() -> void:
	world.remove_meta("final_blow_rows")
	world._worn_stat_rows.clear()
	world._worn_checked_rows.clear()
	world._locked_enhancement_rows.clear()
	world._stat_memo.clear()
	world.equipment_records_dirty = true
	var catalog: RefCounted = world.original_skills.catalog
	catalog.resolved_signature = ""
	catalog.resolved_cache.clear()
	catalog.stat_signature = ""

func start() -> Dictionary:
	var service: RefCounted = world.original_skills
	return {"hp":world.hp, "mp":world.mp, "buffs":world.active_skill_buffs.duplicate(true), "cooldowns":world.skill_cooldowns.duplicate(true),
		"counts":service.reference_hit_counts.duplicate(true), "charges":service.stackable.charges.duplicate(true), "gaps":service.stackable.gaps.duplicate(true)}

func back(from: Dictionary, seed_value: int) -> void:
	var service: RefCounted = world.original_skills
	world.hp = from.hp; world.mp = from.mp
	world.active_skill_buffs = from.buffs.duplicate(true)
	world.skill_cooldowns = from.cooldowns.duplicate(true)
	service.reference_hit_counts = from.counts.duplicate(true)
	service.stackable.charges = from.charges.duplicate(true)
	service.stackable.gaps = from.gaps.duplicate(true)
	target.hp = 2000000000; target.mp = 1000; target.dead = false
	target.last_damage_amount = 0; target.armor_class = 100000 # easy to hit
	target.stun_remaining = 0.0; target.slow_remaining = 0.0
	world.selected_monster = target
	service.status.debuffs.clear()
	world.rng.seed = seed_value
	seed(seed_value)

func hits() -> Array:
	var result: Array = []
	world._resolve_normal_attack(target, world._current_attack_kind())
	result.append([target.hp, target.last_damage_amount, world.hp, world.mp, world.rng.state])
	if not skill.is_empty(): world.original_skills.deal_damage(skill, target)
	result.append([target.hp, target.last_damage_amount, world.hp, world.mp, world.rng.state])
	world._try_trigger_passives("on_kill", target)
	result.append([world.hp, world.mp, world.rng.state, var_to_str(world.active_skill_buffs), var_to_str(world.skill_cooldowns), var_to_str(world.original_skills.stackable.charges)])
	return result

func probe() -> Array:
	var service: RefCounted = world.original_skills
	var attack: Dictionary = service.attack_context(world._current_attack_kind(), false, true)
	var scales: Array = []
	for seed_value: int in 12:
		world.rng.seed = seed_value
		scales.append([service._amplify_multiplier(attack, false), service._amplify_multiplier(attack, true), world.rng.state])
	return [FINAL.totals(world), hash(world._all_equipped_records()), scales, world._effective_attack(), world._effective_max_hp(), world._equipment_accuracy_bonus("melee"),
		world._equipment_additional_damage("melee"), world._equipped_weapon_record().get("name", ""), service.stat("atk"), world._effective_attack_speed_bonus_percent()]

## `change` runs right after hits with the previous state.
func after(label: String, change: Callable) -> void:
	for seed_value: int in 3:
		back(start(), seed_value)
		hits()
	last_probe = probe()
	var accepted: Variant = change.call()
	if accepted is bool and not check(accepted, label + ": the change went through"): return
	var from: Dictionary = start()
	var landed: int = 0
	for seed_value: int in range(11, 15):
		back(from, seed_value)
		var first: Array = hits()
		if seed_value == 11:
			var kept: Array = probe()
			forget()
			var new: Array = probe()
			check(var_to_str(kept) == var_to_str(new), label + ": kept values are the new ones\n%s\n%s" % [kept, new])
			check(var_to_str(new) != var_to_str(last_probe), label + ": the change is a real one")
		back(from, seed_value)
		forget()
		landed += 1 if int(first[0][0]) < 2000000000 else 0
		var again: Array = hits()
		check(var_to_str(first) == var_to_str(again), label + ": hit %d equals one with nothing kept\n%s\n%s" % [seed_value, first, again])
	check(landed >= 3, label + ": the hits land (%d of 4)" % landed)
	done.append(label)

func run() -> void:
	root.size = Vector2i(1280, 720)
	var pack: bool = Array(OS.get_cmdline_user_args()).any(func(value: String) -> bool: return value.begins_with("--source523-pack="))
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -1e9
	if not check(QA.enter_game(world, "기사"), "actual Main class selection"): finish(false); return
	if pack: await QA.wait_for_aden_source(self, world)
	await frames()
	world.set_process(false)
	world.player.set_physics_process(false)
	world.background_save_enabled = false
	world.background_transactions_enabled = false
	if world.field_population != null: world.field_population.set_process(false)
	world.level = 89; world.gold = 50000000
	target = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"시험 대상", "hp":2000000000, "lv":80, "atk":0, "def":10}, world.player, world, null)
	target.set_physics_process(false)
	target.global_position = world.player.global_position + Vector2(40, 0)
	var catalog: RefCounted = world.original_skills.catalog
	for record: Dictionary in catalog.records:
		if skill.is_empty() and catalog.permitted(record) and str(record.get("mode", "")) == "attack" and str(record.get("shape", "single")) == "single": skill = catalog.resolve(record)
	if pack: await gear()
	skills()
	finish(pack)

func finish(pack: bool) -> void:
	print("COMBAT_FIRST_HIT_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "changes":done}, pack, "original gear, cards, enhancement and save changes")))
	world.queue_free()
	await process_frame
	quit(1 if not failures.is_empty() else 0)

func uid_of(id: int) -> String:
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == id: return uid
	return ""

func wear(uid: String) -> bool:
	world._activate_inventory_input(str(world.item_instances[uid].name) + "@@@" + uid)
	return worn(uid)

func worn(uid: String) -> bool:
	return world.equipped_items.values().any(func(entry: Variant) -> bool: return entry is Dictionary and str(entry.get("instance_id", "")) == uid)

func gear() -> void:
	var picked: Dictionary = {}
	for row: Dictionary in world.catalog_db["아이템"]:
		if not row.get("source_m_native_item", false) or not DROPS.equipment(row) or not DROPS.equipment_error(row, world.job_class, 89).is_empty(): continue
		var slot: String = str(row.get("slot", ""))
		if slot == "weapon" and world._normalized_weapon_type(str(row.get("type", ""))) != "한손검": continue
		if slot in ["offhand", "fishing_rod", "rune"] or not (slot == "weapon" or world.EQUIPMENT_SLOT_ORDER.has(slot)): continue
		if slot == "weapon" and str(row.get("grade", "")) != "영웅": continue
		if not picked.has(slot): picked[slot] = int(row.source_item_class_id)
		elif slot == "weapon" and not picked.has("weapon2"): picked["weapon2"] = int(row.source_item_class_id)
	picked["rune"] = RUNE
	var grants: Array = [{"item_class_id":SCROLL, "amount":9, "bless_raw":1, "enchant":0}]
	for id: int in picked.values():
		var grant: Dictionary = {"item_class_id":id, "amount":1, "bless_raw":1, "enchant":0}
		if INVENTORY.stage(world, [grant], {"kind":"qa_first_hit"}).get("ok"): grants.append(grant)
	if not check(INVENTORY.commit(world, grants, {"kind":"qa_first_hit"}), "original gear is supplied"): return
	for slot: String in picked:
		if slot != "weapon2" and not uid_of(picked[slot]).is_empty(): wear(uid_of(picked[slot]))
	await frames()
	var weapon: String = uid_of(picked.weapon)
	var other: String = uid_of(picked.weapon2)
	var rune: String = uid_of(RUNE)
	if not check(worn(weapon) and worn(rune) and not other.is_empty(), "weapon and final blow rune are worn"): return
	check(float(FINAL.totals(world).chance_pct) > 0.0, "the rune gives a final blow")
	after("rune off", func() -> bool: world._unequip_item_reference(str(world.item_instances[rune].name) + "@@@" + rune); return not worn(rune))
	after("rune on", func() -> bool: return wear(rune))
	after("another weapon", func() -> bool: return wear(other))
	after("first weapon again", func() -> bool: return wear(weapon))
	await frames()
	after("enhanced", func() -> bool: return enhance(weapon))
	await frames(6)
	world.hud._close_workspace()
	after("saved and loaded", func() -> bool:
		# The load itself must drop what the hits before it kept: the buff and
		# a learned skill of the moment are not in the file.
		var saved: int = world._save_game(true)
		if saved != OK:
			print("COMBAT_FIRST_HIT_NOTE save refused: ", saved, " ", world._hud_message_text())
			return false
		# Only in memory: 해제 itself would save the worn list without the rune.
		for slot: String in world.equipped_items.keys():
			if str(world.equipped_items[slot].get("instance_id", "")) == rune: world.equipped_items.erase(slot)
		world._invalidate_equipment_static()
		last_probe = probe()
		world._load_game(true)
		return worn(rune))
	world.set_process(false)
	after("rune blessed", func() -> bool:
		var owned: Dictionary = world.item_instances[rune].duplicate(true)
		owned.record["bless_state"] = "blessed"; owned.record["source_bless_raw"] = 2
		owned["bless_state"] = "blessed"; owned["source_bless_code"] = 2
		world.item_instances[rune] = owned
		world.item_instances[weapon] = world.item_instances[weapon].duplicate(true)
		world.item_instances[weapon]["level"] = int(world.item_instances[weapon].level) + 1
		world._invalidate_equipment_static()
		return true)
	for category: String in ["성물", "마법인형", "변신"]: card(category)

func enhance(uid: String) -> bool:
	var level: int = int(world.item_instances[uid].level)
	var proof: Dictionary = STACK.proof(world, uid_of(SCROLL))
	if proof.is_empty(): return false
	world.rng.seed = 5
	world._attempt_enhancement(str(proof.record.name), str(world.item_instances[uid].name) + "@@@" + uid)
	var raised: bool = world.item_instances.has(uid) and int(world.item_instances[uid].level) > level
	if not raised: print("COMBAT_FIRST_HIT_NOTE enhancement refused: ", world._hud_message_text())
	return raised

func card(category: String) -> void:
	var rows: Array = []
	for record: Dictionary in world.catalog_db.get(category, []):
		if record.get("source_snapshot", "") != "patch523" or str(record.get("grade", "")) not in ["영웅", "전설"]: continue
		world.card_draw_fusion.owned[category][world.CARD_DRAW_FUSION.card_id(record)] = true
		if world._patch523_card_available(category, record): rows.append(record)
		if rows.size() >= 2: break
	world._publish_card_collection_state()
	if not check(rows.size() == 2, category + ": two original cards"): return
	for record: Dictionary in rows:
		after(category + " " + str(record.name), func() -> bool:
			world._equip_catalog(category, record)
			return str(world.equipped_catalog[category].get("name", "")) == str(record.name))
	if category != "변신":
		after(category + " off", func() -> bool:
			world._equip_catalog(category, {})
			return (world.equipped_catalog[category] as Dictionary).is_empty())

func skills() -> void:
	var catalog: RefCounted = world.original_skills.catalog
	var record: Dictionary = {"id":"first_hit_scale", "name":"first_hit_scale", "class":world.job_class, "classes":[world.job_class], "activation":"passive", "grade":"일반",
		"mp":0, "hp":0, "cooldown":0, "duration":5, "level":1, "mode":"amplify", "proc_chance":0.5, "multiplier":2.0}
	catalog.records.append(record)
	catalog.by_id[record.id] = record
	after("skill learned", func() -> bool:
		catalog.learned[record.id] = 1
		catalog.revision += 1
		return true)
	after("buff on", func() -> bool:
		world.active_skill_buffs["시험"] = {"skill_id":"first_hit_scale", "remaining":60.0, "atk":30, "skill_stats":{"atk":30, "doubleChance":0.5, "doubleMultiplier":3}}
		world._invalidate_equipment_static()
		return true)
	after("buff off", func() -> bool:
		world.active_skill_buffs.erase("시험")
		world._invalidate_equipment_static()
		return true)
	after("another class", func() -> bool:
		world._on_job_class_selected("요정")
		return world.job_class == "요정")
	after("class back", func() -> bool:
		world._on_job_class_selected("기사")
		return world.job_class == "기사")
