extends RefCounted
## The two original infinite-use, slot-11 summon scrolls. A name or a
## primary-slot scroll with the same duration cannot enable these rules.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const DOLL := 346891
const RELIC := 365758
const SLOT := 11
const IDENTITIES := {DOLL: "native_subslot_identity", RELIC: "native_relic_subslot_identity"}
const TIMERS := {DOLL: "native_doll_summon_time", RELIC: "native_relic_summon_time"}
## In a doll timer started under the 같은 등급 rule (native_doll_subslot.held).
const GRADE_RULE := "grade_rule"
const DECKS := {DOLL: 2, RELIC: 98}
const UNITS := {
	"BuffDuration": "Seconds", "BuffDeckID": "BuffDeckID", "AutoBuffOverlapDuration": "MilliSeconds",
	"PresetConsumeItem": "TrueFalse", "InfiniteAmount": "Value", "BuffCardSummonSlotIndex": "BuffCardSummonSlotType",
}

static var _generation := -1
static var _specs: Dictionary = {}


static func spec(item_id: int) -> Dictionary:
	if not DECKS.has(item_id): return {}
	if _generation != SOURCE.cache_generation():
		_generation = SOURCE.cache_generation()
		_specs.clear()
	if not _specs.has(item_id): _specs[item_id] = _read_spec(item_id)
	return _specs[item_id]


static func _read_spec(item_id: int) -> Dictionary:
	var item: Dictionary = SOURCE.row("ItemClass", item_id)
	if item.get("TestItem") != false or item.get("CategoryID") != 4 or item.get("MaxStackAmount") != 1 \
			or item.get("TargettingTypeID") != 1 or item.get("ServiceRegionCode") != "" \
			or not SOURCE.declared_exclusion("ItemClass", item).is_empty(): return {}
	var effects: Array[Dictionary] = SOURCE.related("ItemBonus", "ItemClassID", item_id)
	if effects.size() != UNITS.size(): return {}
	var expected: Dictionary = {"BuffDuration": 1800, "BuffDeckID": DECKS[item_id], "AutoBuffOverlapDuration": 5000,
		"PresetConsumeItem": 1, "InfiniteAmount": 1, "BuffCardSummonSlotIndex": SLOT}
	var seen: Dictionary = {}
	for link: Dictionary in effects:
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		var type: Dictionary = SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0)))
		var kind: String = str(type.get("Name", ""))
		var unit: String = str(SOURCE.row("Unit", int(type.get("UnitID", 0))).get("Name", ""))
		if not UNITS.has(kind) or seen.has(kind) or unit != UNITS[kind] or link.get("IsPossession") != false \
				or bonus.get("BonusApplicationTypeID") != 0 or bonus.get("BonusApplicationTargetID") != 0 \
				or bonus.get("Value") != expected[kind]: return {}
		seen[kind] = true
	return {"seconds": int(expected.BuffDuration), "overlap_ms": int(expected.AutoBuffOverlapDuration)}


static func timer(item_id: int, identity: String, rule: Dictionary = {}) -> Dictionary:
	var value: Dictionary = {"schema": 1, "item_class_id": item_id, "identity": identity, "slot_index": SLOT, "expires_utc": 0}
	if not rule.is_empty():
		value.expires_utc = int(Time.get_unix_time_from_system()) + int(rule.seconds)
		value["source_duration_seconds"] = int(rule.seconds)
		value["source_auto_overlap_ms"] = int(rule.overlap_ms)
		value["source_infinite_amount"] = true
		if item_id == DOLL: value[GRADE_RULE] = true
	return value


static func valid_timer(value: Variant, item_id: int, identity: Variant) -> bool:
	if not value is Dictionary or value.get("schema") != 1 or value.get("item_class_id") != item_id \
			or value.get("slot_index") != SLOT or not value.get("identity") is String or value.identity != identity: return false
	var expires: Variant = value.get("expires_utc")
	return (expires is int or expires is float) and is_finite(float(expires)) \
		and float(expires) >= 0 and float(expires) <= 9007199254740991 and float(expires) == floorf(float(expires))
