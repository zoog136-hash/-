extends SceneTree
## Normal-monster drop grade distribution per kill (2026-12-07 build 523.1264,
## "재료들이 희귀 영웅 이상 등급들이 드랍이 너무잘돼").
##
## Original NpcItemDropView rows hold membership only (ID, NpcClassID,
## ItemClassID, Bless, RequiredQuestID): no chance field exists, so chances
## are host policy (loot_drop.gd). The 28% material roll picked uniformly
## among a monster's non-gear items and ignored grade, so a 희귀/영웅
## material listed beside two or three common ones dropped on ~5% of kills
## (installed pack, 10,000 kills: 고룡의 성지 59061 용의 심장 영웅 5.36%,
## 봉인된 희귀 무기 제작 비법서 5.52%; 92402/92512 희귀 제작 비법서 5.64%).
## Graded materials 희귀+ (and 특수, under 희귀's interval) now share the
## single gear rarity roll (normal 희귀 0.1%, 영웅 0.05% per kill, split
## with that grade's gear); common materials keep the 28% roll.
##
## Synthetic part (always): item_kind routing and a seeded 200,000-kill roll
## through loot_drop.roll_patch523 / base508 pick over a mixed membership.
## Installed-pack part (with -- --source523-pack=<root>): Main boots on the
## original pack, admitted normal field monsters' real candidate groups are
## read and 4,000 kills each are rolled through loot_drop.roll_detailed (the
## world kill path's call): no 희귀+ group may sit in the material roll and
## the per-kill 희귀+ rate stays within the gear rarity intervals.
const PACK = preload("res://scripts/boot/source523_pack.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const LOOT = preload("res://scripts/loot_drop.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const BASE508_DROPS = preload("res://scripts/loot/base508_monster_drops.gd")
const BASE508 = preload("res://scripts/lineagem_base508.gd")
const HIGH: Array[String] = ["희귀", "영웅", "전설", "신화", "유일", "특수"]
var checks: int = 0
var failures: Array[String] = []
var report: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RARE_MATERIAL_DROP_RATE_CHECK_FAILED: ", label)

func _initialize() -> void: _run.call_deferred()

func _pack_root() -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): return value.trim_prefix("--source523-pack=")
	return ""

## Upper bound of the per-kill 희귀+ chance on a normal monster: one gear
## roll, every 희귀..유일 interval (특수 shares 희귀's).
func high_bound() -> float:
	var total: float = 0.0
	for grade: String in ["희귀", "영웅", "전설", "신화", "유일"]: total += float(LOOT.NORMAL_EQUIPMENT_RATES[grade])
	return total

func group(id: int, item: Dictionary) -> Dictionary:
	var variants: Dictionary = {"1:0": {"bless_state":"normal", "bless_raw":1}}
	return {"item_class_id":id, "item":item, "kind":DROPS.item_kind(item), "variants":variants}

func synthetic() -> void:
	# Routing: 희귀+ and 특수 materials leave the common material roll.
	for grade: String in ["일반", "고급"]:
		check(DROPS.item_kind({"name":"m", "slot":"material", "grade":grade}) == "material", "common material stays in the material roll: " + grade)
	for grade: String in HIGH:
		check(DROPS.item_kind({"name":"m", "slot":"material", "grade":grade}) == "equipment", "graded material shares the gear rarity roll: " + grade)
	check(DROPS.item_kind({"name":"c", "slot":"currency", "grade":"영웅"}) == "currency", "currency kind unchanged")
	check(DROPS.item_kind({"name":"p", "slot":"consumable", "heal":10, "grade":"희귀"}) == "potion", "potion kind unchanged")
	check(DROPS.roll_grade({"grade":"특수"}) == "희귀" and DROPS.roll_grade({"grade":"영웅"}) == "영웅", "특수 takes 희귀's interval")
	# A membership like 고룡의 성지 59061: three common materials, one 희귀
	# and one 영웅 material, one 특수 consumable, one 희귀 gear, currency.
	var groups: Dictionary = {}
	var rows: Array = [
		{"name":"퓨어 엘릭서", "slot":"material", "grade":"일반"},
		{"name":"할파스의 집념", "slot":"material", "grade":"일반"},
		{"name":"철", "slot":"material", "grade":"고급"},
		{"name":"봉인된 희귀 무기 제작 비법서", "slot":"material", "grade":"희귀"},
		{"name":"용의 심장", "slot":"material", "grade":"영웅"},
		{"name":"안타라스의 숨결", "slot":"material", "grade":"전설"},
		{"name":"드래곤의 진주", "slot":"material", "grade":"특수"},
		{"name":"민첩의 부츠", "slot":"boots", "grade":"희귀"},
		{"name":"아데나", "slot":"currency", "grade":"일반"},
	]
	for index: int in rows.size(): groups[str(index + 1)] = group(index + 1, rows[index])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5231264
	var kills: int = 200000
	var tally: Dictionary = {}
	var high_kills: int = 0
	for kill: int in kills:
		var high: bool = false
		for entry: Dictionary in LOOT.roll_patch523(groups, false, rng):
			var grade: String = str(entry.item_record.get("grade", ""))
			var key: String = ("gear|" if DROPS.equipment(entry.item_record) else ("currency|" if entry.item_record.get("slot", "") == "currency" else "item|")) + grade
			tally[key] = int(tally.get(key, 0)) + 1
			high = high or grade in HIGH
		if high: high_kills += 1
	var rates: Dictionary = {}
	for key: String in tally: rates[key] = float(tally[key]) / kills
	report["synthetic_per_kill"] = rates
	# 3-sigma binomial bounds at 200,000 kills.
	var bound: float = high_bound()
	var sigma: float = sqrt(bound * (1.0 - bound) / kills)
	check(float(high_kills) / kills <= bound + 3.0 * sigma, "synthetic 희귀+ per kill %.5f <= %.5f" % [float(high_kills) / kills, bound])
	check(float(rates.get("item|영웅", 0.0)) <= float(LOOT.NORMAL_EQUIPMENT_RATES["영웅"]) + 3.0 * sqrt(0.005 / kills), "영웅 material per kill within the 영웅 interval: %.5f" % float(rates.get("item|영웅", 0.0)))
	check(float(rates.get("item|희귀", 0.0)) + float(rates.get("gear|희귀", 0.0)) + float(rates.get("item|특수", 0.0)) <= float(LOOT.NORMAL_EQUIPMENT_RATES["희귀"]) + 3.0 * sqrt(float(LOOT.NORMAL_EQUIPMENT_RATES["희귀"]) / kills), "희귀 interval shared by 희귀 gear, 희귀 material and 특수")
	check(float(rates.get("item|희귀", 0.0)) > 0.0 and float(rates.get("item|영웅", 0.0)) > 0.0, "graded materials still drop (not removed)")
	# The common material roll is unchanged: 28% of kills, split over the
	# three common materials only.
	var common: float = float(rates.get("item|일반", 0.0)) + float(rates.get("item|고급", 0.0))
	check(absf(common - LOOT.MATERIAL_DROP_RATE) < 4.0 * sqrt(0.28 * 0.72 / kills), "common materials keep the 28%% roll: %.4f" % common)
	# base508 membership uses the same rule (pick filters by roll grade).
	var base_groups: Dictionary = {}
	for index: int in rows.size():
		var item: Dictionary = rows[index]
		var kind: String = "equipment" if DROPS.equipment(item) or (str(item.grade) in BASE508_DROPS.RARE_MATERIAL_GRADES) else ("currency" if item.slot == "currency" else "material")
		base_groups[str(index + 1)] = {"item_class_id":index + 1, "item":item, "kind":kind, "variants":{"1":{"bless_raw":1, "bless_state":"normal"}}}
	var picked: Dictionary = BASE508_DROPS.pick(base_groups, "equipment", "희귀", rng)
	check(not picked.is_empty(), "base508 희귀 interval picks a member")
	var material_grades: Dictionary = {}
	for i: int in 400:
		var m: Dictionary = BASE508_DROPS.pick(base_groups, "material", "", rng)
		if not m.is_empty(): material_grades[str(m.item_record.get("grade", ""))] = true
	check(material_grades.keys().all(func(g: String) -> bool: return g in ["일반", "고급"]), "base508 material roll holds common grades only: %s" % str(material_grades.keys()))
	var aliased: bool = false
	for i: int in 400:
		var m: Dictionary = BASE508_DROPS.pick(base_groups, "equipment", "희귀", rng)
		if str(m.get("item_name", "")) == "드래곤의 진주": aliased = true
	check(aliased, "base508 특수 shares the 희귀 interval")

func _wait_for(condition: Callable, frames: int) -> bool:
	for _frame: int in frames:
		if condition.call(): return true
		await process_frame
	return condition.call()

func installed(base: String) -> void:
	if root.get_node_or_null("Source523Pack") == null or not bool(root.get_node("Source523Pack").get("configured")):
		var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
		check(read.ok, "installed pack descriptor")
		if not read.ok: return
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
	HOST.refresh()
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	var opened: bool = await _wait_for(func() -> bool: return bool(world.get("current523_aden_play_active")), 1500)
	check(opened, "523 play mode active")
	if not opened: world.queue_free(); return
	QA.enter_game(world)
	for i: int in 30: await process_frame
	world.save_timer = -100000.0
	var catalog: Variant = world.get("patch523_npc_spells").get("catalog")
	var names: Array = []
	var seen: Dictionary = {}
	for slot: Dictionary in world.field_population.slots:
		if str(slot.region.get("mode", "")) == "boss": continue
		for value: Variant in slot.region.get("monster_types", []):
			if seen.has(str(value)): continue
			seen[str(value)] = true
			names.append(str(value))
	names.sort()
	# The report's monsters first (영웅/희귀 materials beside common ones).
	var priority: Array = [59061, 92402, 92512, 75411]
	var first: Array = names.filter(func(n: String) -> bool: return int(world.field_population.records.get(n, {}).get("source_m_npc_id", -1)) in priority)
	names = first + names.filter(func(n: String) -> bool: return not first.has(n))
	var kills: int = 4000
	var sampled: int = 0
	var with_high_material: int = 0
	var monsters: Dictionary = {}
	var total_kills: int = 0
	var total_high: int = 0
	for name_value: String in names:
		var record: Dictionary = world.field_population.records.get(name_value, {})
		var npc: int = int(record.get("source_m_npc_id", -1))
		if npc < 0 or monsters.has(str(npc)): continue
		var source: Dictionary = BASE508.npc_record(npc, record)
		var projected: Variant = catalog.project_actor_record(source)
		if projected is Dictionary: source = projected
		if LOOT.is_boss_record(source): continue
		var identity: Dictionary = DROPS.identity(source, catalog)
		if not identity.get("current_source_admitted", false): continue
		var groups: Dictionary = DROPS.candidates(identity, world.loot_catalog, true)
		var high_material: Array = []
		for g: Dictionary in groups.values():
			var grade: String = str(g.item.get("grade", ""))
			check(not (g.kind == "material" and grade in HIGH), "npc %d: %s %s is not in the 28%% material roll" % [npc, str(g.item.get("name", "")), grade])
			if g.kind != "currency" and not DROPS.equipment(g.item) and grade in HIGH: high_material.append(str(g.item.get("name", "")) + "/" + grade)
		if high_material.is_empty() and sampled >= 6: continue
		if not high_material.is_empty(): with_high_material += 1
		var rng := RandomNumberGenerator.new()
		rng.seed = 523 + npc
		var tally: Dictionary = {}
		var high_kills: int = 0
		var drops: Array[String] = []
		for kill: int in kills:
			var high: bool = false
			for entry: Dictionary in LOOT.roll_detailed(drops, false, world.loot_catalog, rng, name_value, identity, "", {}, {}):
				var item: Dictionary = entry.get("item_record", {})
				var grade: String = str(item.get("grade", ""))
				var key: String = ("gear|" if DROPS.equipment(item) else ("currency|" if item.get("slot", "") == "currency" else "item|")) + grade
				tally[key] = int(tally.get(key, 0)) + 1
				high = high or grade in HIGH
			if high: high_kills += 1
		var rates: Dictionary = {}
		for key: String in tally: rates[key] = snappedf(float(tally[key]) / kills, 0.0001)
		monsters[str(npc)] = {"high_materials":high_material, "per_kill":rates}
		total_kills += kills
		total_high += high_kills
		sampled += 1
		if sampled >= 16: break
	check(sampled >= 4, "admitted normal field monsters sampled: %d" % sampled)
	var bound: float = high_bound()
	if total_kills > 0:
		check(float(total_high) / total_kills <= bound + 3.0 * sqrt(bound / total_kills), "installed 희귀+ per kill %.5f <= %.5f" % [float(total_high) / total_kills, bound])
	report["installed"] = {"sampled":sampled, "with_high_materials":with_high_material, "kills_each":kills, "high_per_kill":float(total_high) / maxi(1, total_kills), "monsters":monsters}
	world.queue_free()
	for i: int in 5: await process_frame

func _run() -> void:
	synthetic()
	var base: String = _pack_root()
	report["installed_skipped"] = base.is_empty()
	if not base.is_empty(): await installed(base)
	print("RARE_MATERIAL_DROP_RATE_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "report":report}, not base.is_empty(), "admitted field monsters' real candidate groups")))
	quit(0 if failures.is_empty() else 1)
