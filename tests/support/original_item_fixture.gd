extends RefCounted
## Test-only item records for runs without the installed original 523 pack.
##
## catalog_v19 (Inven) and game_db_v17 were deleted 2026-12-09 (original 523
## only). Without the owned pack a no-pack run has no item records at all, so
## tests that exercise logic (quick slots, pickup, equipping, enhancement
## kinds) register these few minimal records instead, all marked
## `source_test_fixture: true`. Records with a pinned original ItemClass ID keep
## that ID and Korean name (`source_item_class_id`, `source_original_item.ID`);
## the rest are named "[테스트]" and claim no original identity. Numeric values
## are test values, not original data. Worn fixture gear adds no stats: the
## world reads worn stat fields only from original 523 records.
##
## Never shipped: tools/check_no_legacy_resources.py refuses any runtime file
## that names this script or `source_test_fixture`.

const MARK := "source_test_fixture"

## kind -> record. `item_class_id` is set only where the repository already
## pins that original ItemClass ID and name (current523_starter_kit.gd,
## data/shop/source523_npc_consumables.json). The other kinds carry no
## original identity: their names say "[테스트]" and they claim no ID.
const RECORDS: Dictionary = {
	"potion": {"name":"체력 회복제 (각인)", "item_class_id":233, "slot":"consumable", "type":"회복물약", "grade":"일반", "kind":"heal", "heal":28},
	# A second definition under the potion's name (a different bless state),
	# the way several original ItemClass rows share one Korean name.
	"potion_variant": {"name":"체력 회복제 (각인)", "variant_of":"potion", "slot":"consumable", "type":"회복물약", "grade":"일반", "kind":"heal", "heal":28, "source_bless_raw":2},
	# A "[테스트]" pair sharing one name (no original name can collide with it,
	# unlike potion_variant, whose name the original pack also registers).
	"shared_name": {"name":"[테스트] 같은 이름 물약", "slot":"consumable", "type":"회복물약", "grade":"일반", "kind":"heal", "heal":28},
	"shared_name_variant": {"name":"[테스트] 같은 이름 물약", "variant_of":"shared_name", "slot":"consumable", "type":"회복물약", "grade":"일반", "kind":"heal", "heal":28, "source_bless_raw":2},
	"mana_potion": {"name":"마나 회복 물약 (각인)", "item_class_id":385, "slot":"consumable", "type":"회복물약", "grade":"일반"},
	"sword": {"name":"장검", "item_class_id":702, "slot":"weapon", "type":"한손검", "grade":"일반", "damage_small":8, "damage_large":12},
	"bow": {"name":"[테스트] 활", "slot":"weapon", "type":"활", "grade":"일반", "damage_small":6, "damage_large":6},
	"helmet": {"name":"[테스트] 투구", "slot":"helmet", "type":"투구", "grade":"일반", "ac":1},
	"armor": {"name":"[테스트] 갑옷", "slot":"armor", "type":"갑옷", "grade":"일반", "ac":2},
	"ring": {"name":"[테스트] 반지", "slot":"ring", "type":"반지", "grade":"고급", "melee_damage":2},
	"necklace": {"name":"[테스트] 목걸이", "slot":"necklace", "type":"목걸이", "grade":"고급"},
	"belt": {"name":"[테스트] 벨트", "slot":"belt", "type":"벨트", "grade":"고급"},
	"earring": {"name":"[테스트] 귀걸이", "slot":"earring", "type":"귀걸이", "grade":"고급"},
	"box": {"name":"[테스트] 물약 상자 (각인)", "slot":"consumable", "type":"상자", "grade":"일반"},
	"seal": {"name":"[테스트] 인장", "slot":"seal", "type":"인장", "grade":"영웅"},
	# An enchant scroll shaped like the original weapon scroll: its name holds
	# "무기 마법 주문서", which world._scroll_kind() reads as a weapon scroll.
	"weapon_scroll": {"name":"[테스트] 무기 마법 주문서", "slot":"consumable", "type":"주문서", "grade":"일반"},
}

## The record for `kind`, as the world catalog stores it.
static func record(kind: String) -> Dictionary:
	var spec: Dictionary = RECORDS.get(kind, {})
	if spec.is_empty(): return {}
	var variant_of: String = str(spec.get("variant_of", ""))
	var id: int = int(spec.get("item_class_id", RECORDS.get(variant_of, {}).get("item_class_id", 0)))
	var out: Dictionary = spec.duplicate(true)
	out.erase("item_class_id")
	out.erase("variant_of")
	out["source"] = "test_fixture"
	out["sourceId"] = "fixture:item:%s" % kind
	if id > 0:
		out["source_item_class_id"] = id
		out["source_original_item"] = {"ID": id, "TestItem": false}
	out[MARK] = true
	return out

## Registers `kinds` (all when empty) into `world.catalog_db` and re-indexes
## the catalog. Returns the registered records by kind. A kind already
## registered (same fixture sourceId) is returned as it is.
static func install(world: Node, kinds: Array = []) -> Dictionary:
	var items: Array = world.catalog_db.get("아이템", []) as Array
	world.catalog_db["아이템"] = items
	var result: Dictionary = {}
	for kind: String in (kinds if not kinds.is_empty() else RECORDS.keys()):
		var value: Dictionary = record(kind)
		if value.is_empty(): continue
		var existing: Dictionary = world._catalog_item_from_source_id(str(value.sourceId))
		if not existing.is_empty():
			result[kind] = existing
			continue
		items.append(value)
		result[kind] = value
	world._index_catalog_item_sources()
	world._index_item_weights()
	return result

## Registers `count` numbered copies of `kind` ("<name> #<n>", own fixture
## sourceIds) for tests that need many distinct names, e.g. a full bag for a
## frame-budget walk. They claim no original identity. Returns their names.
static func install_bulk(world: Node, kind: String, count: int) -> Array:
	var base: Dictionary = record(kind)
	if base.is_empty(): return []
	var items: Array = world.catalog_db.get("아이템", []) as Array
	world.catalog_db["아이템"] = items
	var names: Array = []
	for index: int in count:
		var value: Dictionary = base.duplicate(true)
		value.erase("source_item_class_id")
		value.erase("source_original_item")
		value["name"] = "[테스트] %s #%04d" % [str(base.name).trim_prefix("[테스트] "), index]
		value["sourceId"] = "fixture:item:%s:%d" % [kind, index]
		names.append(value.name)
		if world._catalog_item_from_source_id(str(value.sourceId)).is_empty(): items.append(value)
		# Floor drops by name resolve through the loot catalog (ground_loot
		# item_record), which no longer holds any record without the pack.
		var by_name: Dictionary = world.loot_catalog.get("by_name", {})
		world.loot_catalog["by_name"] = by_name
		if not by_name.has(value.name): by_name[value.name] = value
	world._index_catalog_item_sources()
	world._index_item_weights()
	return names

## True for a record this helper registered.
static func is_fixture(value: Variant) -> bool:
	return value is Dictionary and (value as Dictionary).get(MARK, false) == true
