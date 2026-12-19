extends "res://tests/skill_material_engraved_main_test.gd"
## 혈맹 상인 on the actual Main without a clan (user list 2026-11-30 D
## "혈맹 상인: 혈맹 레벨 제한 및 조건 삭제, 구매 가능하게").
## User decision: the original MerchantGoods clan columns (ClanLevelMin,
## LimitMinClanLevel, DaysAfterClanJoin, LimitDaysAfterClanJoin,
## LimitClanMemberRank = 혈맹 레벨·가입·군주) are not read on a 혈맹 상인's rows;
## the currency, the price and the item's own class / level limits stay
## original. Every other merchant keeps reading them.
## With the real 523 pack (--source523-pack, original UI pack): a character
## without a clan opens each placed 혈맹 상인 with a screen touch, buys every
## eligible sale row with the original Store_All row tap -> keypad 1 -> 확 인,
## checks the active class's visible books and a direct purchase refusal, and reads
## and learns a bought skill book with two touches on its bag slot. Without
## the pack (CI) the waiver and the other merchants' clan reading are checked
## on the rule itself. Everything written under user:// is put back.
const RUNTIME := preload("res://scripts/shop/source523_shop_runtime.gd")
const SUPPLY := preload("res://scripts/loot/patch523_item_inventory.gd")
const CLAN := preload("res://scripts/clan523/clan523.gd")
const COORD := preload("res://scripts/maps/world_coordinates.gd")
const CLAN_KEYS: Array[String] = ["ClanLevelMin","LimitMinClanLevel","DaysAfterClanJoin","LimitDaysAfterClanJoin","LimitClanMemberRank"]
const BOOK_JOBS := {3531: ["기사"], 3311: ["요정", "마법사"], 3651: ["군주"], 13214: ["총사"]}
var rows_seen: Array = []

func run() -> void:
	snapshot_user("user://")
	_rules()
	root.size = Vector2i(2408,1080)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world,"기사"),"normal Main entry"):
		await frames(10)
		var ctl: Variant = world.hud.get("original_main_ui_controller")
		var runtime: Variant = world.get("source_shop")
		pack_mode = is_instance_valid(ctl) and ctl.get("_pack") != null and runtime != null and runtime.npc_definitions.problem.is_empty() and not runtime.npc_definitions.loaded_sha256.is_empty()
		metrics["pack_mode"] = pack_mode
		if pack_mode: await _pack_route()
	print("CLAN_MERCHANT_PURCHASE_METRICS ",JSON.stringify(metrics))
	print("CLAN_MERCHANT_PURCHASE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack_mode":pack_mode}, pack_mode, "혈맹 상인 Store_All purchases")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _rules() -> void:
	check(RUNTIME.clan_conditions_waived("린 · 기란 혈맹 상인"),"a 혈맹 상인 label waives the original clan columns")
	check(not RUNTIME.clan_conditions_waived("무기 방어구 상인 배틀 사이드") and not RUNTIME.clan_conditions_waived(""),"other merchants keep them")
	var clan = CLAN.new()
	check(not clan.merchant_gate({"ClanLevelMin":3,"LimitMinClanLevel":3}).get("ok",true),"the clan reading itself still refuses a clan-level row without a clan")
	check(not clan.merchant_gate({"LimitClanMemberRank":true}).get("ok",true),"and a 군주·rank row")

## --- Real pack ---------------------------------------------------------------

func _clan_merchant_spawns() -> Array:
	var runtime = world.source_shop
	var out: Array = []
	var seen: Dictionary = {}
	for npc: Dictionary in world.field_map.data.get("npc_spawn",[]):
		if not "shop" in npc.get("source523_actions",[]): continue
		var class_id: int = int(npc.get("source523_earth_object_class_id",0))
		var merchants: Array[int] = preload("res://scripts/ui/original_ui/source_main_store_window.gd").merchants_for(runtime.npc_definitions.records,class_id)
		for merchant: int in merchants:
			if RUNTIME.clan_conditions_waived(runtime.npc_label(merchant)) and not seen.has(class_id):
				seen[class_id] = true
				out.append(npc)
	return out

## A screen touch on the merchant (the player stands beside it).
func _open_by_touch(npc: Dictionary) -> Object:
	var hud: Node = world.hud
	var ctl: Variant = hud.original_main_ui_controller
	var open: Object = ctl.get("_store_window")
	if open != null and open.is_open(): open.close()
	hud._close_workspace()
	await frames(2)
	var at: Vector2 = COORD.array_vector(npc.position)
	world.player.global_position = at + Vector2(40,0)
	world.player.clear_click_path()
	for wait: int in 90:
		await process_frame
		var point: Vector2 = COORD.world_to_screen(root,at+Vector2(0,-28))
		if root.get_visible_rect().grow(-60).has_point(point) and COORD.world_to_screen(root,world.player.global_position).distance_to(root.get_visible_rect().get_center()) < 260.0: break
	for attempt: int in 3:
		# A drawn pixel of the NPC body (displayed_body_pick, 4b355077).
		await tap(preload("res://tests/npc_touch_point.gd").screen_point(root,world,npc))
		await frames(6)
		var window: Object = ctl.get("_store_window")
		if window != null and window.is_open(): return window
	return null

## Row tap -> keypad 1 -> 확 인 at the open store; "" or the refusal.
func _buy_row(window: Object, index: int) -> Dictionary:
	var list: Object = window.get("_list")
	var viewport: Rect2 = root.get_visible_rect()
	var tapped: bool = false
	for scroll: int in 80:
		await frames(1)
		if not is_instance_valid(list.content) or list.content.get_child_count() == 0: break
		# The list's own visible band: the first row's place when the list is
		# at its top, and the next three rows (inside the ListView clip).
		var scale_y: float = absf((list.content as Node2D).get_global_transform_with_canvas().get_scale().y)
		var first: Vector2 = button_point(routable_button(_slot_root(list.content.get_child(0))))
		var top_y: float = first.y - ((list.content as Node2D).position.y - float(list.top)) * scale_y
		var row_h: float = 82.0 * scale_y
		# b378103d8 (2026-12-07): goods rows are built only as far as the list
		# has been revealed, so a row below the first screen has no node until
		# the list is dragged up to it (as a player scrolls).
		if index >= list.content.get_child_count():
			if not first.is_finite(): break
			var reveal: Vector2 = Vector2(first.x, top_y + row_h * 2.0)
			await drag(reveal, reveal + Vector2(0, -row_h * 2.5))
			continue
		var row: Node = list.content.get_child(index)
		var slot: Node = _slot_root(row) if row != null else null
		var button: Variant = routable_button(slot) if slot != null else null
		var at: Vector2 = button_point(button) if button != null else Vector2.INF
		if at.is_finite() and at.y >= top_y - 4.0 and at.y <= top_y + row_h * 3.0 and viewport.has_point(at):
			for attempt: int in 2:
				await tap(at, 3)
				await frames(2)
				if window.calculator.is_open(): break
			tapped = true
			break
		if not at.is_finite() or not first.is_finite(): break
		var start: Vector2 = Vector2(first.x, top_y + row_h * 2.0)
		var step: float = clampf((top_y + row_h - at.y), -row_h * 2.5, row_h * 2.5)
		await drag(start, start + Vector2(0, step))
	if not tapped: return {"ok":false,"reason":"row_not_reached"}
	if not window.calculator.is_open():
		# Diagnosis only (never counted as a purchase): what the row tap answered.
		var answer: Dictionary = window._buy_requested(index)
		if window.calculator.is_open(): window.calculator.close()
		return {"ok":false,"reason":"keypad:"+JSON.stringify(answer)}
	await tap(keypad_point(window.calculator, "Nd_Keypad/Btn_No_1"), 3)
	await tap(keypad_point(window.calculator, "Btn_Select"), 3)
	await preload("res://tests/shop_purchase523_test.gd").confirm_cart(self,window)
	await frames(4)
	var bought: Dictionary = window.get("last_purchase")
	if window.calculator.is_open(): window.calculator.close()
	return bought if bought is Dictionary else {"ok":false,"reason":"no_purchase"}

func _is_book(name: String) -> bool:
	var record: Dictionary = world._find_catalog_item_record(name)
	for id: String in world.item_instances:
		if str(world.item_instances[id].get("name","")) == name and world.item_instances[id].get("record") is Dictionary: record = world.item_instances[id].record; break
	return preload("res://scripts/loot/current523_native_stack.gd").profile(record).get("kind","") == "skill_book" or str(record.get("source","")) == "twilight-shop523-book"

## Jobs this run buys on (--clan-merchant-jobs=기사,군주 ...; default all).
func _jobs() -> Array:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--clan-merchant-jobs="): return Array(arg.trim_prefix("--clan-merchant-jobs=").split(",",false))
	return Array(world.JOB_CLASS_ORDER)

func _check_clan_book_rows(window: Object, job: String) -> void:
	if not 91 in window.get("_merchants"): return
	var listed: Array = window.goods().map(func(good: Dictionary) -> int: return int(good.id))
	var hidden_id: int = 0
	for id: int in BOOK_JOBS:
		var allowed: bool = job in BOOK_JOBS[id]
		check(listed.has(id) == allowed, "clan skill book #%d visibility as %s" % [id, job])
		if not allowed: hidden_id = id
	check(listed.has(23164) and listed.has(3291), "shared spell book and generic scroll are listed as " + job)
	var runtime = world.source_shop
	_fund(runtime, hidden_id)
	var snapshot: PackedByteArray = var_to_bytes([world.inventory, world.item_instances, world.gold, runtime.export_state()])
	var path: String = world.save_path()
	var saved_sha: String = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	var quote: Dictionary = runtime.quote_merchant(hidden_id, 1)
	var bought: Dictionary = runtime.buy_merchant(hidden_id, 1, RUNTIME.Delivery.BAG)
	check(not quote.ok and not bought.ok and str(bought.reason).contains("직업 조건"), "hidden book purchase is refused by job as " + job)
	var after_sha: String = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	check(snapshot == var_to_bytes([world.inventory, world.item_instances, world.gold, runtime.export_state()]) and saved_sha == after_sha, "refusal preserves the bag, currencies, orders and save")

func _pack_route() -> void:
	check(not world.clan523.has_clan(),"the character has no clan")
	var spawns: Array = _clan_merchant_spawns()
	metrics["clan_merchants"] = spawns.map(func(n: Dictionary) -> String: return str(n.name))
	if not check(not spawns.is_empty(),"a 혈맹 상인 is placed in town"): return
	var runtime = world.source_shop
	var merchant_rows: Dictionary = {}
	for row: Dictionary in preload("res://scripts/shop/source523_shop_catalog.gd").session().rows("MerchantGoods"): merchant_rows[int(row.ID)] = row
	# The books' own original level limits (CharacterMinLevel up to 80) stay;
	# the test character is raised to that level (test setup).
	world.level = maxi(int(world.level), 80)
	world._update_hud()
	var totals: Dictionary = {"rows":0,"bought":0,"clan_rows":0,"refused":{}}
	var books: Array = []
	var state: Dictionary = {}
	var started: int = Time.get_ticks_msec()
	for job: String in _jobs():
		if str(world.job_class) != job and not check(QA.enter_game(world,job),"class window switches to "+job): continue
		await frames(4)
		for npc: Dictionary in spawns:
			var window: Object = await _open_by_touch(npc)
			if not check(window != null,"a touch on %s opens the original store as %s" % [str(npc.name),job]): continue
			_check_clan_book_rows(window, job)
			var goods: Array = window.goods().duplicate(true)
			for index: int in goods.size():
				var g: Dictionary = goods[index]
				var key: String = str(g.id)
				if state.get(key,{}).get("ok",false): continue
				var row: Dictionary = merchant_rows.get(int(g.id),{})
				if not state.has(key):
					var clan_row: bool = false
					for column: String in CLAN_KEYS:
						var value: Variant = row.get(column,false)
						if (value is bool and value) or ((value is int or value is float) and int(value) != 0): clan_row = true
					totals.rows += 1
					if clan_row: totals.clan_rows += 1
					state[key] = {"id":g.id,"name":g.name,"clan":clan_row,"ok":false,"reason":"","jobs":[]}
				_fund(runtime, int(g.id))
				var quote: Dictionary = runtime.quote_merchant(int(g.id),1)
				# The row tap shows this same quote's refusal. The visible books
				# still have their own level, prerequisite and repeat rules.
				if not quote.get("ok",false):
					# Keep the reason seen on the book's own class over another
					# class's "직업 조건" refusal.
					var said: String = str(quote.get("reason",""))
					if state[key].reason.is_empty() or not said.contains("직업 조건 불일치"): state[key].reason = said
					continue
				if not window.is_open(): window = await _open_by_touch(npc)
				var bag_before: Dictionary = world.inventory.duplicate()
				var bought: Dictionary = await _buy_row(window, index)
				state[key].ok = bought.get("ok",false)
				state[key].reason = str(bought.get("reason",""))
				state[key].jobs.append(job)
				if bought.get("ok",false):
					totals.bought += 1
					var gained: Array = []
					for item: Variant in world.inventory:
						if int(world.inventory[item]) > int(bag_before.get(item,0)): gained.append(str(item))
					state[key]["gained"] = gained
					for item: String in gained:
						if job == "기사" and _is_book(item) and books.size() < 8: books.append({"row":g,"gained":[item]})
			window.close()
			await frames(2)
		# Read every book bought on this class (two touches on its bag slot);
		# a row that needed one of them as its 선행 스킬 is bought afterwards.
		var learned_here: Array = []
		for key: String in state:
			if job in state[key].jobs and state[key].ok:
				for item: String in state[key].get("gained",[]):
					if _is_book(item) and int(world.inventory.get(item,0)) > 0 and await _read_book(item): learned_here.append(item)
		metrics["learned_"+job] = learned_here.size()
		var waiting: Array = state.keys().filter(func(k: String) -> bool: return not state[k].ok and str(state[k].reason).begins_with("선행 스킬"))
		if not learned_here.is_empty() and not waiting.is_empty():
			for npc: Dictionary in spawns:
				var window: Object = await _open_by_touch(npc)
				if window == null: continue
				var goods: Array = window.goods().duplicate(true)
				for index: int in goods.size():
					var key: String = str(goods[index].id)
					if not waiting.has(key): continue
					_fund(runtime, int(goods[index].id))
					var quote: Dictionary = runtime.quote_merchant(int(goods[index].id),1)
					if not quote.get("ok",false): state[key].reason = str(quote.get("reason","")); continue
					var bought: Dictionary = await _buy_row(window, index)
					state[key].ok = bought.get("ok",false)
					state[key].reason = str(bought.get("reason",""))
					state[key].jobs.append(job)
					if bought.get("ok",false): totals.bought += 1
				window.close()
				await frames(2)
		metrics["elapsed_ms_"+job] = Time.get_ticks_msec() - started
	for key: String in state:
		var entry: Dictionary = state[key]
		rows_seen.append(entry)
		if not entry.ok:
			totals.refused[entry.reason] = int(totals.refused.get(entry.reason,0)) + 1
			check(not entry.reason.contains("혈맹"),"row %s %s is not refused for a clan condition: %s" % [key,str(entry.name),entry.reason])
	metrics["totals"] = totals
	metrics["rows"] = rows_seen
	check(totals.clan_rows > 0,"the 혈맹 상인 sells original clan-condition rows")
	check(totals.bought > 0,"the 혈맹 상인 sells to a character without a clan")
	var learned: int = 0
	for job: String in _jobs(): learned += int(metrics.get("learned_"+job,0))
	check(learned > 0,"혈맹 상인 skill books are learned without a clan (%d)" % learned)
	check(not world.clan523.has_clan(),"still no clan after buying and learning")

## Funds the row's original currency (price unchanged) on the test character:
## the currency's original CurrencyUnitClass item, through the shared 523
## supplier when the game owns it as a receipted stack.
func _fund(runtime, id: int) -> void:
	var price: Dictionary = runtime.merchant_price(id)
	if not price.get("ok",false): return
	var need: int = int(price.amount) * 3
	if int(price.unit_id) != 201: return
	var currency: Dictionary = runtime.catalog.currency(int(price.class_id))
	var funded: Array = []
	for source: Dictionary in currency.get("sources",[]):
		if int(source.get("UnitID",0)) != 4: continue
		var class_id: int = int(source.ClassID)
		var binding: Dictionary = runtime._bindings.get("4:%d" % class_id,{})
		if binding.get("gold",false): world.gold = maxi(int(world.gold), need); funded.append("gold"); break
		if not binding.is_empty():
			world.inventory[str(binding.name)] = maxi(int(world.inventory.get(str(binding.name),0)), need); funded.append(str(binding.name)); break
		var native: Dictionary = runtime._native_supply_binding(class_id,1)
		if native.is_empty(): continue
		var have: int = int(world.inventory.get(str(native.name),0))
		if have < need and SUPPLY.commit(world,[{"item_class_id":class_id,"amount":need-have,"bless_raw":1,"enchant":0}],{"kind":"clan_merchant_test"}): funded.append(str(native.name))
		break
	if not metrics.has("funding"): metrics["funding"] = {"currency":int(price.class_id),"sources":currency.get("sources",[]),"funded":funded,"amount":int(price.amount)}

## Two touches on the book's bag slot; true when a skill was learned.
func _read_book(name: String) -> bool:
	var catalog = world.original_skills.catalog
	var before: int = catalog.learned.size()
	if not await open_bag(): return false
	world.hud.refresh_inventory(world.inventory); await frames(2)
	var ref: String = bag_reference(name)
	var at: Vector2 = await bag_point(ref) if not ref.is_empty() else Vector2.INF
	if at.is_finite():
		await tap(at); await frames(2); await tap(at); await frames(4)
	if world.hud.original_inventory_is_open(): world.hud.toggle_inventory()
	await frames(2)
	if catalog.learned.size() <= before: metrics["read_problem_"+name] = str(world.hud.message_label.text)
	return catalog.learned.size() > before
