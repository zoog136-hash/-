extends SceneTree
## Skill usage on the actual Main, the way a phone player does it, for every
## class (a fresh character each):
##  - learn: the skill window's 스킬북 구입 -> 스킬 습득 for every listed skill
##  - register: 퀵슬롯 · 자동 -> the 퀵슬롯 등록 picker -> its 왼쪽 1 button
##  - cast: a real screen touch on that quick slot with a target selected
## Sweep: every learned active skill of the class (also the ones the original
## shares with other classes) registers, and its quick slot press either casts
## (MP / HP / cooldown / motion / buff / toggle / summon) or says why.
## A cast that strikes nothing by itself moves the body as its original
## SpellClass.CastingMotionType says: a weapon swing only for Attack (user
## report 2026-12-24 "버프류 주문서류 사용할때마다 왜 공격모션이 나오지?").
## Effect samples per type: damage, buff, heal; passives change stats.
## Everything written under user:// is put back at the end.
const QA := preload("res://tests/qa_class_selection.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const RULES := preload("res://scripts/skill_rules.gd")
const SOURCE := preload("res://scripts/resources/current523_definition_rows.gd")
var checks: int = 0
var failures: Array[String] = []
var metrics: Dictionary = {}
var user_files: Dictionary = {}
var world: Node
var service
var reasons: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_USAGE_SWEEP_FAIL ", note)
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

func open_detail(id: String) -> Node:
	if world.hud.workspace.visible: world.hud._close_workspace()
	world.hud.open_skills_workspace(id)
	await frames(2)
	var view = world.hud.skills_view
	if not is_instance_valid(view) or str(view.selected.get("id","")) != id: return null
	view._process(1.0)
	return view

func learn(record: Dictionary) -> bool:
	var c = service.catalog
	if c.owned(record): return true
	var view = await open_detail(str(record.id))
	if view == null: return false
	if not view.book_button.disabled: view.book_button.pressed.emit()
	view = await open_detail(str(record.id))
	if view != null and not view.learn_button.disabled: view.learn_button.pressed.emit()
	return c.owned(record)

## 퀵슬롯 · 자동 -> picker -> touch on the bottom quick slot 1.
func register(record: Dictionary) -> String:
	var view = await open_detail(str(record.id))
	if view == null: return "detail"
	if view.quick_button.disabled: return "quick_disabled:" + view.quick_button.tooltip_text
	view.quick_button.pressed.emit()
	await frames(1)
	if world.hud.pending_quickslot_binding.is_empty(): return "picker:" + str(world.hud.message_label.text)
	var picked: bool = false
	for b: Node in world.hud.workspace.find_children("*","Button",true,false):
		if b is Button and (b as Button).text == "왼쪽 1" and (b as Button).is_visible_in_tree():
			(b as Button).pressed.emit(); picked = true; break
	await frames(1)
	var entry: Dictionary = world.quickslots[world.hud.quickslot_index(0)]
	if world.hud.workspace.visible: world.hud._close_workspace()
	if not picked: return "picker_button_missing"
	return "ok" if str(entry.get("skill_id",entry.get("id",""))) in [str(record.id),str(record.name)] else "picker_not_assigned"

func spawn(offset: Vector2):
	var actor = MONSTER.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"sweep_target","hp":60000,"lv":1,"mr":0,"ac":0},world.player,world,null)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + offset
	return actor

func cast(record: Dictionary) -> Dictionary:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	for m: Node in world.monsters_root.get_children(): m.free()
	# Right beside the player: line of sight holds on any start cell.
	var target = spawn(Vector2(world.tile_size*0.3,0))
	world.selected_monster = target
	world.hp = int(world._effective_max_hp()*0.5)
	world.mp = world._effective_max_mp()
	var before := {"thp":target.hp,"hp":world.hp,"mp":world.mp,"buffs":world.active_skill_buffs.duplicate(true),"toggles":service.toggles.duplicate(),"summon":service.summons.active()}
	world.hud.message_label.text = ""
	world.hud._close_workspace()
	world._update_hud()
	await frames(1)
	var swings: int = world.player.motion.sequence
	await tap(center(slot_control()))
	var result := {"swung":world.player.motion.sequence > swings,"pending":not world.pending_attack.is_empty(),"cooldown":float(world.skill_cooldowns.get(str(record.name),0)),
		"mp":int(before.mp)-world.mp,"msg":str(world.hud.message_label.text)}
	if result.pending:
		var id: int = int(world.pending_attack.get("id",-1))
		world._release_player_attack(id)
		world._release_player_attack(id)
	for f: int in 12: world.combat_flights._physics_process(1.0/30.0)
	await frames(2)
	result["damage"] = int(before.thp) - (int(target.hp) if is_instance_valid(target) else 0)
	result["heal"] = world.hp - int(before.hp)
	result["buff"] = world.active_skill_buffs != before.buffs
	result["toggle"] = service.toggles != before.toggles
	result["summon"] = service.summons.active() and not before.summon
	# 텔레포트 opens its destination window (기억 장소) instead of casting.
	result["window"] = str(world.hud.active_section) if world.hud.workspace.visible or str(world.hud.active_section) == "teleport" else ""
	result["cast"] = result.pending or result.cooldown > 0 or result.mp > 0 or result.buff or result.toggle or result.summon or result.heal > 0 or not str(result.window).is_empty()
	world.hud._close_workspace()
	world.pending_attack.clear(); world.player.cancel_attack()
	for m: Node in world.monsters_root.get_children(): m.free()
	world.selected_monster = null
	return result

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
func learn_fast(record: Dictionary) -> bool:
	var c = service.catalog
	if c.owned(record): return true
	if not c.reason(record,true).is_empty(): return false
	if not c.buy_book(str(record.id)): return false
	return c.learn(str(record.id))

## The picker's slot button: the registration check, then the assignment.
func register_fast(record: Dictionary) -> String:
	var reason: String = world._quickslot_registration_error("skill",str(record.id))
	if not reason.is_empty(): return reason
	world.hud._emit_quickslot_assignment(world.hud.quickslot_index(0),"skill",str(record.id))
	var entry: Dictionary = world.quickslots[world.hud.quickslot_index(0)]
	return "ok" if str(entry.get("skill_id",entry.get("id",""))) in [str(record.id),str(record.name)] else "picker_not_assigned"

## Real-UI samples: 상세 보기 keeps the chosen skill, the skill window's
## buttons learn it, the picker registers it and a screen touch casts it.
func ui_samples() -> void:
	var c = service.catalog
	c.learned.clear(); c.seed_starters(); c.revision += 1
	var first: Dictionary = c.record_for("실드")
	var second: Dictionary = c.record_for("에너지 볼트")
	var view = await open_detail(str(first.id))
	check(view != null, "detail opens on 실드")
	world.hud._close_workspace()
	world.hud.open_skills_workspace(str(second.id))
	await frames(3)
	view = world.hud.skills_view
	check(is_instance_valid(view) and str(view.selected.get("id","")) == str(second.id), "상세 보기 keeps the chosen skill, not the one of the last close")
	for name: String in ["쇼크 스턴","리덕션 아머"]:
		var record: Dictionary = c.record_for(name)
		check(await learn(record), "skill window buttons learn " + name)
	var stun: Dictionary = c.record_for("쇼크 스턴")
	world.equipped_items["weapon"] = {"name":"검증 양손검","type":"양손검","slot":"weapon"}
	world._invalidate_equipment_static()
	check(await register(stun) == "ok", "picker button registers 쇼크 스턴")
	var result: Dictionary = await cast(stun)
	check(result.cast, "quick slot touch casts 쇼크 스턴 " + str(result))

## A buff and the normal attack share the body: a buff waits while a hit is
## pending, and once cast it holds back neither the next attack nor its interval.
func buff_beside_attack() -> void:
	world.skill_cooldowns.clear(); world.skill_global_cooldown = 0
	world.active_skill_buffs.clear(); world.mp = world._effective_max_mp()
	var target = spawn(Vector2(world.tile_size*0.3,0))
	world.player.cancel_attack(); world.pending_attack.clear()
	check(world._queue_player_attack(target,"melee",func() -> void: pass,0.6,true), "a normal attack starts")
	world.auto_attack_timer = 0.6
	var id: int = int(world.pending_attack.get("id",-1))
	check(not world._cast_job_skill("실드",false) and world.player.motion.sequence == id and int(world.pending_attack.get("id",-1)) == id, "실드 waits for its hit")
	world.pending_attack.clear(); world.player.cancel_attack()
	check(world._cast_job_skill("실드",false) and world.active_skill_buffs.has("실드"), "실드 is cast between attacks")
	check(not world.player.motion.active and is_equal_approx(world.auto_attack_timer,0.6), "without a swing or a change of the attack interval")
	check(world._queue_player_attack(target,"melee",func() -> void: pass,0.6,true) and world.player.motion.sequence == id + 1, "the next attack starts at once")
	world.pending_attack.clear(); world.player.cancel_attack(); target.free()
	world.auto_attack_timer = 0.0; world.active_skill_buffs.clear()

var weapon_by_type: Dictionary = {}
## A skill with a weapon rule gets one of the catalog's weapons of that type.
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

## The reference skill test's open combat ground: line of sight holds.
func setup_grid() -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-17, -17, 38, 38)
	grid.cell_size = Vector2.ONE * world.tile_size
	grid.update()
	world.astar = grid
	# A new character stands in an original village, a safe zone where casts
	# are refused before payment (64598c78 / 8191b97e, 2026-12-10/12). With the
	# source map, cast on its own clear combat ground outside the village, as
	# reference_skills523_main_test does; the grid stays the no-pack fixture.
	var combat_ground: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(world.tile_size*0.3,0)]) if world.current523_aden_source_active() else Vector2.INF
	world.player.global_position = combat_ground if combat_ground.is_finite() else Vector2.ONE * world.tile_size * 0.5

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
	setup_grid()
	var records := job_records(job)
	var stat_before: Dictionary = c.static_stat_totals.duplicate(true)
	var learned := 0
	for pass_i: int in 2:
		for r: Dictionary in records:
			if not c.owned(r) and learn_fast(r): learned += 1
	c._ensure_stat_index()
	var passives := 0
	for r: Dictionary in records:
		if c.owned(r) and RULES.is_passive(c.resolve(r)) and str(c.resolve(r).get("mode","")) == "stats": passives += 1
	if passives > 0: check(c.static_stat_totals != stat_before, job + " learned stat passives change the character")
	var stats := {"listed":records.size(),"learned":learned,"active":0,"registered":0,"cast":0,"refused":0,"silent":[],"unregistered":[],"posed":0,"switched":0,"swung":[],"wrong_pose":[]}
	# Enough of every casting material: a refused cast shows no movement at all.
	for r: Dictionary in records:
		for material: String in c.resolve(r).get("items",{}): world.inventory[material] = 100000
	if job == "기사": buff_beside_attack()
	for r: Dictionary in records:
		# 텔레포트 starts a map loading that this stopped-world test never finishes.
		if not c.owned(r) or RULES.is_passive(c.resolve(r)) or str(c.resolve(r).get("mode","")) == "teleport": continue
		stats.active += 1
		var reg: String = register_fast(r)
		if reg != "ok":
			# Only an original/runtime hold may refuse a learned active skill.
			if reg.contains("현재 직업의 스킬이 아닙니다") or reg.begins_with("picker_"): stats.unregistered.append(str(r.name)+":"+reg)
			continue
		stats.registered += 1
		if not c.enabled(r): equip_for(r)
		var result: Dictionary = await cast(r)
		if result.cast: stats.cast += 1
		elif not str(result.msg).is_empty():
			stats.refused += 1
			reasons[str(result.msg)] = int(reasons.get(str(result.msg),0)) + 1
		else: stats.silent.append(str(r.name))
		var resolved: Dictionary = c.resolve(r)
		if result.cast and not result.pending and str(result.window).is_empty() and str(resolved.get("mode","")) not in ["attack","status","turn_undead"]:
			stats.posed += 1
			var original: Dictionary = SOURCE.row("SpellClass",int(resolved.get("source523",{}).get("spell_id",0)))
			if result.swung: stats.swung.append(str(r.name))
			if result.toggle: stats.switched += 1
			if result.toggle and result.swung: stats.wrong_pose.append(str(r.name) + " switched on")
			var held: int = world.player.motion.sequence
			if result.toggle:
				world.skill_cooldowns.clear(); world.skill_global_cooldown = 0
				if world._cast_job_skill(str(r.name),false) and world.player.motion.sequence != held: stats.wrong_pose.append(str(r.name) + " switched off")
			if result.swung != (int(original.get("CastingMotionType",0)) == 2): stats.wrong_pose.append(str(r.name))
		if job == "기사" and str(r.name) == "에너지 볼트":
			# A magic hit may miss: a few presses must land one.
			for attempt: int in 8:
				if result.damage > 0: break
				result = await cast(r)
			metrics["damage_sample"] = result.duplicate()
			check(result.damage > 0 and result.mp > 0, "damage sample: 에너지 볼트 hits the target and spends MP " + str(result))
		if str(r.name) == "실드":
			check(result.buff, job + " buff sample: 실드 adds its buff")
		if job == "요정" and str(r.name) == "힐":
			check(result.heal > 0, "heal sample: 힐 restores HP")
	check(stats.unregistered.is_empty(), job + " every learned active skill registers through the quick slot picker " + str(stats.unregistered))
	check(stats.silent.is_empty(), job + " every quick slot press casts or says why " + str(stats.silent))
	check(stats.posed > 0 and stats.wrong_pose.is_empty(), job + " a buff or heal swings the weapon only where the original casts with Attack " + str(stats.wrong_pose))
	check(stats.registered > 0 and stats.cast > 0, job + " casts from the quick slot")
	stats.erase("silent"); stats.erase("unregistered"); stats.erase("wrong_pose")
	metrics[job] = stats

func run() -> void:
	snapshot_user("user://")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "기사"), "actual Main entry")
	preload("res://tests/weightless_bag.gd").apply(world)
	await frames(10)
	service = world.original_skills
	for job: String in world.JOB_CLASS_ORDER:
		await sweep(job)
		if job == "기사": await ui_samples()
	world.queue_free()
	await frames(2)
	restore_user("user://")
	metrics["refusals"] = reasons
	print("SKILL_USAGE_SWEEP_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"metrics":metrics}))
	quit(0 if failures.is_empty() else 1)
