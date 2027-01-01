extends "res://tests/skill_target_effect_sweep_main_test.gd"
## Every active skill of every class, cast once each way (a switch ON and OFF):
## what the cast publishes is what a full publish would show right after it,
## and no cast publishes everything itself.
var how: Dictionary = {}
var ends_on_attack: bool = false
var ended: int = 0
var aura: bool = false
## The casts that took the last way out: a full publish before.
var others: Dictionary = {}

func texts(state: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in state: out[str(key)] = str(state[key])
	return out

func shown() -> Dictionary:
	var out: Dictionary = texts(world.hud.character_state)
	out["slots"] = str(world.hud.get("quickslot_entries")) + str(world.hud.get("active_buffs"))
	return out

func materials(skill: Dictionary) -> void:
	var items: Variant = skill.get("items", {})
	if items is Dictionary:
		for item: Variant in items: world.inventory[str(item)] = maxi(int(world.inventory.get(str(item), 0)), int(items[item]) * 4)

var _weapons: Array[Dictionary] = []
func weapons() -> Array[Dictionary]:
	var types: Dictionary = {}
	if _weapons.is_empty():
		for one: Dictionary in world.catalog_db.get("아이템", []):
			if str(one.get("slot", "")) == "weapon" and not types.has(one.get("type")):
				types[one.get("type")] = true
				_weapons.append(one)
	return _weapons

func worn_instances() -> Dictionary:
	var out: Dictionary = {}
	for worn: Variant in world.equipped_items.values():
		var uid: String = str(worn.get("instance_id", "")) if worn is Dictionary else ""
		if world.item_instances.has(uid): out[uid] = world.item_instances[uid]
	return out

func try_cast(record: Dictionary, key: String, light: bool, keeps: bool = false) -> bool:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	for m: Node in world.monsters_root.get_children(): m.free()
	# Nothing of the cast before stands in the way: states, a full bag, a guard.
	world.player.clear_status_effects()
	world.patch523_npc_spells.player_buffs.clear()
	world.inventory.clear()
	world.item_instances = worn_instances()
	if not keeps: world.active_skill_buffs.clear(); service.toggles.clear()
	var target = spawn(Vector2(world.tile_size * 0.6, 0))
	if str(record.get("mode", "")) == "turn_undead": target.undead = true
	world.selected_monster = target
	materials(service.catalog.resolve(record))
	world.hp = int(world._effective_max_hp() * 0.5)
	world.mp = int(world._effective_max_mp() * 0.9)
	if ends_on_attack: world.active_skill_buffs["시험 은신"] = {"remaining":60.0, "skill_id":"", "stats":{}, "skill_stats":{"str":7, "dex":7, "int":7, "ac":5}, "break_on_attack":true, "break_on_cast":true, "stealth":false}
	world._update_hud()
	if aura: world.ENCHANT_AURA523._of(world).buffs["test"] = {"remaining":9.0, "values":{"melee_damage":6, "mr":8, "move_speed":20}}
	world.hud.message_label.text = ""
	var full: int = world.hud_publish_counts.full
	var items: int = world.hud_publish_counts.items
	service.light_casts = light
	var other: int = service.other_casts
	var cast: bool = service.cast(record, true)
	if not cast and "해제" in world.hud.message_label.text or "중독" in world.hud.message_label.text:
		# A cure needs something to cure.
		world.player.apply_poison(5.0, 3)
		world.player.apply_silence(5.0) if "중독" not in world.hud.message_label.text and world.player.has_method("apply_silence") else null
		world.hud.message_label.text = ""
		cast = service.cast(record, true)
	service.light_casts = true
	if cast and service.other_casts > other: others[key] = true
	if cast and ends_on_attack: ended += int(not world.active_skill_buffs.has("시험 은신"))
	if cast:
		var kind: String = "full" if world.hud_publish_counts.full > full else "light" if world.hud_publish_counts.items > items else "vitals"
		if not how.has(key): how[key] = []
		how[key].append(kind)
		if light:
			var now: Dictionary = shown()
			world._update_hud()
			var after: Dictionary = shown()
			# An area attack that pays only MP draws the bars, not the sheet.
			if kind == "vitals":
				for bar: String in ["hp", "mp"]: now[bar] = after[bar]
			# The casts that were light before know nothing of the aura.
			if aura and service.other_casts == other: now = after
			var different: Array = after.keys().filter(func(name: String) -> bool: return now.get(name) != after[name])
			check(different.is_empty(), "%s (%s): shown as after a full publish, but %s" % [key, str(record.get("mode", "")), different.map(func(name: String) -> Array: return [name, str(now.get(name)).left(80), str(after[name]).left(80)])])
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.ENCHANT_AURA523._of(world).buffs.erase("test")
	return cast

func sweep(job: String) -> void:
	if not check(QA.enter_game(world, job), "enter " + job): return
	await frames(4)
	var c = service.catalog
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world._clear_monsters()
	world.active_skill_buffs.clear()
	world.level = 92
	setup_grid()
	var records: Array[Dictionary] = job_records(job)
	c.learned.clear()
	for record: Dictionary in records: c.learned[str(record.id)] = 1
	c.revision += 1
	var cast: int = 0
	for record: Dictionary in records:
		var skill: Dictionary = c.resolve(record)
		if record.has("map_spell523") or RULES.is_passive(skill) or str(skill.get("mode", "")) not in SERVICE.CAST_MODES: continue
		if not c.enabled(record): equip_for(record)
		world.rng.seed = 7
		seed(7)
		var key: String = "%s %s" % [job, str(record.name)]
		if str(record.get("school", "")) in ["water", "earth", "wind", "fire"] and str(record.get("class", "")) == "요정": c.schools["요정"] = str(record.school)
		var done: bool = try_cast(record, key, true)
		for weapon: Dictionary in weapons(): # Every weapon type once.
			if done or "장비" not in world.hud.message_label.text: break
			world.equipped_items["weapon"] = weapon.duplicate(true)
			world.equipped_items["offhand"] = {"name":"시험 가더", "instance_id":"", "type":"가더", "slot":"offhand"}
			world._invalidate_equipment_static()
			done = try_cast(record, key, true)
		if not done:
			evidence.refused[key] = str(world.hud.message_label.text)
			continue
		cast += 1
		try_cast(record, key, true, true) # a switch goes OFF, a stack grows
		ends_on_attack = true # the cast itself ends a buff that gives stats
		try_cast(record, key, true)
		ends_on_attack = false
		aura = true # one of the worn gear has started since the last publish
		try_cast(record, key, true)
		aura = false
		try_cast(record, key, false)
		await process_frame
	evidence["cast_" + job] = [cast, records.size()]

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -1e9
	check(QA.enter_game(world, "기사"), "actual Main entry")
	if not world.CURRENT523_DEFINITION_ROWS.verified_key().is_empty(): await QA.wait_for_aden_source(self, world)
	await frames(10)
	service = world.original_skills
	for job: String in world.JOB_CLASS_ORDER: await sweep(job)
	report()
	check(how.size() > 40 and others.size() > 10 and ended > 20, "skills are cast: %d, %d of them the last way, %d ended a buff" % [how.size(), others.size(), ended])
	world.queue_free()
	await frames(2)
	print("CAST_PUBLISH_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "cast":how.size(), "last_way":others.size(), "refused":evidence.refused.size()}))
	quit(0 if failures.is_empty() else 1)

func report() -> void:
	var groups: Dictionary = {}
	for key: String in how: groups.get_or_add(str(how[key]), []).append(key)
	for group: String in groups: print("CAST_PUBLISH ", group, " ", groups[group].size(), " ", groups[group].slice(0, 6))
