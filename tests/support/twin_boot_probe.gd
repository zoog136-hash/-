extends TwilightWorld
## No-pack test only. Drive Main._ready with the same large input at the twin
## scan in both runs. The fixture never becomes grantable inventory or part
## of a bake. Keep real catalog rows in the lookup as well.
const MIG = preload("res://scripts/loot/legacy_item_migration523.gd")
var control := false
var fixture: Array = []
var lookup_us := 0
var lookup_calls := 0

func _note_legacy_twin_rows(rows: Array) -> void:
	var combined := rows + fixture
	var start := Time.get_ticks_usec()
	if control:
		legacy_twin_ids.merge(previous(combined), true)
	else:
		super(combined)
	lookup_us += Time.get_ticks_usec() - start
	lookup_calls += 1

## e235d97d, prior scan. The filtering and ID rules are shared.
static func previous(rows: Array) -> Dictionary:
	var natives: Dictionary = {}
	for row: Variant in rows:
		if row is Dictionary and row.get("source_m_native_item") == true and str(row.get("sourceId", "")).begins_with("m523:item:"):
			natives[str(row.sourceId)] = row
	var twins: Dictionary = {}
	if natives.is_empty(): return twins
	for row: Variant in rows:
		if not row is Dictionary or row.get("source") != "inven" or row.get("source_m_native_item", false) or MIG.D.equipment(row): continue
		var name_value: String = str(row.get("name", ""))
		var source_id: String = str(row.get("sourceId", ""))
		if name_value.is_empty() or MIG._id_suffix(name_value) > 0 or name_value in MIG.SYSTEM_KEYS or name_value == MIG.POWDER_SHOP_KEY: continue
		if str(row.get("slot", "")) == "currency" or not source_id.is_valid_int() or str(int(source_id)) != source_id or int(source_id) <= 0: continue
		var id: int = int(source_id)
		if id in MIG.PATCH523_ITEMS.SHARED_SHOP_MATERIAL_IDS: continue
		var native: Variant = natives.get("m523:item:%d" % id)
		if not native is Dictionary or native.get("source_test_item", false) == true or MIG.D.equipment(native): continue
		var native_name: String = str(native.get("name", ""))
		if MIG._id_suffix(native_name) != id or MIG.normalize(native_name.substr(0, native_name.rfind(" · 원본#"))) != MIG.normalize(name_value): continue
		twins[name_value] = id
	return twins
