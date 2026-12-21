extends SceneTree
## Device reports name the original definition stores the phone still built
## after start instead of reading them from the startup seed (boot.missed):
## 523.1854 (card level-up / merge, blessing powder, elixir craft, item use
## refusal text, Icon) and 523.1868 (the bag detail 세트효과 page of #1950:
## ItemForItemSet / ItemSet / ItemSetBonus, and the awakening body effect:
## BuffCardAwakenEffect). The seed build (benchmark_full_startup.gd) stores
## SEED_DEFINITION_TABLES and SEED_RELATIONS; every reported store must be one
## of them, listed once.
## With the original 523 installed (--source523-pack) each reported table is
## also absent on this fresh profile and stored by the seed build step, and
## each reported relation index is built (the same calls the build makes).
const BOOT = preload("res://tools/boot/benchmark_full_startup.gd")
const REPORTED_TABLES: Array[String] = [
	# 523.1854 (T111050Z)
	"UIErrorTextData_Korean", "BuffCardRuleMergeView", "ItemConsumeRate", "ElixirCraft",
	"BuffCardLevelUpMapping", "UIBuffCardLevelUpDesc", "BuffCardLevelUp", "BlessPowderAmount", "Icon",
	# 523.1868 (T232641Z)
	"ItemForItemSet", "ItemSet", "ItemSetBonus", "BuffCardAwakenEffect"]
const REPORTED_RELATIONS: Array = [["Icon", "ID"]]
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("STARTUP_SEED_DEVICE_MISSED_FAIL ", label)

func _initialize() -> void:
	var seen: Dictionary = {}
	for table: String in BOOT.SEED_DEFINITION_TABLES:
		check(table.is_valid_identifier() and not seen.has(table), "seed table listed once: " + table)
		seen[table] = true
	for table: String in REPORTED_TABLES:
		check(seen.has(table), "reported table is seeded: " + table)
	for relation: Array in REPORTED_RELATIONS:
		check(BOOT.SEED_RELATIONS.has(relation), "reported relation is seeded: " + ".".join(relation))
	var rows := load("res://scripts/resources/current523_definition_rows.gd") as Script
	var pack: bool = rows != null and not rows._not_installed and rows._open()
	var timings: Dictionary = {}
	if pack:
		for table: String in REPORTED_TABLES:
			var before: bool = rows.stored_current(table)
			var started: int = Time.get_ticks_usec()
			rows.prepare_table(table)
			timings[table] = Time.get_ticks_usec() - started
			check(not before and rows.stored_current(table), "seed build stores %s (before=%s problem=%s)" % [table, str(before), str(rows.problem())])
		for relation: Array in REPORTED_RELATIONS:
			rows.related(relation[0], relation[1], 0)
			check(rows._relations.has(relation[0] + ":" + relation[1]), "seed build indexes " + ".".join(relation))
	print("STARTUP_SEED_DEVICE_MISSED_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "pack":pack, "convert_us":timings}))
	quit(0 if failures.is_empty() else 1)
