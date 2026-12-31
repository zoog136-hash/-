extends SceneTree
## Every class skill on the actual Main, the way a phone player uses it
## (fresh character per class, quick slot registration, a real screen touch on
## the quick slot with a target selected). Three sweeps per cast:
##  - effect: the press changes the game the way its mode says (damage, buff,
##    heal, status, summon, toggle, movement, window) or the game says why;
##  - cooldown: the reuse delay written is the skill's (original CastDelay when
##    the record is bound to an original row, × the cooldown factor), the quick
##    slot shows it, a press just before the end waits and one after casts;
##  - presentation: observe each source phase from the cast and independently
##    test each declared SpellClass phase up to its first drawable frame.
## With `-- --source523-pack=<root>` (local, private pack) the original rows,
## CastDelay and effect selection are checked for every bound skill too.
## `--android-effect-renderer --twilight-cooked-actors=<cooked root>` tests with
## Android's cooked-only, copy-free effect settings. `--probe-spell-effects=ID,ID`
## runs just the per-phase resource check. Add `--require-source-effect-frames`
## when all phases of the named fixture spells should have drawable frames.
## Everything written under user:// is put back at the end.
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const ELF = preload("res://scripts/skills/elf_original523.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const RULES := preload("res://scripts/skill_rules.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const PRESENTATION = preload("res://scripts/animation/source_presentation_policy.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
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
var checked_source_phases: Dictionary = {}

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

func spell_views() -> Array:
	var views: Array = world.player.original_source_preview._overlay_nodes.duplicate()
	views.append_array(world.combat_flights.get_children())
	return views.filter(func(view: Variant) -> bool:
		return is_instance_valid(view) and view is PREVIEW and view._reference_overlay_parent.get("consumer") == "spell_effect")

func observe_spell_views(before: Array, observations: Dictionary) -> void:
	for view: Node2D in spell_views():
		if view in before: continue
		var identity: Dictionary = view._reference_overlay_parent.source_reference
		var frame: Dictionary = view.reference_source_frame_status()
		var state: Dictionary = {"sprite":frame.get("source_actor_id",-1),"action":frame.get("source_action_id",-1),"drawable":drawable_effect(view)}
		var key: String = "%d:%s" % [int(identity.row.ID),str(identity.stage)]
		if not observations.get(key,{}).get("drawable",false): observations[key] = state

func drawable_effect(view: Node2D) -> bool:
	if view.cooked_actor():
		return view._cooked_state >= 0 and view._sprite_bounds(view._cooked_sprites).has_area()
	return view._sprite_bounds(view._layers + view._effect_nodes.values() + view._composite_nodes.values()).has_area()

func unavailable_overlay(preview: Node2D, selected: Dictionary, reason: String) -> Dictionary:
	if reason == "strict_source_effect_timing_unresolved":
		return {"state":"timing_unresolved","reason":reason}
	if reason != "current523_item_effect_cooked_overlay_missing":
		return {"state":"renderer_failed","reason":reason}
	var inputs: Dictionary = COOKED.request_inputs(selected.manifest_path,selected.manifest_sha256,selected.sprite_id,selected.role_actions,selected.loop_policy,"overlay",{},preview.playback_mode_override)
	var path: String = COOKED.root().path_join(COOKED.file_for(inputs))
	if not FileAccess.file_exists(path):
		return {"state":"cooked_sprite_bundle_missing","reason":reason}
	var bundle: Dictionary = COOKED.load_actor(path)
	if not bundle.ok:
		return {"state":"renderer_failed","reason":bundle.error}
	if not bundle.actor.entries.has(COOKED.entry_key(inputs)):
		return {"state":"cooked_action_entry_missing","reason":reason}
	return {"state":"renderer_failed","reason":reason}

func probe_spell_phase(preview: Node2D, row: Dictionary, phase: String, facing: int, selected: Dictionary) -> Dictionary:
	if not selected.get("ok",false):
		return {"state":"selection_unavailable","reason":str(selected.get("reason",""))}
	var result: Dictionary = {"action":int(selected.action_id)}
	if not preview.notify_current_source_spell_event(row,phase,Vector2.INF,facing):
		result.merge(unavailable_overlay(preview,selected,str(preview.source_effect_status.get("reason",""))))
		return result
	var view: Node2D = preview._overlay_nodes.pop_back()
	var source_direction: int = view.source_facing
	var frames_in_direction: Array = view._playback_tracks.idle.directions[source_direction]
	# A valid source track may start on an intentionally empty pose. Use its
	# own frame timing and stop as soon as the same renderer has a drawable pose.
	var elapsed: float = 0.0
	var position_in_track: float = 0.0
	var leading_frames: int = 0
	for frame: Dictionary in frames_in_direction:
		if drawable_effect(view): break
		leading_frames += 1
		if leading_frames == frames_in_direction.size(): break
		elapsed += PRESENTATION.duration(frame)
		var next_frame: Dictionary = frames_in_direction[leading_frames]
		var next_sample: float = elapsed + PRESENTATION.duration(next_frame)*0.5
		view.advance_reference_source(next_sample-position_in_track,"idle",source_direction)
		position_in_track = next_sample
	var status: Dictionary = view.reference_source_frame_status()
	var matching: bool = status.get("source_actor_id") == selected.sprite_id and status.get("source_action_id") == selected.action_id
	var correct_backend: bool = EFFECT.raw_effects_in_play or view.cooked_actor()
	if drawable_effect(view) and matching and correct_backend:
		result.merge({"state":"drawable","lead_in_frames":leading_frames,"first_frame":view.last_source_frame,"cooked":view.cooked_actor()})
	else:
		result.merge({"state":"renderer_failed","reason":"source_frame_identity_or_backend_differs" if not matching or not correct_backend else "no_drawable_source_frame"})
	view.free()
	return result

func audit_source_phases(preview: Node2D, row: Dictionary, facing: int) -> Dictionary:
	var phases: Dictionary = {}
	var id: int = int(row.get("ID",0))
	if id <= 0: return phases
	for phase: String in EFFECT.STAGES:
		var field: String = EFFECT.STAGES[phase]
		var sprite: int = int(row.get(field,0))
		if sprite <= 0: continue
		var key: String = "%d:%s" % [id,phase]
		if not checked_source_phases.has(key):
			var selected: Dictionary = EFFECT.select_spell_row(row,phase,"patch523",preview._reference_request_context)
			var evidence: Dictionary = probe_spell_phase(preview,row,phase,facing,selected)
			evidence.merge({"spell":id,"field":field,"sprite":sprite})
			if phase == "effect": evidence["declared_action"] = row.get("EffectSpriteActionNo")
			checked_source_phases[key] = evidence
			check(evidence.state == "drawable" or (evidence.state != "renderer_failed" and not str(evidence.get("reason","")).is_empty()), "%s first source frame or specific unavailable reason: %s" % [key,evidence])
		phases[phase] = checked_source_phases[key]
	return phases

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
	# 마나 드레인 takes a monster's MP, up to what the caster is short of.
	var drains: bool = service.catalog.resolve(record).has("mana_drain523")
	if drains:
		world.mp = 0
		target.mp = 1000
	var before := {"thp":target.hp,"hp":world.hp,"mp":world.mp,"buffs":world.active_skill_buffs.keys(),"toggles":service.toggles.duplicate(),"summon":service.summons.active(),"pos":world.player.global_position,"ref":reference_live(str(record.id)),"src":source_overlays()}
	world.hud.message_label.text = ""
	world.hud._close_workspace()
	world._update_hud()
	await frames(1)
	var factor: float = world._skill_cooldown_factor()
	var previous_views: Array = spell_views() if with_pack else []
	var observed: Dictionary = {}
	await tap(center(slot_control()))
	var r := {"cooldown":float(world.skill_cooldowns.get(str(record.name),0)),"factor":factor,"mp":int(before.mp)-world.mp,"msg":str(world.hud.message_label.text),"pending":not world.pending_attack.is_empty()}
	if with_pack: observe_spell_views(previous_views,observed)
	if r.pending:
		var id: int = int(world.pending_attack.get("id",-1))
		world._release_player_attack(id)
		world._release_player_attack(id)
	if with_pack: observe_spell_views(previous_views,observed)
	for f: int in 12:
		world.combat_flights._physics_process(1.0/30.0)
		if with_pack: observe_spell_views(previous_views,observed)
	await frames(2)
	if with_pack: observe_spell_views(previous_views,observed)
	r["damage"] = int(before.thp) - (int(target.hp) if is_instance_valid(target) else 0)
	r["heal"] = world.hp - int(before.hp)
	r["status"] = statuses(target)
	r["drained"] = drains and is_instance_valid(target) and target.mp < 1000 and world.mp > 0
	# 위크 엘리멘탈 changes nothing: it tells the target's weakness.
	r["told"] = record.has("reveals_weakness523") and str(world.hud.message_label.text).contains("취약 속성: ")
	r["buff"] = world.active_skill_buffs.keys().any(func(k): return k not in before.buffs)
	r["toggle"] = service.toggles != before.toggles or r.msg.ends_with(" ON") or r.msg.ends_with(" OFF")
	r["summon"] = service.summons.active() and not before.summon
	r["moved"] = (world.player.global_position - before.pos).length() > 1.0
	r["window"] = world.hud.workspace.visible
	r["reference"] = reference_live(str(record.id)) - int(before.ref)
	r["source"] = source_overlays() - int(before.src)
	r["source_phases"] = observed
	# The HUD refreshes its quick slot readout every 0.15 s of its own clock.
	world._update_hud()
	if world.hud.get("refresh_clock") != null: world.hud.refresh_clock = 0.0
	await frames(2)
	r["label"] = str(world.hud.quickslot_cooldown_labels[0].text) if world.hud.get("quickslot_cooldown_labels") is Array and not world.hud.quickslot_cooldown_labels.is_empty() else ""
	var resolved: Dictionary = service.catalog.resolve(record)
	if r.cooldown > 0.2:
		world.skill_global_cooldown = 0
		world._tick_skill_cooldowns(r.cooldown - 0.1)
		# 타임 클리어 (known here) carries one use during the reuse of two skills;
		# with it spent they wait like every other.
		if service.extra_use(resolved):
			check(str(resolved.name) in ["세인트 스턴", "세인트 컨퓨즈"] and service.ready(resolved), "%s: 타임 클리어 allows one more" % resolved.name)
			service._load_extra_use()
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
	if mode in DAMAGE_MODES: return r.told or r.drained or r.damage > 0 or not r.status.is_empty() or r.moved or r.buff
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
	# With its upgrades learned another spell is cast in its place
	# (이뮨 투 함 333 -> 77551, 3000 ms).
	var to: int = int(service.catalog._resolved_reference(record).get("approx_transform",{}).get("to_spell",0))
	if to > 0: profile = {"row":service.catalog.source523.SOURCE_ROWS.row("SpellClass",to), "cast_groups":service.catalog.source523.SOURCE_ROWS.related("SpellChangeCastGroup","SpellClassID",to)}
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
	var stats := {"active":0,"cast":0,"reflected":0,"refused":0,"cooldown_checked":0,"source_delay":0,"source_effect":0,"reference_effect":0,"observed_source_phases":{},"no_source_phases":{}}
	var no_effect: Array = []
	for r: Dictionary in records:
		if not c.owned(r): continue
		var resolved: Dictionary = c.resolve(r)
		var mode: String = str(resolved.get("mode",""))
		if RULES.is_passive(resolved) or mode == "teleport": continue
		stats.active += 1
		var effect_row: Dictionary = service._current_source_effect_row(resolved) if with_pack else {}
		var phases: Dictionary = {}
		if with_pack:
			var preview: Node2D = world.player.original_source_preview
			var facing: int = world.player.motion.facing8
			var own_row: Dictionary = service._own_source_effect_row(resolved)
			if own_row != effect_row: audit_source_phases(preview,own_row,facing)
			phases = audit_source_phases(preview,effect_row,facing)
			if phases.is_empty(): stats.no_source_phases[str(r.id)] = "source_row_missing" if effect_row.is_empty() else "no_spellclass_sprite_declared"
		world.hud._emit_quickslot_assignment(world.hud.quickslot_index(0),"skill",str(r.id))
		var entry: Dictionary = world.quickslots[world.hud.quickslot_index(0)]
		if str(entry.get("skill_id",entry.get("id",""))) not in [str(r.id),str(r.name)]: continue
		if not c.enabled(r): equip_for(r)
		var result: Dictionary = await press(r)
		# 마나 드레인 lands on 20 % of the casts: 60 more presses, never all missed.
		for attempt: int in 60 if resolved.has("mana_drain523") else 12:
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
		var reuse: float = float(resolved.get("cooldown",0))
		# 엘리멘탈 마스터 (known here) shortens this one to 600 s (121572 CastDelay).
		if str(r.id) == ELF.CURE and c.enabled(c.by_id[str(ELF.data()[ELF.CURE].queen.master)]): reuse = minf(reuse, 600.0)
		var expected: float = reuse * result.factor * clampf(1 - service.equipment_modifier(resolved,"cooldown_percent")/100.0,.1,1)
		if mode not in ["toggle_proc"] and not result.toggle:
			stats.cooldown_checked += 1
			check(absf(result.cooldown - expected) < 0.011, label + ": reuse delay %.3f = skill %.3f %s" % [result.cooldown, expected, str(result)])
			var delay: int = source_delay(r, job)
			# A replaced cast keeps the delay of the spell that runs (이뮨 투 함 with
			# 매직 마스터(에이션트) and (에이션트): 77551, 3000 ms).
			if resolved.has("approx_transform"): delay = int(c.source523.SOURCE_ROWS.row("SpellClass", int(resolved.approx_transform.to_spell)).CastDelay)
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
		if with_pack:
			if not result.source_phases.is_empty(): stats.observed_source_phases[str(r.id)] = result.source_phases
			var required: Array[String] = []
			if result.damage > 0 and service.self_area_effect_pair(resolved,effect_row):
				required.assign(["effect","impact"])
			elif result.buff and mode in ["buff","counter","stealth"] and not service._has_custom_cast_owner(resolved) and not service.stackable.handles(resolved) and not service.progression.is_toggle(resolved):
				required.append("effect")
			for phase: String in required:
				var expected_phase: Dictionary = phases.get(phase,{})
				if expected_phase.get("state") != "drawable": continue
				var actual: Dictionary = result.source_phases.get("%d:%s" % [int(effect_row.ID),phase],{})
				check(actual.get("drawable",false) and actual.get("sprite") == expected_phase.sprite and actual.get("action") == expected_phase.action, label + ": renders the original " + phase + " on the quick slot cast")
	stats["no_effect"] = no_effect
	metrics[job] = stats
	check(stats.cast > 0, job + " casts from the quick slot")

func run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var probes := PackedStringArray()
	if "--android-effect-renderer" in args:
		EFFECT.raw_effects_in_play = false
		COOKED.COMPOSITOR.screen_copy_available = false
		COOKED.reset_for_tests()
	for v: String in args:
		if v.begins_with("--probe-spell-effects="): probes = v.trim_prefix("--probe-spell-effects=").split(",",false)
	if probes.is_empty(): snapshot_user("user://")
	var base: String = ""
	for v: String in OS.get_cmdline_user_args():
		if v.begins_with("--source523-pack="): base = v.trim_prefix("--source523-pack=")
	if not base.is_empty():
		var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
		HOST.refresh()
		with_pack = true
	if not probes.is_empty():
		run_effect_probe(probes,"--require-source-effect-frames" in args)
		return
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
	print("SKILL_EFFECT_COOLDOWN_SWEEP_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack":with_pack,"metrics":metrics,"source_phases":checked_source_phases}, with_pack, "original source effect phases on the 523 play map")))
	quit(0 if failures.is_empty() else 1)

func run_effect_probe(ids: PackedStringArray, require_frames: bool) -> void:
	var preview: Node2D = PREVIEW.new()
	root.add_child(preview)
	var source: Dictionary = EFFECT.SOURCE.source_tables({})
	if check(source.get("ok",false),"pinned source spell definitions available: " + str(source.get("reason",""))):
		for id: String in ids:
			var row: Dictionary = EFFECT.SOURCE.table_row("SpellClass",int(id))
			var phases: Dictionary = audit_source_phases(preview,row,0)
			if not check(not phases.is_empty(), "known spell has declared phases: " + id): continue
			if require_frames:
				for phase: String in phases:
					check(phases[phase].state == "drawable","%s:%s has a drawable source frame: %s" % [id,phase,phases[phase]])
	preview.free()
	print("SKILL_EFFECT_PHASE_PROBE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"source_phases":checked_source_phases,"raw_effects":EFFECT.raw_effects_in_play}))
	quit(0 if failures.is_empty() else 1)
