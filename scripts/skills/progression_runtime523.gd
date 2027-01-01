extends RefCounted
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const HITCH_DRAWS = preload("res://scripts/boot/frame_hitch_draws.gd")
## Existing skills only: persisted ON/OFF, explicit native execution and host timing.
const RULES = preload("res://scripts/skills/progression_rules523.gd")
const RECOVERY = preload("res://scripts/skills/recovery_rules523.gd")
const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const SPELLS = preload("res://scripts/resources/current523_spell_data.gd")
const STATIC_FIELD = preload("res://scripts/skills/static_field523.gd")
var static_field: RefCounted=STATIC_FIELD.new()
var owner_ref: WeakRef
var service: RefCounted:
	get:return owner_ref.get_ref() if owner_ref!=null else null
var on: Dictionary={}
var staged: Variant=null
var clocks: Dictionary={}
var light: PointLight2D
var fired: Dictionary={}
## Attack interval of the last repeat try_repeat registered (world._attack).
var last_repeat_interval: float=0.0
## Why the last try_repeat fell back to a normal attack ("" after a cast).
var last_repeat_refusal: String=""

func configure(owner: RefCounted) -> void:owner_ref=weakref(owner);static_field.configure(owner)

func source() -> RefCounted:return service.catalog.source523

func spec(record: Dictionary) -> Dictionary:
	var id: String=str(record.get("id",""))
	var profile: Dictionary=source().profiles.get(id,{})
	if profile.is_empty():return {}
	return source().progression_rules.spec_for(id,profile,source().recovery_rules.percent_denominator)

func is_toggle(record: Dictionary) -> bool:
	return str(record.get("progression523",{}).get("kind","")) in ["aura","repeat","static","attack_change"]

func is_on(record: Dictionary) -> bool:return bool(on.get(str(record.get("id","")),false))

## AttackChangeSpellToggleOff (다크 블레이드): while OFF a press casts the skill
## once; the slot's pull switches it (world._switch_job_skill sets `switching`).
var switching: bool=false
func off_shot(skill: Dictionary) -> Dictionary:
	return {} if switching or not skill.has("attack_change523") or is_on(skill) else skill.attack_change523.off

func can_disable(record: Dictionary) -> bool:
	if service==null:return false
	return service.catalog.owned(record) and is_on(record) and is_toggle(service.catalog._resolved_reference(record))

func toggle(record: Dictionary) -> bool:
	var next: Dictionary=on.duplicate(true)
	var id: String=str(record.id)
	next[id]=not bool(next.get(id,false))
	# Export a proposed snapshot without publishing state, costs or aura effects.
	staged=next
	var result: Error=service.world._save_game(true)
	staged=null
	if result!=OK:service.world.hud.show_message("스킬 ON/OFF 저장 실패 · 기존 상태 보존");return false
	on=next
	clocks.erase(id)
	service.world.hud.show_message(str(record.name)+(" ON"+service.original_procs.on_notice(record) if bool(on[id]) else " OFF"))
	service.world._update_hud("progression_runtime523.toggle")
	return true

func export_state() -> Dictionary:
	return staged.duplicate(true) if staged is Dictionary else on.duplicate(true)

func restore(value: Variant) -> void:
	on.clear();clocks.clear();staged=null;attack_buff={};static_field.clear()
	if value is Dictionary:
		for id: String in value:
			if value[id] is bool:on[id]=value[id]

func suspend() -> void:
	clocks.clear();attack_buff={};static_field.clear()
	if is_instance_valid(light):light.hide()

func tick(delta: float) -> void:
	for id: String in clocks:clocks[id]=maxf(0,float(clocks[id])-delta)
	var world: Node=service.world
	_drop_converted_passives(world)
	static_field.tick(delta)
	update_light()
	if world.hp<=0 or world.player.motion.dead or world.player.is_stunned() or world.player.is_feared() or world.player.is_silenced():return
	for id: String in on:
		if not bool(on[id]) or float(clocks.get(id,0))>0:continue
		# Only auras act here, and a skill's kind never changes. Non-aura skills
		# switched on (no clock) resolved their record every frame
		# (523.699: skills.progression still 80 ms/s on the phone).
		if not _is_aura(id):continue
		var record: Dictionary=service.catalog.record_for(id)
		if record.is_empty() or not service.catalog.enabled(record):continue
		var skill: Dictionary=service.catalog.resolve(record)
		if str(skill.get("progression523",{}).get("kind",""))!="aura":continue
		var config: RefCounted=source().progression_rules
		var detail:=spec(record)
		if detail.is_empty():continue
		var aura:=RULES.node_for(detail.graph,99231)
		var seconds:=RECOVERY.values(aura,"SpellBuffDuration","Seconds")
		if seconds.size()!=1:continue
		var reach: float=RULES.aura_radius(aura,config.value(id,"radius"))
		var count:=0
		for child: Node in world.monsters_root.get_children():
			if not child is TwilightMonster or child.dead or child.is_boss or child.concealed523:continue
			if child.global_position.distance_to(world.player.global_position)>reach or not world._has_line_of_sight_world(world.player.global_position,child.global_position):continue
			child.aggro_remaining=maxf(child.aggro_remaining,float(seconds[0]));count+=1
			if count>=int(aura.row.TargetLimitCount):break
		clocks[id]=maxf(.1,config.value(id,"interval"))
		if count>0:fired[id]=int(fired.get(id,0))+1;service.vfx.emit_skill(id,"impact",world.player.global_position)

## Skill id -> whether its resolved progression kind is "aura" (static per catalog).
var _aura_kind: Dictionary = {}
var _aura_catalog: Object = null

func _is_aura(id: String) -> bool:
	if _aura_catalog != service.catalog:
		_aura_catalog = service.catalog
		_aura_kind.clear()
	if _aura_kind.has(id): return bool(_aura_kind[id])
	var record: Dictionary=service.catalog.record_for(id)
	var aura: bool=false
	if not record.is_empty():
		aura=str(service.catalog.resolve(record).get("progression523",{}).get("kind",""))=="aura"
	# An unknown id may become known once the source loads: only cache knowns.
	if not record.is_empty(): _aura_kind[id]=aura
	return aura

var _checked_buff_ids: Dictionary = {}
var _buff_catalog: RefCounted
var _buff_catalog_revision: int = -1
var _buff_source_revision: int = -1

## Old saves can keep the active package of a converted passive. Check each
## new identity once. Changing a remaining timer does not change its skill.
func _drop_converted_passives(world: Node) -> void:
	var buffs: Dictionary = world.active_skill_buffs
	if buffs.is_empty():
		if not _checked_buff_ids.is_empty(): _checked_buff_ids.clear()
		return
	var catalog: RefCounted = service.catalog
	if _buff_catalog != catalog or _buff_catalog_revision != catalog.revision or _buff_source_revision != catalog.source523.revision:
		_checked_buff_ids.clear()
		_buff_catalog = catalog
		_buff_catalog_revision = catalog.revision
		_buff_source_revision = catalog.source523.revision
	var converted: Variant = null
	for name: String in buffs:
		var buff: Variant = buffs[name]
		var id: String = str(buff.get("skill_id", name)) if buff is Dictionary else ""
		if _checked_buff_ids.get(name) == id: continue
		_checked_buff_ids[name] = id
		if id.is_empty(): continue
		var record: Dictionary = catalog.record_for(id)
		if record.is_empty(): continue
		var resolved: Dictionary = catalog._resolved_reference(record)
		if resolved.has("progression523") and (resolved.get("activation") == "passive" or resolved.has("attack_change523")):
			if converted == null: converted = {}
			converted[name] = str(record.id)
	if converted != null:
		for name: String in converted:
			buffs.erase(name)
			service.vfx.remove_persistent(converted[name])
	if _checked_buff_ids.size() > buffs.size():
		for name: String in _checked_buff_ids.keys():
			if not buffs.has(name): _checked_buff_ids.erase(name)

func update_light() -> void:
	# The cheap checks first: stat() sums the stat index and the carried
	# weight every call, and without a darkened canvas the light stays hidden.
	var world: Node = service.world
	if world.hp <= 0 or not scene_darkened(world):
		if is_instance_valid(light) and light.visible: light.hide()
		return
	var radius: float=service.catalog.stat("lightRadius")
	# Original rule: 라이트 (SpellClass 2, "밝은 광원을 만들어 주위를 밝힌다")
	# gives LightRadius (BonusType 56, shown as 시야거리). The original client
	# lights it in the engine, with no sprite (its effect 2507 is a 34-byte
	# blank), so this gradient is the TWILIGHT approximation and stays under
	# the 523 original-only presentation too.
	# The original light reveals a radius of a dark screen; it is not a glow.
	# TWILIGHT fields have no darkness (no CanvasModulate), where an additive
	# PointLight2D only washed a warm halo over the character and the ground
	# (user report 2026-11-19 "케릭 부착물 뿌연건 여전히 존재"). Light only a
	# darkened canvas.
	if radius <= 0 or world.hp <= 0:
		if is_instance_valid(light) and light.visible: light.hide()
		return
	if not is_instance_valid(light):
		light=PointLight2D.new();light.name="Source523PassiveLight";light.position=Vector2(0,-30);light.energy=.35
		var gradient:=Gradient.new();gradient.colors=PackedColorArray([Color(1,.95,.7,.6),Color(1,.95,.7,0)])
		var texture:=GradientTexture2D.new();texture.width=256;texture.height=256;texture.gradient=gradient
		texture.fill=GradientTexture2D.FILL_RADIAL;texture.fill_from=Vector2(.5,.5);texture.fill_to=Vector2(1,.5)
		light.texture=texture;world.player.add_child(light)
	var scale_value: float = radius / 128.0
	if light.texture_scale != scale_value: light.texture_scale = scale_value
	if not light.visible: light.show()

## True when the world's canvas is darkened (a CanvasModulate below full
## brightness), the only case where the original light radius is visible.
var _shade_tree: SceneTree
var _shades: Array[CanvasModulate] = []
var _dark_checked_msec: int = -1000000
var _dark_cached: bool = false

func scene_darkened(world: Node) -> bool:
	if world == null or not world.is_inside_tree(): return false
	var tree: SceneTree = world.get_tree()
	if _shade_tree != tree:
		if is_instance_valid(_shade_tree): _shade_tree.node_added.disconnect(_track_shade)
		_shade_tree = tree
		_shades.clear()
		for node: Node in tree.root.find_children("*", "CanvasModulate", true, false): _track_shade(node)
		tree.node_added.connect(_track_shade)
		reset_darkness_cache()
	# Keep the existing color/visibility interval. Track later additions so
	# the interval never traverses every sprite, monster and UI node again.
	var now: int = Time.get_ticks_msec()
	if now - _dark_checked_msec < 1000: return _dark_cached
	_dark_checked_msec = now
	_dark_cached = false
	for index: int in range(_shades.size() - 1, -1, -1):
		var shade: Variant = _shades[index]
		if not is_instance_valid(shade) or not shade.is_inside_tree() or shade.get_tree() != tree:
			_shades.remove_at(index)
		elif shade.visible and shade.color.get_luminance() < 0.95:
			_dark_cached = true
	return _dark_cached

func _track_shade(node: Node) -> void:
	if node is CanvasModulate and node not in _shades: _shades.append(node)

func reset_darkness_cache() -> void:
	_dark_checked_msec = -1000000

func ammo_problem(skill: Dictionary) -> String:
	if not skill.has("progression523"):return ""
	var kind: String=skill.progression523.kind
	if kind!="rapid" and not bool(skill.get("source523_repeated_attack",false)):return ""
	var ammo: String=service.world._current_ammo_name()
	if not ammo.is_empty() and not service.world._ammo_worn(ammo,true):return ammo+" 미착용"
	return ""

func _apply_reviewed_child_element_input(skill: Dictionary, record: Dictionary, detail: Dictionary, node: Dictionary) -> Dictionary:
	# The caller has already selected this reviewed execution effect. Read its
	# own direct original element; never search another child or traverse a graph.
	if service==null or not skill.get("source523") is Dictionary: return skill
	var adapter: RefCounted = source()
	var profile_type: Script = adapter.get_script()
	var constants: Dictionary = profile_type.get_script_constant_map()
	var definitions: Variant = constants.get("SOURCE_ROWS")
	var channels: Variant = constants.get("SOURCE_ELEMENT_CHANNELS")
	var pin: Variant = constants.get("SOURCE_SHA")
	if not definitions is Script or not channels is Dictionary or not pin is String: return skill
	var id: String = str(record.get("id",""))
	var profile: Dictionary = adapter.profiles.get(id,{})
	var binding: Dictionary = adapter.bindings.get("skills",{}).get(id,{})
	var rule: Dictionary = adapter.progression_rules.rules.get(id,{})
	if profile.is_empty() or binding.is_empty() or rule.get("kind") not in ["repeat","static"] or detail.get("meta",{}).get("kind")!=rule.kind: return skill
	if adapter.bindings.get("source_zip_sha256")!=pin or not adapter._profile_problem(id,profile,binding).is_empty(): return skill
	var graph: Dictionary = adapter.progression_rules.graph_for(id,profile)
	if graph.is_empty() or graph!=detail.get("graph",{}): return skill
	var effect_id: Variant = rule.get("effect_id")
	if not profile_type._source_integer(effect_id): return skill
	var selected: Dictionary = RULES.node_for(graph,int(effect_id))
	if selected.is_empty() or selected!=node or not node.get("row") is Dictionary or node.row.get("ID")!=effect_id: return skill
	var identity: Dictionary = definitions.identity()
	if identity.is_empty() or identity.get("source_sha256")!=pin: return skill
	var root: Dictionary = profile.row
	var roots: Array = definitions.related("SpellClass","ID",int(root.ID))
	if roots.size()!=1 or roots[0]!=root or root.get("TestSpell") is not bool or root.TestSpell or not definitions.declared_exclusion("SpellClass",root).is_empty(): return skill
	var children: Array = definitions.related("SpellClass","ID",int(effect_id))
	if children.size()!=1 or children[0]!=node.row: return skill
	var child: Dictionary = children[0]
	if not profile_type._source_integer(child.get("SpellCompositionNode")) or child.SpellCompositionNode!=0 or child.get("TestSpell") is not bool or child.TestSpell or not definitions.declared_exclusion("SpellClass",child).is_empty(): return skill
	var element_id: Variant = child.get("ElementalTypeID")
	if not profile_type._source_integer(element_id) or int(element_id)<0: return skill
	var elements: Array = definitions.related("ElementalType","ID",int(element_id))
	if elements.size()!=1 or not definitions.declared_exclusion("ElementalType",elements[0]).is_empty(): return skill
	var element: Dictionary = elements[0]
	if not channels.has(element.get("Name")) or not channels[element.Name] is String: return skill
	var applied: Variant = skill.source523.get("applied")
	if not applied is Array: return skill
	var prior: Variant = skill.get("element")
	skill["element"] = channels[element.Name]
	if not applied.has("element"): applied.append("element")
	skill.source523["reviewed_child_element_input"] = {"source":identity,"root_spell_id":root.ID,
		"root_bound_row_sha256":binding.row_sha256,"execution_spell_id":effect_id,"source_child_spell":child.duplicate(true),
		"source_field":"SpellClass.ElementalTypeID","elemental_type":element.duplicate(true),
		"prior_host_element":prior,"host_element_input":skill.element,
		"mapping":"existing_SOURCE_ELEMENT_CHANNELS","scope":"existing_selected_reviewed_execution_effect_only"}
	return skill


func repeat_skill(record: Dictionary) -> Dictionary:
	var change: Dictionary=service.catalog._resolved_reference(record).get("attack_change523",{})
	if not change.is_empty():
		if service.world._melee_blocked_by_weapon("melee"):return {}
		var shot: Dictionary=change.on.duplicate(true)
		shot["cast_time"]=service.world._normal_attack_interval()
		return shot
	var detail:=spec(record)
	if detail.is_empty() or str(detail.meta.kind)!="repeat":return {}
	var id: String=str(record.id)
	var rule: Dictionary=source().progression_rules.rules[id]
	var effect:=RULES.node_for(detail.graph,int(rule.effect_id))
	var hits:=RECOVERY.values(effect,"SpellAttackMultiple","Value")
	var attack:=RECOVERY.values(effect,"SpellAttackType","AttackTypeID")
	if hits.size()!=1 or attack.size()!=1 or int(effect.row.TargettingTypeID)!=2 or int(effect.row.TargetAreaRadius)!=0 or not effect.costs.is_empty():return {}
	if int(effect.row.SpellMaterialItemAmount)>0:return {}
	var skill: Dictionary=service.catalog.resolve(record)
	skill.merge({"activation":"active","mode":"attack","shape":"single","targets":1,"hits":int(hits[0]),"attack_type":"ranged" if int(attack[0])==2 else "melee","element":"physical","mp":int(effect.row.MPCost),"hp":int(effect.row.HPCost),"items":{},"source523_repeated_attack":true,"execution_spell_id":int(effect.row.ID)},true)
	# Owned skills that replace the repeated effect (original SpellTransformID:
	# 포우 슬레이어(임팩트) 122992→64163, 할파스 64163→123142) set the hit count
	# to the replacing effect's own SpellAttackMultiple (3 → 4 with 할파스).
	var cast_effect: int=source().transformed_effect(int(effect.row.ID),_owns,service.catalog.possible_owned_records())
	cast_effect=service.runaway.effect(cast_effect)
	var cast_row: Dictionary=effect.row
	var cast_bonuses: Array=effect.get("bonuses",[])
	if cast_effect!=int(effect.row.ID):
		skill.hits=source().source_attack_multiple(cast_effect)
		skill["source_transformed_effect_id"]=cast_effect
		cast_row=SOURCE_ROWS.row("SpellClass",cast_effect)
		cast_bonuses=SPELLS.describe(cast_effect).get("bonuses",[])
		if cast_row.is_empty():return {}
	# The repeated effect's SpellClass row sets the cadence (2026-12-11 "원본대로").
	var cadence: Dictionary=repeat_cadence(id,detail,cast_row,cast_bonuses)
	skill["cooldown"]=float(cadence.cooldown)
	skill["cast_time"]=float(cadence.interval)
	skill["source523_repeat_cadence"]=cadence
	# No SpellDamageBase / dice on the effect: each hit is the weapon attack of
	# its SpellAttackType (1 melee, 2 ranged), rolled like a normal attack.
	if _bonus_values(cast_bonuses,"SpellDamageBase").is_empty() and _bonus_values(cast_bonuses,"SpellDamageDiceNumber").is_empty():
		skill["source523_weapon_attack"]=true
	# Original range in cells, on the existing cell grid of normal attacks
	# (world._weapon_cell_distance): IsAttackRange uses the worn weapon's
	# WeaponType.AttackRange (포우 슬레이어 122992, "2칸 내" with a ChainSword),
	# otherwise CastRange (트리플 애로우 120712: 10, "10칸 내").
	var cells: int=int(service.world._current_attack_range_cells()) if bool(cast_row.get("IsAttackRange",false)) else int(cast_row.get("CastRange",0))
	if cells<=0:return {}
	skill["range_cells"]=cells
	skill["range"]=float(cells*int(service.world.tile_size))
	skill["source523_cast_buff"]=cast_buff(cast_row,cast_bonuses,skill)
	skill.source523.target_kind=effect.target_kind.Name
	# One arrow per hit from the arrows the bow is wearing, like a normal
	# attack: a worn shop arrow (상급 오리하루콘 화살 (각인), 523.1710 device)
	# is its own stack; native arrows keep the "화살" cost role.
	if int(attack[0])==2:skill.items={_worn_arrow_key():int(skill.hits)};skill.weapons=["활"]
	return _apply_reviewed_child_element_input(skill,record,detail,effect)

## The buff the repeated effect casts on each cast (SpellBonus BuffClassID),
## read from its BuffBonus rows:
##   트리플 애로우 120712 → 53011 "트리플 공격력 상승": RangeDamage 1/2/3/4 at
##     MinSpellLevel 1/2/3/4; the level is 350's (SpellLevelFrom 350), which
##     this host takes from the existing spell-level projection (skill card
##     stage + relic raise, relic_spell_levels.gd). At level 0 nothing applies.
##   포우 슬레이어 122992 → 76538 "추가 대미지": InvokeOption 15618
##     Attack_AdditionalDamage Param1 35 at 1000000 (100 %), WeaponGroup 203
##     (ChainSword); (임팩트) 64163 → 76548, 할파스 123142 → 97422.
## Both end after BuffRemoveAttackCount (4) attacks; a new cast replaces it
## (same BuffGroup). {} when the effect casts no such buff.
func cast_buff(cast_row: Dictionary, cast_bonuses: Array, skill: Dictionary) -> Dictionary:
	var buff_ids: Array=_bonus_values(cast_bonuses,"BuffClassID")
	if buff_ids.size()!=1:return {}
	var buff_id: int=int(buff_ids[0])
	var level: int=maxi(int(skill.get("relic_spell_effect",{}).get("effective_level",0)),int(source().stages.get("buff",{}).get(buff_id,0)))
	var range_damage: int=0
	var range_level: int=-1
	var additional: int=0
	var chance: float=0.0
	var weapon_types: Array=[]
	var attacks: int=0
	var scale: float=1.0
	var denominator: float=float(source().recovery_rules.percent_denominator)
	for link: Dictionary in SOURCE_ROWS.related("BuffBonus","BuffClassID",buff_id):
		if int(link.get("CharacterLevel",0))!=0 or int(link.get("CharacterClass",0))!=0:continue
		var bonus: Dictionary=SOURCE_ROWS.row("Bonus",int(link.BonusID))
		var type: Dictionary=SOURCE_ROWS.row("BonusType",int(bonus.get("BonusTypeID",-1)))
		var minimum: int=int(link.get("MinSpellLevel",0))
		match str(type.get("Name","")):
			"RangeDamage":
				if int(bonus.BonusApplicationTypeID)==0 and minimum<=level and minimum>range_level:range_damage=int(bonus.Value);range_level=minimum
			"BuffRemoveAttackCount":
				if minimum==0:attacks=int(bonus.Value)
			"InvokeOption":
				if minimum!=0 or int(bonus.BonusApplicationTypeID)!=10 or denominator<=0:continue
				var option: Dictionary=SOURCE_ROWS.row("InvokeOption",int(bonus.BonusApplicationTargetID))
				var option_type: String=str(SOURCE_ROWS.row("InvokeOptionType",int(option.get("InvokeOptionTypeID",-1))).get("Name",""))
				if option_type=="Attack_DamageScaleAfterReduction" and int(bonus.Value)==int(denominator*100.0):
					# 트리플 애로우(스피릿) 77761: 13021, ×1.5 on each of its attacks.
					scale=float(option.Param1)/(denominator*100.0)
				if option_type!="Attack_AdditionalDamage" or int(option.get("Param2",0))!=0:continue
				additional=int(option.Param1);chance=clampf(float(bonus.Value)/(denominator*100.0),0.0,1.0)
				for group: Dictionary in SOURCE_ROWS.related("WeaponTypeForWeaponGroup","WeaponGroupID",int(option.get("WeaponGroupID",0))):weapon_types.append(int(group.WeaponTypeID))
	if attacks<=0 or (range_damage<=0 and additional<=0 and scale<=1.0):return {"buff_class_id":buff_id,"spell_level":level,"active":false}
	return {"buff_class_id":buff_id,"spell_level":level,"active":true,"range_damage":range_damage,"additional":additional,"chance":chance,"weapon_types":weapon_types,"attacks":attacks,"scale":scale}

## The cast buff in force (one at a time, BuffGroup 5), with attacks left.
var attack_buff: Dictionary={}

## The after-reduction scale of the attack just counted; read once by its hit.
var attack_scale: float=1.0
func take_attack_scale() -> float:
	var scale: float=attack_scale
	attack_scale=1.0
	return scale

## Damage the cast buff adds to one landed attack of `kind`, and one attack
## counted (BuffRemoveAttackCount). TWILIGHT: a miss is not counted (the rows
## do not say); the flat value is added before the target's reductions.
func consume_attack_buff(kind: String) -> int:
	attack_scale=1.0
	if attack_buff.is_empty() or int(attack_buff.get("left",0))<=0:return 0
	var world: Node=service.world
	var amount: int=0
	if kind=="ranged":amount+=int(attack_buff.get("range_damage",0))
	if int(attack_buff.get("additional",0))>0 and kind=="melee":
		var allowed: Array=attack_buff.get("weapon_types",[])
		if (allowed.is_empty() or allowed.has(service.catalog.source_weapon_type_id())) and world.rng.randf()<float(attack_buff.get("chance",0.0)):amount+=int(attack_buff.additional)
	attack_scale=maxf(1.0,float(attack_buff.get("scale",1.0)))
	attack_buff.left=int(attack_buff.left)-1
	attack_buff.used=int(attack_buff.get("used",0))+1
	if int(attack_buff.left)<=0:attack_buff={}
	return amount

## OverridePlanAttackRange of a repeat toggle that is ON (트리플 애로우 94182:
## 10): the approach/target range while its effect can fire with the worn
## weapon (effect WeaponType). 0 when none.
var _plan_override_cache: Dictionary={}
func plan_range_override() -> int:
	if service==null or on.is_empty():return 0
	for id: String in on:
		if not bool(on[id]):continue
		if not _plan_override_cache.has(id):_plan_override_cache[id]=_plan_override_for(id)
		var entry: Dictionary=_plan_override_cache[id]
		if int(entry.get("cells",0))<=0:continue
		var record: Dictionary=service.catalog.record_for(id)
		if record.is_empty() or not service.catalog.enabled(record):continue
		if entry.has("shot") and not _can_shoot(entry.shot):continue
		# Of catalog weapons too, which have no native WeaponType row.
		if int(entry.get("weapon_type",-1))>=0 and service.catalog.source_weapon_type_id()!=int(entry.weapon_type):continue
		return int(entry.cells)
	return 0

## 다크 블레이드 replaces a melee attack: without MP, silenced or with a shooting
## weapon the plain attack and its own reach are back.
func _can_shoot(shot: Dictionary) -> bool:
	var world: Node=service.world
	if world._melee_blocked_by_weapon("melee") or world.player.is_silenced() or world._skill_zone_blocked():return false
	return world.mp>=int(shot.mp) or world.mp>=int(world.STAT_EFFECTS523.skill_mp(world,shot))

## A melee attack that could not be the shot does not strike from its distance.
func waits_for_shot(target: TwilightMonster) -> bool:
	if on.is_empty() or service.world._current_attack_kind()!="melee" or plan_range_override()<=0:return false
	return service.world._weapon_cell_distance(target)>service.world._current_attack_range_cells(true)

func _plan_override_for(id: String) -> Dictionary:
	var record: Dictionary=service.catalog.record_for(id)
	var change: Dictionary=service.catalog._resolved_reference(record).get("attack_change523",{}) if not record.is_empty() else {}
	# CastRange of the ON spell (every upgrade has the same 8).
	if not change.is_empty():return {"cells":int(change.on.range_cells),"weapon_type":-1,"shot":change.on}
	var rule: Dictionary=source().progression_rules.rules.get(id,{})
	if record.is_empty() or str(rule.get("kind",""))!="repeat":return {}
	var detail:=spec(record)
	if detail.is_empty():return {}
	var on_node:=RULES.node_for(detail.graph,int(rule.on_id))
	var effect:=RULES.node_for(detail.graph,int(rule.effect_id))
	var bonuses: Array=[]
	for buff: Dictionary in on_node.get("buffs",[]):bonuses.append_array(buff.get("bonuses",[]))
	var cells: Array=_bonus_values(bonuses,"OverridePlanAttackRange")
	var weapon: Array=_bonus_values(effect.get("bonuses",[]),"WeaponType")
	return {"cells":int(cells[0]) if cells.size()==1 else 0,"weapon_type":int(weapon[0]) if weapon.size()==1 else -1}

## The inventory key the repeat's arrows are paid from: the worn shop arrow
## (source523_ammo.gd, family 화살), else the "화살" role.
func _worn_arrow_key() -> String:
	if service.world._shoots_invisible_arrow():return "화살"
	var worn: Dictionary=preload("res://scripts/shop/source523_ammo.gd").selected(service.world,"화살")
	return str(worn.get("name","화살")) if not worn.is_empty() else "화살"

## Plain bonus values of one SpellClass (both graph and SPELLS.describe entries).
static func _bonus_values(bonuses: Array, name: String) -> Array:
	var result: Array=[]
	for entry: Dictionary in bonuses:
		if str(entry.get("type",{}).get("Name",""))!=name:continue
		if int(entry.get("link",{}).get("MinSpellLevel",0))!=0 or int(entry.bonus.get("BonusApplicationTypeID",0))!=0:continue
		result.append(float(entry.bonus.Value))
	return result

## Original cadence of a repeat toggle (RepeatingSpellBehavior):
## - ApplyCastDelayToRepeatingSpell 1 on the effect: its CastDelay (ms) gates
##   each repeat (포우 슬레이어 122992 2000, (임팩트) 64163/123142 1500); the
##   attacks between repeats stay normal attacks.
## - Without it (트리플 애로우 120712 / 77761, CastDelay 80) every attack while
##   ON is the effect. The ON buff's IgnoreSpellAttackWeaponSpeed drops the
##   weapon's own speed and CommonAttackSpeedRecoveryPercent (Percentage,
##   UIUnit 10000) shortens the attack recovery for that effect.
## The absolute attack time is not in the tables (SPR action timing); the
## rows-only figure uses the existing TWILIGHT normal-attack interval 0.72 s.
## A rule's "user_confirmed_repeat_interval_s" replaces it (사용자 확인(원본
## 플레이 관찰), 트리플 애로우 0.5 s, 2026-12-11).
func repeat_cadence(id: String, detail: Dictionary, cast_row: Dictionary, cast_bonuses: Array) -> Dictionary:
	var rule: Dictionary=source().progression_rules.rules.get(id,{})
	var world: Node=service.world
	var on:=RULES.node_for(detail.graph,int(rule.get("on_id",0)))
	var buff_bonuses: Array=[]
	for buff: Dictionary in on.get("buffs",[]):buff_bonuses.append_array(buff.get("bonuses",[]))
	var ignore_weapon: bool=_bonus_values(buff_bonuses,"IgnoreSpellAttackWeaponSpeed")==[1.0]
	var recovery: float=0.0
	var denominator: float=float(source().recovery_rules.percent_denominator)
	for entry: Dictionary in buff_bonuses:
		if str(entry.type.Name)=="CommonAttackSpeedRecoveryPercent" and int(entry.bonus.BonusApplicationTypeID)==1 and int(entry.bonus.BonusApplicationTargetID)==int(cast_row.get("ID",-1)) and denominator>0:
			recovery=float(entry.bonus.Value)/denominator
	var speed: float=float(world._effective_attack_speed_bonus_percent())
	if ignore_weapon:speed=maxf(0.0,speed-float(world._weapon_intrinsic_attack_speed_percent(world._equipped_weapon_record())))
	var rows_interval: float=clampf(0.72/clampf(1.0+speed/100.0,0.5,4.0)*(1.0-clampf(recovery,0.0,90.0)/100.0),0.12,1.5)
	var interval: float=rows_interval
	var basis: String="원본 행"
	if float(rule.get("user_confirmed_repeat_interval_s",0.0))>0.0:
		interval=float(rule.user_confirmed_repeat_interval_s);basis="사용자 확인(원본 플레이 관찰)"
	var applies_delay: bool=_bonus_values(cast_bonuses,"ApplyCastDelayToRepeatingSpell")==[1.0]
	# Without ApplyCastDelayToRepeatingSpell the CastDelay only spaces the cast
	# group; the attack interval paces the repeats.
	var cooldown: float=float(cast_row.get("CastDelay",0))/1000.0 if applies_delay else interval
	if applies_delay:interval=world._normal_attack_interval()
	return {"interval":interval,"cooldown":cooldown,"rows_interval":rows_interval,"basis":basis,"apply_cast_delay":applies_delay,
		"cast_delay_ms":int(cast_row.get("CastDelay",0)),"ignore_weapon_speed":ignore_weapon,"recovery_percent":recovery,"effect_id":int(cast_row.get("ID",-1))}

func _owns(id: String) -> bool:
	var record: Dictionary=service.catalog.record_for(id)
	return not record.is_empty() and service.catalog.owned(record)

func try_repeat(target: TwilightMonster) -> bool:
	if not is_instance_valid(target) or target.dead:return false
	for id: String in on:
		if not bool(on[id]):continue
		var record: Dictionary=service.catalog.record_for(id)
		if record.is_empty() or not service.catalog.enabled(record):continue
		var skill:=repeat_skill(record)
		if skill.is_empty():continue
		var world: Node=service.world
		# 다크 블레이드 ON is the attack itself: like a plain attack it neither
		# waits for the global delay nor starts one. The reuse delay under this
		# name is the OFF shot's (SpellCastGroup 1584, ON 694).
		var own_group: bool=skill.has("ammo523")
		if world.hp<=0 or world.player.motion.dead or world.player.is_stunned() or world.player.is_feared() or world.player.is_silenced() or not world.pending_attack.is_empty() or (not own_group and (world.skill_global_cooldown>0 or float(world.skill_cooldowns.get(str(record.name),0))>0)):last_repeat_refusal="state";return false
		if world.has_method("_skill_zone_blocked") and world._skill_zone_blocked():last_repeat_refusal="zone";return false
		if service.catalog.level_locked(record):last_repeat_refusal="level";return false
		# The reason a repeat falls back to a normal attack (kept for diagnosis).
		var cost: String=ammo_problem(skill)
		if cost.is_empty():cost=service.cost_reason(skill)
		if not cost.is_empty():last_repeat_refusal=cost;return false
		if service.world._weapon_cell_distance(target)>int(skill.range_cells) or not service.world._has_line_of_sight_world(service.world.player.global_position,target.global_position):last_repeat_refusal="range";return false
		if not service.catalog.SOURCE523.target_allowed(skill,target):last_repeat_refusal="target";return false
		# Queue first; a refused motion never spends. Validation and payment are synchronous.
		# A refused payment withdraws only this motion (not every combat action).
		skill[service.REPEAT_ATTACK]={"fired":false,"kind":str(skill.attack_type),"scales":{}}
		var kept: Dictionary=service.world._break_on_attack_buffs()
		if not service.world._queue_player_attack(target,str(skill.attack_type),service.impact.bind(skill,target),float(skill.cast_time),false,float(skill.range)):return false
		var registered: int=int(service.world.pending_attack.get("id",-1))
		var payment: Dictionary={"revision_before":int(service.world.get("ownership_revision")) if "ownership_revision" in service.world else -1}
		if not service.spend(skill,payment):service.world._withdraw_player_attack(registered,kept);last_repeat_refusal="spend";return false
		payment["revision_paid"]=int(service.world.get("ownership_revision")) if "ownership_revision" in service.world else -1
		service.world.pending_attack["original_skill"]=skill
		service.world.pending_attack["original_target_life_id"]=target.life_id
		service.world.pending_attack["range_cells"]=int(skill.range_cells)
		# The effect's buff is cast with it and counts the cast's own hits.
		var buff: Dictionary=skill.get("source523_cast_buff",{})
		if bool(buff.get("active",false)):
			attack_buff=buff.duplicate(true);attack_buff["left"]=int(buff.attacks);attack_buff["skill_id"]=str(id)
		# The skill and its cast group take the effect's CastDelay (120712:
		# 80 ms, 122992: 2000 ms); the attack interval (world._attack reads
		# last_repeat_interval) paces every repeat (repeat_cadence).
		if not own_group:service.set_cooldown(skill, float(skill.source523_repeat_cadence.cast_delay_ms)/1000.0*service.world._skill_cooldown_factor())
		last_repeat_interval=float(skill.cast_time)
		last_repeat_refusal=""
		if not own_group:service.world.skill_global_cooldown=.3
		var concealed: bool=world.is_player_concealed()
		if concealed:world._break_invisibility()
		service.vfx.begin_cast(str(id),world.player,target)
		if not kept.is_empty() or concealed or not (_publish_vitals(world,skill,payment) or _publish_counted_arrows(world,skill,payment)):
			var why: String="repeat.full." + ("buff_ended" if not kept.is_empty() else "concealed" if concealed else "cost")
			var started: int=FRAME_HITCH.now()
			FRAME_HITCH.count_untrailed(why)
			service.world._update_hud("progression_runtime523.try_repeat")
			HITCH_DRAWS.ran(why,started)
		FRAME_HITCH.count_untrailed("repeat." + service.cast_mark(skill))
		return true
	return false

## A shot that costs MP alone changes nothing a stat or the bag reads: the bars
## are enough (the full publish took 10 ms a shot).
## So it is with 무형 화살: the shot names arrows and spends none.
static func _publish_vitals(world: Node,skill: Dictionary,payment: Dictionary) -> bool:
	var unpaid: bool=skill.get("invisible_arrow",false)==true and payment.get("counted_debits") is Dictionary and payment.counted_debits.is_empty() and int(payment.get("revision_paid",-1))==int(world.get("ownership_revision")) and int(payment.revision_paid)==int(payment.get("revision_before",-1))+1
	if (not skill.items.is_empty() and not unpaid) or not world.has_method("_refresh_combat_hud"):return false
	world._refresh_combat_hud()
	return true

## A partial debit of an already worn shop arrow affects MP, the stack and
## weight. Keep the ordinary full publish on depletion, an equipment change,
## a transition between weight bands or any other cost/buff owner.
static func _publish_counted_arrows(world: Node,skill: Dictionary,payment: Dictionary) -> bool:
	var spent: Dictionary=payment.get("counted_debits",{})
	if spent.size()!=1 or skill.get("attack_type")!="ranged" or int(skill.get("hp",0))!=0:return false
	var ammo: String=world.equipped_ammo
	if ammo.is_empty() or not spent.has(ammo) or int(spent[ammo])<=0 or int(world.inventory.get(ammo,0))<=0:return false
	var previous: Dictionary=world.hud.character_state
	if previous.get("weapon_ammo")!=ammo or previous.get("equipped_ammo")!=ammo:return false
	if preload("res://scripts/shop/source523_ammo.gd").selected(world,"화살").is_empty():return false
	# Nothing but this arrow debit moved the ownership since the last publish.
	var bag: Variant=world.hud.get("lineage_inventory_ui")
	var hold: bool=is_instance_valid(bag) and bag.has_method("hold_bag_digest") and int(payment.get("revision_paid",-1))==int(world.get("ownership_revision")) and int(payment.revision_paid)==int(payment.get("revision_before",-1))+1
	if hold and world.has_method("publish_arrow_shot") and world.publish_arrow_shot(ammo,int(payment.revision_before)):return true
	if hold:bag.hold_bag_digest(int(payment.revision_before))
	var published: bool=world._try_publish_skill_material_hud()
	if hold:bag.release_bag_digest()
	return published

func on_normal_hit(target: TwilightMonster, source_skill: Dictionary) -> void:
	if not source_skill.is_empty() or not is_instance_valid(target) or target.dead:return
	var id: String="lm_b08f206fe97abc83"
	var record: Dictionary=service.catalog.record_for(id)
	if record.is_empty() or not is_on(record) or not service.catalog.enabled(record) or float(clocks.get(id,0))>0:return
	var detail:=spec(record)
	if detail.is_empty():return
	var option:=RULES.option_for(detail.graph,19153,"Attack_Spell")
	var parent:=RULES.node_for(detail.graph,70961)
	var chances: Array=[]
	for buff: Dictionary in parent.buffs:
		for entry: Dictionary in buff.bonuses:
			if str(entry.type.Name)=="InvokeOption" and int(entry.link.MinSpellLevel)==0 and int(entry.bonus.BonusApplicationTypeID)==10 and int(entry.bonus.BonusApplicationTargetID)==19153:chances.append(float(entry.bonus.Value)/(source().recovery_rules.percent_denominator*100))
	if chances.size()!=1:return
	var bridge: Dictionary=source().bindings.material_inventory_keys.get(str(int(option.MaterialTypeID)),{})
	if bridge.is_empty() or source().material_holds.has(str(int(option.MaterialTypeID))):return
	var skill: Dictionary=service.catalog.resolve(record)
	skill.merge({"mode":"attack","shape":"self_circle","attack_type":"melee","element":"physical","items":{str(bridge.inventory_key):int(option.MaterialAmount)},"targets":6,"stats":{}},true)
	skill.source523.target_kind="Enemy";skill.source523.applied=["materials","reviewed_execution"]
	var effect:=RULES.node_for(detail.graph,107963)
	var base:=RECOVERY.values(effect,"SpellDamageBase","Value")
	var dice:=RECOVERY.values(effect,"SpellDamageDiceNumber","Value")
	var sides:=RECOVERY.values(effect,"SpellDamageDiceSpotCount","Value")
	if base.size()!=1 or dice.size()!=1 or sides.size()!=1:return
	skill = _apply_reviewed_child_element_input(skill,record,detail,effect)
	if not service.cost_reason(skill).is_empty() or service.world.rng.randf()>=float(chances[0]):return
	if not service.spend(skill):return
	var policy: RefCounted=source().progression_rules
	skill["power"]=int(base[0]);skill["radius"]=maxf(24,policy.value(id,"radius"))
	for _die: int in range(clampi(int(dice[0]),0,100)):
		skill.power+=int((int(sides[0])+1)/2.0) if policy.value(id,"average_dice")>=.5 else service.world.rng.randi_range(1,int(sides[0]))
	clocks[id]=maxf(.1,policy.value(id,"interval"))
	skill = _apply_reviewed_child_element_input(skill,record,detail,effect)
	# 기가 드라이브 replaces the effect: the same damage row, its own sprites and a field.
	var original: Dictionary=STATIC_FIELD.spec(source().transformed_effect(STATIC_FIELD.EFFECT,_owns,service.catalog.possible_owned_records()))
	skill["source_spell"]=int(original.get("id",STATIC_FIELD.EFFECT))
	if int(original.get("id",STATIC_FIELD.EFFECT))!=STATIC_FIELD.EFFECT:skill["source523_effect_row"]=original.row
	for victim: TwilightMonster in service.targets(skill,null):
		service.deal_damage(skill,victim)
		static_field.weaken(victim,original.get("debuff",{}))
	static_field.open(skill,original)
	fired[id]=int(fired.get(id,0))+1
	service.world.hud.show_message("스태틱 필드 발동 · 번개석 "+str(int(option.MaterialAmount))+"개")
