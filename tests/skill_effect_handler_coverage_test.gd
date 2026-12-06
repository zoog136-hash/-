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
## ALLOWLIST: rows that truly cannot run offline, each with its reason (empty now).
const QA := preload("res://tests/qa_class_selection.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const RULES := preload("res://scripts/skill_rules.gd")
const PROFILES := preload("res://scripts/skills/reference_profiles523.gd")
const ALLOWLIST: Dictionary = {}
const PASSIVE_MODES: Array[String] = ["stats", "proc", "mark", "stack_attack", "stack_defense", "upgrade", "amplify", "recovery", "local_passive"]
const LOCAL_ACTIVE_MODES: Array[String] = ["local_buff", "local_heal", "local_toggle"]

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
		out.append(r)
	return out

## Whether the resolved row reaches an owner that does something.
func effect_problem(record: Dictionary) -> String:
	var c = service.catalog
	var res: Dictionary = c.resolve(record)
	var mode: String = str(res.get("mode",""))
	if bool(record.get("runtime_blocked",false)): return "runtime_blocked: " + str(record.get("reference_offline_hold523", record.get("source_direct523_hold","")))
	if mode == "official_pending": return "official_pending"
	if RULES.is_passive(res):
		if mode not in PASSIVE_MODES: return "passive mode without owner: " + mode
		if mode == "stats" and res.get("stats",{}).is_empty(): return "passive without stats"
		if mode == "upgrade":
			var rel: Dictionary = c.relations.get(str(record.id),{})
			if str(rel.get("upgrades_from","")).is_empty() or c.record_for(str(rel.upgrades_from)).is_empty(): return "upgrade without base"
		return ""
	if service.stackable.handles(res) or service.progression.is_toggle(res): return ""
	if service._has_custom_cast_owner(res):
		return "" if mode in LOCAL_ACTIVE_MODES or mode in service.CAST_MODES else "local owner mode " + mode
	if mode not in service.CAST_MODES: return "active mode without owner: " + mode
	match mode:
		"attack":
			var any: bool = int(res.get("power",0)) > 0 or int(res.get("hits",0)) > 0 or not res.get("reference_debuff",{}).is_empty() \
				or int(res.get("reference_dot",0)) > 0 or not res.get("approx_child",{}).is_empty() or res.has("damage_dice") or res.has("source523")
			if not any: return "attack without damage or debuff"
		"status":
			if str(res.get("status","")).is_empty() and res.get("debuff",{}).is_empty(): return "status without status"
		"buff", "counter":
			var any: bool = not res.get("stats",{}).is_empty() or int(res.get("reference_shield",0)) > 0 or float(res.get("counter_chance",0)) > 0 \
				or res.has("approx_self_child") or res.has("source523") or res.has("reference_pulse") or res.has("skill_stats") \
				or not res.get("reference_reset_skills",[]).is_empty() or not res.get("reference_cleanse",[]).is_empty() or res.has("reference_deck")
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

func setup_grid() -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-17, -17, 38, 38)
	grid.cell_size = Vector2.ONE * world.tile_size
	grid.update()
	world.astar = grid
	world.player.global_position = Vector2.ONE * world.tile_size * 0.5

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
	if not c.reason(record,true).is_empty(): return false
	if not c.buy_book(str(record.id)): return false
	return c.learn(str(record.id))

var weapon_by_type: Dictionary = {}
func equip_for(record: Dictionary) -> void:
	if weapon_by_type.is_empty():
		for rec: Variant in world.item_db:
			if rec is Dictionary and str(rec.get("slot","")) == "weapon" and not str(rec.get("name","")).is_empty():
				var t: String = world._normalized_weapon_type(str(rec.get("type","")))
				if not t.is_empty() and not weapon_by_type.has(t): weapon_by_type[t] = rec
	for t: String in weapon_by_type:
		var rec: Dictionary = weapon_by_type[t]
		world.equipped_items["weapon"] = {"name":str(rec.name),"type":str(rec.get("type","")),"slot":"weapon"}
		world._invalidate_equipment_static()
		if service.catalog.enabled(record): return

func cast_once(record: Dictionary) -> Dictionary:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	for m: Node in world.monsters_root.get_children(): m.free()
	world.player.global_position = Vector2.ONE * world.tile_size * 0.5
	var target: TwilightMonster = spawn()
	world.selected_monster = target
	world.hp = world._effective_max_hp()
	world.mp = world._effective_max_mp()
	var resolved: Dictionary = service.catalog.resolve(record)
	for item: String in resolved.get("items",{}): world.inventory[PROFILES.local_item_name(resolved,item)] = 999
	var buffs_before: Dictionary = world.active_skill_buffs.duplicate(true)
	var counters_before: int = service.shields.size()
	world.hud.message_label.text = ""
	var cast: bool = world._cast_job_skill(str(record.id))
	if not world.pending_attack.is_empty():
		var id: int = int(world.pending_attack.get("id",-1))
		world._release_player_attack(id)
		world._release_player_attack(id)
	for f: int in 12: world.combat_flights._physics_process(1.0/30.0)
	await frames(1)
	var out := {"cast":cast,"msg":str(world.hud.message_label.text)}
	if is_instance_valid(target):
		out["damage"] = target.max_hp - target.hp
		out["debuff"] = not service.status.debuffs.get(target.get_instance_id(),{}).get("sources",{}).is_empty()
		out["status"] = target.stun_remaining > 0 or target.hold_remaining > 0 or target.fear_remaining > 0 or target.slow_remaining > 0 or target.bleed_remaining > 0 or target.silence_remaining > 0
	out["buff"] = world.active_skill_buffs != buffs_before or service.shields.size() != counters_before
	out["effect"] = int(out.get("damage",0)) > 0 or bool(out.get("debuff",false)) or bool(out.get("status",false)) or bool(out.buff)
	world.pending_attack.clear(); world.player.cancel_attack()
	for m: Node in world.monsters_root.get_children(): m.free()
	world.selected_monster = null
	return out

func live_admitted() -> void:
	var c = service.catalog
	var admitted: Array[Dictionary] = []
	for r: Dictionary in c.records:
		if bool(r.get("reference_pvp_to_npc523",false)): admitted.append(r)
	metrics["pvp_to_npc_admitted"] = admitted.size()
	check(admitted.size() >= 24, "the 24 former offline holds are admitted against monsters " + str(admitted.size()))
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
		check(str(r.get("desc","")).contains("몬스터에게 적용"), "detail explains the PvE adaptation " + name)
		var res: Dictionary = c.resolve(r)
		if str(res.get("mode","")) == "upgrade":
			var base: Dictionary = c.record_for(str(c.relations[str(r.id)].upgrades_from))
			var patched: Dictionary = c.resolve(base)
			var patch: Dictionary = c.relations[str(r.id)].get("patch",{})
			var applied: bool = bool(patched.get("reference_upgrade523",false))
			for key: String in patch: applied = applied and patched.get(key) == patch[key]
			check(applied, "upgrade patch reaches its base " + name + " -> " + str(base.name))
			results[name] = "upgrade"
			continue
		if RULES.is_passive(res):
			c._ensure_stat_index()
			var gained: bool = true
			for key: String in res.get("stats",{}): gained = gained and float(c.static_stat_totals.get(key,0)) > 0
			check(gained and not res.get("stats",{}).is_empty(), "passive stat applies " + name + " " + str(res.get("stats",{})))
			results[name] = "passive"
			continue
		if not c.enabled(r): equip_for(r)
		var outcome: Dictionary = {}
		for attempt: int in 12:
			outcome = await cast_once(r)
			if outcome.cast and outcome.effect: break
		results[name] = outcome
		check(outcome.cast and outcome.effect, "admitted skill acts on a monster " + name + " " + str(outcome))
	metrics["live"] = results

func run() -> void:
	snapshot_user("user://")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "기사"), "actual Main entry")
	await frames(8)
	service = world.original_skills
	check(PROFILES.OFFLINE_PLAYER_TARGET_TO_NPC, "PvP-only public profiles follow the PvE admission decision")
	static_audit()
	await live_admitted()
	world.queue_free()
	await frames(2)
	restore_user("user://")
	print("SKILL_EFFECT_HANDLER_RESULT ", JSON.stringify({"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures,"metrics":metrics}))
	quit(0 if failures.is_empty() else 1)
