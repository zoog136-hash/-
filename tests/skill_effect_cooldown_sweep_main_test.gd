extends SceneTree
## Every class skill on the actual Main, the way a phone player uses it
## (fresh character per class, quick slot registration, a real screen touch on
## the quick slot with a target selected). Three sweeps per cast:
##  - effect: the press changes the game the way its mode says (damage, buff,
##    heal, status, summon, toggle, movement, window) or the game says why;
##  - cooldown: the reuse delay written is the skill's (original CastDelay when
##    the record is bound to an original row, × the cooldown factor), the quick
##    slot shows it, a press just before the end waits and one after casts;
##  - presentation: the cast requests its effect; a skill bound to an original
##    row that selects an original effect shows no TWILIGHT effect beside it.
## With `-- --source523-pack=<root>` (local, private pack) the original rows,
## CastDelay and effect selection are checked for every bound skill too.
## Everything written under user:// is put back at the end.
const QA := preload("res://tests/qa_class_selection.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const RULES := preload("res://scripts/skill_rules.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
## Modes whose press must change the game (or say why).
const DAMAGE_MODES := ["attack"]
const SELF_MODES := ["buff","counter","stealth","local_buff"]
var checks: int = 0
var failures: Array[String] = []
var metrics: Dictionary = {}
var user_files: Dictionary = {}
var world: Node
var service
var with_pack: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_EFFECT_COOLDOWN_SWEEP_FAIL ", note)
	return ok

func frames(n: int = 2) -> void:
	for i: int in n: await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event,true)

func tap(at: Vector2) -> void:
	touch(at,true); await process_frame
	touch(at,false); await frames(2)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*0.5) if is_instance_valid(control) else Vector2.INF

func slot_control() -> Control:
	var control: Control = world.hud.original_quickslot_control(0) if world.hud.has_method("original_quickslot_control") else null
	return control if control != null else world.hud.v20_quickslot_buttons[0]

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

func spawn(offset: Vector2):
	var actor = MONSTER.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"sweep_target","hp":60000,"lv":1,"mr":0,"ac":0},world.player,world,null)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + offset
	return actor

func statuses(m: Node) -> Array:
	var out: Array = []
	if not is_instance_valid(m): return out
	for name: String in ["stun_remaining","silence_remaining","hold_remaining","fear_remaining","poison_remaining","slow_remaining","bleed_remaining"]:
		if float(m.get(name)) > 0: out.append(name)
	if service.status.debuffs.has(m.get_instance_id()): out.append("debuff")
	return out

## TWILIGHT effects of this skill (a learned passive may add its own on a hit).
func reference_live(id: String) -> int:
	var effects: Variant = service.vfx.get("reference_effects")
	if not is_instance_valid(effects): return 0
	return (effects.live as Array).filter(func(item: Dictionary) -> bool: return str(item.id) == id).size()

func source_overlays() -> int:
	return (world.player.original_source_preview._overlay_nodes as Array).size()

## One quick slot touch with a fresh target beside the player.
func press(record: Dictionary) -> Dictionary:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	for m: Node in world.monsters_root.get_children(): m.free()
	var target = spawn(Vector2(world.tile_size*0.3,0))
	world.selected_monster = target
	world.hp = int(world._effective_max_hp()*0.5)
	world.mp = world._effective_max_mp()
	var before := {"thp":target.hp,"hp":world.hp,"mp":world.mp,"buffs":world.active_skill_buffs.keys(),"toggles":service.toggles.duplicate(),"summon":service.summons.active(),"pos":world.player.global_position,"ref":reference_live(str(record.id)),"src":source_overlays()}
	world.hud.message_label.text = ""
	world.hud._close_workspace()
	world._update_hud()
	await frames(1)
	var factor: float = world._skill_cooldown_factor()
	await tap(center(slot_control()))
	var r := {"cooldown":float(world.skill_cooldowns.get(str(record.name),0)),"factor":factor,"mp":int(before.mp)-world.mp,"msg":str(world.hud.message_label.text),"pending":not world.pending_attack.is_empty()}
	if r.pending:
		var id: int = int(world.pending_attack.get("id",-1))
		world._release_player_attack(id)
		world._release_player_attack(id)
	for f: int in 12: world.combat_flights._physics_process(1.0/30.0)
	await frames(2)
	r["damage"] = int(before.thp) - (int(target.hp) if is_instance_valid(target) else 0)
	r["heal"] = world.hp - int(before.hp)
	r["status"] = statuses(target)
	r["buff"] = world.active_skill_buffs.keys().any(func(k): return k not in before.buffs)
	r["toggle"] = service.toggles != before.toggles or r.msg.ends_with(" ON") or r.msg.ends_with(" OFF")
	r["summon"] = service.summons.active() and not before.summon
	r["moved"] = (world.player.global_position - before.pos).length() > 1.0
	r["window"] = world.hud.workspace.visible
	r["reference"] = reference_live(str(record.id)) - int(before.ref)
	r["source"] = source_overlays() - int(before.src)
	# The HUD refreshes its quick slot readout every 0.15 s of its own clock.
	world._update_hud()
	if world.hud.get("refresh_clock") != null: world.hud.refresh_clock = 0.0
	await frames(2)
	r["label"] = str(world.hud.quickslot_cooldown_labels[0].text) if world.hud.get("quickslot_cooldown_labels") is Array and not world.hud.quickslot_cooldown_labels.is_empty() else ""
	var resolved: Dictionary = service.catalog.resolve(record)
	if r.cooldown > 0.2:
		world.skill_global_cooldown = 0
		world._tick_skill_cooldowns(r.cooldown - 0.1)
		r["ready_before"] = service.ready(resolved)
		world._tick_skill_cooldowns(0.2)
		world.skill_global_cooldown = 0
		r["ready_after"] = service.ready(resolved)
		if not r.ready_after:
			world.hud.message_label.text = ""
			service.ready(resolved, true)
			r["after_reason"] = str(world.hud.message_label.text)
	world.hud._close_workspace()
	world.pending_attack.clear(); world.player.cancel_attack()
	for m: Node in world.monsters_root.get_children(): m.free()
	world.selected_monster = null
	for k: Variant in world.active_skill_buffs.keys():
		if k not in before.buffs: world.active_skill_buffs.erase(k)
	service.toggles = before.toggles.duplicate()
	return r

func reflected(mode: String, r: Dictionary) -> bool:
	var any: bool = r.damage > 0 or r.heal > 0 or not r.status.is_empty() or r.buff or r.toggle or r.summon or r.moved or r.window
	if mode in DAMAGE_MODES: return r.damage > 0 or not r.status.is_empty() or r.moved or r.buff
	if mode in SELF_MODES: return r.buff or r.toggle
	if mode == "heal": return r.heal > 0 or r.buff
	if mode == "summon": return r.summon or r.buff
	return any

func job_records(job: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in service.catalog.records:
		var allowed: Array = r.get("classes",[r.get("class","공용")])
		if not (allowed.has(job) or str(r.get("class","")) == "공용"): continue
		if r.has("equipment_spell523") or bool(r.get("runtime_blocked",false)): continue
		out.append(r)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return service.catalog.minimum_level_for(a) < service.catalog.minimum_level_for(b))
	return out

## Same owners the 스킬북 구입 / 스킬 습득 buttons call.
func learn(record: Dictionary) -> bool:
	var c = service.catalog
	if c.owned(record): return true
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

func setup_grid() -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-17, -17, 38, 38)
	grid.cell_size = Vector2.ONE * world.tile_size
	grid.update()
	world.astar = grid
	world.player.global_position = Vector2.ONE * world.tile_size * 0.5

## Original CastDelay (ms) of a bound record for its class, -1 when unbound.
func source_delay(record: Dictionary, job: String) -> int:
	var profile: Dictionary = service.catalog.source523.profiles.get(str(record.id),{})
	if not profile.get("row") is Dictionary: return -1
	return int(service.catalog.source523.source_cast_timing(profile, job).delay_ms)

func original_effect_row(record: Dictionary) -> bool:
	var row: Dictionary = service._current_source_effect_row(record)
	return not row.is_empty() and service._row_has_original_effect(row)

func sweep(job: String) -> void:
	check(QA.enter_game(world, job), "enter " + job)
	await frames(4)
	var c = service.catalog
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world._clear_monsters()
	c.learned.clear(); c.seed_starters(); c.revision += 1
	for i: int in world.quickslots.size(): world.quickslots[i] = {}
	world.active_skill_buffs.clear()
	world.level = 80
	world.gold = 100000000
	# Hit rolls repeat run to run (a magic hit may miss; 12 presses land one).
	world.rng.seed = 20261130
	seed(20261130)
	setup_grid()
	var records := job_records(job)
	for pass_i: int in 2:
		for r: Dictionary in records:
			if not c.owned(r): learn(r)
	var stats := {"active":0,"cast":0,"reflected":0,"refused":0,"cooldown_checked":0,"source_delay":0,"source_effect":0,"reference_effect":0}
	var no_effect: Array = []
	for r: Dictionary in records:
		if not c.owned(r): continue
		var resolved: Dictionary = c.resolve(r)
		var mode: String = str(resolved.get("mode",""))
		if RULES.is_passive(resolved) or mode == "teleport": continue
		stats.active += 1
		world.hud._emit_quickslot_assignment(world.hud.quickslot_index(0),"skill",str(r.id))
		var entry: Dictionary = world.quickslots[world.hud.quickslot_index(0)]
		if str(entry.get("skill_id",entry.get("id",""))) not in [str(r.id),str(r.name)]: continue
		if not c.enabled(r): equip_for(r)
		var result: Dictionary = await press(r)
		for attempt: int in 12:
			if reflected(mode,result) or not result.msg.is_empty(): break
			result = await press(r)
		var cast: bool = result.cooldown > 0 or result.mp > 0 or result.pending or reflected(mode,result)
		# A refusal message with nothing paid is a refusal (the first press of
		# a class may still settle the player onto the test ground).
		if not result.msg.is_empty() and result.cooldown <= 0 and result.mp <= 0 and not result.pending: cast = false
		if not cast:
			check(not result.msg.is_empty(), "%s %s: the quick slot press casts or says why" % [job, r.name])
			stats.refused += 1
			continue
		stats.cast += 1
		var label: String = "%s %s (%s)" % [job, r.name, mode]
		# Effect sweep.
		if reflected(mode,result): stats.reflected += 1
		else:
			no_effect.append("%s:%s" % [r.name, mode])
			# A target-conditional skill (detection, cleansing, taunt) has
			# nothing to change on a plain target; the others must act.
			check(mode not in DAMAGE_MODES + SELF_MODES + ["summon"], label + ": the cast changes the game " + str(result))
		# Cooldown sweep.
		var expected: float = float(resolved.get("cooldown",0)) * result.factor * clampf(1 - service.equipment_modifier(resolved,"cooldown_percent")/100.0,.1,1)
		if mode not in ["toggle_proc"] and not result.toggle:
			stats.cooldown_checked += 1
			check(absf(result.cooldown - expected) < 0.011, label + ": reuse delay %.3f = skill %.3f %s" % [result.cooldown, expected, str(result)])
			var delay: int = source_delay(r, job)
			if delay > 0:
				stats.source_delay += 1
				check(absf(float(resolved.cooldown) - delay/1000.0) < 0.001, label + ": original CastDelay %d ms, record %.3f s" % [delay, float(resolved.cooldown)])
			if result.cooldown >= 0.05: check(not result.label.is_empty(), label + ": the quick slot shows the reuse delay ")
			if result.cooldown > 0.2:
				check(not bool(result.ready_before), label + ": a press before the end waits")
				# A living summon keeps its own hold (가디언 유지 중), not the delay.
				check(bool(result.ready_after) or (mode == "summon" and result.summon), label + ": a press after the end casts " + str(result.get("after_reason","")))
		# Presentation sweep.
		if original_effect_row(r):
			stats.source_effect += 1
			check(int(result.reference) == 0, label + ": no TWILIGHT effect beside the original")
		elif int(result.reference) > 0: stats.reference_effect += 1
	stats["no_effect"] = no_effect
	metrics[job] = stats
	check(stats.cast > 0, job + " casts from the quick slot")

func run() -> void:
	snapshot_user("user://")
	var base: String = ""
	for v: String in OS.get_cmdline_user_args():
		if v.begins_with("--source523-pack="): base = v.trim_prefix("--source523-pack=")
	if not base.is_empty():
		var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
		HOST.refresh()
		with_pack = true
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	if with_pack:
		for i: int in 1500:
			if bool(world.get("current523_aden_play_active")): break
			await process_frame
	check(QA.enter_game(world, "기사"), "actual Main entry")
	await frames(10)
	service = world.original_skills
	var jobs: Array = world.JOB_CLASS_ORDER
	for v: String in OS.get_cmdline_user_args():
		if v.begins_with("--jobs="): jobs = Array(v.trim_prefix("--jobs=").split(","))
	for job: String in jobs: await sweep(job)
	world.queue_free()
	await frames(2)
	restore_user("user://")
	print("SKILL_EFFECT_COOLDOWN_SWEEP_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"pack":with_pack,"metrics":metrics}))
	quit(0 if failures.is_empty() else 1)
