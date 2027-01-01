extends "res://tests/original_proc_main_base.gd"
## The base weapon range is the original WeaponType.AttackRange (창 2, 체인소드
## 2, 룬소드 2, 활 12, 라이플 10, 핸드캐넌 9, 건틀렛 8, 바주카 6) on actual Main,
## and nothing else about the weapon changed: every family's type rows, ammo,
## attack kind, damage, interval and skill ranges. A saved weapon has it after a
## load, the character window shows it, and AUTO walks to it, stands there and
## hits - never through a wall or off a 2000x897 screen.
##   --kills=N  only measures kill times against field monsters (창, 체인소드)
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const AMMO = preload("res://scripts/loot/patch523_ammo.gd")
const ROSTER = preload("res://scripts/monsters/base508_source_roster.gd")
## [class, original ItemClass, WeaponType, attack kind, ammo role, local name]
const FAMILIES := [["기사", 302, 1, "melee", "", "한손검"], ["기사", 472, 2, "melee", "", "도끼"], ["요정", 331, 3, "ranged", "화살", "활"],
	["기사", 329, 4, "melee", "", "창"], ["마법사", 480, 5, "melee", "", "지팡이"], ["기사", 326, 6, "melee", "", "단검"], ["기사", 318, 7, "melee", "", "양손검"],
	["다크엘프", 489, 8, "melee", "", "이도류"], ["다크엘프", 500, 9, "melee", "", "크로우"], ["투사", 30593, 10, "ranged", "스팅", "건틀렛"],
	["투사", 114062, 11, "melee", "", "체인소드"], ["총사", 96364, 34, "ranged", "총알", "라이플"], ["총사", 96374, 54, "ranged", "총알", "핸드캐넌"],
	["사신", 185764, 84, "melee", "", "사이드"], ["마검사", 291672, 102, "melee", "", "마검"]]
const SPEAR := 329
const BOW := 331
const GAUNTLET := 30593
const RIFLE := 96364
const CHAIN_SWORD := 114062
const HEADINGS := [Vector2i(1, 1), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]

func job() -> String: return "기사"
func marker() -> String: return "RULES523_WEAPONRANGE"

func run() -> void:
	if PRESENCE.absent(self, "RULES523_WEAPONRANGE_RESULT", "original weapon ranges on actual Main"): return
	root.size = Vector2i(2000, 897)
	await enter()
	var kills: int = 0
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--kills="): kills = int(value.get_slice("=", 1))
	if kills > 0:
		await kill_times(kills)
	else:
		original_rows_agree()
		families()
		skill_bonuses()
		await edges()
		walls()
		for row: Array in [["투사", CHAIN_SWORD], ["투사", GAUNTLET], ["요정", BOW], ["총사", RIFLE]]:
			for heading: int in [0, 2, 3, 5]: await walk(row[0], row[1], HEADINGS[heading])
		await rapid_auto()
		skill_cells()
		for heading: Vector2i in HEADINGS: await genocide_auto(heading)
		await genocide_auto(HEADINGS[1], 150.0)
		await old_save()
	print("RULES523_WEAPONRANGE_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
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

func original(type_id: int) -> int: return int(SOURCE.row("WeaponType", type_id).AttackRange)
func reach() -> int: return world._current_attack_range_cells()

func be(name: String, weapon_id: int, learned: Array = [], enchant: int = 0) -> void:
	world.job_class = name
	world.level = 90
	world._sync_card_class_variant()
	catalog.learned.clear()
	for skill: String in learned: catalog.learned[str(catalog.record_for(skill).id)] = 1
	catalog.revision += 1
	world.active_skill_buffs.clear()
	hold(weapon_id, enchant)

## A physical original item, worn by the normal equip path.
func hold(id: int, enchant: int = 0) -> void:
	world.inventory = {}
	world.item_instances = {}
	world.equipped_items = world._empty_equipment_slots()
	var staged: Dictionary = INVENTORY.stage(world, [{"item_class_id":id, "amount":1, "bless_raw":1, "enchant":enchant}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok", false), "weapon %d granted: %s" % [id, staged.get("reason", "")]): return
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	# Few enough to stay light: an overweight character does not attack.
	for role: String in ["화살", "총알", "스팅"]: world.inventory[role] = 100
	check(world._inventory_total_weight() * 2 < world._carrying_capacity(), "a light bag: %d of %d" % [world._inventory_total_weight(), world._carrying_capacity()])
	for uid: String in world.item_instances: world._equip_or_acquire_item(world.item_instances[uid].record, false, uid)
	check(not (world.equipped_items["weapon"] as Dictionary).is_empty(), "%s wears weapon %d: %s" % [world.job_class, id, world.hud.message_label.text])
	world._invalidate_equipment_static()

func original_rows_agree() -> void:
	var copied: Dictionary = {}
	for row: Dictionary in load("res://scripts/animation/source_weapon_banks.gd").data().source_weapon_type_rows: copied[int(row.ID)] = int(row.AttackRange)
	for id: int in copied: check(copied[id] == original(id), "WeaponType %d: committed row %d, original %d" % [id, copied[id], original(id)])
	for row: Array in FAMILIES + [["", 0, 74, "", "", "바주카"]]:
		check(world._weapon_range_cells_from_type(row[5]) == original(row[2]), "%s: %d cells, original %d" % [row[5], world._weapon_range_cells_from_type(row[5]), original(row[2])])
	var counts: Dictionary = {}
	for item: Variant in world.catalog_db.get("아이템", []):
		if not item is Dictionary or str(item.get("slot", "")) != "weapon": continue
		var type_id: int = int(item.get("source_weapon_type_id", 0))
		var got: int = world._weapon_range_cells_from_type(world._normalized_weapon_type(str(item.get("type", ""))))
		counts[type_id] = int(counts.get(type_id, 0)) + 1
		if got != original(type_id) or not AMMO.weapon_type(item).is_empty(): check(false, "catalog weapon %s: %d cells, original %d" % [item.get("name"), got, original(type_id)])
	evidence["catalog_weapons_by_type"] = counts
	check(counts.size() >= 15, "every family is in the catalog")

## What the range must not touch.
func other_rules() -> Dictionary:
	world._invalidate_equipment_static()
	var stats: Dictionary = world._character_stats_snapshot().duplicate(true)
	stats.erase("weapon_range_cells")
	var ranges: Dictionary = {}
	for record: Dictionary in catalog.class_records():
		var skill: Dictionary = catalog.resolve(record)
		ranges[str(record.name)] = [world.SKILL_RULES.range_pixels(skill), skill.get("range_cells", 0), skill.get("radius", 0)]
	return {"stats":JSON.stringify(stats).md5_text(), "skill_ranges":JSON.stringify(ranges).md5_text(), "skills":ranges.size(),
		"kind":world._current_attack_kind(), "ammo":world._weapon_ammo_family(), "ammo_category":AMMO.weapon_category(world._equipped_weapon_record()),
		"type_rows":AMMO.weapon_type(world._equipped_weapon_record()).size(), "interval":world._normal_attack_interval(), "melee":world._melee_damage_stat(), "ranged":world._ranged_normal_damage_stat()}

func families() -> void:
	var table: Dictionary = {}
	var memo: Variant = world.get("_weapon_type_ranges")
	for row: Array in FAMILIES:
		be(row[0], row[1])
		var worn: Dictionary = world._equipped_weapon_record()
		check(int(worn.get("source_weapon_type_id", 0)) == row[2] and world._current_weapon_type() == row[5], "%s is a %s" % [worn.get("name"), row[5]])
		check(reach() == original(row[2]), "%s %s reaches %d cells, original %d" % [row[0], worn.get("name"), reach(), original(row[2])])
		var now: Dictionary = other_rules()
		check(now.kind == row[3] and now.ammo == row[4] and now.type_rows == 0, "%s keeps kind %s, ammo %s, no type rows: %s" % [row[5], row[3], row[4], now])
		check(int(world._character_stats_snapshot().weapon_range_cells) == reach(), "%s: the character window has it" % row[5])
		if memo is Dictionary:
			var cells: int = memo[row[5]]
			memo[row[5]] = 5
			check(reach() == 5 and other_rules() == now, "%s: another range changes no other rule" % row[5])
			memo[row[5]] = cells
		table["%s %s" % [row[0], worn.get("name")]] = [reach(), now]
	evidence["families"] = table
	be("요정", BOW)
	world._update_hud()
	world.hud._refresh_character_panel()
	check(world.hud.character_info.text.count("사거리 12칸") == 2, "the character window's rule line and worn weapon both say 12")

## The original ChangeWeaponAttackRange (7631) value of a buff for one type.
func changed(buff_id: int, type_id: int) -> int:
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff_id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if int(bonus.BonusTypeID) == 7631 and int(bonus.BonusApplicationTargetID) == type_id: return int(bonus.Value)
	return 0

func skill_bonuses() -> void:
	var table: Array = []
	for row: Array in [["뇌신", SPEAR, 4, ["발키리"], 70171], ["마검사", 291672, 102, ["룬 마스터리"], 79622], ["마검사", 291672, 102, ["룬 마스터리", "룬 마스터리(에이스)"], 79632],
		["투사", CHAIN_SWORD, 11, ["체인소드 마스터리"], 97282], ["투사", CHAIN_SWORD, 11, ["체인소드 마스터리", "체인소드 마스터리 (임팩트)"], 97022],
		["다크엘프", 500, 9, ["어쌔신"], 68501], ["다크엘프", 489, 8, ["어쌔신"], 68501],
		# No original row for this weapon: its own range.
		["투사", GAUNTLET, 10, ["체인소드 마스터리", "체인소드 마스터리 (임팩트)"], 97022]]:
		if row[3].any(func(name: String) -> bool: return catalog.record_for(name).is_empty()):
			check(false, "skills %s" % [row[3]])
			continue
		be(row[0], row[1], row[3])
		var wanted: int = maxi(original(row[2]), changed(row[4], row[2]))
		table.append([row[0], world._current_weapon_type(), row[3][-1], reach(), wanted])
		check(reach() == wanted, "%s %s with %s: %d cells, original %d" % [row[0], world._current_weapon_type(), row[3][-1], reach(), wanted])
	# Evidence only: skill sides that differ from the original rows, older than this rule.
	for row: Array in [["마검사", 291672, 102, ["룬 마스터리", "룬 마스터리(에이스)", "룬 마스터리(레전드)"], 79642], ["신성검사", 302, 1, ["세인트 블로우", "세인트 블로우(디바인)"], 93414],
		["뇌신", 302, 1, ["발키리"], 70171], ["마검사", 326, 6, ["룬 마스터리", "룬 마스터리(에이스)", "룬 마스터리(레전드)"], 79642], ["암흑기사", 302, 1, ["다크 블레이드", "다크 블레이드(어벤져)"], 54752]]:
		be(row[0], row[1], row[3])
		table.append([row[0], world._current_weapon_type(), row[3][-1], reach(), maxi(original(row[2]), changed(row[4], row[2])), "evidence"])
	# 트리플 애로우 (94182) OverridePlanAttackRange: 10 instead of the bow's 12 while ON.
	be("요정", BOW, ["트리플 애로우"])
	var triple: String = str(catalog.record_for("트리플 애로우").id)
	check(reach() == 12, "트리플 애로우 OFF: %d cells" % reach())
	skills.progression.on[triple] = true
	check(reach() == 10, "트리플 애로우 ON: %d cells" % reach())
	skills.progression.on[triple] = false
	check(reach() == 12, "OFF again: %d cells" % reach())
	skills.progression.on.erase(triple)
	evidence["skills"] = table

## Measured here, not asked of the rule under test.
func on_screen(monster: TwilightMonster) -> bool:
	var foot: Vector2 = root.get_canvas_transform() * monster.global_position
	return Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(2).intersects(Rect2(foot - Vector2(60, 260), Vector2(120, 260)))

## Open ground with a clear line `cells` cells away along `heading`.
func open_line(heading: Vector2i, cells: int) -> Vector2:
	var field: Object = world.field_map
	var random := RandomNumberGenerator.new()
	random.seed = 523 + heading.x * 7 + heading.y
	for attempt: int in 6000:
		var p: Vector2 = field.random_landing(random, world.player.global_position, 100.0, 5200.0)
		if not p.is_finite() or field.is_safe(p): continue
		p = world._cell_to_world(world._world_to_cell(p))
		var q: Vector2 = world._cell_to_world(world._world_to_cell(p) + heading * cells)
		if field.walkable(q) and not field.is_safe(q) and field.line_clear(p, q) and field.line_clear(q, p): return p
	return Vector2.INF

func place(ground: Vector2) -> void:
	for child: Node in world.monsters_root.get_children(): child.free()
	var player: TwilightPlayer = world.player
	player.set_auto_enabled(false)
	world._clear_combat_actions()
	player.clear_click_path()
	player.velocity = Vector2.ZERO
	player.global_position = ground
	player.camera.reset_smoothing()
	player.camera.force_update_scroll()
	world.selected_monster = null
	world.auto_target = null
	world.auto_target_failed_paths.clear()
	world.auto_target_stuck_until.clear()
	world.auto_target_next_search_ms = 0
	world.auto_attack_timer = 0.0

func spawn_at(cell: Vector2i) -> TwilightMonster:
	var foe: TwilightMonster = spawn(Vector2.ZERO)
	foe.global_position = world._cell_to_world(cell)
	return foe

## Standing still: every heading and distance, the 활 and the 라이플, both aspects.
func edges() -> void:
	var seen: Dictionary = {"in_view":0, "off_screen":0, "farthest_in_view":0}
	for aspect: int in [Window.CONTENT_SCALE_ASPECT_KEEP, Window.CONTENT_SCALE_ASPECT_EXPAND]:
		var normal: int = root.content_scale_aspect
		root.content_scale_aspect = aspect
		for heading: Vector2i in HEADINGS:
			var ground: Vector2 = open_line(heading, 13)
			if not check(ground.is_finite(), "open line %s" % heading): continue
			for row: Array in [["요정", BOW], ["총사", RIFLE]]:
				be(row[0], row[1])
				place(ground)
				await process_frame
				await process_frame
				for cells: int in range(1, 14):
					var foe: TwilightMonster = spawn_at(world._world_to_cell(ground) + heading * cells)
					var shown: bool = on_screen(foe)
					var wanted: bool = cells <= original(3 if row[1] == BOW else 34)
					var ready: bool = world._target_in_current_weapon_range(foe)
					if cells <= 4: check(ready and shown, "%d cells: in reach and on the screen" % cells)
					if ready: check(wanted and shown, "%s strikes at %d cells %s only on the screen" % [row[0], cells, heading])
					if wanted and shown and world.world_interactions.monster_in_view(foe): check(ready, "%s reaches a visible target at %d cells %s" % [row[0], cells, heading])
					world.auto_attack_timer = 0.0
					world.player.cancel_attack()
					world.pending_attack.clear()
					world.selected_monster = foe
					world._attack(true)
					check(world.pending_attack.is_empty() != ready, "%s attack at %d cells %s: %s" % [row[0], cells, heading, ready])
					if wanted: seen["in_view" if ready else "off_screen"] += 1
					if ready: seen.farthest_in_view = maxi(seen.farthest_in_view, cells)
					foe.free()
		root.content_scale_aspect = normal
	evidence["edges"] = seen
	check(seen.farthest_in_view == 12 and seen.off_screen > 0, "12 cells are used where the screen shows them: %s" % seen)

## Seeded pairs up to 12 cells apart next to walls: no attack without a clear line.
func skill_cells() -> void:
	var table: Dictionary = {}
	var cast: int = 0
	for heading: Vector2i in HEADINGS:
		var ground: Vector2 = open_line(heading, 16)
		if not check(ground.is_finite(), "open line %s" % heading): continue
		for row: Array in FAMILIES + [["군주", 302, 1, "melee", "", "한손검"], ["요정", 302, 1, "melee", "", "한손검"], ["암흑기사", 302, 1, "melee", "", "한손검"], ["암흑기사", 318, 7, "melee", "", "양손검"],
			["신성검사", 302, 1, "melee", "", "한손검"], ["광전사", 472, 2, "melee", "", "도끼"], ["뇌신", 329, 4, "melee", "", "창"]]:
			if row[2] in [2, 5, 6] and row[0] == "기사": continue # the same skills
			be(row[0], row[1])
			for record: Dictionary in catalog.class_records():
				if str(record.get("activation", "")) == "passive" or bool(record.get("runtime_blocked", false)) or record.has("equipment_spell523") or record.has("map_spell523"): continue
				catalog.learned.clear()
				catalog.learned[str(record.id)] = 1
				catalog.revision += 1
				var skill: Dictionary = catalog.resolve(record)
				var spell: Dictionary = SOURCE.row("SpellClass", skills._cast_spell(skill))
				if str(skill.get("mode", "")) not in ["attack", "status", "turn_undead"] or spell.is_empty() or not catalog.enabled(skill): continue
				if str(skill.get("attack_type", "")) == "melee" and world._melee_blocked_by_weapon("melee"): continue
				# A search row (파이널 데스 62794) casts the spell that has the range.
				if int(spell.TargettingTypeID) != 2: spell = SOURCE.row("SpellClass", int(catalog.source523.cast_spell_of(int(spell.ID))))
				if int(spell.TargettingTypeID) != 2 or int(spell.CastRange) <= 0: continue
				var more: Dictionary = skill.get("range_by_weapon523", {})
				var wanted: int = int(spell.CastRange) + int(more.get(row[2], 0)) + int(more.get(0, 0))
				if spell.IsAttackRange: wanted = reach() if str(skill.get("progression523", {}).get("kind", "")) != "rapid" else wanted + int(row[2] == 34) # 104621 with a rifle
				if skill.has("weapon_forms523") and row[2] == 3: wanted = int(SOURCE.row("SpellClass", 119732).CastRange) # 피닉스's bow form
				var got: Array = []
				for cells: int in [wanted, wanted + 1]:
					place(ground)
					skills.clear()
					world.skill_cooldowns.clear()
					world.skill_global_cooldown = 0.0
					world.patch523_npc_spells.player_buffs.clear()
					world.hp = world._effective_max_hp()
					world.mp = 5000
					for item: String in skill.get("items", {}): world.inventory[item] = int(skill["items"][item]) * 2
					var foe: TwilightMonster = spawn_at(world._world_to_cell(ground) + heading * cells)
					if str(skill.mode) == "turn_undead": foe.undead = true
					if skill.has("reference_execute_below"): foe.hp = 1
					world.selected_monster = foe
					world.hud.message_label.text = ""
					var done: bool = skills.cast(record, true)
					var said: String = world.hud.message_label.text
					got.append("cast" if done else said)
					cast += int(done)
					if is_instance_valid(foe) and not foe.is_queued_for_deletion(): foe.free()
				var far: Callable = func(text: String) -> bool: return text.contains("거리가 멉니다") or text.contains("사거리")
				check(not far.call(got[0]) and (got[0] == "cast") and far.call(got[1]), "%s %s %s: %d cells reach, %d do not: %s" % [row[0], record.name, heading, wanted, wanted + 1, got])
				table[row[0] + " " + str(record.name) + " " + row[5]] = wanted
	evidence["skill_cells"] = table
	evidence["skill_cells_cast"] = cast

## 제노사이드 62624 (IsAttackRange): AUTO casts it wherever the scythe strikes, and
## as often as the scythe, also when that is more than twice a second.
func genocide_auto(heading: Vector2i, haste: float = 0.0) -> void:
	var ground: Vector2 = open_line(heading, 4)
	if not check(ground.is_finite(), "open line %s" % heading): return
	be("사신", 185764, ["제노사이드"])
	place(ground)
	if haste > 0.0: world.active_skill_buffs["검증"] = {"remaining":99.0, "skill_id":"test", "skill_stats":{"attackSpeed":haste}, "speed":1.0}
	world._refresh_speed_modifiers()
	var foe: TwilightMonster = spawn_at(world._world_to_cell(ground) + heading * reach())
	foe.max_hp = 10000000
	foe.hp = foe.max_hp
	foe.set_physics_process(false)
	var id: String = str(catalog.record_for("제노사이드").id)
	for index: int in world.quickslots.size(): world.quickslots[index] = {}
	world.quickslots[0] = {"kind":"skill", "id":"제노사이드", "skill_id":id, "auto":true}
	world.inventory["영혼석"] = 100
	skills.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	world.pending_attack.clear()
	world.selected_monster = foe
	world.player.set_physics_process(true)
	world.set_process(true)
	await physics_frame
	world.player.set_auto_enabled(true)
	var clock: float = 0.0
	while clock < 4.0:
		world.hp = world._effective_max_hp()
		await physics_frame
		clock += 1.0 / Engine.physics_ticks_per_second
	var used: int = 100 - int(world.inventory.get("영혼석", 0))
	var interval: float = world._normal_attack_interval()
	world.player.set_auto_enabled(false)
	world.set_process(false)
	world.player.set_physics_process(false)
	world.active_skill_buffs.clear()
	evidence["genocide %d %d %.2f s" % [heading.x, heading.y, interval]] = used
	check(used >= int(4.0 / interval * 0.55) and used <= ceili(4.0 / interval) + 1, "제노사이드 AUTO at %d cells %s: %d in 4 s, an attack every %.2f s" % [reach(), heading, used, interval])

func walls() -> void:
	var field: Object = world.field_map
	var random := RandomNumberGenerator.new()
	random.seed = 1224
	be("요정", BOW)
	var seen: Dictionary = {"blocked":0, "clear":0, "blocked_beyond_10":0}
	for attempt: int in 20000:
		if seen.blocked >= 150 and seen.clear >= 150: break
		var p: Vector2 = field.random_landing(random, world.player.global_position, 100.0, 5200.0)
		if not p.is_finite() or field.is_safe(p): continue
		var cell: Vector2i = world._world_to_cell(p) + Vector2i(random.randi_range(-12, 12), random.randi_range(-12, 12))
		var q: Vector2 = world._cell_to_world(cell)
		if cell == world._world_to_cell(p) or not field.walkable(q) or field.is_safe(q): continue
		# A corner the line only grazes (under 6 px) is no wall between them.
		var inside: int = 0
		var deepest: int = 0
		var steps: int = ceili(p.distance_to(q) / 2.0)
		for step: int in range(steps + 1):
			inside = 0 if field.walkable(p.lerp(q, float(step) / steps)) else inside + 1
			deepest = maxi(deepest, inside)
		if deepest > 0 and deepest < 4: continue
		var open: bool = deepest == 0
		if seen["clear" if open else "blocked"] >= 150: continue
		place(p)
		var foe: TwilightMonster = spawn_at(cell)
		var cells: int = world._weapon_cell_distance(foe)
		if not open:
			seen.blocked += 1
			if cells > 10: seen.blocked_beyond_10 += 1
			world.selected_monster = foe
			world._attack(true)
			if cells > 1: check(world.pending_attack.is_empty() and not world._auto_attack_position(foe), "no shot through the wall at %d cells" % cells)
		else: seen.clear += 1
		foe.free()
	evidence["walls"] = seen
	check(seen.blocked >= 50 and seen.blocked_beyond_10 > 5, "walls between at 11 and 12 cells too: %s" % seen)

## AUTO from 14 cells away: walk up once, stand, strike. A new AUTO start looks
## 10 cells around first and roams any way until its wider search finds the
## target. It waits for that search in place here, and is judged from then on,
## a lost target included.
func walk(name: String, weapon_id: int, heading: Vector2i) -> void:
	var ground: Vector2 = open_line(heading, 14)
	if not check(ground.is_finite(), "open walk %s" % heading): return
	be(name, weapon_id)
	place(ground)
	var foe: TwilightMonster = spawn_at(world._world_to_cell(ground) + heading * 14)
	var player: TwilightPlayer = world.player
	player.set_physics_process(true)
	world.set_process(true)
	await physics_frame
	player.set_auto_enabled(true)
	world._auto_roam_retry_ms = Time.get_ticks_msec() + 60000
	var label: String = "AUTO %s %s" % [world._current_weapon_type(), heading]
	var landed: int = world.player_attacks_landed
	var began: int = Time.get_ticks_msec()
	var struck: Array = []
	var last_action: Dictionary = {}
	var at: Vector2 = player.global_position
	var walked: float = 0.0
	var walked_after: float = 0.0
	var roamed: float = 0.0
	var found_at: Vector2 = Vector2.INF
	var idle_from: int = began
	var idle: int = 0
	while Time.get_ticks_msec() - began < 25000 and world.player_attacks_landed < landed + 4:
		world.hp = world._effective_max_hp()
		await process_frame
		var step: float = player.global_position.distance_to(at)
		at = player.global_position
		if found_at.is_finite(): walked += step
		else: roamed += step
		if not found_at.is_finite():
			idle_from = Time.get_ticks_msec()
			if world.auto_target == foe:
				found_at = at
				world._auto_roam_retry_ms = 0
		if not struck.is_empty(): walked_after += step
		if step > 0.1 or not world.pending_attack.is_empty() or world.auto_attack_timer > 0.0: idle_from = Time.get_ticks_msec()
		idle = maxi(idle, Time.get_ticks_msec() - idle_from)
		if not world.pending_attack.is_empty() and not is_same(world.pending_attack, last_action):
			last_action = world.pending_attack
			struck.append([world._weapon_cell_distance(foe), on_screen(foe)])
	player.set_auto_enabled(false)
	world.set_process(false)
	player.set_physics_process(false)
	check(found_at.is_finite(), label + " finds the target")
	var net: float = found_at.distance_to(at)
	evidence[label] = {"struck_at":struck, "walked":roundi(walked), "straight":roundi(net), "roamed_before":roundi(roamed), "after_first_strike":roundi(walked_after), "idle_ms":idle, "seconds":(Time.get_ticks_msec() - began) / 1000.0}
	check(world.player_attacks_landed >= landed + 4, label + " walks up and hits four times")
	check(not struck.is_empty() and struck.all(func(row: Array) -> bool: return row[0] <= reach() and row[1]), "%s strikes within %d cells, on the screen: %s" % [label, reach(), struck])
	check(walked <= net * 1.3 + 48.0 and walked_after < 8.0, "%s: one way, then it stands: %s" % [label, evidence[label]])
	check(idle < 3000, "%s never stands idle: %d ms" % [label, idle])

## Saves from before this rule: an original weapon, and an unknown old record that
## carries its own copy of the old range.
func old_save() -> void:
	be("기사", SPEAR)
	check(world._save_game_durable(true) == OK, "saved")
	var path: String = world.save_path()
	var text: String = FileAccess.get_file_as_string(path)
	for legacy: bool in [false, true]:
		var data: Dictionary = JSON.parse_string(text)
		if legacy: data.equipped_items["weapon"] = {"name":"낡은 창", "type":"창", "slot":"weapon", "atk":5, "grade":"일반"}
		data.equipped_items["weapon"]["attackRangeCells"] = 3
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(data))
		file.close()
		root.remove_child(world)
		world.free()
		await process_frame
		await enter()
		evidence["old_save_legacy" if legacy else "old_save"] = [world.equipped_items["weapon"].get("name", ""), reach()]
		check(world._current_weapon_type() == "창" and reach() == 2, "an older save's %s: %d cells" % [world.equipped_items["weapon"].get("name", ""), reach()])

## Kill time of the same character against ordinary monsters of this field.
## AUTO stands still where the gun reaches and shoots 래피드 샷 from there: sideways
## 6 to 9 cells are more pixels than 9 x 32 (it was never cast there after #2620).
func rapid_auto() -> void:
	for gun: int in [RIFLE, 96374]:
		for heading: int in [0, 1, 3]:
			var ground: Vector2 = open_line(HEADINGS[heading], 13)
			be("총사", gun, ["래피드 샷"])
			world.inventory["정제석"] = 100
			place(ground)
			var foe: TwilightMonster = spawn_at(world._world_to_cell(ground) + HEADINGS[heading] * 12)
			var id: String = str(catalog.record_for("래피드 샷").id)
			var slots: Array = world.quickslots.duplicate(true)
			for i: int in world.quickslots.size(): world.quickslots[i] = {}
			world.quickslots[0] = {"kind":"skill", "id":"래피드 샷", "skill_id":id, "auto":true}
			skills.event_counts.clear()
			world.player.set_physics_process(true)
			world.set_process(true)
			await physics_frame
			world.player.set_auto_enabled(true)
			var frames: int = 0
			while frames < 1500 and int(skills.event_counts.get(id, 0)) < 3:
				world.hp = world._effective_max_hp()
				world.mp = world._effective_max_mp()
				await physics_frame
				frames += 1
			world.player.set_auto_enabled(false)
			world.set_process(false)
			world.player.set_physics_process(false)
			var label: String = "AUTO 래피드 샷 %s %s" % [world._current_weapon_type(), HEADINGS[heading]]
			evidence[label] = {"casts":int(skills.event_counts.get(id, 0)), "cells":world._weapon_cell_distance(foe), "px":roundi(foe.global_position.distance_to(world.player.global_position))}
			check(evidence[label].casts >= 3, "%s: %s" % [label, evidence[label]])
			world.quickslots = slots
			world._clear_monsters()

func kill_times(count: int) -> void:
	var chosen: Array = []
	for key: String in ["lineagem_base508:npc:355:spawn:1785:territory:774", "lineagem_base508:npc:720:spawn:423781:territory:1257", "lineagem_base508:npc:733:spawn:3230:territory:1257"]:
		var got: Dictionary = ROSTER.for_spawn_lookup(key, str(world.field_map.data.map_id), true)
		if check(not got.record.is_empty(), "%s: %s" % [key, got.reason]): chosen.append(got.record)
	evidence["foes"] = chosen.map(func(row: Dictionary) -> Array: return [row.get("name"), row.get("lv"), row.get("hp")])
	var ground: Vector2 = open_line(HEADINGS[1], 13)
	for row: Array in [["기사", 346, "창"], ["투사", CHAIN_SWORD, "체인소드"]]:
		be(row[0], row[1], [], 7)
		for foe_record: Dictionary in chosen:
			world.rng.seed = 523
			var times: Array = []
			for i: int in count:
				place(ground)
				var foe: TwilightMonster = world.MONSTER_SCENE.instantiate()
				world.monsters_root.add_child(foe)
				foe.global_position = world._cell_to_world(world._world_to_cell(ground) + HEADINGS[1] * 8)
				if not check(foe.setup(foe_record.duplicate(true), world.player, world, null), "a %s stands there" % foe_record.name): return
				foe.apply_hunt_balance()
				world.player.set_physics_process(true)
				world.set_process(true)
				await physics_frame
				world.player.set_auto_enabled(true)
				var clock: float = 0.0
				while clock < 60.0 and is_instance_valid(foe) and not foe.dead:
					world.hp = world._effective_max_hp()
					world.mp = world._effective_max_mp()
					await physics_frame
					clock += 1.0 / Engine.physics_ticks_per_second
				times.append(snappedf(clock, 0.01))
				world.player.set_auto_enabled(false)
				world.set_process(false)
				world.player.set_physics_process(false)
			var total: float = 0.0
			for value: float in times: total += value
			evidence["%s %s" % [row[2], foe_record.name]] = {"cells":reach(), "mean":snappedf(total / times.size(), 0.01), "times":times, "damage":world._melee_damage_stat(), "interval":world._normal_attack_interval()}
