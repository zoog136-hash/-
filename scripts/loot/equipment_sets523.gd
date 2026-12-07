extends RefCounted
## 장비 1/2/3SET (original CharacterInfo_EquipInfo Menu_Button). A SET is the
## physical equipment worn in each slot (slot -> item instance id). The live
## equipment is always the active SET; switching stores it into the active
## SET and wears the chosen one. A SET never used before starts as a copy of
## the current equipment, so a first tap never strips the character.
## Saved per character under SAVE_KEY; an unreadable value is preserved as is
## and the feature stays off for that save.
const SAVE_KEY := "equipment_sets523"
const SCHEMA: int = 1
const COUNT: int = 3

static func default_state() -> Dictionary:
	return {"schema":SCHEMA,"active":0,"sets":[{},{},{}]}

static func copy(value: Variant) -> Variant:
	return value.duplicate(true) if value is Dictionary or value is Array else value

static func _whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value)==floorf(float(value))

## "" when `value` is a readable SET state.
static func validate(value: Variant) -> String:
	if not value is Dictionary: return "형식"
	var state: Dictionary = value
	if not _whole(state.get("schema")) or int(state.schema)!=SCHEMA: return "버전"
	if not _whole(state.get("active")) or int(state.active)<0 or int(state.active)>=COUNT: return "활성 SET"
	if not state.get("sets") is Array or (state.sets as Array).size()!=COUNT: return "SET 수"
	for entry: Variant in state.sets:
		if not entry is Dictionary: return "SET 형식"
		if (entry as Dictionary).is_empty(): continue
		if (entry as Dictionary).size()!=1 or not entry.get("slots") is Dictionary: return "SET 형식"
		for slot: Variant in entry.slots:
			if not slot is String or not entry.slots[slot] is String or str(entry.slots[slot]).is_empty(): return "장비 슬롯"
	return ""

## Normalised copy of a valid saved state (JSON numbers become ints).
static func load_state(value: Variant) -> Dictionary:
	var state: Dictionary = (value as Dictionary).duplicate(true)
	state["schema"] = SCHEMA
	state["active"] = int(state.active)
	return state

## slot -> instance id of the physical equipment worn now.
static func capture(equipped_items: Dictionary) -> Dictionary:
	var slots: Dictionary = {}
	for slot: Variant in equipped_items:
		var worn: Variant = equipped_items[slot]
		if worn is Dictionary and not str((worn as Dictionary).get("instance_id","")).is_empty():
			slots[str(slot)] = str(worn.instance_id)
	return slots

## What to take off and put on to go from `current` to `target` slots.
static func plan(current: Dictionary, target: Dictionary) -> Dictionary:
	var remove: Array = []
	var wear: Array = []
	for slot: String in current:
		if str(target.get(slot,""))!=str(current[slot]): remove.append([slot,str(current[slot])])
	for slot: String in target:
		if str(current.get(slot,""))!=str(target[slot]): wear.append([slot,str(target[slot])])
	return {"remove":remove,"wear":wear}
