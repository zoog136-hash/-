extends SceneTree
## Every skill a class lists in its skill window has a working effect owner.
## 2026-12-06 "미구현 스킬들이 너무 많다": the 24 rows that only showed
## "미구현 · 오프라인 실행 보류" (originals aimed at another player) now run
## their public TWILIGHT 근사 profile against monsters, following the user
## decision 2026-11-16 (player_skills523.PVP_TARGET_TO_NPC).
##  - static: no listed row stays runtime_blocked / source-blocked, and each
##    row resolves to a mode the cast or passive owners execute with an effect
##  - live: each admitted former hold is learned by its own class and casts on
##    a monster with a visible effect (damage, debuff, status, buff, counter,
##    passive stat or the base skill's upgrade patch).
## ALLOWLIST: rows that truly cannot run offline, each with its reason.
const QA := preload("res://tests/qa_class_selection.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const RULES := preload("res://scripts/skill_rules.gd")
const PROFILES := preload("res://scripts/skills/reference_profiles523.gd")
const ALLOWLIST: Dictionary = {"m523:spell:17744":"클리어 샷: TargetKind 601 is a party member other than the caster; there is no party"}
const GUNNER := preload("res://scripts/skills/gunner_spells523.gd")
const PASSIVE_MODES: Array[String] = ["stats", "proc", "mark", "stack_attack", "stack_defense", "upgrade", "amplify", "recovery", "local_passive"]
const LOCAL_ACTIVE_MODES: Array[String] = ["local_buff", "local_heal"]

var checks: int = 0
var failures: Array[String] = []
var metrics: Dictionary = {}
var user_files: Dictionary = {}
var world: Node
var service

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_EFFECT_HANDLER_FAIL ", note)
	return ok

func frames(n: int = 2) -> void:
	for i: int in n: await process_frame

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full,FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func listed(job: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in service.catalog.records:
		var allowed: Array = r.get("classes",[r.get("class","공용")])
		if not (allowed.has(job) or str(r.get("class","")) == "공용"): continue
		if r.has("equipment_spell523"): continue
		# A map skill (GivenSpellClassID) is owned through its Land, never
		# learned, like an equipment spell through its item.
		if r.has("map_spell523"): continue
		# User rule 2026-12-08: a row with no original 523 spell (or one that
		# needs such a row first) is blocked, never listed as playable.
		if not original_chain(r):
			check(bool(r.get("runtime_blocked", false)) or original_bound(r), "unbound skill is blocked " + str(r.name))
			continue
		out.append(r)
	return out

func original_bound(r: Dictionary) -> bool:
	return service.catalog.original_spell_bound(r)

## The row and every prerequisite/upgrade base it needs are original rows.
func original_chain(r: Dictionary, seen: Dictionary = {}) -> bool:
	var id: String = str(r.get("id",""))
	if seen.has(id): return true
	seen[id] = true
	if not service.catalog.original_spell_bound(r) and service.catalog.by_id.has(id) and not r.has("equipment_spell523"):
		if bool(r.get("runtime_blocked", false)): return false
	var relation: Dictionary = service.catalog.relations.get(id, {})
	var needed: Array = []
	if not str(relation.get("upgrades_from","")).is_empty(): needed.append(str(relation.upgrades_from))
	for raw: Variant in relation.get("requires_skill", []): needed.append(str(raw))
	for base_id: String in needed:
		var base: Dictionary = service.catalog.record_for(base_id)
		if not base.is_empty() and not original_chain(base, seen): return false
	return true

## A passive that changes something: stat rows, invoke/transform rows or a combat owner.
func passive_has_effect(record: Dictionary, res: Dictionary) -> bool:
	var mode: String = str(res.get("mode",""))
	for value: Variant in res.get("stats",{}).values():
		if (value is float or value is int) and value != 0: return true
	var approx: Dictionary = res.get("source_approx523",{})
	if not approx.get("rows",[]).is_empty() or not approx.get("invokes",[]).is_empty() or not approx.get("transforms",[]).is_empty(): return true
	# 컨트롤 오라: a row of the step its learned auras reach.
	var steps: Dictionary = approx.get("steps",{})
	if not steps.is_empty(): return steps.rows.all(func(rows: Array) -> bool: return not rows.is_empty())
	if not res.get("source_direct523",{}).get("rows",[]).is_empty(): return true
	if replaces_a_cast_effect(str(record.id)): return true
	if not res.get("reference_extra_use", []).is_empty(): return true # 타임 클리어
	# 브레이크 샷: 배리어 / 카운터 add buff groups to what 브레이크 샷 removes.
	var breaks: Dictionary = {GUNNER.BREAK_BARRIER:67471, GUNNER.BREAK_COUNTER:67721}
	if breaks.has(GUNNER.spell_of(str(record.id))): return not GUNNER.numbers(int(breaks[GUNNER.spell_of(str(record.id))]), "SpellBuffGroup").is_empty()
	if mode == "upgrade":
		var parent: Variant = service.catalog.relations.get(str(record.id),{}).get("upgrades_from")
		return parent != null and not service.catalog.record_for(str(parent)).is_empty()
	return mode in PASSIVE_MODES and mode != "stats"

## 기가 드라이브 has no number of its own: its original SpellTransformID puts a
## stronger effect spell in the place of the one a listed skill casts (썬더
## 플릭 107273 -> 107403). It counts only when that skill's owner reads the
## replacement (source_reference_hits, _transformed_passes_reduction) and the
## replacement differs in what they read.
func replaces_a_cast_effect(id: String) -> bool:
	var source523 = service.catalog.source523
	var transforms: Dictionary = source523.source_transforms()
	for base_id: String in source523.REFERENCE_SOURCE_EFFECTS:
		var from: int = int(source523.REFERENCE_SOURCE_EFFECTS[base_id])
		var base: Dictionary = service.catalog.record_for(base_id)
		if base_id == id or base.is_empty() or bool(base.get("runtime_blocked", false)): continue
		for entry: Dictionary in transforms.get(from, []):
			if str(entry.skill) != id: continue
			if source523.source_attack_multiple(int(entry.to)) != source523.source_attack_multiple(from) \
					or source523.passes_reduction(int(entry.to)) != source523.passes_reduction(from): return true
	return false

## 포텐셜 has no number of its own either: its buff changes what a worn weapon
## invokes. It counts only for the buff its owner reads, and with the pack only
## when the rows really replace a spell.
func replaces_weapon_spells(res: Dictionary) -> bool:
	const OWNER = preload("res://scripts/crafting/weapon_spell_buff523.gd")
	if int(res.get("weapon_spells523",0)) != OWNER.BUFF_CLASS: return false
	return OWNER.SOURCE.not_installed() or not OWNER.spells().is_empty()

## Whether the resolved row reaches an owner that does something.
func effect_problem(record: Dictionary) -> String:
	var c = service.catalog
	var res: Dictionary = c.resolve(record)
	var mode: String = str(res.get("mode",""))
	if bool(record.get("runtime_blocked",false)): return "runtime_blocked: " + str(record.get("reference_offline_hold523", record.get("source_direct523_hold","")))
	if mode == "official_pending": return "official_pending"
	if RULES.is_passive(res):
		if mode not in PASSIVE_MODES: return "passive mode without owner: " + mode
		return "" if passive_has_effect(record, res) else "passive without stats or owner"
	if service.stackable.handles(res) or service.progression.is_toggle(res): return ""
	if service._has_custom_cast_owner(res):
		return "" if mode in LOCAL_ACTIVE_MODES or mode in service.CAST_MODES else "local owner mode " + mode
	if mode not in service.CAST_MODES: return "active mode without owner: " + mode
	match mode:
		"attack":
			var any: bool = int(res.get("power",0)) > 0 or int(res.get("hits",0)) > 0 or not res.get("reference_debuff",{}).is_empty() \
				or int(res.get("reference_dot",0)) > 0 or not res.get("approx_child",{}).is_empty() or res.has("damage_dice") or res.has("source523") or res.has("mana_drain523") \
				or res.has(service.WEAK_ELEMENTAL.KEY) \
				or (str(res.get("gunner523","")) in ["break"] and not GUNNER.numbers(67461, "SpellBuffGroup").is_empty())
			if not any: return "attack without damage or debuff"
		"status":
			if str(res.get("status","")).is_empty() and res.get("debuff",{}).is_empty() and not res.has("source_contract"): return "status without status"
		"buff", "counter":
			var any: bool = not res.get("stats",{}).is_empty() or int(res.get("reference_shield",0)) > 0 or float(res.get("counter_chance",0)) > 0 \
				or res.has("approx_self_child") or res.has("source523") or res.has("reference_pulse") or res.has("skill_stats") \
				or not res.get("reference_cleanse",[]).is_empty() or res.has("reference_deck") \
				or replaces_weapon_spells(res) or bool(res.get("reference_magic_normal", false)) # 매직 마스터: the staff strikes with magic
			if not any: return mode + " without stats"
	return ""

func static_audit() -> void:
	var c = service.catalog
	var total: Dictionary = {}
	var missing: Array[String] = []
	var allowed_seen: Dictionary = {}
	for job: String in world.JOB_CLASS_ORDER:
		world.job_class = job
		c.revision += 1
		for r: Dictionary in listed(job):
			total[str(r.id)] = true
			var problem: String = effect_problem(r)
			var hold: String = str(c.resolve(r).get("source523_block_reason",""))
			if problem.is_empty() and not hold.is_empty() and c.permitted(r): problem = "source block: " + hold
			if problem.is_empty(): continue
			if ALLOWLIST.has(str(r.id)):
				allowed_seen[str(r.id)] = true
				continue
			missing.append("%s %s(%s): %s" % [job, str(r.name), str(r.id), problem])
	metrics["listed_unique"] = total.size()
	metrics["without_effect"] = missing.size()
	check(missing.is_empty(), "every listed skill has an implemented effect owner " + str(missing))
	for id: String in ALLOWLIST:
		check(not str(ALLOWLIST[id]).is_empty(), "allowlist entry carries a reason " + id)

func spawn() -> TwilightMonster:
	var actor: TwilightMonster = MONSTER.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"effect_target","hp":200000,"lv":1,"mr":0,"ac":0},world.player,world,null)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + Vector2(world.tile_size*0.6,0)
	return actor

var base_position: Vector2 = Vector2.ZERO
## With a loaded field (original pack maps) cast from a real clear combat cell;
## otherwise the reference skill test's open AStar ground.
func setup_grid() -> void:
	if world.field_map != null:
		var point: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world,[Vector2(world.tile_size*0.3,0),Vector2(world.tile_size*3,0),Vector2(-50,0),Vector2(0,50),Vector2(0,-50),Vector2(50,50),Vector2(-50,-50)])
		if point.is_finite():
			base_position = point
			world.player.global_position = base_position
			return
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-17, -17, 38, 38)
	grid.cell_size = Vector2.ONE * world.tile_size
	grid.update()
	world.astar = grid
	base_position = Vector2.ONE * world.tile_size * 0.5
	world.player.global_position = base_position

func learn(record: Dictionary) -> bool:
	var c = service.catalog
	if c.owned(record): return true
	var rel: Dictionary = c.relations.get(str(record.id),{})
	for need: Variant in rel.get("requires_skill",[]):
		var base: Dictionary = c.record_for(str(need))
		if not base.is_empty() and not learn(base): return false
	var parent: Variant = rel.get("upgrades_from")
	if parent != null and not str(parent).is_empty():
		var base: Dictionary = c.record_for(str(parent))
		if base.is_empty() or not learn(base): return false
	# An aura-counting passive (컨트롤 오라) is measured with one aura to count.
	for aura: String in record.get("source_approx523",{}).get("steps",{}).get("chain",[]).slice(0,1):
		c.learned[aura] = 1
		c.revision += 1
	return learn_one(record)

## The skill window's 스킬북 구입 -> 습득, or (native 523 rows without a host
## price) the original skill book the skill merchant sells, used from the bag.
var native_books: Dictionary = {}
var native_drop_learned: Dictionary = {}
func learn_one(record: Dictionary) -> bool:
	var c = service.catalog
	if c.owned(record): return true
	if not c.reason(record,true).is_empty(): return false
	if record.get("book_cost") is int or record.get("book_cost") is float:
		return c.buy_book(str(record.id)) and c.learn(str(record.id))
	if native_books.is_empty():
		var contracts: Dictionary = preload("res://scripts/shop/source523_skill_books.gd")._contracts()
		for key: String in contracts: native_books[str(contracts[key].skill_id)] = str(contracts[key].name)
	var book: String = str(native_books.get(str(record.id), ""))
	if book.is_empty():
		# With the original 523 pack a native row is learned from its original
		# skill book (monster/quest drop, patch523 learn_skill_book). This test
		# grants the learned state directly to measure the effect.
		c.learned[str(record.id)] = 1
		c.revision += 1
		native_drop_learned[str(record.id)] = true
		return true
	world.inventory[book] = int(world.inventory.get(book,0)) + 1
	return c.learn(str(record.id), book)

## Each skill starts bare-handed, as before #1513 left item_db without
## weapons: a weapon equipped for one weapon-bound skill must not stay on for
## the next skill (its original weapon range and detection would change).
func unequip_weapon() -> void:
	if world.equipped_items.has("weapon") or world.equipped_items.has("offhand"):
		world.equipped_items.erase("weapon")
		world.equipped_items.erase("offhand")
		world._invalidate_equipment_static()

var weapon_by_type: Dictionary = {}
func equip_for(record: Dictionary) -> void:
	if weapon_by_type.is_empty():
		# Weapons come from the original 523 item registration (catalog_db 아이템)
		# since #1513 removed the Inven catalog from item_db; item_db is kept
		# for the pack-less fixture records.
		for rec: Variant in world.item_db + world.catalog_db.get("아이템", []):
			if rec is Dictionary and str(rec.get("slot","")) == "weapon" and not str(rec.get("name","")).is_empty():
				var t: String = world._normalized_weapon_type(str(rec.get("type","")))
				if not t.is_empty() and not weapon_by_type.has(t): weapon_by_type[t] = rec
	# Original RequiredEquipSlotID 19: 다크 스턴 34842, 다크 미러 34872.
	if bool(record.get("requires_shield523", false)): world.equipped_items["offhand"] = {"name":"검사 방패","type":"방패","slot":"offhand"}
	for t: String in weapon_by_type:
		var rec: Dictionary = weapon_by_type[t]
		world.equipped_items["weapon"] = {"name":str(rec.name),"type":str(rec.get("type","")),"slot":"weapon"}
		world._invalidate_equipment_static()
		if service.catalog.enabled(record): return
	# A weapon type the item table does not carry (e.g. 총): a fixture weapon.
	for t: Variant in record.get("weapons",[]):
		world.equipped_items["weapon"] = {"name":"검사 " + str(t),"type":str(t),"slot":"weapon"}
		world._invalidate_equipment_static()
		if service.catalog.enabled(record): return
	# Without the pack no weapon record is listed: a fixture weapon of a type
	# its original rows name (피닉스 119732 / 119742).
	if weapon_by_type.is_empty() and (record.get("weapons",[]) as Array).is_empty() and not record.get("approx_weapon_types",[]).is_empty():
		var types: Dictionary = preload("res://scripts/animation/source_weapon_banks.gd").data().get("local_weapon_type_to_source",{})
		for t: String in types:
			world.equipped_items["weapon"] = {"name":"검사 " + t,"type":t,"slot":"weapon"}
			world._invalidate_equipment_static()
			if service.catalog.enabled(record): return
	# Elf element / class spell-group mastery: select the skill's own group.
	var groups = world.get("spell_group_conversion")
	if groups != null and groups.members.has(groups.source_id(record)):
		var group: int = int(groups.members[groups.source_id(record)].SpellGroupID)
		if str(world.job_class) == "요정":
			for school: String in ["water","earth","wind","fire"]:
				service.catalog.schools["요정"] = school
				if groups.current_group() == group: break
		else:
			groups.state.classes[str(world.job_class)] = {"group":group,"count":0}
		service.catalog.revision += 1
		# With its group chosen, the weapon of its WeaponType row (아쿠아 애로우
		# 77881: 3, the bow).
		if not record.get("approx_weapon_types", []).is_empty():
			for t: String in weapon_by_type:
				world.equipped_items["weapon"] = {"name":str(weapon_by_type[t].name),"type":str(weapon_by_type[t].get("type","")),"slot":"weapon"}
				world._invalidate_equipment_static()
				if service.catalog.enabled(record): return

func player_state() -> Dictionary:
	return {"buffs":hash(world.active_skill_buffs),"shields":hash(service.shields),"toggles":hash(service.toggles),"progression":hash(service.progression.on),
		"stacks":hash(service.stacks),"marks":hash(service.marks),"summon":service.summons.active(),
		"concealed":world.is_player_concealed(),"cloak":float(service.estimated_nodes.get("cloak_lock")),
		"poisoned":world.player.is_poisoned(),"pos":world.player.global_position,"moving":service.spell_move.busy()}

## A skill that takes hold by chance is cast until it does. The number of casts
## follows its own chance p, so that all of them missing is under one in a
## million: (1 - p)^n < 0.000001. The lowest is 위크니스 / 디지즈: 0.14, with the
## 0.95 of a magic hit 0.133, so 97 casts; the former fixed 30 missed in
## 0.86^30 = 1.1 % of the runs.
func casts_for(resolved: Dictionary) -> int:
	var chance: float = minf(float(resolved.get("approx_child", {}).get("hit_chance", 1.0)), float(resolved.get("status_chance", 1.0)))
	var actor: TwilightMonster = spawn()
	chance *= service.hit_chance(resolved, actor)
	actor.free()
	if chance <= 0.0: return 30
	return maxi(30, ceili(log(0.000001) / log(1.0 - minf(chance, 0.95))))

## One cast with every resource a cast may ask for. "effect" lists what changed.
func cast_once(record: Dictionary) -> Dictionary:
	# Finish an earlier original spell move (플래시 ...) of this stopped world.
	for i: int in 20:
		if service.spell_move.busy(): service.spell_move.tick(0.5)
	service.summons.clear()
	world.active_skill_buffs.clear()
	world.patch523_npc_spells.player_buffs.clear() # 임페리얼 배리어 holds the hands for 4 s
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	for m: Node in world.monsters_root.get_children(): m.free()
	world.player.global_position = base_position
	var resolved: Dictionary = service.catalog.resolve(record)
	var target: TwilightMonster = spawn()
	if bool(resolved.get("reference_dash",false)) or bool(resolved.get("spell_move523",{}).get("ok",false)) or str(resolved.get("mode","")) in ["summon"] or str(resolved.get("local_kind","")) == "guardian": target.global_position = world.player.global_position + Vector2(world.tile_size*3,0)
	else: target.global_position = world.player.global_position + Vector2(world.tile_size*0.3,0)
	target.undead = str(resolved.get("mode","")) == "turn_undead"
	if target.undead: target.monster_type = "언데드"
	if float(resolved.get("reference_execute_below",0)) > 0: target.hp = int(target.max_hp * float(resolved.reference_execute_below) * 0.5)
	var thp: int = target.hp
	if resolved.has("mana_drain523"): target.mp = 1000
	var tmp: int = target.mp
	# 세인트 컨퓨즈 only lengthens the stuns its rows list: one is on the target.
	var listed: Array = resolved.get("reference_extend_buffs", [])
	if not listed.is_empty(): service.status.set_source_debuff(target, "listed", 5.0, {}, service.status.buff_identity(int(listed[0])))
	# 디텍션 and 카운터 디텍션 bring out one that hides.
	var hidden: bool = str(resolved.get("mode","")) == "detect" and target.set_concealed523(true)
	world.selected_monster = target
	world.hp = int(world._effective_max_hp() * 0.5)
	world.mp = 0 if str(resolved.get("mode","")) == "convert" or resolved.has("mana_drain523") else maxi(world._effective_max_mp(), 100000)
	world.player.clear_status_effects()
	service.estimated_nodes.cloak_lock = 0.0
	if str(resolved.get("mode","")) == "cleanse" or resolved.get("statuses",[]).has("poison") or resolved.get("reference_cleanse",[]).has("poison"): world.player.apply_poison(10,1)
	if service.stackable.handles(resolved):
		# Charges come from normal hits and kills (원본 충전형).
		for i: int in 200:
			service.stackable.tick(5.0)
			service.stackable.on_event("on_kill", {})
			service.stackable.on_event("on_hit", {"by_spell":false})
	for field: String in ["items","proc_items"]:
		for item: String in resolved.get(field,{}): world.inventory[PROFILES.local_item_name(resolved,item)] = 99999
	for item: String in ["화살","은 화살","탄환","총알","마력의 돌","정령옥","흑요석","정제석","인장석","신성석","영혼석","번개석","명예 코인","혈정석","흑마법 결정체","에테르 결정체"]:
		world.inventory[item] = maxi(99999, int(world.inventory.get(item,0)))
		world.inventory["스킬 재료 · " + item] = 99999
	var before: Dictionary = player_state()
	var hp_before: int = world.hp
	var mp_before: int = world.mp
	world.hud.message_label.text = ""
	var cast: bool = world._cast_job_skill(str(record.id))
	if not world.pending_attack.is_empty():
		var id: int = int(world.pending_attack.get("id",-1))
		world._release_player_attack(id)
		world._release_player_attack(id)
	for f: int in 12: world.combat_flights._physics_process(1.0/30.0)
	await frames(1)
	var after: Dictionary = player_state()
	var out := {"cast":cast,"msg":str(world.hud.message_label.text),"changed":[]}
	if is_instance_valid(target):
		if thp - target.hp > 0 or target.dead: out.changed.append("damage")
		var sources: Dictionary = service.status.debuffs.get(target.get_instance_id(),{}).get("sources",{}).duplicate()
		if float(sources.get("listed",{}).get("remaining",0)) > 5.0: out.changed.append("longer_debuff")
		sources.erase("listed")
		if not sources.is_empty(): out.changed.append("debuff")
		if target.stun_remaining > 0 or target.hold_remaining > 0 or target.fear_remaining > 0 or target.slow_remaining > 0 or target.bleed_remaining > 0 or target.silence_remaining > 0 or target.poison_remaining > 0: out.changed.append("status")
		if service.invokes.contract.get("life_id", -1) == target.life_id: out.changed.append("contract")
		if service.gunner.enemies.has(target.get_instance_id()): out.changed.append("cold_or_broken_buff")
		if target.aggro_remaining > 2.0: out.changed.append("taunt")
		if target.mp < tmp: out.changed.append("drained")
		if hidden and not target.concealed523: out.changed.append("revealed")
	elif cast: out.changed.append("damage")
	for key: String in before:
		if before[key] != after[key]: out.changed.append(key)
	if world.hp > hp_before: out.changed.append("heal")
	if str(resolved.get("mode","")) == "convert" and world.mp > mp_before: out.changed.append("mana")
	# 위크 엘리멘탈 changes nothing: it tells the target's weakness.
	if resolved.has(service.WEAK_ELEMENTAL.KEY) and out.msg.contains("취약 속성: "): out.changed.append("told")
	if world.hud.workspace.visible and str(world.hud.active_section) == "teleport": out.changed.append("teleport_window")
	# A refused press changes nothing that counts (the actor may still settle).
	out["effect"] = cast and not out.changed.is_empty()
	if world.hud.workspace.visible: world.hud._close_workspace()
	world.pending_attack.clear(); world.player.cancel_attack()
	for m: Node in world.monsters_root.get_children(): m.free()
	world.selected_monster = null
	return out

func live_admitted() -> void:
	var c = service.catalog
	# The former holds: public profiles whose original (or whose base) targets
	# another player. With the native pack some run on their native PvE route.
	var admitted: Array[Dictionary] = []
	var profiles: Dictionary = PROFILES.profiles()
	for id: String in profiles:
		var required: String = str(profiles[id].get("requires",""))
		var player_only: bool = PROFILES._other_player_target(id, c.source523.profiles.get(id,{})) \
			or (str(profiles[id].runtime.get("mode","")) == "upgrade" and not required.is_empty() and PROFILES._other_player_target(required, c.source523.profiles.get(required,{})))
		if player_only and id != "lm_ad6488f0cedbc544": admitted.append(c.record_for(id))
	var by_fallback: int = 0
	for r: Dictionary in admitted:
		check(not bool(r.get("runtime_blocked",false)) and not r.has("reference_offline_hold523"), "former offline hold runs " + str(r.get("name","")))
		by_fallback += int(bool(r.get("reference_pvp_to_npc523",false)))
	metrics["former_holds"] = admitted.size()
	metrics["pvp_to_npc_fallbacks"] = by_fallback
	check(admitted.size() == 24, "the 24 former offline holds are covered " + str(admitted.size()))
	var results: Dictionary = {}
	for r: Dictionary in admitted:
		var job: String = str(r["class"])
		check(QA.enter_game(world, job), "enter " + job)
		await frames(2)
		world.set_process(false)
		world.player.set_physics_process(false)
		world.player.set_auto_enabled(false)
		world._clear_monsters()
		c.learned.clear(); c.seed_starters(); c.revision += 1
		world.active_skill_buffs.clear()
		world.level = 90
		world.gold = 1000000000
		setup_grid()
		var name: String = str(r.name)
		if not check(learn(r), "learn " + name + " as " + job + ": " + c.reason(r,true)): continue
		if bool(r.get("reference_pvp_to_npc523",false)):
			check(str(r.get("desc","")).contains("몬스터에게 적용"), "detail explains the PvE adaptation " + name)
		var res: Dictionary = c.resolve(r)
		if str(res.get("mode","")) == "upgrade" and bool(r.get("reference_pvp_to_npc523",false)):
			var base: Dictionary = c.record_for(str(c.relations[str(r.id)].upgrades_from))
			var patched: Dictionary = c.resolve(base)
			var patch: Dictionary = c.relations[str(r.id)].get("patch",{})
			var applied: bool = bool(patched.get("reference_upgrade523",false))
			for key: String in patch: applied = applied and patched.get(key) == patch[key]
			# A base open on its original rows runs the replacing spell instead
			# (데스페라도 48671 -> 115192).
			applied = applied or (patched.has("approx_transform") and (patched.has("source_approx523_active") or patched.has("source_debuff") or patched.has("source_kill_debuff")))
			check(applied, "upgrade patch reaches its base " + name + " -> " + str(base.name))
			results[name] = "upgrade"
			continue
		if RULES.is_passive(res):
			c._ensure_stat_index()
			var gained: bool = passive_has_effect(r, res)
			for key: String in res.get("stats",{}): gained = gained and float(c.static_stat_totals.get(key,0)) > 0
			check(gained, "passive applies " + name + " " + str(res.get("stats",{})))
			results[name] = "passive"
			continue
		unequip_weapon()
		if not c.enabled(r): equip_for(r)
		var outcome: Dictionary = {}
		for attempt: int in casts_for(res):
			outcome = await cast_once(r)
			if outcome.cast and outcome.effect: break
		outcome["msg"] = str(outcome.get("msg",""))
		results[name] = outcome
		check(outcome.cast and outcome.effect, "admitted skill acts on a monster " + name + " " + str(outcome))
	metrics["live"] = results


func prepare_job(job: String) -> void:
	check(QA.enter_game(world, job), "enter " + job)
	await frames(2)
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world._clear_monsters()
	service.catalog.learned.clear(); service.catalog.seed_starters(); service.catalog.revision += 1
	service.toggles.clear()
	world.active_skill_buffs.clear()
	world.level = 90
	world.gold = 1000000000
	setup_grid()

## Every skill each class can learn: an active cast changes something
## measurable; a passive contributes stats, a combat owner or an upgrade patch.
func live_all() -> void:
	var c = service.catalog
	var silent: Array[String] = []
	var unlearned: Array[String] = []
	var counts := {"active":0,"passive":0,"measured":0}
	for job: String in world.JOB_CLASS_ORDER:
		await prepare_job(job)
		var records := listed(job)
		for pass_i: int in 3:
			for r: Dictionary in records:
				if not c.owned(r): learn_one(r)
		c._ensure_stat_index()
		for r: Dictionary in records:
			if not c.owned(r) and c.permitted(r) and not bool(r.get("source_bag_book",false)):
				unlearned.append("%s %s: %s" % [job, str(r.name), c.reason(r,true)])
			if not c.owned(r) or ALLOWLIST.has(str(r.id)): continue
			var res: Dictionary = c.resolve(r)
			var mode: String = str(res.get("mode",""))
			if RULES.shown_passive(res) and not service.stackable.handles(res):
				counts.passive += 1
				var ok: bool = passive_has_effect(r, res)
				if res.has("reference_always_on"): # worn as a buff without a press
					service._keep_always_on()
					ok = world.active_skill_buffs.has(str(r.name))
					world.active_skill_buffs.erase(str(r.name))
				if ok: counts.measured += 1
				else: silent.append("%s %s(%s) passive %s %s" % [job, str(r.name), str(r.id), mode, str(res.get("stats",{}))])
				continue
			if mode == "teleport": continue # opens the map loader this stopped-world test never finishes
			counts.active += 1
			if str(r.get("class","")) == "요정" and str(r.get("school","")) in ["water","earth","wind","fire"]: c.schools["요정"] = str(r.school)
			unequip_weapon()
			if not c.enabled(r): equip_for(r)
			var outcome: Dictionary = {}
			for attempt: int in casts_for(res):
				outcome = await cast_once(r)
				if outcome.effect: break
			if outcome.effect: counts.measured += 1
			elif world.field_map == null and service.estimated_nodes.kind(res) == "grab" and str(outcome.msg) == "이동할 수 있는 경로가 없습니다":
				# This stopped test world has no walkable field map for the grab
				# dash; the press says why. The actual-map sweeps cast it.
				counts["needs_field_map"] = int(counts.get("needs_field_map",0)) + 1
			else: silent.append("%s %s(%s) %s %s" % [job, str(r.name), str(r.id), mode, str(outcome)])
	metrics["live_all"] = counts
	metrics["no_measurable_effect"] = silent.size()
	metrics["unlearned"] = unlearned
	metrics["native_drop_book_rows"] = native_drop_learned.size()
	check(unlearned.is_empty(), "every listed skill of the class can be learned " + str(unlearned))
	check(silent.is_empty(), "every learnable skill has a measurable effect " + str(silent))

func run() -> void:
	snapshot_user("user://")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "기사"), "actual Main entry")
	preload("res://tests/weightless_bag.gd").apply(world)
	await frames(8)
	service = world.original_skills
	check(PROFILES.OFFLINE_PLAYER_TARGET_TO_NPC, "PvP-only public profiles follow the PvE admission decision")
	static_audit()
	await live_admitted()
	await live_all()
	world.queue_free()
	await frames(2)
	restore_user("user://")
	print("SKILL_EFFECT_HANDLER_RESULT ", JSON.stringify({"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures,"metrics":metrics}))
	quit(0 if failures.is_empty() else 1)
