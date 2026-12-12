extends SceneTree
## The read-only comparison must give the existing projection's verdict,
## including rejected legacy markers. Granting still owns a detached record.
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const MARKET = preload("res://scripts/exchange/trade523_market.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
var checks := 0
var failed := 0

class Substitute extends RefCounted:
	var calls := 0
	func record(_id: String) -> Dictionary:
		calls += 1
		return {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FIELD_READ_FAIL ",label)

func compare(item: Dictionary, source: Dictionary) -> void:
	var expected: Dictionary = DROPS.expected_variant(source,item)
	var matched: bool = DROPS.matches(item,expected)
	check(DROPS.matches_variant(item,source)==matched,"same identity decision")
	for key: String in ["name","source","sourceId","sourceUrl","slot","type","grade"]:
		var changed := item.duplicate()
		changed[key] = "changed"
		check(DROPS.matches_variant(changed,source)==DROPS.matches(changed,expected),"changed "+key)

func _initialize() -> void:
	for slot: String in ["weapon","ring","material","consumable","currency","domination_stone"]:
		var source := {"source_m_native_item":true,"source_item_class_id":323353,"name":"fixture","source":"fixture","sourceId":"m523:item:323353","slot":slot,"type":"type","grade":"grade","source_bless_raw":1,"nested":[{"key":1}]}
		for bless in [1,2,3,7]:
			var item := DROPS.variant_item(source,bless)
			item.nested[0].key = 2
			check(source.nested[0].key==1,"mutable grants are still detached")
			compare(item,source)
			var legacy := item.duplicate()
			legacy.source_legacy_stack_variant = true
			compare(legacy,source)
			var stone := DROPS.legacy_stone_variant(source,bless)
			if not stone.is_empty(): compare(stone,source)
			if slot=="material" and bless!=1:
				item.name=source.name
				item.sourceId=source.sourceId
				check(not DROPS.matches_variant(item,source),"blessed stack cannot claim plain identity")
	var provider := Substitute.new()
	FIELDS.bind(provider)
	check(MARKET._index_record(1,FIELDS.slim({"source_item_class_id":1}),{}).is_empty() and provider.calls==0,"substitute cannot supply index shortcut")
	FIELDS.bind(null)
	check(MARKET._index_record(1,{},{}).is_empty(),"missing file takes the original path")
	print("FIELD_READ_EQUIVALENCE ",checks," failures ",failed)
	quit(1 if failed else 0)
