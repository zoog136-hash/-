extends RefCounted
## One original NpcAttack row per monster attack.
##
## Every row of an NpcClass is read once and kept: its dice or its spell, its own
## Range, its Prob weight, the row that follows it (NextAttack) and its reuse time
## (FixedDelayTime). Choosing and resolving an attack only reads what is kept
## here, so no table is searched and no array is built per hit.
##
## Prob is a weight among the rows of the class. A row with Prob 0 is never
## chosen by itself (its condition is not in the tables); it still runs as the
## NextAttack of another row. When a class gives no Prob at all, every row that
## is not a NextAttack counts the same.
##
## FixedDelayTime (0 to 300,000) is read as the milliseconds before the same row
## is chosen again: the tables have no text for it, and as a pause of the whole
## monster the larger values would stop it for minutes. It never changes the
## attack interval: when every row still waits, the wait is ignored.
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const RANGE_POLICY := "res://data/monsters/current523_npc_range_input_policy.json"
## The one place that can weaken a boss: see "source" in the file.
const BOSS_RATIO := "res://data/monsters/boss_damage_ratio523.json"
## TargetKind names that include the player a monster fights. A heal or a buff is
## never read from this list.
const HOSTILE_KINDS := {2:"All", 3:"Enemy", 10:"TargetNEnemy", 11:"AllButMe", 52:"PCButMe"}
const SELF_KINDS := {1:"Me", 2:"All"}
const ALLY_KINDS := {4:"Company"}
## SpecialResistanceType -> the status a cleanse and a player resistance name.
const RESISTANCE_KINDS := {1:"ice", 2:"lapidification", 4:"sleep", 5:"dark", 6:"stun", 7:"hold", 8:"fear", 22:"poison", 41:"silence"}

var catalog: RefCounted
var _plans: Dictionary = {}
var _terms: Dictionary = {}
var _spells: Dictionary = {}
var _cell: float = 0.0
var _ratios: Dictionary = {}
## Compiled classes and their total time (diagnostics).
var compiled: int = 0
var compile_usec: int = 0

func reset() -> void:
	_plans.clear(); _terms.clear(); _spells.clear()

## Original rows never change once their class is admitted; a synthetic catalog
## (tests, tools) may be edited between two reads and is never kept.
func _keeps() -> bool:
	return catalog != null and catalog.source_mode == "current523_original" and not catalog.source_identity.is_empty()

func _row(table: String, id: int) -> Dictionary:
	return catalog.content.get("tables",{}).get(table,{}).get(str(id),{}).get("row",{})

func _owned(table: String, id: int) -> Array:
	return catalog.indexes.get(table,{}).get(str(id),[])

## Name -> [[value, unit name, application type, application target], ...] of the
## unconditional bonus rows of a SpellClass or BuffClass.
func terms(table: String, id: int) -> Dictionary:
	var kept: Dictionary = _terms.get(table,{})
	if kept.has(id): return kept[id]
	var result: Dictionary = {}
	for link: Dictionary in _owned(table,id):
		if int(link.get("MinSpellLevel",0)) != 0 or int(link.get("CharacterLevel",0)) != 0 or int(link.get("CharacterClass",0)) != 0: continue
		var bonus: Dictionary = _row("Bonus",int(link.BonusID))
		var type: Dictionary = _row("BonusType",int(bonus.get("BonusTypeID",-1)))
		if type.is_empty(): continue
		var name: String = str(type.get("Name",""))
		if not result.has(name): result[name] = []
		result[name].append([bonus.get("Value"),str(_row("Unit",int(type.get("UnitID",-1))).get("Name","")),int(bonus.get("BonusApplicationTypeID",-1)),int(bonus.get("BonusApplicationTargetID",-1))])
	if _keeps():
		kept[id] = result
		_terms[table] = kept
	return result

## The same contract as the catalog's values(): untargeted rows only.
func values(table: String, id: int, name: String, unit: String = "") -> Array:
	var result: Array = []
	for term: Array in terms(table,id).get(name,[]):
		if term[2] == 0 and term[3] == 0 and (unit.is_empty() or term[1] == unit): result.append(term[0])
	return result

func scalar(table: String, id: int, name: String, unit: String = "", fallback: float = 0.0) -> float:
	var found: Array = values(table,id,name,unit)
	return float(found[0]) if found.size() == 1 else fallback

func duration(spell_id: int) -> Vector2:
	var fixed: Array = values("SpellBonus",spell_id,"SpellBuffDuration","Seconds")
	if fixed.size() == 1: return Vector2(float(fixed[0]),float(fixed[0]))
	var low: Array = values("SpellBonus",spell_id,"SpellDebuffMinDuration","Seconds")
	var high: Array = values("SpellBonus",spell_id,"SpellDebuffMaxDuration","Seconds")
	if low.size() != 1 or high.size() != 1: return Vector2.ZERO
	# Some rows name the longer time as the minimum (바실리스크 7 ~ 1 s).
	return Vector2(minf(float(low[0]),float(high[0])),maxf(float(low[0]),float(high[0])))

## Pixels of one Range step, the declared scale of the range input policy.
func cell() -> float:
	if _cell <= 0.0:
		var policy: Variant = JSON.parse_string(FileAccess.get_file_as_string(RANGE_POLICY))
		_cell = float((policy as Dictionary).get("raw_attack_range_to_host_length",58.0)) if policy is Dictionary else 58.0
	return _cell

## The damage of one hit after BOSS_RATIO. Every original hit on the player
## passes World.resolve_patch523_npc_hit(), the only caller.
func boss_damage(actor: Node, raw: int) -> int:
	if _ratios.is_empty():
		var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(BOSS_RATIO))
		var valid: bool = kept is Dictionary and kept.get("by_npc_class") is Dictionary
		_ratios = {"boss":float(kept.get("boss",1.0)), "by_npc_class":kept.by_npc_class} if valid else {"boss":1.0, "by_npc_class":{}}
	var by_class: Dictionary = _ratios.by_npc_class
	var ratio: float = 1.0
	if not by_class.is_empty() and by_class.has(str(int(actor.source_m_npc_id))): ratio = float(by_class[str(int(actor.source_m_npc_id))])
	elif actor.shows_boss_marker(): ratio = float(_ratios.boss)
	return raw if ratio == 1.0 or raw <= 0 else maxi(1,roundi(float(raw)*maxf(0.0,ratio)))

## The kept rows of one class: {"rows", "by_id", "picks", "weights", "total"}.
## {} while no row of the class can run: the host keeps its substitute strike.
func plan(service: RefCounted, npc_id: int) -> Dictionary:
	if _plans.has(npc_id): return _plans[npc_id]
	var attacks: Array = _owned("NpcAttack",npc_id)
	if attacks.is_empty(): return {}
	var started: int = Time.get_ticks_usec()
	var by_id: Dictionary = {}
	var children: Dictionary = {}
	var total_prob: int = 0
	for attack: Dictionary in attacks:
		by_id[int(attack.ID)] = _compile(service,attack)
		total_prob += maxi(0,int(attack.get("Prob",0)))
		if int(attack.get("NextAttack",0)) > 0: children[int(attack.NextAttack)] = true
	var picks: Array = []
	var weights: Array[int] = []
	var total: int = 0
	for id: int in by_id:
		var row: Dictionary = by_id[id]
		var weight: int = maxi(0,int(row.attack.get("Prob",0))) if total_prob > 0 else (0 if children.has(id) else 1)
		if weight <= 0 or not bool(row.runs): continue
		picks.append(row); weights.append(weight); total += weight
	var result: Dictionary = {"by_id":by_id,"picks":picks,"weights":weights,"total":total,
		"free":picks.any(func(row: Dictionary) -> bool: return int(row.cost) == 0)} if total > 0 else {}
	if _keeps():
		_plans[npc_id] = result
		compiled += 1
		compile_usec += Time.get_ticks_usec()-started
	return result

func _compile(service: RefCounted, attack: Dictionary) -> Dictionary:
	var native: bool = bool(attack.get("IsSpell",false))
	var spell: Dictionary = _row("SpellClass",int(attack.get("SpellID",0))) if native else {}
	var reason: String = service.support_reason(attack)
	var weapon: Dictionary = {} if native else _row_of_weapon(int(attack.get("WeaponType",0)))
	var kind: String = "magic"
	if not native: kind = "ranged" if int(attack.get("AttackType",0)) == 2 or int(weapon.get("DefaultAmmoEffectSpriteID",0)) > 0 else "melee"
	# TargettingType 1 spreads from the caster: a player outside TargetAreaRadius is
	# not hit. Around the target (type 2) the player stands in the middle.
	var around_self: bool = native and int(spell.get("TargettingTypeID",0)) == 1
	return {"id":int(attack.ID),"attack":attack,"native":native,"spell":spell,"runs":reason.begins_with("사용 가능"),"reason":reason,
		"kind":kind,"ammo":int(weapon.get("DefaultAmmoEffectSpriteID",0)),
		"reach":float(maxi(1,int(attack.get("Range",1))))*cell() if attack.has("Range") else 0.0,
		"wait_msec":maxi(0,int(attack.get("FixedDelayTime",0))),"next":int(attack.get("NextAttack",0)),
		"cost":int(spell.get("MPCost",0)),
		"area":float(maxi(0,int(spell.get("TargetAreaRadius",0))))*cell() if around_self else 0.0,
		"near":float(maxi(0,int(spell.get("MinCastRange",0))))*cell(),
		# Raw NpcAttack.ChangeTarget, probably the % chance to change the target
		# after this attack (추정). Read it from monster.last_attack_row.
		"change_target":int(attack.get("ChangeTarget",0)),
		"through_silence":native and scalar("SpellBonus",int(attack.get("SpellID",0)),"IgnoreCannotCastSpell","TrueFalse") == 1,
		"dice":service.damage_spec(attack,spell) if not native or not spell.is_empty() else {}}

static func _row_of_weapon(id: int) -> Dictionary:
	return DEFINITIONS.row("WeaponType",id) if id > 0 else {}

## The spell's own landing chance (1000000 = 100 %): {"base","low","high",
## "rate","by_level"}; {} without a SpellHitProbabilityBase row.
func _chance(spell_id: int) -> Dictionary:
	var base: Array = values("SpellBonus",spell_id,"SpellHitProbabilityBase")
	if base.size() != 1: return {}
	return {"base":float(base[0]),"low":scalar("SpellBonus",spell_id,"SpellHitProbabilityMin"),
		"high":minf(1000000.0,scalar("SpellBonus",spell_id,"SpellHitProbabilityMax","",1000000.0)),
		"rate":scalar("SpellBonus",spell_id,"SpellHitProbabilityMultiplier"),
		"by_level":scalar("SpellBonus",spell_id,"SpellHitProbabilityByLevel") == 1.0,
		"no_mr":scalar("SpellBonus",spell_id,"IgnoreMagicResistance","TrueFalse") == 1.0}

## What a landed spell does to the player, read once per SpellClass:
## {"duration", "buffs":[{"id","values"}], "resist", "fear", "kind", "chance"}; {} for none.
func status(service: RefCounted, spell_id: int) -> Dictionary:
	if _spells.has(spell_id): return _spells[spell_id]
	var result: Dictionary = {}
	var time: Vector2 = duration(spell_id)
	if time.x > 0 and time.y <= 86400:
		var buffs: Array = []
		for value: Variant in values("SpellBonus",spell_id,"BuffClassID","BuffClassID"):
			var supported: Dictionary = service.buff_values(int(value))
			if not supported.is_empty(): buffs.append({"id":int(value),"values":supported})
		var fear: bool = scalar("SpellBonus",spell_id,"SpellDebuffCastFear","TrueFalse") == 1
		if not buffs.is_empty() or fear:
			var type: int = int(scalar("SpellBonus",spell_id,"SpecialResistanceTypeID","SpecialResistanceTypeID"))
			var kind: String = str(RESISTANCE_KINDS.get(type,"fear" if fear else ""))
			if kind.is_empty() and buffs.any(func(buff: Dictionary) -> bool: return buff.values.has("PoisonDamageDiceNumber")): kind = "poison"
			result = {"duration":time,"buffs":buffs,"resist":type,"kind":kind,"fear":fear,"chance":_chance(spell_id)}
	if _keeps(): _spells[spell_id] = result
	return result
