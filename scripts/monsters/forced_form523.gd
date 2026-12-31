extends RefCounted
## 강제 변신: a monster's buff spell on the player (SpellClass 5132, 6461, 32472,
## 37411, 44493 -> BuffClass 95473 for 5 s) whose PolymorphSetID (3552 스파토이)
## replaces the look. PolymorphEntity.CanCast 0: no spell and no skill while it
## lasts (user decision 2026-12-31). The worn 변신, its numbers and its scroll go
## on underneath and the look comes back when it ends; nothing is saved.
## Not applied, as the rows do not say what they do: HPHealPenalty 130 % and
## WeakHolyMaxDamage 15.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const BANK = preload("res://scripts/resources/current523_source_bank.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const WEAPONS = preload("res://scripts/cards/polymorph_weapon_limit523.gd")
const SET := "PolymorphSetID"

static func _entity(set_id: int) -> Dictionary:
	var links: Array[Dictionary] = SOURCE.related("PolymorphEntityForSet", SET, set_id)
	return SOURCE.row("PolymorphEntity", int(links[0].get("PolymorphEntityID", 0))) if links.size() == 1 else {}

## The buff values of a monster's transforming spell: the set, and what a form
## that cannot cast forbids. {} when the buff transforms nobody.
static func values(rows: RefCounted, buff_id: int) -> Dictionary:
	var sets: Array = rows.values("BuffBonus", buff_id, SET, SET)
	if sets.size() != 1: return {}
	var entity: Dictionary = _entity(int(sets[0]))
	if entity.is_empty(): return {}
	var out: Dictionary = {SET:int(sets[0])}
	if int(entity.get("CanCast", 1)) == 0: out.merge({"CannotCastSpell":1, "CannotCastSkill":1})
	return out

## The PolymorphSet of the running debuffs, or 0.
static func running(buffs: Dictionary) -> int:
	for buff: Dictionary in buffs.values():
		if buff.values.has(SET): return int(buff.values[SET])
	return 0

static func record(set_id: int) -> Dictionary:
	return {"source":"lineagem_patch523", "sourceId":BANK.FORM_IDENTITY + str(set_id), "name":str(SOURCE.row("PolymorphSet", set_id).get("Name", ""))}

## `context` with the bare hand for a weapon the form cannot hold.
static func visual_context(set_id: int, context: Dictionary) -> Dictionary:
	var allowed: Array = WEAPONS.allowed_types(int(_entity(set_id).get("ID", 0)))
	if not allowed.is_empty() and int(context.get("source_weapon_type", 0)) not in allowed: context.merge({"source_weapon_type":0, "local_weapon_type":""}, true)
	return context

## False on a phone whose picture pack has no prepared body of this form: the
## player keeps the look they have instead of none.
static func drawable(set_id: int, context: Dictionary) -> bool:
	var selected: Dictionary = BANK.select_card("transform:" + BANK.FORM_IDENTITY + str(set_id), context)
	if not selected.get("ok", false) or not selected.get("enabled", false): return false
	if not STORE.phone_required: return true
	# A bow or gun is drawn, and prepared, with its shot action (original_source_preview.configure).
	var shot: Dictionary = BANK.ranged_selection(selected)
	return STORE.has_entry(STORE.selection_inputs(selected)) or (not shot.is_empty() and STORE.has_entry(STORE.selection_inputs(shot)))
