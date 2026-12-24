extends "res://tests/source_catalog_stack_bag_test.gd"
## User report 2026-12-07 (build 523.1260): "강화 실패시 축복의 가루 안나옴".
## A vaporized (소실) item pays 축복의 가루 from the original BlessPowderAmount
## table (equipment GradeID x pre-roll enchant level) through the normal native
## item grant, so it stacks; the amount is shown with the result: a
## "축복의 가루 +N개" row on the original result screen, a HUD message, and
## the 다중 강화 summary. An item enhanced by TWILIGHT's own rule (no original
## ItemClass row) pays the same table by its shown grade (TWILIGHT 근사).
## Always (no original files): the result plumbing, the window's reward row,
## and no powder without the original table.
## With the private 523 pack (-- --source523-pack=<dir>): actual Main, a
## catalog (도감 지급) weapon and an original weapon scroll, the player's bag
## touches and the original EnchantScene 강화 시작 button at a vaporizing roll.
const WINDOW = preload("res://scripts/ui/original_ui/source_main_enchant_window.gd")
const ENHANCE = preload("res://scripts/crafting/patch523_enhancement.gd")
const POWDER_RULES = preload("res://scripts/refine523/bless_refine523_rules.gd")
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const SCROLL: int = 137
const POWDER: int = 3732

func run() -> void:
	_synthetic()
	var pack: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--source523-pack="): pack = true
	if pack and POWDER_RULES.installed():
		_table_rules()
		await _main_flow()
	print("ENCHANT_VAPORIZE_POWDER_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "pack_checked": pack and POWDER_RULES.installed()}, pack and POWDER_RULES.installed(), "original powder table and EnchantScene vaporize on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _synthetic() -> void:
	var window = WINDOW.new()
	window.set_result_reward({"label": "축복의 가루", "amount": 12345})
	var reward: Dictionary = window._result_reward
	var rows: Array = window._single_rows("x", {}, "destroy", 7, 0, reward)
	check(rows.size() == 2 and rows[0].next == "소실" and rows[1] == {"label": "축복의 가루", "now": "", "next": "+1만2345개"},
		"the destroyed result lists the powder award: " + str(rows))
	window.set_result_reward({"label": "축복의 가루", "amount": 0})
	check(window._result_reward.is_empty(), "no award, no row")
	check(window._single_rows("x", {}, "destroy", 7, 0).size() == 1, "a roll without award keeps the single 강화 단계 row")
	var hud_args: int = -1
	for method: Dictionary in (load("res://scripts/hud.gd") as Script).get_script_method_list():
		if method.name == "show_enhancement_result": hud_args = method.args.size()
	check(hud_args == 5, "the HUD result takes the committed powder amount")
	var world_text: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(world_text.contains("show_enhancement_result\", result, target_name, from, to, powder)") and world_text.contains("_present_enhancement(result_type,target_name,current_level,result_level,powder_amount,chance,result_message,banner)")
		and world_text.contains("ENHANCE.approximate_vaporize_powder(target_record, current_level)")
		and FileAccess.get_file_as_string("res://scripts/enhancement_series.gd").contains("powder+=int(last.get(\"powder\",0))"),
		"Main passes the award to the result, pays TWILIGHT-rule items and sums 다중 강화")
	var hud_text: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_text.contains("window.call(\"set_result_reward\"") and hud_text.contains("축복의 가루 %s개 획득"), "the original window and the HUD message show the award")
	if not POWDER_RULES.installed():
		check(ENHANCE.approximate_vaporize_powder({"grade": "영웅"}, 7) == 0, "without the original table no powder is invented")

func _table_rules() -> void:
	var amount: Dictionary = {}
	for row: Dictionary in DEFINITIONS.rows("BlessPowderAmount"):
		amount[Vector2i(int(row.GradeID), int(row.Enchant))] = int(row.Amount)
	check(ENHANCE.approximate_vaporize_powder({"grade": "영웅"}, 7) == int(amount.get(Vector2i(4, 7), -1)) and int(amount.get(Vector2i(4, 7), 0)) > 0,
		"a TWILIGHT-rule 영웅 item pays the Grade4 +7 row")
	check(ENHANCE.approximate_vaporize_powder({"grade": "신화"}, 0) == int(amount.get(Vector2i(32, 0), -1))
		and ENHANCE.approximate_vaporize_powder({"grade": "일반"}, 3) == int(amount.get(Vector2i(1, 3), -1)), "신화 and 일반 use their Grade rows")
	check(ENHANCE.approximate_vaporize_powder({"grade": "없음"}, 3) == 0 and ENHANCE.approximate_vaporize_powder({"grade": "영웅"}, 21) == 0,
		"an unknown grade or a level outside the table pays nothing")

func _expected_powder(record: Dictionary, level: int) -> int:
	var id: String = ENHANCE.item_id(record)
	var row: Dictionary = POWDER_RULES.item_row(int(id)) if id.is_valid_int() else {}
	var grade: int = int(row.get("GradeID", 0)) if not row.is_empty() else preload("res://scripts/loot/current523_item_grade.gd").grade_id(record)
	for table: Dictionary in DEFINITIONS.rows("BlessPowderAmount"):
		if int(table.GradeID) == grade and int(table.Enchant) == level: return int(table.Amount)
	return 0

func _main_flow() -> void:
	root.size = Vector2i(1280, 720)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000.0
	if check(QA.enter_game(world, "기사"), "enter Main with a knight"):
		await QA.wait_for_aden_source(self, world)
		await frames()
		world.set_process(false)
		world.player.set_physics_process(false)
		world.background_save_enabled = false
		world.background_transactions_enabled = false
		world.gold = 50000000
		await _vaporize_catalog_weapon(world)
	world.hud._close_workspace()
	world.queue_free()
	await frames()

## A 도감 지급 catalog weapon with an original scroll: the phone's ordinary
## 강화 window touches, a vaporizing roll, and the stacked powder award.
func _vaporize_catalog_weapon(world: Node) -> void:
	# The world's registered catalog (original 523 items only since the
	# Inven catalog_v19 was deleted, 2026-12-09).
	var source_id: String = ""
	var level: int = 7
	for item: Dictionary in world.catalog_db.get("아이템", []):
		if str(item.get("slot", "")) != "weapon" or str(item.get("grade", "")) != "영웅": continue
		var record: Dictionary = world._catalog_item_from_source_id(str(item.sourceId))
		if record.is_empty() or world._enhancement_kind_for_record(record) != "weapon": continue
		var rule: Dictionary = world._source_enhancement_rule(record, level, "normal")
		if float(rule.get("destroy", 0.0)) > 0.0 and float(rule.get("success", 0.0)) > 0.0 and _expected_powder(record, level) > 0:
			source_id = str(item.sourceId)
			break
	if not check(not source_id.is_empty(), "a catalog 영웅 weapon can vaporize at +7"): return
	var record: Dictionary = world._catalog_item_from_source_id(source_id)
	var name_value: String = str(record.name)
	var before_ids: Dictionary = world.item_instances.duplicate()
	world._grant_playtest_catalog_variant(source_id, 1)
	var uid: String = ""
	for id: String in world.item_instances:
		if not before_ids.has(id) and str(world.item_instances[id].get("name", "")) == name_value: uid = id
	if not check(not uid.is_empty(), "the catalog grant made one physical weapon"): return
	world.item_instances[uid]["level"] = level
	world.mark_ownership_changed()
	if not check(SUPPLY.commit(world, [{"item_class_id": SCROLL, "amount": 3, "bless_raw": 1, "enchant": 0}], {"kind": "qa_enchant_failure_powder"}),
		"supply the original weapon scroll"): return
	var expected: int = _expected_powder(record, level)
	var powder_key: String = str(world._catalog_item_from_source_id("m523:item:%d" % POWDER).name)
	var baseline: int = int(world.inventory.get(powder_key, 0))
	var scroll_uid: String = instance_id(world, SCROLL)
	var owned: Dictionary = STACK.proof(world, scroll_uid)
	if not check(not owned.is_empty(), "own the exact weapon scroll"): return
	var reference: String = str(owned.record.name) + "@@@" + scroll_uid
	world.hud._close_workspace()
	await frames()
	if not await use(world, reference): return
	var forge: RefCounted = world.hud.original_main_ui_controller.enchant_window()
	if not check(is_instance_valid(forge) and forge.is_open(), "the bag opens the original weapon EnchantScene"): return
	var candidate: Dictionary = {}
	for row: Dictionary in forge._candidates:
		if str(row.get("instance_id", "")) == uid or str(row.get("target_id", "")).ends_with(uid): candidate = row
	if not check(not candidate.is_empty() and int(candidate.get("level", -1)) == level, "the +7 catalog weapon is listed: " + str(candidate).left(200)): return
	var destroy_seed: int = _seed_for_roll(100.0 - float(candidate.get("destroy_chance", 0.0)), 100.0)
	if not check(destroy_seed >= 0, "a vaporizing roll exists"): return
	var request: Signal = world.hud.enhancement_requested
	var owner: Callable = Callable(world, "_attempt_enhancement")
	if not check(request.is_connected(owner), "the original button reaches Main"): return
	var at_roll: Array = [] # the file at the moment the roll returns
	var seeded: Callable = func(scroll: String, selected: String) -> void:
		world.rng.seed = destroy_seed
		owner.call(scroll, selected)
		at_roll.append_array([FileAccess.get_file_as_bytes(world.save_path()), world.gold, world.inventory.duplicate(true)])
	request.disconnect(owner)
	request.connect(seeded)
	await tap_enchant(forge, str(candidate.target_id))
	request.disconnect(seeded)
	request.connect(owner)
	await frames()
	check(not world.item_instances.has(uid), "the weapon vaporized")
	check(expected > 0 and int(world.inventory.get(powder_key, 0)) == baseline + expected,
		"축복의 가루 +%d (BlessPowderAmount) reaches the bag: %d -> %d" % [expected, baseline, int(world.inventory.get(powder_key, 0))])
	var rows: Array = []
	var screen: RefCounted = forge.get("_screen")
	# Every roll first plays Fx_Enchant_Start (the streak from the scroll to
	# the target); the 강화 결과 screen opens when that timer ends, so wait
	# for the screen as the player does instead of reading it at once.
	var waited_ms: int = 0
	while screen != null and not screen.is_open() and forge.is_presenting() and waited_ms < 8000:
		await create_timer(0.1).timeout
		waited_ms += 100
	check(screen != null and screen.is_open(), "the 강화 결과 screen opens after the start streak (%d ms)" % waited_ms)
	if screen != null and screen.get("result") is Dictionary and screen.result.get("rows") is Callable:
		rows = (screen.result.rows as Callable).call()
	var shown: bool = false
	for row: Dictionary in rows:
		if str(row.get("label", "")) == "축복의 가루" and str(row.get("next", "")) == "+%s개" % preload("res://scripts/ui/korean_amount.gd").full(expected): shown = true
	check(shown, "the original result screen lists the powder award: " + str(rows))
	var stacks: int = 0
	for entry: Dictionary in world.hud.lineage_inventory_ui._inventory_entries():
		if entry.name == powder_key: stacks += 1
	check(stacks == 1, "the award stacks in one bag row")
	world._load_game(true)
	await frames()
	check(int(world.inventory.get(powder_key, 0)) == baseline + expected, "the award is saved once")
	# The app killed right after the roll: only that file is left.
	if not check(at_roll.size() == 3 and not at_roll[0].is_empty(), "the roll left a save file"): return
	var file := FileAccess.open(world.save_path(), FileAccess.WRITE)
	file.store_buffer(at_roll[0])
	file.close()
	world.inventory.erase(powder_key)
	world._load_game(true)
	await frames()
	check(not world.item_instances.has(uid) and int(world.inventory.get(powder_key, 0)) == baseline + expected and world.gold == at_roll[1] and world.inventory == at_roll[2],
		"killed right after the roll: the weapon is gone, the powder is there, scroll and Adena are paid")

func instance_id(world: Node, item_id: int) -> String:
	for uid: String in world.item_instances:
		var owned: Dictionary = STACK.proof(world, uid)
		if int(owned.get("receipt", {}).get("item_class_id", 0)) == item_id and int(owned.receipt.bless_raw) == 1: return uid
	return ""

func _seed_for_roll(low: float, high: float) -> int:
	var probe := RandomNumberGenerator.new()
	for seed_value: int in 2048:
		probe.seed = seed_value
		var roll: float = minf(probe.randf_range(0.0, 100.0), 99.999999)
		if roll >= low and roll < high: return seed_value
	return -1
