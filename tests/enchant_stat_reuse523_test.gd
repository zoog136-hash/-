extends SceneTree
## Run with TWILIGHT_PATCH523_CONTENT set to the verified 523 definitions for
## the rank/variant comparison. No save or player is needed.
const DTO = preload("res://scripts/loot/current523_native_item_projection.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const ENCHANT = preload("res://scripts/original_enhancement.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ENCHANT_REUSE_FAIL ", label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	check(DTO.enchant_stats({}, 5, 1).is_empty(), "missing item")
	check(DTO.enchant_stats({"source_item_class_id":30671}, -1, 1).is_empty(), "negative level")
	check(DTO.enchant_stats({"source_item_class_id":30671}, 5, 0).is_empty(), "invalid blessing")
	if SOURCE.not_installed():
		print("ENCHANT_REUSE partial, original rank tests require definitions, checks=", checks)
		quit(failures)
		return
	for id: String in ["30671","130551"]:
		var item: Dictionary = DROPS.definition_id(id).get("native_record", {}).duplicate(true)
		if item.is_empty():
			check(false, "verified item unavailable")
			continue
		var expected: Dictionary = {}
		for bless: int in [1,2,3]:
			for level in range(22):
				DTO._enchant_stats.clear()
				expected[[level,bless]] = DTO.enchant_stats(item, level, bless)
		DTO._enchant_stats.clear()
		for pass_index in range(2):
			for key: Array in expected:
				var got := DTO.enchant_stats(item, key[0], key[1])
				check(got == expected[key], "rank and blessing")
				got["foreign"] = true
		check(DTO._enchant_stats.size() == expected.size(), "one entry per rank and blessing")
		var active: Dictionary = expected[[5,1]]
		check(not active.is_empty(), "positive control")
		var worn: Dictionary = item.duplicate()
		worn["enhancement_extra_options"] = {"5":{"test":123}}
		check(ENCHANT.stat_values("accessory",5,worn).get("test") == 123, "per-item extras")
		check(DTO.enchant_stats(item,5,1) == active, "caller cannot edit cached stats")
		var broken: Dictionary = item.duplicate()
		broken["source_original_item"] = {}
		check(DTO.enchant_stats(broken,5,1).is_empty(), "changed ItemClass")
		broken = item.duplicate()
		broken["source_definition_archive"] = {}
		check(DTO.enchant_stats(broken,5,1).is_empty(), "changed archive")
		var groups: Array = item.source_enchant_group_ids
		var original: Array = groups.duplicate()
		groups.clear()
		check(DTO.enchant_stats(item,5,1).is_empty(), "groups removed")
		groups.assign(original)
		groups.append_array(original)
		var twice := DTO.enchant_stats(item,5,1)
		for stat: String in active:
			check(twice[stat] == active[stat] * 2, "duplicate group ordering")
		groups.assign(original)
		check(DTO.enchant_stats(item,5,1) == active, "original group restored")
		var size := DTO._enchant_stats.size()
		groups.append(999999999)
		check(DTO.enchant_stats(item,5,1) == active and DTO._enchant_stats.size() == size, "retry unresolved group")
		groups.assign(original)
		for level in range(DTO.ENCHANT_CACHE_LIMIT + 1): DTO.enchant_stats(item,level,1)
		check(DTO._enchant_stats.size() <= DTO.ENCHANT_CACHE_LIMIT, "bounded")
		SOURCE.reset()
		check(DTO.enchant_stats(item,5,1) == active and DTO._enchant_stats.size() == 1, "archive reopened")
	print("ENCHANT_REUSE checks=",checks," failures=",failures)
	quit(1 if failures > 0 else 0)
