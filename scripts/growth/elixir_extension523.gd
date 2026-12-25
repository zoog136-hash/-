extends RefCounted
## The original 523 extension of the elixir limit (35 to 45 a character):
## - ElixirExtendCost: one row per step, its currency, cost, success chance
##   (of 1,000,000) and the count after a success (+1 each, 10 steps);
## - ElixirStatExtend: by how much a step raises the maximum of a stat
##   (ConstantData 282 MaxStatValue). A row is the whole raise at that step,
##   not one more part of a sum: the update notice of 2021-07-07 lists
##   50 without extension, 51 at steps 1-4, 52 at 5-8 and 53 at 9-10
##   (https://lineagem.plaync.com/board/update/view?articleId=60e4fefc29dc5c0001a58f16).
##   The same notice: from 35 used elixirs on, steps 1-3 cost adena and 4-10
##   퓨어 엘릭서, a success adds 1, a failure only spends the cost.
## Its rows for the stats 7 and 8 (Life, Death) stay unused: an ordinary elixir
## of this game raises the six base stats only.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const QUEST_CONSUME = preload("res://scripts/quests/quest_reward_consumption.gd")
const MAX_STEPS: int = 10
const CHANCE_SCALE: int = 1000000
const ADENA: int = 1
const ITEM_UNIT: int = 4
const STAT_IDS: Dictionary = {"STR":1, "INT":2, "WIS":3, "DEX":4, "CON":5, "CHA":6}
static var _steps: Dictionary = {}
static var _raises: Dictionary = {}
static var _generation: int = -1

static func _read() -> void:
	if _generation == SOURCE.cache_generation(): return
	_steps = {}
	_raises = {}
	if not SOURCE.not_installed():
		for row: Dictionary in SOURCE.rows("ElixirExtendCost"):
			_steps[int(row.BeforeExtendPoint)] = {"after":int(row.AfterExtendPoint), "currency":int(row.CurrencyID), "cost":int(row.Cost), "chance":int(row.Probability)}
		for row: Dictionary in SOURCE.rows("ElixirStatExtend"):
			_raises[Vector2i(int(row.ElixirExtendPoint), int(row.StatID))] = int(row.StatMaxPoint)
	_generation = SOURCE.cache_generation()

## {after, currency, cost, chance} of the next step; {} after the last one or
## without the original pack.
static func step(extension: int) -> Dictionary:
	_read()
	return _steps.get(extension, {})

static func stat_raise(extension: int, stat_name: String) -> int:
	if extension <= 0: return 0
	_read()
	return int(_raises.get(Vector2i(extension, int(STAT_IDS.get(stat_name, 0))), 0))

## The ItemClass that pays a currency (CurrencyUnitClass); 0 for adena.
static func material_id(currency: int) -> int:
	if currency == ADENA: return 0
	for row: Dictionary in SOURCE.rows("CurrencyUnitClass"):
		if int(row.CurrencyID) == currency and int(row.UnitID) == ITEM_UNIT and not bool(row.ForGive): return int(row.ClassID)
	return -1

## Units of one original item the bag can spend: stacks with a receipt, and
## the units an older save counts under the item's name only. Locked ones stay.
static func held(world: Node, item_id: int) -> Dictionary:
	var name_value: String = str(world.source_item_record(item_id).get("name", ""))
	var result: Dictionary = {"name":name_value, "stacks":[], "plain":0, "total":0}
	if name_value.is_empty(): return result
	var claimed: int = 0
	var uids: Array = world.item_instances.keys()
	uids.sort()
	for uid: String in uids:
		var entry: Variant = world.item_instances[uid]
		if not entry is Dictionary: continue
		var receipted: bool = false
		for kind: String in [STACK.RECEIPT, "quest_reward_receipt"]:
			var receipt: Variant = entry.get(kind)
			if receipt is Dictionary and STACK.whole(receipt.get("item_class_id")) == item_id: receipted = true
		var owned: Dictionary = STACK.material_owned(world, uid) if receipted else {}
		if entry.get("name") == name_value:
			# An entry this check cannot read leaves no nameless remainder.
			if owned.is_empty(): claimed = int(world.inventory.get(name_value, 0))
			else: claimed += int(owned.remaining)
		if owned.is_empty() or world._item_locked(str(owned.inventory_key)) or world._item_locked(str(owned.inventory_key), uid): continue
		result.stacks.append({"uid":uid, "owned":owned})
		result.total += int(owned.remaining)
	if not world._item_locked(name_value): result.plain = maxi(0, int(world.inventory.get(name_value, 0)) - claimed)
	result.total += result.plain
	return result

## The staged save parts after paying `cost` units; {} plus an error text.
static func pay(world: Node, item_id: int, cost: int) -> Dictionary:
	var owned: Dictionary = held(world, item_id)
	if owned.total < cost: return {"ok":false, "reason":"재화가 부족합니다"}
	var need: int = cost
	var requests: Array = []
	for stack: Dictionary in owned.stacks:
		var amount: int = mini(need, int(stack.owned.remaining))
		if amount <= 0: break
		requests.append({"physical_id":stack.uid, "quantity":amount, "expected_quantity":stack.owned.remaining,
			"expected_remaining":int(stack.owned.remaining) - amount,
			("quest_reward_receipt" if stack.owned.ownership_kind == "quest" else STACK.RECEIPT):stack.owned.receipt.duplicate(true)})
		need -= amount
	var paid: Dictionary = STACK.stage_owned_debits(world, requests)
	if not paid.get("ok", false): return paid
	if need > 0:
		var bag: Dictionary = paid.overrides.inventory
		bag[owned.name] = int(bag[owned.name]) - need
		if int(bag[owned.name]) == 0: bag.erase(owned.name)
	if not paid.quest_step.is_empty() and not QUEST_CONSUME.matches_payload(world, paid.quest_step, paid.overrides): return {"ok":false, "reason":"재화 수량을 확인할 수 없습니다"}
	return paid
