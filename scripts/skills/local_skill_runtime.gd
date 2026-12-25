extends RefCounted
## Specialized TWILIGHT proc/toggle behavior; generic spells use SkillService.
## All damage observes real gameplay events; texture/animation callbacks are absent.
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const EVENT_PICTURES = preload("res://scripts/animation/event_pictures523.gd")
const AMMO_FLIGHT = preload("res://scripts/animation/current523_ammo_flight.gd")
const REINFORCED = preload("res://scripts/skills/area_bundle523.gd")

var owner_ref: WeakRef
var service: RefCounted:
	get: return owner_ref.get_ref()
var world: Node
var cooldowns: Dictionary = {}
var depth := 0
var proc_events: Dictionary = {}
var runtime_rows: Array = []

func configure(owner: RefCounted) -> void:
	owner_ref = weakref(owner)
	world = owner.world
	runtime_rows = owner.catalog.current_official.records.filter(func(row: Dictionary) -> bool: return bool(row.get("local_design",false)))

func rows() -> Array:
	return runtime_rows

## runtime_rows the current job may use (catalog.permitted), for the loops
## that count only active() rows: other classes' rows can never be enabled.
var _job_rows: Array = []
var _job_rows_key: Array = []
func job_rows() -> Array:
	var owner_service: Variant = service if owner_ref != null else null
	var catalog: Variant = owner_service.catalog if owner_service != null else null
	if catalog == null or catalog.world == null: return runtime_rows
	var job: String = str(catalog.world.get("job_class"))
	if _job_rows_key.size() == 3 and is_same(_job_rows_key[0], runtime_rows) and _job_rows_key[1] == runtime_rows.size() and _job_rows_key[2] == job:
		return _job_rows
	_job_rows = runtime_rows.filter(func(row: Dictionary) -> bool: return catalog.permitted(row))
	_job_rows_key = [runtime_rows, runtime_rows.size(), job]
	return _job_rows

func row_named(name_value: String) -> Dictionary:
	return service.catalog.record_for(name_value)

func active(row: Dictionary) -> bool:
	return bool(row.get("local_design",false)) and service.catalog.enabled(row)

func tick(delta: float) -> void:
	for id: String in cooldowns.keys():
		cooldowns[id] = maxf(0,float(cooldowns[id])-delta)
		if float(cooldowns[id]) <= 0: cooldowns.erase(id)

func suspend() -> void:
	depth = 0

## `manual`: a player's press says why it did nothing (no silent quick slot).
func cast(row: Dictionary, manual: bool = false) -> bool:
	var kind := str(row.local_kind)
	if kind not in ["pride","berserk","aqua_heal","guardian"]: return false
	if kind == "aqua_heal" and world.hp >= world._effective_max_hp():
		if manual: world.hud.show_message("HP가 가득 차 있습니다")
		return false
	if kind == "aqua_heal": row["heal"] = service.elf523.aqua_amount()
	var prepared_landing := Vector2.INF
	if kind == "guardian":
		# Validate placement before consuming 600 MP / 100 gems.
		if service.summons.active():
			if manual: world.hud.show_message("가디언 또는 보호막 유지 중")
			return false
		prepared_landing = service.summons.safe_landing(world.player.global_position,30,72)
		if not prepared_landing.is_finite():
			if manual: world.hud.show_message("소환할 수 있는 자리가 없습니다")
			return false
	if not service.spend(row): return false
	service.set_cooldown(row, float(row.cooldown) * world._skill_cooldown_factor())
	world.skill_global_cooldown = float(row.global_cooldown)
	service.vfx.begin_cast(str(row.id),world.player)
	service._emit_verified_source_effect(row,"cast",world.player.global_position)
	match kind:
		"pride","berserk":
			var buff := row.duplicate(true)
			if kind == "berserk": buff.stats = berserk_stats(row)
			service.apply_buff(buff)
			if str(row.get("source_next523",{}).get("effect","")) == "self_buff": service.approx_cast_child(str(row.id), row.source_next523, null)
		# The heal first (워터 라이프), then 이글 아이(스피릿)'s own scale: each counts once.
		"aqua_heal": service.heal(row,int(service.elf523.healing(int(row.heal)) * service.invokes.heal_scale()))
		"guardian":
			if not service.summons.spawn(row,prepared_landing): return false
	service.pose_cast(row)
	world._update_hud();world._request_deferred_save()
	return true

func stat(key: String) -> float:
	var result := 0.0
	for row: Dictionary in job_rows():
		# A row whose passive stats lack this key adds 0 whatever its state;
		# skip the ownership check (enabled()) for it. A buff cast sums ~16
		# keys over every local row (Twm diag 2026-11-28: ~1,050 enabled()).
		var stats: Variant = row.get("passive_stats",{})
		if not stats is Dictionary or not (stats as Dictionary).has(key): continue
		# The original passive of this skill gives its own rows (skill_catalog).
		if row.has("source_active_passive523"): continue
		if not active(row): continue
		var weapons: Array = row.get("passive_weapons",[])
		if not weapons.is_empty() and not weapons.has(world._current_weapon_type()): continue
		result += float(row.get("passive_stats",{}).get(key,0))
	return result

## 엘리멘탈 웨폰 (original spells 120632 bow / 120642 melee): what it gives with
## the worn weapon, {} when it gives nothing. Hits read it several times, so it
## is worked out again only when one of its inputs or the frame changes.
const ELEMENTAL_WEAPON := "lmref_46c10825f5f82a80"
var _elemental_weapon: Dictionary = {}
var _elemental_weapon_no_flat: Dictionary = {}
var _elemental_weapon_key: Array = []

func elemental_weapon() -> Dictionary:
	if world == null or world.job_class != "요정": return {}
	var catalog: RefCounted = service.catalog
	if int(catalog.learned.get(ELEMENTAL_WEAPON,0)) <= 0: return {}
	var worn: Variant = world.equipped_items.get("weapon",{})
	if not worn is Dictionary: return {}
	var key: Array = [Engine.get_process_frames(),int(world.level),str(catalog.schools.get("요정","water")),worn.get("source_item_class_id"),worn.get("type"),worn.get("source_weapon_type_id"),worn.get("name"),catalog.revision]
	if key == _elemental_weapon_key: return _elemental_weapon
	_elemental_weapon_key = key
	_elemental_weapon = {}
	_elemental_weapon_no_flat = {}
	var row: Dictionary = catalog.record_for(ELEMENTAL_WEAPON)
	if not active(row): return _elemental_weapon
	var type_id: int = catalog.source_weapon_type_id()
	for part: Dictionary in row.weapon_effects:
		if not part.weapon_types.any(func(id: float) -> bool: return int(id) == type_id): continue
		_elemental_weapon = part.duplicate()
		_elemental_weapon.element = key[2]
		_elemental_weapon_no_flat = _elemental_weapon.duplicate()
		_elemental_weapon["equipment523_element_flat_" + str(key[2])] = int(row.get("element_flat",0))
		break
	return _elemental_weapon

## The same without the added element damage, for hits that do not carry it.
func elemental_weapon_no_flat() -> Dictionary:
	elemental_weapon()
	return _elemental_weapon_no_flat

## The picture of a landed normal melee attack with 엘리멘탈 웨폰.
var _swings: int = 0
func elemental_swing(target: TwilightMonster, kind: String) -> void:
	if kind != "melee" or not elemental_weapon().has("melee_reduction_ignore_pct") or not is_instance_valid(target): return
	var way: Vector2 = target.global_position - world.player.global_position
	if EVENT_PICTURES.elemental_swing(world, str(_elemental_weapon.element), _swings, AMMO_FLIGHT._facing(way) if way != Vector2.ZERO else world.player.motion.facing8): _swings += 1

## What 엘리멘탈 웨폰 does right now, for its skill window: [title, text] rows.
func elemental_weapon_rows() -> Array:
	var row: Dictionary = service.catalog.record_for(ELEMENTAL_WEAPON)
	if row.is_empty() or not service.catalog.owned(row): return []
	if service.catalog.level_locked(row): return [["상태","적용 안 됨"],["조건","Lv.%d 필요" % service.catalog.minimum_level_for(row)]]
	var now: Dictionary = elemental_weapon()
	if now.is_empty(): return [["상태","적용 안 됨"],["조건","활, 한손검, 단검, 도끼, 창"],["","착용 필요"]]
	var rows: Array = [["상태","적용 중"]]
	if now.has("arrow"): rows.append(["화살","무형 화살" if world._shoots_invisible_arrow() else "착용한 화살 먼저 사용"])
	if now.has("arrow") and not world._shoots_invisible_arrow(): rows.append_array([["","가방에서 화살 착용을"],["","해제하면 무형 화살"]])
	return rows

func auto_wants(row: Dictionary) -> bool:
	match str(row.local_kind):
		"aqua_heal": return float(world.hp)/maxf(1,world._effective_max_hp()) <= float(row.auto_hp_threshold)
		"pride","berserk": return not world.active_skill_buffs.has(str(row.name))
		"guardian": return not service.summons.active()
	return false

## `option`: the InvokeOption a running buff may raise (뱅가드).
func attempt(row: Dictionary, channel: String = "", option: String = "") -> bool:
	var key := str(row.id)+channel
	if not active(row) or float(cooldowns.get(key,0)) > 0: return false
	# ICD starts on attempt: secondary weapon hits cannot roll a second proc.
	cooldowns[key] = float(row.proc_cooldown)
	if world.rng.randf() >= float(row.proc_chance) + (REINFORCED.reinforced(world, option) if not option.is_empty() else 0.0): return false
	var cost := row.duplicate(true)
	cost.mp = int(row.proc_mp)
	cost.mp_exact = true
	cost.items = row.get("proc_items",{}).duplicate(true)
	if not service.spend(cost): return false
	proc_events[str(row.id)] = int(proc_events.get(str(row.id),0))+1
	return true

func damage(row: Dictionary, target: TwilightMonster, power: int, from: Vector2 = Vector2.INF) -> int:
	if not is_instance_valid(target) or target.dead: return 0
	var before: int = target.hp
	var amount: int = world._elemental_damage_to_monster(maxi(1,power),str(row.get("element","physical")),target)
	amount = service.target_damage(amount,target)
	# Direct, tagged proc damage avoids normal-hit/weapon/lifesteal recursion.
	target.take_damage(amount,false,"local_skill:"+str(row.id))
	_emit_fx(service.presentation_id(row),"impact",target.combat_hit_position(),from)
	var dealt: int = maxi(0,before-target.hp)
	_emit_source(row,"impact",target.combat_hit_position())
	service.event_counts[str(row.id)] = int(service.event_counts.get(str(row.id),0))+1
	return dealt

func on_hit(target: TwilightMonster, source_skill: Dictionary) -> void:
	if depth > 0 or not source_skill.is_empty() or not is_instance_valid(target) or target.dead: return
	depth += 1
	for base: Dictionary in job_rows():
		if str(base.local_kind) != "wings" or not active(base) or not attempt(base): continue
		var row: Dictionary = service.catalog.resolve(base)
		var start: Vector2 = world.player.global_position
		var end: Vector2 = start.move_toward(target.global_position,float(row.dash_distance))
		if world._is_walkable_world(end) and world.field_map.point_clear(end,4.0) and world._has_line_of_sight_world(start,end):
			world.player.clear_click_path();world.player.global_position=end
		_emit_fx(str(row.id),"impact",world.player.global_position)
		_emit_source(row,"success",world.player.global_position)
	depth -= 1

func incoming(attacker: TwilightMonster, kind: String, amount: int) -> int:
	if depth > 0 or not is_instance_valid(attacker) or attacker.dead or amount <= 0: return amount
	depth += 1
	var riposte := row_named("리포스트")
	if kind in ["melee","charge"] and attempt(riposte, "", "17481" if kind == "melee" else "17521"):
		damage(riposte,attacker,maxi(1,int(amount*float(riposte.counter_multiplier))),world.player.global_position)
		amount = maxi(0,int(amount*float(riposte.received_factor)))
		if kind=="charge" and not attacker.dead: attacker.apply_stun(float(riposte.charge_stun))
	var wings := row_named("엘븐 윙 슈즈")
	if attempt(wings,":wing"):
		amount = maxi(0,amount-int(wings.wing_reduction))
		_emit_fx(str(wings.id),"impact",world.player.global_position)
		_emit_source(wings,"success",world.player.global_position)
	depth -= 1
	return amount

## The self-made reagent shop (local_design reagent_prices) was removed
## (user decision 2026-12-08 (B)).
func buy_reagents(_row: Dictionary) -> bool:
	return false

func export_state() -> Dictionary:
	return {"cooldowns":cooldowns.duplicate(true)}

## Older saves also hold "windows", the self-made ON time of four switches that
## now stay as the player left them (service.toggles).
func restore(saved: Dictionary) -> void:
	cooldowns.clear();depth=0
	for row: Dictionary in rows():
		var id := str(row.id)
		for key: String in [id,id+":wing"]:
			var left := clampf(float(saved.get("cooldowns",{}).get(key,0)),0,float(row.get("proc_cooldown",0)))
			if left>0:cooldowns[key]=left
	for row: Dictionary in rows():
		if str(row.local_kind)=="berserk" and world.active_skill_buffs.has(str(row.name)):
			world.active_skill_buffs[str(row.name)].skill_stats=berserk_stats(service.catalog._resolved_reference(row))
			service.hit_stats_dirty=true

## 버서커스's stats with its INT share; nothing while the weapon does not count.
func berserk_stats(row: Dictionary) -> Dictionary:
	var stats: Dictionary = row.get("stats",{}).duplicate(true)
	if stats.has("meleeDamage"): stats.meleeDamage += int(world._effective_attribute("INT") * float(row.int_damage_scale))
	return stats

func attack_range_bonus() -> int:
	if not world.active_skill_buffs.has("버서커스"): return 0
	var row := row_named("버서커스")
	if not active(row): return 0
	# The original buff states the whole range (weaponRangeAll).
	if service.hit_stats().has("weaponRangeAll"): return 0
	return int(row.stats.get("attackRangeCells",0))

## A trigger's picture under 발동형 스킬 이펙트 출력 범위 (on_hit, incoming, procs).
func _fx_hidden() -> bool:
	return (depth > 0 or service.proc_depth > 0) and not OPTION_PREFS.invoke_effects()

func _emit_fx(id: String, stage: String, point: Vector2, from: Vector2 = Vector2.INF) -> void:
	if not _fx_hidden(): service.vfx.emit_skill(id, stage, point, from)

func _emit_source(row: Dictionary, stage: String, point: Vector2) -> void:
	if not _fx_hidden(): service._emit_verified_source_effect(row, stage, point)
