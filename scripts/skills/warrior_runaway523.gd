extends RefCounted
## 폭주 of 포우 슬레이어 (SpellClass 29092): a normal attack with a chain sword may
## start 87058 (InvokeOption 15348, again after its 5.5 s), 6 s of BuffClass
## 75858, with 할파스 122972 -> 96012. It ends the reuse of 포우 슬레이어
## (NextSpellClassID 87218, SpellCastGroupClear 888), and while it lasts:
##   SpellTransformID  포우 슬레이어 122992 -> 87088, 64163 -> 87108,
##                     할파스 123142 -> 123412 (1 s / 0.5 s, more damage)
##   SpellRangeBonus   드래곤 스턴 31472 one cell farther
##   the weapon's grade: reach and damage-reduction ignore of the chain sword.
## 추정: which grade has which chance, reach and percent. The values are the
## original Bonus rows in their order, the grades the order of the text ("무기
## 등급에 따라 증가"); the table between them is not in the tables. All of it is
## data/skills/warrior_runaway523.json.
## Not read: 96012's ShieldDamageScale (500 %) and its resistances to single PC
## spells (InvokeOptionType 19), and the attack picture SpecialAttackEffectID 8.
const PATH: String = "res://data/skills/warrior_runaway523.json"
const NAME: String = "폭주 (발동)"
const OWNER_SPELL: int = 29092
const OPTION: int = 15348
const START: int = 87058
## 아수라 87228 -> 123542 -> 87888: at once, with no chance and no reuse.
const ASURA: int = 87228
const ASURA_START: int = 87888
const BUFFS: Array[int] = [75858, 96012]
const CHAIN_SWORD: int = 11
static var _rules: Dictionary = {}
var _service: WeakRef
var _swaps: Dictionary = {}
var _reach: Dictionary = {}
var _read_buff: int = 0 # the BuffClass both are of

func _init(service: Object) -> void: _service = weakref(service)

static func rules() -> Dictionary:
	if _rules.is_empty(): _rules = JSON.parse_string(FileAccess.get_file_as_string(PATH)).grades
	return _rules

## The row of the worn chain sword's grade, {} with another weapon.
func _grade() -> Dictionary:
	var service: Object = _service.get_ref()
	if service.catalog.source_weapon_type_id() != CHAIN_SWORD: return {}
	return rules().get(str(service.world._equipped_weapon_record().get("grade", "")), {})

func _owner() -> String: return _service.get_ref().catalog.source523.record_for_spell(OWNER_SPELL)

## The attack option while 포우 슬레이어 is learned. Read when the lists of
## source_invokes523 are made again (learning, level, weapon), never by a hit.
func options() -> Array:
	var service: Object = _service.get_ref()
	if str(service.world.job_class) != "투사" or service.catalog.source523 == null: return []
	var row: Dictionary = _grade()
	var id: String = _owner()
	if row.is_empty() or id.is_empty() or not service.progression._owns(id) or service.catalog.level_locked(service.catalog.record_for(id)): return []
	var option: Dictionary = service.catalog.source523._approx_invoke(OPTION, float(row.chance) * 1000000.0, 0)
	return [] if option.has("reason") else [option.merged({"skill_id":id})]

## What the lists depend on beside their own inputs.
func key() -> String: return str(_service.get_ref().world._equipped_weapon_record().get("grade", ""))

func active() -> bool: return _service.get_ref().world.active_skill_buffs.has(NAME)

func start(spell: int) -> void:
	var service: Object = _service.get_ref()
	var source523: Object = service.catalog.source523
	spell = source523.transformed_effect(spell, service.progression._owns, service.catalog.possible_owned_records())
	var buff_id: int = source523._spell_value(spell, "BuffClassID")
	if buff_id not in BUFFS: return
	_read(buff_id)
	service.apply_buff({"id":_owner(), "name":NAME, "duration":float(source523._spell_value(spell, "SpellBuffDuration")), "stats":stats(),
		"buff_flags":source523._self_buff_rows(buff_id).flags, "mode":"approx_proc"})
	for peer: Dictionary in service.cast_group_peers(source523._spell_value(87218, "SpellCastGroupClear")): service.world.skill_cooldowns.erase(str(peer.name))
	service.event_counts["runaway523"] = int(service.event_counts.get("runaway523", 0)) + 1

func _read(buff_id: int) -> void:
	_read_buff = buff_id
	_swaps.clear()
	_reach.clear()
	for entry: Dictionary in _service.get_ref().catalog.source523.buff_data(buff_id).get("bonuses", []):
		match str(entry.type.get("Name", "")):
			"SpellTransformID": _swaps[int(entry.bonus.BonusApplicationTargetID)] = int(entry.bonus.Value)
			"SpellRangeBonus": _reach[int(entry.bonus.BonusApplicationTargetID)] = int(entry.bonus.Value)

func stats() -> Dictionary:
	var row: Dictionary = _grade()
	return {} if row.is_empty() else {"weaponRangeAdd%d" % CHAIN_SWORD:int(row.range_cells), "reductionIgnorePct":float(row.reduction_ignore_percent)}

## Another weapon was put on: its own values, or none (WeaponType 11).
func refresh() -> void:
	if active(): _service.get_ref().world.active_skill_buffs[NAME]["skill_stats"] = stats()

func _runs() -> bool:
	if not active() or _service.get_ref().catalog.source_weapon_type_id() != CHAIN_SWORD: return false
	# A loaded one brings its BuffClass only.
	var buff_id: int = int(_service.get_ref().world.active_skill_buffs[NAME].get("source_buff_class_id", 0))
	if buff_id != _read_buff: _read(buff_id)
	return true

## The repeated effect 포우 슬레이어 runs now.
func effect(spell: int) -> int: return int(_swaps.get(spell, spell)) if _runs() else spell

## Cells a cast reaches farther now.
func farther(skill: Dictionary) -> float:
	if not _runs(): return 0.0
	return 32.0 * float(_reach.get(_service.get_ref()._cast_spell(skill), 0))
