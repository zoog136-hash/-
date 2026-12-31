extends RefCounted
## 회상의 촛불 #1122 (ItemCategory 89 StatInitializerMeterial, "사용 시 스탯
## 초기화 (요정 클래스는 속성 변경 가능)"): one candle puts the six base stats
## back to the class's own Class.InitStat* values and returns every invested
## point as 보너스 스탯, in one save. Elixir points are returned with the
## others: the original elixir help says "엘릭서를 복용하여 스탯 투자를 할 수
## 있으며 … 투자한 스탯은 회상의 촛불 아이템으로 초기화할 수 있습니다". The number
## of elixirs drunk and the raised stat maximum stay. Points are the base stats
## above the class values, so a save from before this rule loses none.
## The 요정 property change keeps its own owner (spell_group_conversion), which
## takes a candle as its original payment.
const CANDLE: int = 1122
const CATEGORY: int = 89
const STATS: Array[String] = ["str","dex","con","int","wis","cha"]
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const CLASSES = preload("res://scripts/characters/class_catalog.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const TITLE := "스탯 초기화"
const ELEMENT := "속성 변경"
const NOTHING := "초기화 가능한 스탯이 없습니다."
const NO_CANDLE := "회상의 촛불이 부족합니다."
const LOCKED := "스탯 초기화에 필요한 아이템이 잠겨있어 사용되지 않습니다."

static func handles(record: Dictionary) -> bool:
	return record.get("source_m_native_item") == true and int(record.get("source_item_class_id", 0)) == CANDLE

## {"base": {"str": ...}, "points": n}: the class values and what the reset
## returns; {} when the original class row is not available.
static func quote(world: Node) -> Dictionary:
	var row: Dictionary = {}
	for id: int in CLASSES.JOB_NAMES:
		if CLASSES.JOB_NAMES[id] == str(world.job_class): row = SOURCE.row("Class", id)
	var base: Dictionary = {}
	var points: int = 0
	for stat: String in STATS:
		var value: Variant = row.get(CLASSES.STAT_FIELDS[stat])
		if not STACK.integer(value) or int(value) < 1: return {}
		base[stat] = int(value)
		points += int(world.get(stat + "_stat")) - int(value)
	return {"base":base, "points":points}

## An unlocked candle in the bag: {"uid": ...}, or {"reason": ...}.
static func candle(world: Node) -> Dictionary:
	var locked: bool = false
	for uid: Variant in world.item_instances:
		var entry: Variant = world.item_instances[uid]
		if not entry is Dictionary or not entry.get("record") is Dictionary or not handles(entry.record): continue
		if world._item_locked(str(entry.name), str(uid)): locked = true
		elif _held(world, str(uid)) > 0: return {"uid":str(uid)}
	# A stack an older save holds under its name only gets its receipt first.
	var record: Dictionary = world.source_item_record(CANDLE)
	if not record.is_empty() and int(world.inventory.get(record.get("name", ""), 0)) > 0:
		if world._item_locked(str(record.name)): locked = true
		else:
			var adopted: Dictionary = STACK.adopt_plain_balance(world, str(record.name), record)
			if adopted.get("ok", false): return {"uid":str(adopted.id)}
	return {"reason":LOCKED if locked else NO_CANDLE}

static func _held(world: Node, uid: String) -> int:
	return int(STACK.proof(world, uid).get("remaining", 0))

static func _blocked(world: Node) -> String:
	if STACK.busy or world.hp <= 0 or world.death_recovery.blocked() or not world._patch523_item_allowed() or world._option_awakening_busy(): return "현재 사용할 수 없습니다 · 회상의 촛불 보존"
	return ""

## The bag's use of a candle. A 요정 first chooses what it is used for.
static func use_item(world: Node, uid: String) -> void:
	if world.job_class != "요정" or world.spell_group_conversion.candidates().is_empty():
		_show(world, open(world, uid))
		return
	if uid.is_empty() or _held(world, uid) < 1 or world._item_locked(str(world.item_instances[uid].name), uid):
		var found: Dictionary = candle(world)
		if not found.has("uid"):
			world.hud.show_message(str(found.reason))
			return
		uid = found.uid
	world.consumable_service._select_option("회상의 촛불", [TITLE, ELEMENT] as Array[String], "candle", false, func(choice: String) -> void:
		if choice == ELEMENT: world.hud.open_spell_group_conversion()
		else: _show(world, open(world, uid)))

static func _show(world: Node, result: Dictionary) -> void:
	if not result.ok: world.hud.show_message(str(result.reason))

## The review; `done` runs after a reset. Nothing is spent before 확인.
static func open(world: Node, uid: String = "", done: Callable = Callable()) -> Dictionary:
	var blocked: String = _blocked(world)
	if not blocked.is_empty(): return {"ok":false, "reason":blocked}
	var plan: Dictionary = quote(world)
	if plan.is_empty(): return {"ok":false, "reason":"원본 직업 능력치를 확인할 수 없습니다 · 회상의 촛불 보존"}
	if plan.points < 1: return {"ok":false, "reason":NOTHING}
	if uid.is_empty() or _held(world, uid) < 1:
		var found: Dictionary = candle(world)
		if not found.has("uid"): return {"ok":false, "reason":found.reason}
		uid = found.uid
	elif world._item_locked(str(world.item_instances[uid].name), uid): return {"ok":false, "reason":LOCKED}
	world.hud.confirm_action(TITLE, "회상의 촛불 1개를 사용해 투자한 스탯을 초기화합니다.\n돌려받는 보너스 스탯 %d" % plan.points, "초기화", func(_count: int) -> void:
		var result: Dictionary = commit(world, uid, plan)
		world.hud.show_message(str(result.reason))
		if result.ok and done.is_valid(): done.call())
	return {"ok":true, "points":plan.points}

## Spends the candle and returns the points in one save; a refused save or a
## changed state changes nothing.
static func commit(world: Node, uid: String, reviewed: Dictionary) -> Dictionary:
	var blocked: String = _blocked(world)
	if not blocked.is_empty(): return {"ok":false, "reason":blocked}
	var plan: Dictionary = quote(world)
	var owned: Dictionary = STACK.proof(world, uid)
	if plan.is_empty() or plan != reviewed or plan.points < 1 or owned.is_empty(): return {"ok":false, "reason":"상태가 바뀌었습니다 · 회상의 촛불을 다시 사용하세요"}
	if world._item_locked(str(owned.record.name), uid): return {"ok":false, "reason":LOCKED}
	var original: Dictionary = DROPS.item_definition(owned.record).get("original_item", {})
	if not handles(owned.record) or int(original.get("CategoryID", 0)) != CATEGORY or original.get("TestItem") != false: return {"ok":false, "reason":"회상의 촛불 원본을 확인할 수 없습니다 · 아이템 보존"}
	var problem: String = preload("res://scripts/loot/patch523_item_use.gd").eligibility(world, owned.record)
	if not problem.is_empty(): return {"ok":false, "reason":problem}
	var paid: Dictionary = STACK.stage_debit(world, [{"physical_id":uid, "quantity":1, "expected_quantity":owned.remaining,
		"expected_remaining":int(owned.remaining) - 1, "source_native_stack_receipt":owned.receipt}])
	if not paid.get("ok", false): return {"ok":false, "reason":"회상의 촛불 수량 확인 실패 · 아이템 보존"}
	# A stat put back may take its elixirs again.
	world.consumable_service.clear_elixir_stats(paid.overrides.consumable_state)
	# The save writes the live base stats, points, HP and MP: they are set for
	# this one write and put back when it is refused.
	var before: Dictionary = {"stat_points":world.stat_points, "hp":world.hp, "mp":world.mp}
	for stat: String in STATS: before[stat + "_stat"] = world.get(stat + "_stat")
	for stat: String in STATS: world.set(stat + "_stat", plan.base[stat])
	world.stat_points += plan.points
	world.hp = mini(world.hp, world._effective_max_hp())
	world.mp = mini(world.mp, world._effective_max_mp())
	if STACK.sealed_save(world, paid.overrides) != OK:
		for key: String in before: world.set(key, before[key])
		return {"ok":false, "reason":"스탯 초기화 저장 실패 · 스탯과 회상의 촛불 보존"}
	world.inventory = paid.overrides.inventory
	world.item_instances = paid.overrides.item_instances
	world.consumable_service.import_state(paid.overrides.consumable_state)
	STACK.clear_proof_cache()
	world.deferred_save.cancel()
	world.hud.refresh_inventory(world.inventory)
	world._update_hud("stat_reset523.commit")
	return {"ok":true, "points":plan.points, "reason":"스탯 초기화 완료 · 보너스 스탯 +%d" % plan.points}
