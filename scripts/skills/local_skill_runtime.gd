extends RefCounted
## Specialized TWILIGHT proc/toggle behavior; generic spells use SkillService.
## All damage observes real gameplay events; texture/animation callbacks are absent.
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const LINKED_EFFECTS = preload("res://scripts/skills/linked_effect_rows523.gd")

var owner_ref: WeakRef
var service: RefCounted:
	get: return owner_ref.get_ref()
var world: Node
var windows: Dictionary = {}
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

func is_on(row: Dictionary) -> bool:
	return bool(service.toggles.get(str(row.id),false)) and float(windows.get(str(row.id),0)) > 0

func can_disable(row: Dictionary) -> bool:
	return bool(row.get("local_design",false)) and str(row.get("mode")) == "local_toggle" and bool(service.toggles.get(str(row.id),false))

func turn_off(row: Dictionary) -> void:
	if not service.toggles.has(str(row.id)) and not windows.has(str(row.id)) and not world.active_skill_buffs.has(str(row.name)): return
	service.toggles[str(row.id)] = false
	windows.erase(str(row.id))
	world.active_skill_buffs.erase(str(row.name))
	service.vfx.remove_persistent(str(row.id))

func tick(delta: float) -> void:
	for id: String in cooldowns.keys():
		cooldowns[id] = maxf(0,float(cooldowns[id])-delta)
		if float(cooldowns[id]) <= 0: cooldowns.erase(id)
	for id: String in windows.keys():
		windows[id] = float(windows[id])-delta
		var row: Dictionary = service.catalog.record_for(id)
		if row.is_empty() or not active(row) or world.hp <= 0 or float(windows[id]) <= 0:
			if not row.is_empty() and world.hp > 0 and float(windows[id]) > 0: service.original_procs.weapon_ended(row)
			turn_off(row)

func suspend() -> void:
	depth = 0
	for row: Dictionary in rows():
		if str(row.mode)=="local_toggle" and (world.hp<=0 or not active(row)): turn_off(row)

## `manual`: a player's press says why it did nothing (no silent quick slot).
func cast(row: Dictionary, manual: bool = false) -> bool:
	if can_disable(row):
		turn_off(row)
		# A buff toggle may lose its last few seconds on a crash; it is not a
		# transaction. A synchronous save here stalled every cast.
		world._update_hud(); world._request_deferred_save()
		return true
	var kind := str(row.local_kind)
	if kind not in ["pride","berserk","aqua_heal","guardian","shooting","dignity","bloody"]: return false
	if kind == "aqua_heal" and world.hp >= world._effective_max_hp():
		if manual: world.hud.show_message("HP가 가득 차 있습니다")
		return false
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
			if kind == "berserk": buff.stats.meleeDamage += int(world._effective_attribute("INT") * float(row.int_damage_scale))
			service.apply_buff(buff)
			world.player.set_skill_speed_multiplier(world._active_skill_speed_multiplier())
		"aqua_heal": service.heal(row,int(row.heal))
		"guardian":
			if not service.summons.spawn(row,prepared_landing): return false
		"shooting","dignity","bloody":
			service.toggles[str(row.id)] = true
			windows[str(row.id)] = float(row.duration)
			service.apply_buff(row)
			var notice: String = service.original_procs.on_notice(row)
			if not notice.is_empty(): world.hud.show_message(str(row.name) + " ON" + notice)
	world.player.pulse_attack()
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
	var row: Dictionary = catalog.record_for(ELEMENTAL_WEAPON)
	if not active(row): return _elemental_weapon
	var type_id: int = catalog.source_weapon_type_id()
	for part: Dictionary in row.weapon_effects:
		if not part.weapon_types.any(func(id: float) -> bool: return int(id) == type_id): continue
		_elemental_weapon = part.duplicate()
		_elemental_weapon.element = key[2]
		# 추정 (이용자 실측): no original table holds the number, the record is its one owner.
		_elemental_weapon["equipment523_element_flat_" + str(key[2])] = int(row.get("element_flat",0))
		break
	return _elemental_weapon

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
	return false # AUTO must never alternate a toggle every polling frame.

func attempt(row: Dictionary, channel: String = "") -> bool:
	var key := str(row.id)+channel
	if not active(row) or float(cooldowns.get(key,0)) > 0: return false
	# ICD starts on attempt: secondary weapon hits cannot roll a second proc.
	cooldowns[key] = float(row.proc_cooldown)
	if world.rng.randf() >= float(row.proc_chance): return false
	var cost := row.duplicate(true)
	cost.mp = int(row.proc_mp)
	cost.items = row.get("proc_items",{}).duplicate(true)
	if not service.spend(cost): return false
	proc_events[str(row.id)] = int(proc_events.get(str(row.id),0))+1
	return true

## 디그니티 "더블 스탭" hits per target from the installed original rows:
## OFF (single) 87338 SpellAttackMultiple 2; ON (area) 87368 #1타 with its
## unconditional NextSpellClassID 87758 #2타 (BonusApplicationType 0), i.e.
## the damage rows of that chain. 1 without the pack (no evidence to read).
const DIGNITY_SINGLE := 87338
const DIGNITY_AREA := 87368
var _dignity_hits: Dictionary = {}
var _dignity_generation: int = -1

func dignity_hits(area: bool) -> int:
	var source523 = service.catalog.source523
	var generation: int = source523.SOURCE_ROWS.cache_generation()
	if source523.SOURCE_ROWS.not_installed(): return 1
	if generation != _dignity_generation:
		_dignity_generation = generation
		_dignity_hits = {"single":source523.source_attack_multiple(DIGNITY_SINGLE), "area":_damage_chain(DIGNITY_AREA)}
	return int(_dignity_hits.get("area" if area else "single", 1))

## Damage rows reached from `spell_id` through unconditional NextSpellClassID.
func _damage_chain(spell_id: int) -> int:
	var count: int = 0
	var current: int = spell_id
	var seen: Dictionary = {}
	while current > 0 and not seen.has(current) and seen.size() < 8:
		seen[current] = true
		var next: int = 0
		var damage_row: bool = false
		for entry: Dictionary in service.catalog.source523.SOURCE_SPELLS.describe(current).get("bonuses", []):
			if int(entry.link.get("MinSpellLevel", 0)) != 0: continue
			var name: String = str(entry.type.get("Name", ""))
			if name in ["SpellDamageBase", "SpellDamageDiceNumber"]: damage_row = true
			if name == "NextSpellClassID" and int(entry.bonus.get("BonusApplicationTypeID", -1)) == 0: next = int(entry.bonus.Value)
		count += int(damage_row)
		current = next
	return maxi(1, count)

## These two rows are peers, not alternate art for the same event. The
## verified links bind the single-target and area procs to the learned root.
func _dignity_hit_visual(row: Dictionary, area: bool) -> Dictionary:
	var id: String = str(row.id)
	var spell_id: int = 87368 if area else 87338
	for linked: Dictionary in LINKED_EFFECTS.rows_for(id, service._own_source_effect_row(row)):
		if int(linked.ID) == spell_id:
			return {"row":linked, "stage":"impact" if area else "success"}
	return {}

func damage(row: Dictionary, target: TwilightMonster, power: int, from: Vector2 = Vector2.INF, original_impact: Dictionary = {}) -> int:
	if not is_instance_valid(target) or target.dead: return 0
	var before: int = target.hp
	var amount: int = world._elemental_damage_to_monster(maxi(1,power),str(row.get("element","physical")),target)
	amount = service.target_damage(amount,target)
	# Direct, tagged proc damage avoids normal-hit/weapon/lifesteal recursion.
	target.take_damage(amount,false,"local_skill:"+str(row.id))
	_emit_fx(service.presentation_id(row),"impact",target.combat_hit_position(),from)
	var dealt: int = maxi(0,before-target.hp)
	if original_impact.is_empty():
		_emit_source(row,"impact",target.combat_hit_position())
	elif dealt > 0 and not _fx_hidden():
		world.player.original_source_preview.notify_current_source_spell_event(
			original_impact.row, original_impact.stage, target.combat_hit_position(), world.player.motion.facing8)
	service.event_counts[str(row.id)] = int(service.event_counts.get(str(row.id),0))+1
	return dealt

func on_hit(target: TwilightMonster, source_skill: Dictionary) -> void:
	if depth > 0 or not source_skill.is_empty() or not is_instance_valid(target) or target.dead: return
	depth += 1
	for base: Dictionary in job_rows():
		var kind := str(base.local_kind)
		if kind not in ["shooting","dignity","bloody","prison","wings"] or not active(base): continue
		if kind in ["shooting","bloody"] and not is_on(base): continue
		if not attempt(base): continue
		var row: Dictionary = service.catalog.resolve(base)
		match kind:
			"shooting","dignity","bloody":
				var area := row.duplicate(true)
				area.shape = "area" if kind != "dignity" or is_on(base) else "single"
				var victims: Array[TwilightMonster] = service.targets(area,target)
				var primary_dealt := 0
				var dignity_visual: Dictionary = _dignity_hit_visual(row, area.shape == "area") if kind == "dignity" else {}
				var strikes: int = dignity_hits(area.shape == "area") if kind == "dignity" else 1
				for enemy: TwilightMonster in victims:
					for _strike: int in strikes:
						if not is_instance_valid(enemy) or enemy.dead: break
						var dealt := damage(row,enemy,int(row.power),world.player.global_position,dignity_visual)
						if enemy == target: primary_dealt += dealt
				if kind=="bloody" and primary_dealt>0: service.heal(row,mini(primary_dealt,int(row.heal_on_hit)))
			"prison":
				if service.status.apply(row,target,world):
					_emit_fx(service.presentation_id(row),"impact",target.combat_hit_position())
					_emit_source(row,"success",target.combat_hit_position())
					if row.has("shark_power"):
						var dealt := damage(row,target,int(row.shark_power),world.player.global_position)
						service.heal(row,mini(dealt,int(row.heal_on_hit)))
			"wings":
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
	if kind in ["melee","charge"] and attempt(riposte):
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

func guardian_impact(row: Dictionary, primary: TwilightMonster, from: Vector2) -> void:
	var area := row.duplicate(true)
	area.shape = "area"
	area.element = str(service.catalog.schools.get("요정","water"))
	var power := int(row.summon_power)+int(world._spell_power_stat()*float(row.summon_sp_scale))
	for enemy: TwilightMonster in service.targets(area,primary): damage(area,enemy,maxi(1,power-enemy.defense_value),from)

## The self-made reagent shop (local_design reagent_prices) was removed
## (user decision 2026-12-08 (B)).
func buy_reagents(_row: Dictionary) -> bool:
	return false

func export_state() -> Dictionary:
	return {"windows":windows.duplicate(true),"cooldowns":cooldowns.duplicate(true)}

func restore(saved: Dictionary) -> void:
	windows.clear();cooldowns.clear();depth=0
	for row: Dictionary in rows():
		var id := str(row.id)
		for key: String in [id,id+":wing"]:
			var left := clampf(float(saved.get("cooldowns",{}).get(key,0)),0,float(row.get("proc_cooldown",0)))
			if left>0:cooldowns[key]=left
		if str(row.mode)!="local_toggle":continue
		var left := clampf(float(saved.get("windows",{}).get(id,0)),0,float(row.duration))
		if bool(service.toggles.get(id,false)) and active(row) and world.hp>0 and left>0:
			windows[id]=left
			service.apply_buff(row)
			world.active_skill_buffs[str(row.name)].remaining=left
		else:turn_off(row)
	for row: Dictionary in rows():
		if str(row.local_kind)=="berserk" and world.active_skill_buffs.has(str(row.name)):
			var stats: Dictionary = row.stats.duplicate(true)
			stats.meleeDamage += int(world._effective_attribute("INT")*float(row.int_damage_scale))
			world.active_skill_buffs[str(row.name)].skill_stats=stats

func attack_range_bonus() -> int:
	var row := row_named("버서커스")
	if not active(row) or not world.active_skill_buffs.has(str(row.name)): return 0
	return int(row.stats.get("attackRangeCells",0))

## A trigger's picture under 발동형 스킬 이펙트 출력 범위 (depth > 0: on_hit, incoming).
func _fx_hidden() -> bool:
	return depth > 0 and not OPTION_PREFS.invoke_effects()

func _emit_fx(id: String, stage: String, point: Vector2, from: Vector2 = Vector2.INF) -> void:
	if not _fx_hidden(): service.vfx.emit_skill(id, stage, point, from)

func _emit_source(row: Dictionary, stage: String, point: Vector2) -> void:
	if not _fx_hidden(): service._emit_verified_source_effect(row, stage, point)
