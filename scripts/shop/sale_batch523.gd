extends RefCounted
## Several of the player's items sold to a merchant at once: every line is
## quoted again as a single sale is, and all of it is paid in one save. One
## refused line refuses the whole sale. A line is {name, id, quantity, route}
## with the route Sellable.decide gave ("original" or "existing").
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const Sellable = preload("res://scripts/shop/sellable523.gd")
const HELD_TRADE = preload("res://scripts/quests/quest_held_trade523.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const LIMIT: int = 9007199254740991

## An owned item as the bag names it: "+N", the blessing, then its own name.
static func label(world: Node, name: String, id: String) -> String:
	var entry: Dictionary = world.item_instances.get(id, {})
	var record: Dictionary = entry.get("record", {})
	if record.is_empty(): record = world._find_catalog_item_record(name)
	var shown: String = IDENTITY.display_name(record, name)
	var blessing: String = {2:"축복받은 ", 3:"저주받은 "}.get(world.source_shop.owned_bless(record, entry), "")
	if not blessing.is_empty() and not shown.contains(blessing.strip_edges()): shown = blessing + shown
	var level: int = int(entry.get("level", 0))
	return ("+%d " % level if level > 0 else "") + shown

## {ok, payment, lines (with unit and payment)} or the first refused line.
static func quote(world: Node, lines: Array, diamonds: RefCounted) -> Dictionary:
	if lines.is_empty(): return {"ok":false, "reason":"판매할 아이템이 없습니다"}
	var priced: Array = []
	var total: int = 0
	var asked: Dictionary = {}
	var seen: Dictionary = {}
	for line: Dictionary in lines:
		var name: String = str(line.name)
		var id: String = str(line.id)
		var quantity: int = int(line.quantity)
		if seen.has([name, id]) or name.begins_with(HELD_TRADE.PREFIX): return _refused(world, line, "따로 판매해야 하는 아이템입니다")
		seen[[name, id]] = true
		var decision: Dictionary = Sellable.decide(world, line.row, diamonds)
		if not decision.ok: return _refused(world, line, str(decision.reason))
		if decision.route != line.route: return _refused(world, line, "판매 조건이 변경되었습니다")
		if decision.route == "existing":
			var barred: String = _barred(world, name, id)
			if not barred.is_empty(): return _refused(world, line, barred)
		var answer: Dictionary = world.source_shop.sale_quote(name, quantity, id) if decision.route == "original" else world.inventory_automation.sale_quote(name, quantity, id, world.inventory, world.item_instances, int(world.gold), false)
		if not answer.get("ok", false): return _refused(world, line, str(answer.get("reason", "판매할 수 없는 아이템입니다")))
		asked[name] = int(asked.get(name, 0)) + quantity
		if int(asked[name]) > int(world.inventory.get(name, 0)): return _refused(world, line, "판매할 수량이 부족합니다")
		if total > LIMIT - int(world.gold) - int(answer.payment): return _refused(world, line, "판매 금액 범위 초과")
		total += int(answer.payment)
		priced.append(line.merged({"payment":int(answer.payment)}, true))
	return {"ok":true, "payment":total, "lines":priced}

## Sells `lines` when they still cost `payment`.
static func sell(world: Node, lines: Array, payment: int, diamonds: RefCounted) -> Dictionary:
	var shop: RefCounted = world.source_shop
	var started: Dictionary = shop._start()
	if not started.ok: return started
	shop._busy = false # As sale_quote_internal: the quote refuses a running trade.
	var plan: Dictionary = quote(world, lines, diamonds)
	if not plan.ok: return plan
	if int(plan.payment) != payment: return {"ok":false, "reason":"판매 조건이 변경되었습니다. 다시 확인하세요"}
	shop._busy = true
	var inventory: Dictionary = world.inventory.duplicate()
	var instances: Dictionary = shop._staged_table()
	var extra: Dictionary = {}
	var requests: Array = []
	for line: Dictionary in lines:
		if not world.item_instances.get(line.id, {}).has(STACK.RECEIPT): continue
		var owned: Dictionary = STACK.proof(world, line.id)
		requests.append({"physical_id":line.id, "quantity":int(line.quantity), "expected_quantity":owned.remaining, "expected_remaining":int(owned.remaining) - int(line.quantity), "source_native_stack_receipt":owned.receipt.duplicate(true)})
	if not requests.is_empty():
		var debit: Dictionary = STACK.stage_debit(world, requests, true)
		if not debit.get("ok", false):
			shop._busy = false
			return {"ok":false, "reason":str(debit.get("reason", debit.get("message", "아이템 수량을 확인할 수 없습니다")))}
		inventory = debit.overrides.inventory
		instances = debit.overrides.item_instances
		extra["consumable_state"] = debit.overrides.consumable_state
	for line: Dictionary in lines:
		if world.item_instances.get(line.id, {}).has(STACK.RECEIPT): continue
		inventory[line.name] = int(inventory.get(line.name, 0)) - int(line.quantity)
		if not str(line.id).is_empty(): instances.erase(line.id)
	for line: Dictionary in lines: if int(inventory.get(line.name, 0)) <= 0: inventory.erase(line.name)
	var result: Dictionary = shop._commit(shop.export_state(), inventory, int(world.gold) + payment, instances, int(world.next_item_instance_id), extra)
	if result.ok: result.merge({"payment":payment, "lines":plan.lines, "reason":"판매 완료 %d건 · %d 아데나" % [lines.size(), payment]})
	return result

## What the single sale of the older route also refuses (world._sell_shop_item).
static func _barred(world: Node, name: String, id: String) -> String:
	var record: Dictionary = world._find_catalog_item_record(name)
	if world.item_instances.get(id, {}).has(STACK.TOKEN_RANK) or record.get("monsterbook_source_item", false) or world.protection523.managed(record): return "상인이 매입하지 않는 아이템입니다"
	return str(world.expedition_local.transfer_restriction(name, "sell"))

static func _refused(world: Node, line: Dictionary, reason: String) -> Dictionary:
	return {"ok":false, "reason":"%s · %s" % [label(world, str(line.name), str(line.id)), reason]}
