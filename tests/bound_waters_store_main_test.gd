extends "res://tests/counted_waters_main_test.gd"
## 축복의 성수 (귀속) 소/중/대 (#197491, #197501, #197511): their original rows say
## IsStorable and IsDroppable false, but the warehouse, the floor and 자동 보관
## took them, because only native records were asked.
## With the original pack, on actual Main, kept as a count and as entries of an
## older save: storing (one, 모두 맡기기, 자동 보관) and dropping are refused with
## the usual messages and nothing changes or is saved; one that is already in the
## warehouse or on the floor still comes back; the unbound ones are as before.
## 자동 보관 now asks what storing by hand asks: the four wallet coins too.
## Without the pack: nothing is refused, as before.
const GROUND = preload("res://scripts/loot/inventory_ground_transfer.gd")
const BOUNDS: Array[int] = [197491,197501,197511]
const COINS: Array[String] = ["명예 코인","변신 제작 코인","마법인형 제작 코인","성물 제작 코인"]
const NO_STORE := "창고 보관이 제한된 아이템입니다"
const NO_DROP := "내려놓을 수 없는 아이템입니다"

func finish() -> void:
	print("BOUND_WATERS_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, ran, "bound blessing waters in the bag, warehouse, 자동 보관 and on the floor of actual Main")))
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	symbols = SYMBOLS.new()
	if DisplayServer.get_name() == "headless": root.size = Vector2i(1280, 720)
	if PRESENCE.definitions():
		if await enter():
			ran = true
			await with_pack()
			await leave()
	else: await without_pack()
	finish()

func clear() -> void:
	w.mark_ownership_changed()
	for id: int in WATERS.IDS:
		w.inventory.erase(name_of(id))
		for table: Dictionary in [w.item_instances, w.warehouse.instances]:
			for uid: String in WATERS.entries(table, name_of(id)): table.erase(uid)
	w.warehouse.stacks.clear()

func state() -> PackedByteArray:
	return var_to_bytes([w.inventory, w.item_instances, w.warehouse.snapshot(), w.inventory_automation.state, w.ground_loot.records.size(), FileAccess.get_sha256(w.save_path())])

func said() -> String:
	var text: String = str(w.hud.message_label.text)
	w.hud.message_label.text = ""
	return text

func auto_rule(name: String) -> Dictionary:
	return {"name":name,"id":"","keep":0,"identity":w.inventory_automation._identity(name, "")}

func lines_for(plan: Dictionary, name: String) -> int:
	return plan.get("skipped", []).filter(func(line: String) -> bool: return line.begins_with(name + " · ")).size()

func with_pack() -> void:
	check(w._save_game(true) == OK, "saved")
	w.hud.open_warehouse()
	await frames(4)
	var screen: Object = w.hud.transaction_view
	if not check(is_instance_valid(screen) and screen.has_method("rows_for"), "the 창고 opens"): return
	for form: String in ["count","entries"]:
		clear()
		for id: int in BOUNDS:
			if form == "count": w.inventory[name_of(id)] = 3
			else: older(id, 3)
		for id: int in BOUNDS:
			var name: String = name_of(id)
			var label: String = "%s (%s)" % [name, form]
			var uid: String = "" if form == "count" else WATERS.entries(w.item_instances, name)[0]
			var before: PackedByteArray = state()
			said()
			w._warehouse_transfer(name, 1, "deposit", uid)
			check(said() == NO_STORE and state() == before, label + ": one is not stored, with the reason")
			var moved: Dictionary = BATCH.move(w, [{"name":name,"count":3,"instance_id":uid}], 0, "deposit")
			check(moved.moved == 0 and moved.stopped_at == name and said() == NO_STORE and state() == before, label + ": nor by a batch " + str(moved))
			check(not screen.rows_for(true).any(func(row: Dictionary) -> bool: return row.name == name), label + ": 모두 맡기기 does not list it")
			check(not w._drop_inventory_reference(name + ("@@@" + uid if not uid.is_empty() else ""), w.player.global_position, 1) and said() == NO_DROP and state() == before, label + ": it is not dropped, with the reason")
			check(GROUND.quote(w, name).get("message") == NO_DROP, label + ": the count for the floor is not asked")
			check(w.inventory_automation.set_target("deposit", name, "", true).get("ok") == false and state() == before, label + ": 자동 보관 takes no new target of it")
	await automatic()
	await comes_back()
	await unbound()

## A 자동 보관 target chosen before: skipped with its name, never removed.
func automatic() -> void:
	clear()
	var automation: Object = w.inventory_automation
	var large: String = name_of(LARGE)
	w.inventory[large] = 5
	var names: Array[String] = []
	for id: int in BOUNDS: names.append(name_of(id))
	names.append_array(COINS)
	for name: String in names: w.inventory[name] = 4
	for coin: String in COINS: check(w._warehouse_refusal(coin, "deposit", "") == NO_STORE, coin + ": storing it by hand is refused")
	var kept: Dictionary = automation.state.duplicate(true)
	var rules: Array = [auto_rule(large)]
	for name: String in names: rules.append(auto_rule(name))
	automation.state["deposit"] = rules.duplicate(true)
	check(w._save_game(true) == OK, "saved with the older targets")
	var before: PackedByteArray = state()
	var plan: Dictionary = automation.preview("deposit")
	check(plan.get("ok", false) and plan.cart.map(func(row: Dictionary) -> Array: return [row.name, int(row.quantity)]) == [[large, 5]], "자동 보관 takes only the unbound water " + str(plan.get("cart")))
	check(names.all(func(name: String) -> bool: return lines_for(plan, name) == 1), "each of the others is named once " + str(plan.get("skipped")))
	check(state() == before, "looking changes nothing")
	said()
	for turn: int in 30:
		automation.maintenance.tick()
		await process_frame
	check(said() == "" and state() == before, "and nothing is said or done while no run is started")
	var done: Dictionary = automation.execute("deposit", plan.stamp)
	check(done.get("ok", false) and int(w.warehouse.stacks.get(large, 0)) == 5 and int(w.inventory.get(large, 0)) == 0, "the run stores the unbound ones " + str([done, w.warehouse.stacks.get(large), w.inventory.get(large), said()]))
	check(names.all(func(name: String) -> bool: return int(w.inventory.get(name, 0)) == 4 and not w.warehouse.stacks.has(name)), "the others stay in the bag")
	check(automation.state["deposit"] == rules, "every target of the player is still set")
	# A coin an older build stored.
	w.mark_ownership_changed()
	w.warehouse.stacks[COINS[0]] = 50
	w._warehouse_transfer(COINS[0], 50, "withdraw", "")
	check(int(w.inventory[COINS[0]]) == 54 and not w.warehouse.stacks.has(COINS[0]), "%s in the 창고 is taken out (%s)" % [COINS[0], w.inventory.get(COINS[0])])
	automation.state = kept
	for coin: String in COINS: w.inventory.erase(coin)

## What an older build let through.
func comes_back() -> void:
	for form: String in ["count","entries"]:
		clear()
		for id: int in BOUNDS:
			var name: String = name_of(id)
			if form == "count": w.warehouse.stacks[name] = 4
			else: older(id, 4, true)
			check(w._warehouse_refusal(name, "withdraw", "") == "", "%s (%s): may be taken out" % [name, form])
			w._warehouse_transfer(name, 1, "withdraw", "")
			check(int(w.inventory.get(name, 0)) == 1 and int(w.warehouse.stacks.get(name, 0)) == 3, "%s (%s): one comes back" % [name, form])
			said()
			var rest: Dictionary = BATCH.move(w, [{"name":name,"count":3,"instance_id":""}], 0, "withdraw")
			check(int(w.inventory.get(name, 0)) == 4 and not w.warehouse.stacks.has(name) and rest.moved == 1, "%s (%s): and the rest %s" % [name, form, [rest, said(), w.inventory.get(name), w.warehouse.stacks.get(name)]])
			# Entries of an older save stay behind until the next load; the count
			# is what is held (counted_waters_main_test, left_behind).
			w._warehouse_transfer(name, 1, "withdraw", "")
			check(int(w.inventory.get(name, 0)) == 4 and not w.warehouse.stacks.has(name), "%s (%s): nothing more comes out of the empty stack" % [name, form])
	clear()
	for id: int in BOUNDS:
		var name: String = name_of(id)
		w.ground_loot.spawn(name, w.player.global_position, 2, "", {"player_dropped":true,"item_record":symbols.item_record(id)})
		check(await pick_up(name) and int(w.inventory.get(name, 0)) == 2, name + ": two on the floor are picked up")

func unbound() -> void:
	clear()
	for id: int in WATERS.IDS:
		if id in BOUNDS: continue
		var name: String = name_of(id)
		w.inventory[name] = 3
		w._warehouse_transfer(name, 1, "deposit", "")
		check(int(w.inventory[name]) == 2 and int(w.warehouse.stacks.get(name, 0)) == 1, name + ": is stored as before")
		check(w._drop_inventory_reference(name, w.player.global_position, 1) and int(w.inventory[name]) == 1, name + ": is dropped as before")
	# A bound one is still used.
	var bound: String = name_of(BOUND)
	w.inventory[bound] = 2
	var points: int = int(w.growth.state.points)
	await use(bound)
	check(int(w.growth.state.points) == points + 1000 and int(w.inventory[bound]) == 1, "a bound one is used from the bag")

func without_pack() -> void:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "Main without the pack"): return
	await settle_main()
	for id: int in BOUNDS:
		var record: Dictionary = symbols.item_record(id)
		check(not w._warehouse_record_deposit_blocked(record) and GROUND.source_droppable(record), "%s: without the original rows nothing is refused" % record.name)
	w.queue_free()
	await frames(3)
