extends RefCounted
## Original 523 rows of the 랭킹 window's server and class leaderboards
## (RankLeaderboardType of ContentKey 324 HomeWorldNo): RankBonusSetView
## (rank limit, slot, pictures, name) -> RankBonusSetBonus -> Bonus, and the
## rank buffs RankBuffClass -> BuffClass. Read once; {} without them.
const ROWS := preload("res://scripts/resources/current523_definition_rows.gd")
const PVP := preload("res://scripts/ai_users/rank_source523.gd")
const WEIGHT_RULE := preload("res://scripts/combat/weight_penalty523.gd")
const COUNT_ID := 931 # RankExpMaxCount
const SERVER_BOARD := 2 # ExpPoint
const HOME_WORLD := 324 # ContentKey HomeWorldNo; the others are world and master
const SLOTS := ["Btn_Slot_1", "Btn_Slot_2", "Btn_Slot_3", "Btn_Slot_4"]
## BonusType -> the key an existing receiver reads.
const RECEIVERS := {"Strength":"strFlat", "Dexterity":"dexFlat", "Intelligence":"intFlat", "HPPlus":"hp_flat",
	"PVPDamageReduction":"pvp_damage_reduction", "PVPMeleeAdditionDamage":"pvp_melee_damage",
	"PVPRangeAdditionDamage":"pvp_ranged_damage", "PVPMagicAdditionDamage":"pvp_magic_damage",
	"HPMPRegenOverWeight":"hpmp_regen_over_weight", "AttackAbleOverWeight":"attack_over_weight"}
const RETRY_MS := 5000
static var _read: Dictionary = {}
static var _generation: int = -1
static var _checked_ms: int = -RETRY_MS

## {"count", "server":[view], "classes":{class id:[view]}, "buffs":[buff],
## "class_buff":buff}. view: {"id","max","slot","class_id","name","on","off",
## "values":{key:int},"lines":[text],"unapplied":[text]}; class_id 0 is every
## class. buff: {"max","id","row","name"}.
static func tables() -> Dictionary:
	if not _read.is_empty() and _generation == ROWS.cache_generation(): return _read
	var now: int = Time.get_ticks_msec()
	if _read.is_empty() and now - _checked_ms < RETRY_MS: return {}
	_checked_ms = now
	_read = {}
	if ROWS.not_installed(): return {}
	var found: Dictionary = _tables()
	if found.is_empty(): return {}
	_generation = ROWS.cache_generation()
	_read = found
	return _read

static func _tables() -> Dictionary:
	var count: String = str(ROWS.row("ConstantData", COUNT_ID).get("Value", ""))
	if not count.is_valid_int() or int(count) <= 0: return {}
	var boards: Dictionary = {}
	for row: Dictionary in ROWS.rows("RankLeaderboardType"):
		if int(row.get("ContentKeyID", 0)) == HOME_WORLD: boards[int(row.ID)] = []
	var slots: Dictionary = {}
	for row: Dictionary in ROWS.rows("RankBonusSetSlot"): slots[int(row.ID)] = SLOTS.find(str(row.get("Name", "")))
	var sets: Dictionary = {}
	for row: Dictionary in ROWS.rows("RankBonusSetBonus"):
		var id: int = int(row.get("RankBonusSetID", 0))
		if not sets.has(id): sets[id] = []
		sets[id].append(int(row.get("BonusID", 0)))
	for row: Dictionary in ROWS.rows("RankBonusSetView"):
		var board: int = int(row.get("RankLeaderBoardTypeID", 0))
		if not boards.has(board): continue
		var view: Dictionary = _view(row, slots, sets)
		if view.is_empty(): return {}
		boards[board].append(view)
	var classes: Dictionary = {}
	for board: int in boards:
		boards[board].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.slot < b.slot)
		if board == SERVER_BOARD: continue
		for view: Dictionary in boards[board]:
			if view.class_id > 0: classes[view.class_id] = boards[board]
	var buffs: Array = []
	var class_buff: Dictionary = {}
	for row: Dictionary in ROWS.rows("RankBuffClass"):
		if int(row.get("ContentKeyID", 0)) != HOME_WORLD: continue
		var source: Dictionary = ROWS.row("BuffClass", int(row.get("BuffClassID", 0)))
		if source.is_empty(): return {}
		var buff: Dictionary = {"max":int(row.get("UnderboundRank", 0)), "id":int(source.ID), "row":source, "name":PVP._desc(int(source.get("DescID", 0)))}
		if buff.max > 0: buffs.append(buff)
		else: class_buff = buff
	buffs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.max < b.max)
	if boards.get(SERVER_BOARD, []).is_empty() or classes.is_empty() or buffs.is_empty() or class_buff.is_empty(): return {}
	return {"count":int(count), "server":boards[SERVER_BOARD], "classes":classes, "buffs":buffs, "class_buff":class_buff}

static func _view(row: Dictionary, slots: Dictionary, sets: Dictionary) -> Dictionary:
	var slot: int = int(slots.get(int(row.get("RankBonusSetSlotID", 0)), -1))
	var bonuses: Array = sets.get(int(row.get("RankBonusSetID", 0)), [])
	if slot < 0 or bonuses.is_empty() or int(row.get("MaxEffectiveRank", 0)) <= 0: return {}
	var view: Dictionary = {"id":int(row.ID), "max":int(row.MaxEffectiveRank), "slot":slot, "class_id":int(row.get("ClassID", 0)),
		"name":PVP._desc(int(row.get("DescID", 0))), "on":int(row.get("OnIconAssetID", 0)), "off":int(row.get("OffIconAssetID", 0)),
		"values":{}, "lines":[], "unapplied":[]}
	for id: int in bonuses:
		var bonus: Dictionary = ROWS.row("Bonus", id)
		var type: Dictionary = ROWS.row("BonusType", int(bonus.get("BonusTypeID", 0)))
		if type.is_empty(): return {}
		var value: int = int(bonus.get("Value", 0))
		var text: String = _line(type, value)
		if type.get("Name") == WEIGHT_RULE.FREE_BONUS: text = WEIGHT_RULE.shown(text)
		view.lines.append(text)
		var key: String = str(RECEIVERS.get(str(type.get("Name", "")), ""))
		if not key.is_empty() and int(bonus.get("BonusApplicationTypeID", 0)) == 0: view.values[key] = int(view.values.get(key, 0)) + value
		else: view.unapplied.append(text)
	return view

## A yes/no bonus is its name alone ("무게 50% 이상일 때 HP/MP 자연 회복").
static func _line(type: Dictionary, value: int) -> String:
	var unit: Dictionary = ROWS.row("Unit", int(ROWS.row("UIUnit", int(type.get("UnitID", 0))).get("UnitID", 0)))
	return PVP._desc(int(type.get("DescID", 0))) if str(unit.get("Name", "")) == "TrueFalse" else PVP._line(type, value)
