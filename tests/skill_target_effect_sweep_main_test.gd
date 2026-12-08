extends SceneTree
## User report 2026-12-07 "일부 스킬은 몬스터에 이펙트가 안 나온다": every
## player skill that acts on a target, cast the way a phone player does
## (fresh character per class, quick slot registration, a real touch on the
## quick slot with a target selected a little away from the player). For each
## skill whose original SpellClass row (the one the game shows) declares a
## target-side sprite (EffectExplosionSpriteID, SuccessEffectSpriteID, or an
## EffectSpriteID shown on the target because it has no explosion pairing),
## at least one original spell_effect node must be spawned ON THE TARGET (not on
## the player, not nowhere). Self-centred areas (self_circle) show their area
## effect at the player, which is where the original plays it.
## A declared stage the renderer cannot select (no cooked entry on Android,
## declared dummy, unresolved timing) is listed with its reason in the result
## evidence instead: that is a resource gap, not a missing spawn.
## Needs the private pack (otherwise only the static rules are checked):
##   godot --headless --path <repo> --script res://tests/skill_target_effect_sweep_main_test.gd -- --source523-pack=<root>
## `--android-effect-renderer` uses Android's cooked-only effect settings.
## `--jobs=기사,요정` limits the classes. Everything under user:// is put back.
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const RULES := preload("res://scripts/skill_rules.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
const SERVICE = preload("res://scripts/skills/skill_service.gd")
const TARGET_MODES := ["attack","status","turn_undead"]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {"skills":{},"unresolved":{},"no_target_sprite":[],"refused":{}}
var user_files: Dictionary = {}
var world: Node
var service
var with_pack: bool = false
var cooked_ids: Dictionary = {}
var only: PackedStringArray = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_TARGET_EFFECT_SWEEP_FAIL ", note)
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

## The SpellClass stages the game shows on the target of `skill` (see
## skill_service._emit_verified_source_effect / hit_effect_stage).
static func target_stages(skill: Dictionary, row: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if row.is_empty(): return out
	if int(row.get("EffectExplosionSpriteID",0)) > 0: out.append("impact")
	if int(row.get("SuccessEffectSpriteID",0)) > 0: out.append("success")
	if int(row.get("EffectSpriteID",0)) > 0 and (SERVICE.hit_effect_stage(skill,row,"impact") or SERVICE.hit_effect_stage(skill,row,"success")): out.append("effect")
	return out

func spell_views() -> Array:
	var views: Array = world.player.original_source_preview._overlay_nodes.duplicate()
	return views.filter(func(view: Variant) -> bool:
		return is_instance_valid(view) and view is PREVIEW and view._reference_overlay_parent.get("consumer") == "spell_effect")

func observe(before: Array, seen: Array) -> void:
	for view: Node2D in spell_views():
		if view in before: continue
		var identity: Dictionary = view._reference_overlay_parent.get("source_reference",{})
		seen.append({"stage":str(identity.get("stage","")),"row":int(identity.get("row",{}).get("ID",-1)),"position":view.global_position,"cooked":view.cooked_actor()})
		before.append(view)

func spawn(offset: Vector2):
	var actor = MONSTER.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"effect_target","hp":600000,"lv":1,"mr":0,"ac":10},world.player,world,null)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + offset
	return actor

## One quick slot touch on a fresh target; the spell_effect nodes it spawned.
func press(skill: Dictionary, near: bool = false) -> Dictionary:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	for m: Node in world.monsters_root.get_children(): m.free()
	var reach: float = world.tile_size*0.75 if near else clampf(float(skill.get("range",world.tile_size*1.4))*0.6,world.tile_size*1.1,world.tile_size*2.5)
	var target = spawn(Vector2(reach,0))
	if str(skill.get("mode","")) == "turn_undead": target.undead = true
	# The skill's own materials (마력의 돌, 명예 코인 ...) are in the bag.
	var materials: Variant = skill.get("items",{})
	if materials is Dictionary:
		for item: Variant in materials: world.inventory[str(item)] = int(world.inventory.get(str(item),0)) + int(materials[item])*4
	world.selected_monster = target
	world.hp = int(world._effective_max_hp()*0.8)
	world.mp = world._effective_max_mp()
	# An execute skill needs a low-health target.
	if float(skill.get("reference_execute_below",0)) > 0.0: target.hp = maxi(1,int(float(target.max_hp)*float(skill.reference_execute_below)*0.5))
	var mp_before: int = world.mp
	world.hud._close_workspace()
	world._update_hud()
	await frames(1)
	var before: Array = spell_views()
	var seen: Array = []
	var target_point: Vector2 = target.global_position
	var hit_point: Vector2 = target.combat_hit_position()
	await tap(center(slot_control()))
	observe(before,seen)
	if not world.pending_attack.is_empty():
		var id: int = int(world.pending_attack.get("id",-1))
		world._release_player_attack(id)
		world._release_player_attack(id)
	observe(before,seen)
	for f: int in 16:
		world.combat_flights._physics_process(1.0/30.0)
		observe(before,seen)
	# An original move (플래시 돌진) runs on the skill service tick (world
	# processing is off here); its sprite lands when the move is over.
	var moving: int = 0
	while (service.spell_move.busy() or not service._spell_move_effect.is_empty()) and moving < 120:
		service.tick(1.0/30.0)
		moving += 1
		observe(before,seen)
	await frames(2)
	observe(before,seen)
	# A delayed child (플링's AC 감소 디버프 after the 0.4 s cast) lands later.
	var waited: int = 0
	while seen.is_empty() and waited < 16:
		await create_timer(0.05).timeout
		waited += 1
		observe(before,seen)
	var paid: bool = float(world.skill_cooldowns.get(str(skill.get("name","")),0)) > 0 or float(world.skill_cooldowns.get(str(skill.get("id","")),0)) > 0 or world.mp < mp_before
	var result: Dictionary = {"cast":paid or not seen.is_empty(),"seen":seen,"target":target_point,"hit":hit_point,"player":world.player.global_position,"msg":str(world.hud.message_label.text)}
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
	return out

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

static func _child_chain(child: Dictionary) -> Array:
	var out: Array = []
	while not child.is_empty() and out.size() < 8:
		out.append("%s%s%s" % [str(child.get("effect","")),":"+str(child.get("status","")) if child.has("status") else "","+dash" if child.get("dash",false) else ""])
		child = child.get("next",{})
	return out

## The next weapon type (a skill refused for its weapon).
var _weapon_turn: int = 0
func equip_next(record: Dictionary) -> void:
	equip_for(record)
	if weapon_by_type.is_empty(): return
	var types: Array = weapon_by_type.keys()
	_weapon_turn = (_weapon_turn + 1) % types.size()
	var rec: Dictionary = weapon_by_type[types[_weapon_turn]]
	world.equipped_items["weapon"] = {"name":str(rec.name),"type":str(rec.get("type","")),"slot":"weapon"}
	world._invalidate_equipment_static()

func setup_grid() -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-17, -17, 38, 38)
	grid.cell_size = Vector2.ONE * world.tile_size
	grid.update()
	world.astar = grid
	world.player.global_position = Vector2.ONE * world.tile_size * 0.5

func sweep(job: String) -> void:
	if not check(QA.enter_game(world, job), "enter " + job): return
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
	world.rng.seed = 20261207
	seed(20261207)
	setup_grid()
	var records := job_records(job)
	for pass_i: int in 2:
		for r: Dictionary in records:
			if not c.owned(r): learn(r)
	var preview: Node2D = world.player.original_source_preview
	for r: Dictionary in records:
		if not c.owned(r): continue
		var skill: Dictionary = c.resolve(r)
		if RULES.is_passive(skill) or str(skill.get("mode","")) not in TARGET_MODES: continue
		var key: String = "%s %s" % [job,str(r.name)]
		if not only.is_empty() and str(r.name) not in only: continue
		var row: Dictionary = service._current_source_effect_row(skill)
		var stages: Array[String] = target_stages(skill,row)
		if stages.is_empty():
			evidence.no_target_sprite.append(key)
			continue
		var resolvable: Array[String] = []
		var reasons: Dictionary = {}
		for stage: String in stages:
			var selected: Dictionary = EFFECT.select_spell_row(row,stage,"patch523",preview._reference_request_context)
			if selected.get("ok",false):
				resolvable.append(stage)
				if not cooked_ids.is_empty() and not cooked_ids.has(int(selected.sprite_id)):
					if not evidence.has("phone_missing"): evidence["phone_missing"] = {}
					evidence.phone_missing["%s:%s" % [key,stage]] = int(selected.sprite_id)
			else: reasons[stage] = "%d:%s" % [int(row.get(EFFECT.STAGES[stage],0)),str(selected.get("reason",""))]
		if not reasons.is_empty(): evidence.unresolved[key] = reasons
		if resolvable.is_empty(): continue
		world.hud._emit_quickslot_assignment(world.hud.quickslot_index(0),"skill",str(r.id))
		var entry: Dictionary = world.quickslots[world.hud.quickslot_index(0)]
		if str(entry.get("skill_id",entry.get("id",""))) not in [str(r.id),str(r.name)]:
			check(false,key+": quick slot registration")
			continue
		if not c.enabled(r): equip_for(r)
		var self_area: bool = str(skill.get("shape","single")) == "self_circle"
		var on_target: Array = []
		var elsewhere: Array = []
		var last: Dictionary = {}
		var casts: int = 0
		for attempt: int in 8:
			last = await press(skill, attempt >= 4)
			var anchor: Vector2 = last.player if self_area else last.target
			# Strictly nearer the target than the caster (a close target included).
			var radius: float = minf(maxf(world.tile_size*0.9,72.0),(last.target as Vector2).distance_to(last.player)*0.5) if not self_area else maxf(world.tile_size*0.9,72.0)
			for view: Dictionary in last.seen:
				if view.stage not in resolvable: continue
				var close: bool = (view.position as Vector2).distance_to(anchor) <= radius or (not self_area and (view.position as Vector2).distance_to(last.hit) <= radius)
				if close: on_target.append(view.stage)
				else: elsewhere.append({"stage":view.stage,"at":view.position,"target":last.target,"player":last.player})
			if bool(last.get("cast",false)): casts += 1
			if not on_target.is_empty(): break
			if str(last.get("msg","")).contains("장비"): equip_next(r)
		evidence.skills[key] = {"shape":str(skill.get("shape","single")),"area":SERVICE.is_area_cast(skill),"row":int(row.get("ID",0)),"stages":resolvable,"on_target":on_target,"elsewhere":elsewhere.size(),"casts":casts,"msg":last.get("msg","")}
		var cast_any: bool = casts > 0
		if not cast_any:
			# The game refused every press (class element, weapon, state): no
			# cast, nothing to present. Listed, not a missing effect.
			evidence.refused[key] = str(last.get("msg",""))
			continue
		if on_target.is_empty():
			var flags: Array = skill.keys().filter(func(k: Variant) -> bool: return str(k).begins_with("reference_") or str(k).begins_with("approx") or str(k) in ["local_design","status","hits","dash","shape","attack_type"])
			evidence.skills[key]["debug"] = {"mode":skill.get("mode"),"flags":flags,"status":preview.source_effect_status.duplicate(),"local":SERVICE.PUBLIC_COMBAT.uses_local_effect(skill),"own_row":int(service._own_source_effect_row(skill).get("ID",0)),
				"approx_events":int(service.event_counts.get("approx_spell:"+str(skill.id),0)),"events":int(service.event_counts.get(str(skill.id),0)),"children":_child_chain(skill.get("approx_child",{})),"record_row":int(service._current_source_effect_row(c.record_for(str(skill.id))).get("ID",0))}
		check(not on_target.is_empty(),"%s: an original target-side effect %s (row %d) spawns on the %s; seen %s elsewhere %s msg '%s'" % [key,str(resolvable),int(row.get("ID",0)),"player area" if self_area else "target",str(last.get("seen",[]).map(func(v): return v.stage)),str(elsewhere),str(last.get("msg",""))])

## A reached level shows the original SpecialSprite LevelUpEffect on the
## character (the game's own level-up path).
func level_up_effect() -> void:
	var preview: Node2D = world.player.original_source_preview
	var selected: Dictionary = EFFECT.select_combat_result("level_up",preview._reference_request_context)
	evidence["level_up"] = {"selected":selected.get("ok",false),"reason":str(selected.get("reason","")),"sprite":selected.get("sprite_id",-1)}
	if not cooked_ids.is_empty() and selected.get("ok",false): evidence.level_up["phone_cooked"] = cooked_ids.has(int(selected.sprite_id))
	if not selected.get("ok",false): return
	var before: Array = preview._overlay_nodes.duplicate()
	world.experience = world.exp_need
	world._check_level_up()
	await frames(2)
	var shown: Array = (preview._overlay_nodes as Array).filter(func(view: Variant) -> bool:
		return is_instance_valid(view) and view not in before and str(view._reference_overlay_parent.get("request_key","")) == "current523:combat_result:level_up")
	check(not shown.is_empty(),"a level up shows the original LevelUpEffect on the character: "+str(preview.source_effect_status.get("reason","")))
	if not shown.is_empty(): check((shown[0] as Node2D).global_position.distance_to(world.player.global_position) < float(world.tile_size),"the level-up effect is on the player")

## Rules that do not need the pack.
func static_rules() -> void:
	var bolt: Dictionary = {"ID":1,"EffectSpriteID":15843,"EffectExplosionSpriteID":15844}
	check(Array(target_stages({"mode":"attack"},bolt)) == ["impact"],"a projectile row shows its explosion on the target")
	var shield: Dictionary = {"ID":2,"EffectSpriteID":100}
	check(Array(target_stages({"mode":"attack","id":"x"},shield)) == ["effect"],"a row with only EffectSpriteID shows it on the target")
	check(target_stages({"mode":"attack"},{}).is_empty(),"no row, no target sprite")

func run() -> void:
	static_rules()
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--android-effect-renderer" in args:
		EFFECT.raw_effects_in_play = false
		COOKED.COMPOSITOR.screen_copy_available = false
		COOKED.reset_for_tests()
	var base: String = ""
	var jobs_arg: String = ""
	for v: String in args:
		# The cooked pack's effect index (effects/effect_index.bin of the r6
		# actor pack): its action domains select the effect, as on a phone.
		if v.begins_with("--cooked-effect-index="):
			var raw: PackedByteArray = FileAccess.get_file_as_bytes(v.trim_prefix("--cooked-effect-index="))
			var index: Variant = bytes_to_var(COOKED.zstd_frame_bytes(raw,256*1024*1024))
			if check(index is Dictionary and index.has("domains"),"cooked effect index readable"): EFFECT.cooked_domain_index = index
		# One sprite ID per line: the overlays the phone actually has (r6
		# bundles + OTA feedback sidecar). Reported, not asserted.
		if v.begins_with("--cooked-sprite-ids="):
			for line: String in FileAccess.get_file_as_string(v.trim_prefix("--cooked-sprite-ids=")).split("\n",false):cooked_ids[int(line)] = true
		if v.begins_with("--source523-pack="): base = v.trim_prefix("--source523-pack=")
		if v.begins_with("--jobs="): jobs_arg = v.trim_prefix("--jobs=")
		if v.begins_with("--only="): only = v.trim_prefix("--only=").split(",",false)
	if base.is_empty():
		print("SKILL_TARGET_EFFECT_SWEEP_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack":false,"evidence":"no private pack given: static rules only"}, false, "target effect sweep on actual Main")))
		quit(0 if failures.is_empty() else 1)
		return
	snapshot_user("user://")
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
	HOST.refresh()
	with_pack = true
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	for i: int in 1500:
		if bool(world.get("current523_aden_play_active")): break
		await process_frame
	check(QA.enter_game(world, "기사"), "actual Main entry")
	await frames(10)
	service = world.original_skills
	var jobs: Array = world.JOB_CLASS_ORDER if jobs_arg.is_empty() else Array(jobs_arg.split(","))
	for job: String in jobs: await sweep(job)
	await level_up_effect()
	world.queue_free()
	await frames(2)
	restore_user("user://")
	print("SKILL_TARGET_EFFECT_SWEEP_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"pack":true,"raw_effects":EFFECT.raw_effects_in_play,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)
