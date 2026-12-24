extends RefCounted
## The original 523 slot of the paid bangles (EquipSlot 162 Bangle_BM: 빛나는
## 용사/방어/성장의 팔찌), beside the two normal ones (152 Bangle_normal):
## "유료 팔찌는 오른쪽 팔찌 슬롯에만 1개 착용 가능". EquipSlotConfig opens it by
## server set only; on a server without it the paid bangles stay in the normal
## slots as before. Asked when an item is worn or a page is built, never per hit.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const SERVER = preload("res://scripts/loot/current523_server_profile.gd")
const SLOT_ID: int = 162

static func paid(record: Variant) -> bool:
	if not record is Dictionary or not (record as Dictionary).get("source_m_native_item", false): return false
	var ids: Variant = FIELDS.field_view(record, "source_equip_slot_ids", [])
	return ids is Array and ids.size() == 1 and int(ids[0]) == SLOT_ID

static func open(world: Variant) -> bool:
	for row: Dictionary in SOURCE.related("EquipSlotConfig", "EquipSlotID", SLOT_ID):
		if int(row.get("MaxEquipCount", 0)) > 0 and SERVER.allows(world, row.get("ServerLimitSetID")).ok: return true
	return false
