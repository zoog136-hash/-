extends RefCounted
## The one decision whether an NPC buys an owned item, and how: the merchant's
## list, a tap on it and automatic / schedule sale all ask here. It holds no
## price rule of its own; each answer is the quote the sale itself uses.
## `row` is a bag row {name, instance_id, …}. {ok, route, quote} or {ok:false,
## reason}. route: "diamond" (hero_buyback523), "original" (BuyList,
## source_shop.sale_rule), "existing" (inventory_automation.sale_quote).
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const HELD_TRADE = preload("res://scripts/quests/quest_held_trade523.gd")

## The sale list of a whole bag. What the copy itself decides (lock, worn, quest
## origin) is asked for every row; the rest is the same for equal items (name,
## enhancement, blessing, receipt or token), so `memo` keeps that answer.
static func listed(world: Node, row: Dictionary, diamonds: RefCounted, memo: Dictionary) -> bool:
	var name: String = str(row.get("name", ""))
	var id: String = str(row.get("instance_id", ""))
	if world._item_locked(name) or not id.is_empty() and (world._item_locked(name, id) or world._is_instance_equipped(id)): return false
	var entry: Dictionary = world.item_instances.get(id, {})
	if name.begins_with(HELD_TRADE.PREFIX) or HELD_TRADE.from_quest(world, id): return decide(world, row, diamonds, true).ok
	var key: Array = [name, id.is_empty(), entry.get("level", 0), world.source_shop.owned_bless(entry.get("record", {}), entry), entry.has(STACK.RECEIPT), entry.has(STACK.TOKEN_RANK), row.get("legacy_stack", false)]
	if not memo.has(key): memo[key] = decide(world, row, diamonds, true).ok
	return memo[key]

## `listing`: decide the item only, not the wallet or a running transaction.
static func decide(world: Node, row: Dictionary, diamonds: RefCounted, listing: bool = false) -> Dictionary:
	var name: String = str(row.get("name", ""))
	var id: String = str(row.get("instance_id", ""))
	if world._item_locked(name) or world._item_locked(name, id): return {"ok":false, "reason":"잠긴 아이템은 판매할 수 없습니다"}
	if not id.is_empty() and world._is_instance_equipped(id): return {"ok":false, "reason":"장착 중인 장비는 판매할 수 없습니다"}
	# Quest gear: its own rule (no BuyList row, worn before and enhanced/blessed).
	if not HELD_TRADE.listed(world, row): return {"ok":false, "reason":"" if listing else str(world.source_shop.sale_quote(name, 1, id).get("reason", HELD_TRADE.NO_TRADE))}
	if diamonds != null:
		var gems: Dictionary = diamonds.quote(world, row, 1, listing)
		if not gems.is_empty(): return {"ok":gems.ok, "route":"diamond", "quote":gems, "reason":str(gems.get("reason", ""))}
	# The original buy row first (source523 BuyList), else the existing sale.
	var shop: Object = world.source_shop
	var quote: Dictionary = shop.sale_rule(name, 1, id) if listing else shop.sale_quote(name, 1, id)
	if quote.ok: return {"ok":true, "route":"original", "quote":quote, "reason":""}
	# The existing sale asks the same BuyList price: a known class without a row
	# there needs no second question.
	if int(quote.get("item_class_id", 0)) > 0: return {"ok":false, "reason":str(quote.reason)}
	# Both rows of a mixed original stack use the original buy row.
	if not (row.get("native_stack", false) or row.get("legacy_stack", false) or name.begins_with(HELD_TRADE.PREFIX)):
		var existing: Dictionary = world.inventory_automation.sale_quote(name, 1, id, world.inventory, world.item_instances, 0 if listing else int(world.gold), false)
		if existing.get("ok", false): return {"ok":true, "route":"existing", "quote":existing, "reason":""}
	return {"ok":false, "reason":str(quote.get("reason", "판매할 수 없는 아이템입니다"))}
