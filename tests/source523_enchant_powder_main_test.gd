extends "res://tests/source_accessory_enchant_routes_main_test.gd"
## The observed +4 engraved protection cloak loss, with the original bag,
## EnchantScene, installed 523 tables and one disposable knight profile.
const CLOAK: int = 2872
const POWDER: int = 3732
const SCROLL: int = 138
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const POWDER_RULES = preload("res://scripts/refine523/bless_refine523_rules.gd")

func run() -> void:
	if OS.get_environment("TWILIGHT_ENCHANT_POWDER_QA")!="1" or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	_check_powder_table()
	root.size=Vector2i(1280,720)
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.save_timer=-100000.0
	if check(QA.enter_game(world,"기사"),"enter Main with a selected knight"):
		await QA.wait_for_aden_source(self,world)
		await frames()
		world.set_process(false)
		world.player.set_physics_process(false)
		world.background_save_enabled=false
		world.background_transactions_enabled=false
		world.gold=5000000
		if check(world._save_game(true)==OK,"save the disposable knight before staging the test items"):
			await _exercise_powder(world)
			await _exercise_grades(world)
	world.queue_free()
	await frames()
	print("SOURCE523_ENCHANT_POWDER_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _exercise_powder(world: Node) -> void:
	check(world.PATCH523_ENHANCE.vaporize_powder(CLOAK, 4) == 5
		and world.PATCH523_ENHANCE.vaporize_powder(CLOAK, 3) == 4
		and world.PATCH523_ENHANCE.vaporize_powder(CLOAK, 21) == 0,
		"the observed cloak still pays five at +4, and uses the distinct +3 row")
	var stock: Array = [
		{"item_class_id":CLOAK,"amount":2,"bless_raw":1,"enchant":4},
		{"item_class_id":CLOAK,"amount":1,"bless_raw":1,"enchant":3},
		{"item_class_id":SCROLL,"amount":4,"bless_raw":1,"enchant":0},
		{"item_class_id":POWDER,"amount":2,"bless_raw":1,"enchant":0},
	]
	if not check(SUPPLY.commit(world,stock,{"kind":"qa_original_enchant_powder"}),"save actual original cloaks, scrolls and ordinary powder"):return
	var powder_key: String=world._catalog_item_from_source_id("m523:item:3732").name
	var baseline: int = int(world.inventory.get(powder_key,0))
	var forge: RefCounted=await open_armor_scroll(world,SCROLL)
	if forge==null:return
	var candidate: Dictionary=_cloak_at(forge,4)
	if not check(not candidate.is_empty(),"choose the exact +4 engraved cloak in the original window"):return
	var bag: Control = world.hud.lineage_inventory_ui
	bag.acknowledge_new_items()
	var refusal_at: String=FileAccess.get_sha256(world.save_path())
	var scroll_uid: String=instance_id(world,SCROLL)
	var old_scroll: int=int(STACK.proof(world,scroll_uid).remaining)
	var destroy_threshold: float = 100.0-float(candidate.get("destroy_chance",0.0))
	var destroy_seed: int=_seed_for_roll(destroy_threshold,100.0)
	if not check(destroy_seed>=0,"the original chance permits vaporization"):return
	var rejected: Array[bool]=[]
	world.equipment_collections.test_save_writer=func(_path: String,_payload: Dictionary) -> Error:
		rejected.append(true)
		return ERR_CANT_CREATE
	var refused: Dictionary=await _touch_at_seed(world,forge,candidate.target_id,destroy_seed)
	world.equipment_collections.test_save_writer=Callable()
	check(rejected.size()==1 and world.item_instances.has(candidate.instance_id) and int(world.inventory[powder_key])==baseline
		and int(STACK.proof(world,scroll_uid).remaining)==old_scroll and refused.get("entry",0)==refused.get("exit",1)
		and FileAccess.get_sha256(world.save_path())==refusal_at,"failed commit preserves the cloak, scroll, powder, RNG and saved bytes")
	check(not bag.new_items_pending,"a refused award cannot light the bag notice")
	forge=await open_armor_scroll(world,SCROLL)
	if forge==null:return
	# The player has seen the powder slot (marked by the setup grant).
	for uid: Variant in world.item_instances:
		if str(world.item_instances[uid].get("name",""))==powder_key:bag._acknowledge_item_notice(powder_key+"@@@"+str(uid))
	bag._acknowledge_item_notice(powder_key)
	var retried: Dictionary=await _touch_at_seed(world,forge,candidate.target_id,destroy_seed)
	check(not refused.is_empty() and retried.get("entry") == refused.entry and retried.get("exit") != refused.entry,
		"retry uses the same owner RNG entry and consumes the successful transaction roll")
	if not check(not world.item_instances.has(candidate.instance_id) and int(world.inventory[powder_key])==baseline+5
		and int(STACK.proof(world,scroll_uid).remaining)==old_scroll-1,"a successful retry removes one cloak and scroll and grants five ordinary powder once"):return
	# User rule 2026-12-08: the award joins the powder stack the bag already
	# holds (baseline 2), so it is not a new item.
	check(not bag.new_items_pending and bag._unread_items.keys().all(func(r: Variant)->bool:return not str(r).begins_with(powder_key)),"the committed powder award on an existing stack does not light the bag notice")
	world.hud._close_workspace()
	world._load_game(true)
	await frames()
	check(not world.item_instances.has(candidate.instance_id) and int(world.inventory[powder_key])==baseline+5,"reload retains exactly the committed reward")
	check(not bag.new_items_pending,"reload does not announce the old award again")
	await open_bag(world)
	var shown: int=0
	var rows: int=0
	for row: Dictionary in world.hud.lineage_inventory_ui._inventory_entries():
		if row.name==powder_key:
			shown+=int(row.amount)
			rows+=1
	check(shown==baseline+5 and rows==1,"ordinary powder from either source appears in one bag stack")
	forge=await open_armor_scroll(world,SCROLL)
	if forge==null:return
	candidate=_cloak_at(forge,4)
	var success_seed: int=_seed_for_roll(0.0,float(candidate.get("success_chance",0.0)))
	if not check(not candidate.is_empty() and success_seed>=0,"select the success case on a second +4 cloak"):return
	await _touch_at_seed(world,forge,candidate.target_id,success_seed)
	check(int(world.item_instances.get(candidate.instance_id,{}).get("level",0))==5 and int(world.inventory[powder_key])==baseline+5,"enhancement success gives no destruction payout")

func _cloak_at(forge: RefCounted, level: int) -> Dictionary:
	for row: Dictionary in forge._candidates:
		if int(row.get("level",-1))==level and str(row.get("name","")).contains("보호 망토"):return row
	return {}

# The UI pumps frames before dispatch and after rendering a result. Other game
# RNG draws in those frames do not belong to the enhancement transaction.
func _touch_at_seed(world: Node, forge: RefCounted, target: String, seed_value: int) -> Dictionary:
	var request: Signal=world.hud.enhancement_requested
	var owner: Callable=Callable(world,"_attempt_enhancement")
	if not check(request.is_connected(owner),"original enhancement input has its Main owner"):return {}
	var samples: Array[Dictionary]=[]
	var measured: Callable=func(scroll: String, selected: String) -> void:
		world.rng.seed=seed_value
		var entry: int=world.rng.state
		owner.call(scroll,selected)
		samples.append({"entry":entry,"exit":world.rng.state,"selected":selected})
	request.disconnect(owner)
	request.connect(measured)
	await tap_enchant(forge,target)
	request.disconnect(measured)
	request.connect(owner)
	if not check(samples.size()==1 and samples[0].selected==target,"the original button submits the same physical target once"):return {}
	return samples[0]

func _seed_for_roll(low: float, high: float) -> int:
	var probe := RandomNumberGenerator.new()
	for seed_value: int in 512:
		probe.seed=seed_value
		var roll: float=probe.randf_range(0.0,100.0)
		if roll>=low and roll<high:return seed_value
	return -1

func _check_powder_table() -> void:
	var expected := {1:true, 2:true, 3:true, 4:true, 5:true, 32:true, 52:true}
	var seen: Dictionary = {}
	var rows: Array[Dictionary] = DEFINITIONS.rows("BlessPowderAmount")
	check(rows.size() == 147, "exactly seven grades and 21 source levels")
	for row: Dictionary in rows:
		var grade: int = int(row.GradeID)
		var level: int = int(row.Enchant)
		var key := Vector2i(grade, level)
		check(expected.has(grade) and level >= 0 and level <= 20 and not seen.has(key)
			and POWDER_RULES.destruction_powder(grade, level) == int(row.Amount),
			"exact original powder row %d/+%d" % [grade, level])
		seen[key] = true
	check(seen.size() == expected.size() * 21, "complete unique grade/level lookup")
	check(POWDER_RULES.destruction_powder(0, 0) == 0 and POWDER_RULES.destruction_powder(42, 4) == 0
		and POWDER_RULES.destruction_powder(null, 4) == 0 and POWDER_RULES.destruction_powder(1.2, 4) == 0
		and POWDER_RULES.destruction_powder(1, -1) == 0 and POWDER_RULES.destruction_powder(1, 21) == 0,
		"missing grades, malformed values, and out-of-table levels grant no powder")
	var path: String = DEFINITIONS.archive_path()
	if not check(not path.is_empty(), "source archive pinned for runtime checks"):
		return
	var had_explicit: bool = OS.has_environment("TWILIGHT_PATCH523_CONTENT")
	var explicit_path: String = OS.get_environment("TWILIGHT_PATCH523_CONTENT")
	OS.set_environment("TWILIGHT_PATCH523_CONTENT", "")
	check(POWDER_RULES.destruction_powder(1, 4) == 0, "a source loss cannot reuse the previous grade table")
	if had_explicit:
		OS.set_environment("TWILIGHT_PATCH523_CONTENT", explicit_path)
	else:
		OS.unset_environment("TWILIGHT_PATCH523_CONTENT")
	check(POWDER_RULES.destruction_powder(1, 4) == 5, "verified source can populate the lookup again")

## The grade-52 weapon's verified original group has no destruction outcome.
## The same authored button can exercise its actual success and retained failure.
func _exercise_grades(world: Node) -> void:
	const CASES := [
		{"item":230, "grade":2, "level":4, "scroll":138, "fail":"destroy"},
		{"item":3192, "grade":3, "level":0, "scroll":137, "fail":"destroy"},
		{"item":663, "grade":4, "level":0, "scroll":226992, "fail":"destroy"},
		{"item":438, "grade":5, "level":6, "scroll":137, "fail":"destroy"},
		{"item":450, "grade":32, "level":0, "scroll":137, "fail":"destroy"},
		{"item":357641, "grade":52, "level":0, "scroll":362518, "fail":"maintain"},
	]
	var stock: Array = [
		{"item_class_id":137, "amount":8, "bless_raw":1, "enchant":0},
		{"item_class_id":226992, "amount":3, "bless_raw":1, "enchant":0},
		{"item_class_id":362518, "amount":3, "bless_raw":1, "enchant":0},
		{"item_class_id":138, "amount":5, "bless_raw":1, "enchant":0},
		{"item_class_id":27, "amount":1, "bless_raw":1, "enchant":6},
		{"item_class_id":137, "amount":1, "bless_raw":3, "enchant":0},
		{"item_class_id":44932, "amount":1, "bless_raw":1, "enchant":6},
		{"item_class_id":166044, "amount":50, "bless_raw":1, "enchant":0},
	]
	for entry: Dictionary in CASES:
		stock.append({"item_class_id":entry.item, "amount":2, "bless_raw":1, "enchant":entry.level})
	world.hud._close_workspace()
	await frames()
	if not check(SUPPLY.commit(world, stock, {"kind":"qa_enchant_original_grades"}), "supply the original grade fixtures"):
		return
	for entry: Dictionary in CASES:
		var raw: Dictionary = POWDER_RULES.item_row(entry.item)
		check(raw.get("GradeID") == entry.grade, "verify the raw grade for #%d" % int(entry.item))
		await _grade_roll(world, entry, str(entry.fail))
		await _grade_roll(world, entry, "success")
	await _grade_roll(world, {"item":27,"grade":1,"level":6,"scroll":137,"scroll_bless":3}, "decrease")
	await _grade_roll(world, {"item":44932,"grade":42,"level":6,"scroll":166044}, "maintain")

func _grade_roll(world: Node, entry: Dictionary, result: String) -> void:
	var blessing: int = int(entry.get("scroll_bless", 1))
	var scroll_uid: String = instance_id(world, int(entry.scroll), blessing)
	if not check(not scroll_uid.is_empty(), "hold the original scroll #%d" % int(entry.scroll)):
		return
	var scroll_key: String = str(STACK.proof(world, scroll_uid).record.name)
	var forge: RefCounted
	if blessing == 1:
		forge = await open_armor_scroll(world, int(entry.scroll))
	else:
		world.hud._close_workspace()
		await frames()
		var reference := scroll_key + "@@@" + scroll_uid
		if await use(world, reference):
			forge = world.hud.original_main_ui_controller.enchant_window()
			check(is_instance_valid(forge) and forge._scroll_row.get("reference") == reference,
				"the original chooser retains the cursed physical scroll")
	if not is_instance_valid(forge):
		return
	var candidate: Dictionary = candidates_by_id(world).get(entry.item, {})
	if not check(not candidate.is_empty() and int(candidate.get("level", -1)) == entry.level,
		"the original EnchantScene offers #%d +%d" % [int(entry.item), int(entry.level)]):
		return
	var success: float = float(candidate.success_chance)
	var low: float = 0.0
	var high: float = success
	match result:
		"destroy":
			low = 100.0 - float(candidate.destroy_chance)
			high = 100.0
		"maintain":
			low = success
			high = success + float(candidate.no_change_chance)
		"decrease":
			low = success + float(candidate.no_change_chance)
			high = low + float(candidate.decrease_chance)
	var seed_value: int = _seed_for_roll(low, high)
	if not check(seed_value >= 0, "the source chance permits %s for #%d" % [result, int(entry.item)]):
		return
	var powder_key: String = world._catalog_item_from_source_id("m523:item:3732").name
	var before: int = int(world.inventory.get(powder_key, 0))
	var scroll_before: int = int(world.inventory.get(scroll_key, 0))
	await _touch_at_seed(world, forge, str(candidate.target_id), seed_value)
	var current: Dictionary = world.item_instances.get(candidate.instance_id, {})
	var expected: int = POWDER_RULES.destruction_powder(entry.grade, entry.level) if result == "destroy" else 0
	match result:
		"destroy":
			check(current.is_empty() and expected > 0, "the selected physical item is removed")
		"success":
			check(int(current.get("level", -1)) == int(entry.level) + 1, "the selected physical item is enhanced")
		"maintain":
			check(int(current.get("level", -1)) == entry.level, "the failed attempt retains the physical item")
		"decrease":
			check(not current.is_empty() and int(current.get("level", -1)) < int(entry.level), "the failure decreases the original physical item")
	check(int(world.inventory.get(powder_key, 0)) == before + expected
		and int(world.inventory.get(scroll_key, 0)) == scroll_before - int(candidate.count),
		"result %s on #%d debits the source scroll and adds exactly %d powder" % [result, int(entry.item), expected])
	world.hud._close_workspace()
	world._load_game(true)
	await frames()
	check(int(world.inventory.get(powder_key, 0)) == before + expected
		and int(world.inventory.get(scroll_key, 0)) == scroll_before - int(candidate.count)
		and world.item_instances.get(candidate.instance_id, {}).get("level") == current.get("level"),
		"reload keeps the selected item result, debit and powder once")
	print("SOURCE523_ENCHANT_GRADE_RESULT ", JSON.stringify({"grade":entry.grade,"item":entry.item,
		"level":entry.level,"result":result,"expected_powder":expected,"actual_powder":int(world.inventory.get(powder_key, 0))-before}))
