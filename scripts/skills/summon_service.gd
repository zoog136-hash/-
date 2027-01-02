extends RefCounted
class_name TwilightOriginalSummonService

const Actor = preload("res://scripts/skills/summon_actor.gd")
var owner_ref: WeakRef
var owner_service: RefCounted:
	get: return owner_ref.get_ref() if owner_ref != null else null
var world: Node
var actor: TwilightSkillSummonActor
var skill: Dictionary = {}
var remaining: float = 0
var generation: int = -1
var order: String = "guard"
var designated_life: int = -1
var threat_life: int = -1
var designated: WeakRef:
	set(value):
		designated = value
		designated_life = reference_life(value)
var threat: WeakRef:
	set(value):
		threat = value
		threat_life = reference_life(value)
var pending_hit: Dictionary = {}
var attack_clock: float = 0
var path_clock: float = 0
var route: PackedVector2Array = []
var hit_events: int = 0
var sighted_life: int = -1
var shield_events: int = 0
## A summon between two places: its saved state and the job that called it. Its
## buff rows (59332, 55711) end with their time or a death only, so a map change
## or a jump takes the creature along. The time runs on while it cannot stand.
var _following: Dictionary = {}

func configure(service: RefCounted) -> void:
	owner_ref = weakref(service)
	world = service.world

func active(id: String = "") -> bool:
	return is_instance_valid(actor) and remaining > 0 and (id.is_empty() or str(skill.get("id","")) == id)

## True also while it is on its way to the player.
func called() -> bool:
	return active() or not _following.is_empty()

func spawn(record: Dictionary, prepared_landing: Vector2 = Vector2.INF) -> bool:
	if active() or world.hp <= 0: return false
	if _land_refuses():
		world.hud.show_message("이 지역에서는 소환할 수 없습니다")
		return false
	_following = {}
	skill = record.duplicate(true)
	remaining = float(skill.duration)
	generation = world.combat_generation
	order = "guard"
	actor = Actor.new()
	actor.name = "OriginalSkillGuardian"
	world.add_child(actor) # sorted by its feet, as the other bodies
	var landing: Vector2 = prepared_landing if prepared_landing.is_finite() else safe_landing(world.player.global_position,30,72)
	if not landing.is_finite(): clear(); return false
	actor.global_position = landing
	actor.wear(companion(), world, float(skill.summon_speed))
	owner_service.apply_buff(skill)
	world.active_skill_buffs[str(skill.name)]["summon_stage"] = "creature"
	owner_service.vfx.emit_skill(str(skill.id),"summon",actor.global_position)
	if skill.has("reference_visual523"):
		owner_service._emit_verified_source_effect(skill, "success", actor.global_position)
	return true

## LandAttribute NoCreateMonster (1; its value is on in the retired event Land
## 49212 only): no
## summoned creature in that Land.
func _land_refuses() -> bool:
	return world.has_method("current523_land_rule") and not world.current523_land_rule("NoCreateMonster").is_empty()

## The player leaves this place alive: the creature comes after (_come).
func leave() -> void:
	var state: Dictionary = export_state()
	clear()
	if world.hp > 0 and not state.is_empty(): _following = state.merged({"job":str(world.job_class)})

func _come(delta: float) -> void:
	if world.hp <= 0 or _following.get("job", world.job_class) != world.job_class:
		_following = {}
		return
	_following.remaining = float(_following.remaining) - delta
	if float(_following.remaining) <= 0.0:
		_following = {}
		return
	# An 오림 hero is another body; the creature waits for its own master.
	if _land_refuses() or world.dungeon_play.hero_run(): return
	var state: Dictionary = _following
	_following = {}
	restore_state(state)

## Beside the player wherever that is: a cell as at a cast, else (a town, a
## narrow place) the player's own.
func _beside_player() -> Vector2:
	var landing: Vector2 = safe_landing(world.player.global_position,30,72)
	return landing if landing.is_finite() else world.player.global_position

## The original creature of the running skill at the player's level, {} when its
## rows call none (고스트 마리오네트 brings a magic doll of the card deck).
func companion(id: String = str(skill.get("id", ""))) -> Dictionary:
	var bindings: Dictionary = owner_service.catalog.source523.bindings
	var spell: int = int(bindings.get("skills", {}).get(id, {}).get("spell_id", 0))
	return Actor.BODY.companion(spell, int(bindings.get("class_ids", {}).get(str(world.job_class), 0)), int(world.level))

## Its rows read at a map entry, not in the frame of the first cast.
func read_rows() -> void:
	for id: String in owner_service.catalog.learned:
		if str(owner_service.catalog.by_id.get(id, {}).get("mode", "")) == "summon": Actor.BODY.name_of(int(companion(id).get("NpcClassID", 0)))

## This source-grid remake inherits OriginalPlayableField but must NOT use
## global chunk sampling for close guardian placements. Work from the actual
## A3 walkable cells, active collision clearance, edges and reachable paths.
# Current523 source fields only offer a map-wide random_landing, which almost never
# lands inside a short summon radius; sample a local ring with the field's own walkability.
func _local_landing(near: Vector2, min_distance: float, max_distance: float) -> Vector2:
	var field: Object = world.field_map
	if field == null or not near.is_finite() or not is_finite(max_distance): return Vector2.INF
	if not field.has_method("walkable") or not field.has_method("line_clear"): return Vector2.INF
	var start_angle: float = world.rng.randf() * TAU
	for heading: int in range(24):
		for band: int in range(4):
			var angle: float = start_angle + TAU * float(heading) / 24.0
			var point: Vector2 = near + Vector2.from_angle(angle) * lerpf(min_distance,max_distance,float(band+1)/5.0)
			if not field.walkable(point): continue
			if field.has_method("is_safe") and field.is_safe(point): continue
			if field.line_clear(near,point): return point
	return Vector2.INF

func safe_landing(near: Vector2, min_distance: float, max_distance: float) -> Vector2:
	if not world.field_map is RemakePlayableField:
		var local: Vector2 = _local_landing(near,min_distance,max_distance)
		if local.is_finite(): return local
		return world._random_walkable_position(near,min_distance,max_distance)
	var field: RemakePlayableField = world.field_map as RemakePlayableField
	if not near.is_finite(): return Vector2.INF
	var start_angle: float = world.rng.randf() * TAU
	var indirect: Array[Vector2] = []
	for heading: int in range(32):
		for band: int in range(4):
			var angle: float = start_angle + TAU * float(heading) / 32.0
			var radius: float = lerpf(min_distance,max_distance,float(band+1)/5.0)
			var cell: Vector2i = field.nearest_cell(near+Vector2.from_angle(angle)*radius)
			if not field.in_bounds(cell): continue
			var point: Vector2 = field.cell_to_world(cell)
			var actual: float = point.distance_to(near)
			if actual < min_distance or actual > max_distance: continue
			if not field.point_clear(point,4.0) or field.is_safe(point): continue
			if field.line_clear(near,point): return point
			if indirect.size() < 3 and not indirect.has(point): indirect.append(point)
	for candidate: Vector2 in indirect:
		if not field.path(near,candidate).is_empty(): return candidate
	var owner_cell: Vector2i = field.nearest_cell(near)
	if field.in_bounds(owner_cell):
		var last_resort: Vector2 = field.cell_to_world(owner_cell)
		if field.point_clear(last_resort,4.0): return last_resort
	return Vector2.INF

func clear() -> void:
	_following = {}
	pending_hit.clear();route.clear()
	designated = null;threat = null
	if is_instance_valid(actor): actor.queue_free()
	actor = null;remaining = 0
	if not skill.is_empty():
		var buff: Dictionary = world.active_skill_buffs.get(str(skill.name),{})
		if str(buff.get("summon_stage","")) == "creature":
			world.active_skill_buffs.erase(str(skill.name))
			owner_service.vfx.remove_persistent(str(skill.id))
	skill = {};attack_clock = 0;path_clock = 0

func command(value: String, enemy: TwilightMonster = null) -> bool:
	if not active() or value not in ["guard","attack","follow","stay","dismiss"]: return false
	if value == "dismiss": clear();return true
	if value == "attack" and (not is_instance_valid(enemy) or enemy.dead): return false
	order = value
	designated = weakref(enemy) if value == "attack" else null
	pending_hit.clear();route.clear();path_clock = 0
	return true

func export_state() -> Dictionary:
	if not active(): return _following.duplicate()
	# Enemy pointers and in-flight strikes never cross a save file boundary.
	return {"skill_id":str(skill.id),"remaining":remaining,"order":"guard" if order == "attack" else order}

func restore_state(saved: Dictionary) -> bool:
	var record: Dictionary = owner_service.catalog.record_for(str(saved.get("skill_id","")))
	if record.is_empty() or str(record.mode) != "summon" or not owner_service.catalog.enabled(record): return false
	var restored: Dictionary = owner_service.catalog.resolve(record)
	restored.duration = clampf(float(saved.get("remaining",0)),0,float(restored.duration))
	if float(restored.duration) <= 0: return false
	if _land_refuses() or world.dungeon_play.hero_run():
		_following = saved.duplicate()
		return false
	if not spawn(restored, _beside_player()): return false
	var saved_order := str(saved.get("order","guard"))
	command(saved_order if saved_order in ["guard","follow","stay"] else "guard")
	return true

func notify_attack(enemy: TwilightMonster) -> void:
	if active() and is_instance_valid(enemy) and not enemy.dead: designated = weakref(enemy)

func notify_threat(enemy: TwilightMonster) -> void:
	if active() and is_instance_valid(enemy) and not enemy.dead: threat = weakref(enemy)

static func reference_life(reference: WeakRef) -> int:
	var value: Variant = reference.get_ref() if reference != null else null
	return int(value.life_id) if is_instance_valid(value) and value is TwilightMonster else -1

func living(reference: WeakRef, expected_life: int) -> TwilightMonster:
	if reference == null: return null
	var enemy: Node = reference.get_ref()
	return enemy as TwilightMonster if is_instance_valid(enemy) and enemy is TwilightMonster and not enemy.dead and not enemy.is_queued_for_deletion() and enemy.life_id == expected_life and enemy.get_parent() == world.monsters_root else null

func choose_target() -> TwilightMonster:
	if order in ["follow","stay"]: return null
	var enemy := living(designated, designated_life)
	if enemy == null and order == "guard": enemy = living(threat, threat_life)
	if enemy == null and order == "guard" and world.player.auto_enabled:
		enemy = world.selected_monster if is_instance_valid(world.selected_monster) and not world.selected_monster.dead and world.selected_monster.permits_auto_selection() else null
	if enemy != null and enemy.global_position.distance_to(world.player.global_position) > float(skill.summon_leash): return null
	return enemy

func tick(delta: float) -> void:
	if not _following.is_empty(): _come(delta)
	if not active(): return
	if world.hp <= 0:
		clear();return
	if generation != world.combat_generation:
		# A jump of the player cancels what was in flight, not the creature: what
		# ends it (death, another map, a reload) calls clear() itself.
		generation = world.combat_generation
		pending_hit.clear();route.clear()
		designated = null;threat = null
	remaining -= delta
	if remaining <= 0 or not world.active_skill_buffs.has(str(skill.name)):
		clear();return
	attack_clock = maxf(0,attack_clock-delta);path_clock -= delta
	# From 7 cells the sight line is long: the 엘리멘탈 가디언 looks once per attack.
	var elemental: bool = bool(skill.get("elemental_guardian",false))
	if elemental: owner_service.elf523.guardian_aura()
	if not pending_hit.is_empty():
		pending_hit.remaining -= delta
		if float(pending_hit.remaining) <= 0: release_hit()
	if not active(): return
	if _converts_to_shield() and float(world.hp)/maxf(1,world._effective_max_hp()) <= float(skill.guardian_hp_threshold):
		convert_to_shield();return
	var enemy := choose_target()
	actor.fighting = enemy != null
	var destination: Vector2 = world.player.global_position+Vector2(-48,32)
	if order == "stay": destination = actor.global_position
	if enemy != null: destination = enemy.global_position
	if actor.global_position.distance_to(world.player.global_position) > float(skill.summon_leash):
		actor.global_position = _beside_player()
		actor.arrive()
		pending_hit.clear();route.clear()
		owner_service.vfx.emit_skill(str(skill.id),"summon",actor.global_position)
	var can_strike: bool = enemy != null and actor.global_position.distance_to(enemy.global_position) <= float(skill.summon_attack_range) \
		and (elemental and attack_clock > 0 and sighted_life == enemy.life_id or world._has_line_of_sight_world(actor.global_position,enemy.global_position))
	sighted_life = enemy.life_id if can_strike else -1
	var direction := actor.global_position.direction_to(destination)
	var moving := false
	if can_strike:
		var chosen: Dictionary = {}
		if attack_clock <= 0 and pending_hit.is_empty() and actor.age >= float(skill.summon_materialize_time):
			if elemental: chosen = owner_service.elf523.guardian_attack(enemy,actor.global_position)
			if elemental and chosen.is_empty():
				# None of its attacks is ready: look again soon, not every frame.
				attack_clock = 0.1
				actor.update_pose(delta,false,direction,-1)
				return
			pending_hit = {"remaining":float(skill.summon_strike_time),"total":float(skill.summon_strike_time),"target":weakref(enemy),"life":enemy.life_id,"generation":generation,"attack":chosen}
			attack_clock = float(skill.summon_attack_interval)
			actor.strike(int(chosen.get("motion", 2)), direction)
	elif pending_hit.is_empty() and actor.global_position.distance_to(destination) > 18:
		if path_clock <= 0:
			path_clock = float(skill.summon_path_interval)
			route = world.find_world_path(actor.global_position,destination)
		while not route.is_empty() and actor.global_position.distance_to(route[0]) < 8: route.remove_at(0)
		if not route.is_empty():
			var next := actor.global_position.move_toward(route[0],float(skill.summon_speed)*delta)
			if world._is_walkable_world(next):
				direction = actor.global_position.direction_to(next)
				actor.global_position = next;moving = true
	var phase: float = -1 if pending_hit.is_empty() else 1-float(pending_hit.remaining)/maxf(.001,float(pending_hit.total))
	actor.update_pose(delta,moving,direction,phase)

func release_hit() -> void:
	var event := pending_hit.duplicate(false)
	pending_hit.clear()
	var enemy := living(event.get("target"), int(event.get("life", -1)))
	if not active() or enemy == null or int(event.generation) != world.combat_generation or enemy.life_id != int(event.life): return
	if actor.global_position.distance_to(enemy.global_position) > float(skill.summon_attack_range) or not world._has_line_of_sight_world(actor.global_position,enemy.global_position): return
	actor.finish_strike(float(skill.summon_recovery_time))
	if bool(skill.get("elemental_guardian",false)):
		owner_service.elf523.guardian_strike(skill,enemy,event.get("attack",{}))
		hit_events += 1
		return
	var accuracy := int(skill.summon_accuracy)+int(world.level)
	var chance: float = world._physical_hit_chance(accuracy,enemy.hit_armor_class(),0)
	if world.rng.randf() >= chance:
		enemy.show_miss();return
	var damage := maxi(1,int(skill.summon_power)+int(world._spell_power_stat()*float(skill.summon_sp_scale))-enemy.defense_value)
	damage = world._elemental_damage_to_monster(damage,str(skill.get("element","physical")),enemy)
	# NPC deaths award ordinary owner XP/drop. Guardian attacks never recurse
	# through the caster's weapon procs, double hits, HP steal or counters.
	enemy.take_damage(damage,false,"skill_summon")
	owner_service.vfx.emit_skill(str(skill.id),"impact",enemy.combat_hit_position(),actor.global_position)
	if skill.has("reference_visual523"):
		owner_service._emit_verified_source_effect(skill, "impact", enemy.combat_hit_position())
	hit_events += 1

func intercept(amount: int) -> void:
	if not active() or amount <= 0 or not _converts_to_shield(): return
	var after: int = world.hp-amount
	if float(after)/maxf(1,world._effective_max_hp()) <= float(skill.guardian_hp_threshold): convert_to_shield()

## Only a guardian with a shield profile converts. Reference summons carry
## guardian_hp_threshold 0.0 and no guardian_shield_* (no conversion): a lethal
## hit used to reach convert_to_shield and abort on record.guardian_shield_base.
func _converts_to_shield() -> bool:
	return not bool(skill.get("elemental_guardian",false)) and float(skill.get("guardian_hp_threshold",0.0)) > 0.0 and skill.has("guardian_shield_base") \
		and float(world.skill_cooldowns.get(SHIELD_REUSE,0)) <= 0.0
## 가디언 실드 104091 CastDelay 15000: the next guardian turns into a shield only then.
const SHIELD_REUSE: String = "guardian_shield:104091"
const SHIELD_REUSE_SECONDS: float = 15.0

func convert_to_shield() -> void:
	if not active(): return
	var record := skill.duplicate(true)
	var capacity := int(record.guardian_shield_base)+int(world._spell_power_stat()*float(record.guardian_shield_sp_scale))
	capacity = mini(capacity,int(world._effective_max_hp()*float(record.guardian_shield_hp_cap)))
	var location := actor.global_position
	clear()
	world.skill_cooldowns[SHIELD_REUSE] = SHIELD_REUSE_SECONDS
	owner_service.Status.cleanse(world.player, ["stun","hold","fear"]) # 104051 "홀드, 스턴, 공포 해제"
	owner_service.shields[str(record.id)] = {"amount":maxi(1,capacity),"remaining":float(record.guardian_shield_duration)}
	var shield := record.duplicate(true)
	shield.duration = float(record.guardian_shield_duration)
	owner_service.apply_buff(shield)
	world.active_skill_buffs[str(record.name)]["summon_stage"] = "shield"
	owner_service.vfx.emit_skill(str(record.id),"end",location)
	owner_service.vfx.emit_skill(str(record.id),"shield",world.player.global_position)
	shield_events += 1
