extends "res://tests/eva_auto_potion523_main_test.gd"

# With the original 523 definitions: accessories that only accept their own
# dedicated scroll (전용 주문서) must be enchantable with it, and the rank
# effects from the original ItemEnchantBonus rows must reach the stat sheet.
# Pairs (accessory ItemClass, scroll ItemClass) come from the original
# ItemEnchantEquipGroupMapping x ItemEnchantScrollGroupMapping joins:
#   스냅퍼의 지혜/용사/방어 반지 -> 2431 스냅퍼의 반지 강화 주문서
#   사냥꾼의 휘장 -> 183711 휘장 강화 주문서
#   수룡의 수정 -> 213471 수정 강화 주문서
#   빛나는 방어의 팔찌 -> 159291 빛나는 팔찌 강화 주문서
#   룸티스의 검은빛 귀걸이 / 수호의 인장 / 민첩의 룬 / 민첩의 카탈리스트 -> 320802 빛나는 장비 강화 주문서
const PAIRS: Array = [[2391, 2431], [2421, 2431], [2401, 2431], [183691, 183711], [213631, 213471],
	[158771, 159291], [632, 320802], [30671, 320802], [883, 320802], [289072, 320802]]
const STAT_KEYS: Array[String] = ["hp", "mp", "defense", "mr", "reduction", "sp", "melee_damage", "ranged_damage",
	"melee_accuracy", "ranged_accuracy", "magic_accuracy", "stun_resistance", "mp_recovery"]

var report: Array = []

func run() -> void:
	var installed: bool = SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA
	if installed and check(not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "fresh isolated save required"):
		root.size = Vector2i(1280, 720)
		if await start_main():
			await exercise()
	else:
		print("ACCESSORY_DEDICATED_SCROLL_SKIPPED original 523 definitions not installed")
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("ACCESSORY_DEDICATED_SCROLL_REPORT ", JSON.stringify(report))
	print("ACCESSORY_DEDICATED_SCROLL_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures}, installed, "accessory dedicated scrolls on actual Main with original definitions")))
	quit(0 if failures.is_empty() else 1)

func sheet() -> Dictionary:
	world._invalidate_equipment_static()
	world._refresh_equipment_effects()
	var snap: Dictionary = world._character_stats_snapshot()
	return {"hp":world._effective_max_hp(), "mp":world._effective_max_mp(), "defense":-int(snap.ac),
		"mr":int(snap.mr), "reduction":int(snap.damage_reduction), "sp":world._spell_power_stat(),
		"melee_damage":int(snap.melee_damage), "ranged_damage":int(snap.ranged_damage),
		"melee_accuracy":int(snap.melee_accuracy), "ranged_accuracy":int(snap.ranged_accuracy),
		"magic_accuracy":int(snap.magic_accuracy), "stun_resistance":int(snap.stun_resistance),
		"mp_recovery":int(world.equipment_effects.mp_tick_amount)}

func worn_slot(uid: String) -> String:
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var value: Variant = world.equipped_items.get(slot, {})
		if value is Dictionary and str((value as Dictionary).get("instance_id", "")) == uid: return slot
	return ""

func scroll_key(scroll_id: int) -> String:
	for key: String in world.inventory:
		var record: Dictionary = world._find_catalog_item_record(key)
		if int(record.get("source_item_class_id", 0)) == scroll_id: return key
	var ref: String = ref_for(scroll_id)
	return ref.get_slice("@@@", 0) if not ref.is_empty() else ""

func exercise() -> void:
	world.level = 90
	world.gold = 1000000000
	world.enhancement_series_quiet = true
	for pair: Array in PAIRS:
		var item_id: int = pair[0]
		var scroll_id: int = pair[1]
		if not check(INV.commit(world, [{"item_class_id":item_id,"amount":1,"bless_raw":1,"enchant":0},
				{"item_class_id":scroll_id,"amount":60,"bless_raw":1,"enchant":0}], {"kind":"qa_accessory_dedicated_scroll"}),
				"grant original accessory #%d and scroll #%d: %s" % [item_id, scroll_id, hud.message_label.text]): continue
		var ref: String = ref_for(item_id)
		var uid: String = ref.get_slice("@@@", 1)
		var scroll: String = scroll_key(scroll_id)
		if not check(not uid.is_empty() and not scroll.is_empty(), "owned accessory and scroll refs #%d/#%d" % [item_id, scroll_id]): continue
		world._on_inventory_item_activated(ref)
		var slot: String = worn_slot(uid)
		if not check(not slot.is_empty(), "equipped original accessory #%d" % item_id): continue
		var base: Dictionary = sheet()
		var level_value: int = 0
		var destroyed: bool = false
		var last_message: String = ""
		for attempt: int in range(30):
			world.rng.seed = 7000 + attempt
			world._attempt_enhancement(scroll, ref)
			last_message = str(hud.message_label.text)
			if not world.item_instances.has(uid): destroyed = true; break
			level_value = int(world.item_instances[uid].get("level", 0))
			if level_value >= 2: break
		var row: Dictionary = {"item":item_id, "name":str(world.item_instances.get(uid, {}).get("name", "")), "scroll":scroll_id, "level":level_value, "destroyed":destroyed, "message":last_message}
		if destroyed:
			report.append(row)
			check(true, "item destroyed by original vaporize odds #%d" % item_id)
			continue
		if not check(level_value > 0, "dedicated scroll #%d raised accessory #%d (last: %s)" % [scroll_id, item_id, last_message]):
			report.append(row); continue
		if worn_slot(uid).is_empty(): world._on_inventory_item_activated(ref)
		var now: Dictionary = sheet()
		var prepared: Dictionary = world._physical_enhancement_record(world.equipped_items[worn_slot(uid)])
		var expected: Dictionary = world.ENCHANT.stat_values("accessory", level_value, prepared)
		row["expected"] = expected
		row["expected0"] = world.ENCHANT.stat_values("accessory", 0, prepared)
		row["basis"] = prepared.get("patch523_effect_basis", {}).get("selection", "")
		var changed: Dictionary = {}
		for key: String in STAT_KEYS:
			if int(now[key]) != int(base[key]): changed[key] = int(now[key]) - int(base[key])
		row["sheet_delta"] = changed
		report.append(row)
		check(not expected.is_empty() or not changed.is_empty(), "+%d #%d has an enchant effect" % [level_value, item_id])
		var at_zero: Dictionary = row.expected0
		for key: String in expected:
			var gained: float = float(expected[key]) - float(at_zero.get(key, 0.0))
			if not now.has(key) or is_zero_approx(gained): continue
			var delta: int = int(now[key]) - int(base[key])
			if key in ["hp", "mp", "defense", "mr", "reduction", "stun_resistance", "mp_recovery"]:
				check(delta == int(gained), "+%d #%d %s: stat sheet +%d equals original rank gain +%d" % [level_value, item_id, key, delta, int(gained)])
			else:
				# Damage/accuracy also include the item's other original options.
				check(delta >= int(gained), "+%d #%d %s reaches the stat sheet (gain %d, delta %d)" % [level_value, item_id, key, int(gained), delta])
		world._unequip_item_reference(ref)
