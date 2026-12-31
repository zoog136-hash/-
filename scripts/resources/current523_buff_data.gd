extends RefCounted
## Original buff relationships for existing item/spell data readers only.
## No timer, probability, status, priority or replacement behavior is executed.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const BONUSES = preload("res://scripts/resources/current523_bonus_data.gd")

static func _integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value) == floorf(float(value)) and absf(float(value)) <= 9007199254740991.0

static func _reference(blockers: Array[String], table: String, value: Variant) -> Dictionary:
	if not _integer(value) or float(value) < 0:
		blockers.append("invalid_source_reference:"+table)
		return {}
	var row: Dictionary = SOURCE.row(table,int(value))
	if row.is_empty(): blockers.append("missing_source_reference:"+table+":"+str(int(value)))
	return row

static func _fields(row: Dictionary, names: Array[String]) -> Dictionary:
	var result: Dictionary = {}
	for field: String in names:
		if row.has(field): result[field] = row[field]
	return result

static func _status(detail: Dictionary, blockers: Array[String]) -> Dictionary:
	if detail.get("type",{}).get("Name") != "StatusEffectID" or detail.get("unit",{}).get("Name") != "StatusEffectID": return {}
	var value: Variant = detail.get("bonus",{}).get("Value")
	if not _integer(value) or float(value) < 0:
		blockers.append("invalid_source_reference:StatusEffectAttr.StatusEffectID")
		return {}
	var id: int = int(value)
	return {"id":id,"buff_bonus":detail.get("link",{}),"bonus":detail.get("bonus",{}),
		"attributes":SOURCE.related("StatusEffectAttr","StatusEffectID",id),
		"reference_only":true,"can_execute":false}

static func _invoke(detail: Dictionary, blockers: Array[String]) -> Dictionary:
	if detail.get("type",{}).get("Name") != "InvokeOption": return {}
	# The existing NPC catalog joins this exact bonus through its application
	# target. Its Value is retained as raw probability, never used as an ID.
	var option: Dictionary = _reference(blockers,"InvokeOption",detail.get("bonus",{}).get("BonusApplicationTargetID"))
	var type: Dictionary = _reference(blockers,"InvokeOptionType",option.get("InvokeOptionTypeID")) if not option.is_empty() else {}
	return {"edge":detail,"source":option,"type":type,"reference_only":true,"can_execute":false}

## Reads made a few links at a time before the item that needs them is read
## (describe_step), each handed to one describe() call: buff ID -> results.
static var _ahead: Dictionary = {}
static var _pending: Dictionary = {}

static func forget_ahead() -> void:
	_ahead = {}
	_pending = {}

static func describe(buff_id: int) -> Dictionary:
	if _ahead.has(buff_id):
		var made: Array = _ahead[buff_id]
		var kept: Dictionary = made.pop_back()
		if made.is_empty(): _ahead.erase(buff_id)
		if kept.source == SOURCE.identity(): return kept
	var reading: Dictionary = _begin(buff_id)
	while not _advance(reading): pass
	return reading.result

## Reads this buff ahead for at most about `budget_usec` (resumable); true once
## the next describe() of it only has to take the result.
static func describe_step(buff_id: int, budget_usec: int) -> bool:
	var started: int = Time.get_ticks_usec()
	if _pending.is_empty() or _pending.result.buff_class_id != buff_id or _pending.result.source != SOURCE.identity(): _pending = _begin(buff_id)
	while not _advance(_pending):
		if Time.get_ticks_usec() - started >= budget_usec: return false
	# A missing row names the reader's last problem: that one is read in place.
	if not _pending.result.has("problem"): (_ahead.get_or_add(buff_id, []) as Array).append(_pending.result)
	_pending = {}
	return true

## A read in source order: everything before the bonus links here, then one
## link per _advance(), which ends with the plain fields.
static func _begin(buff_id: int) -> Dictionary:
	var identity: Dictionary = SOURCE.identity()
	var buff: Dictionary = SOURCE.row("BuffClass",buff_id) if buff_id >= 0 and not identity.is_empty() else {}
	var blockers: Array[String] = []
	var result: Dictionary = {
		"kind":"twilight.current523.buff-data.v1","ok":false,
		"reference_only":true,"can_execute":false,"activation_authorized":false,"ownership_authorized":false,
		"buff_class_id":buff_id,"source":identity,"buff_class":buff,"group":{},
		"bonuses":[],"statuses":[],"invokes":[],"lifecycle":{},"conditions":{},
		"test_declaration":{},"blockers":blockers}
	if buff.is_empty():
		blockers.append("source_buff_unavailable")
		result["problem"] = SOURCE.problem()
		return {"result":result,"links":null,"index":0}
	var test: Variant = buff.get("TestBuff")
	result.test_declaration = {"field":"TestBuff","present":buff.has("TestBuff"),"value":test}
	if not buff.has("TestBuff"):
		result.test_declaration = {"field":"TestBuff","status":"not_declared","present":false}
	elif typeof(test) != TYPE_BOOL:
		result.test_declaration["status"] = "invalid"
		blockers.append("source_test_declaration_invalid:BuffClass.TestBuff")
	elif test:
		result.test_declaration["status"] = "declared"
		blockers.append("source_TestBuff_true")
		result["excluded"] = true
	else:
		result.test_declaration["status"] = "declared"
	var exclusion: Dictionary = SOURCE.declared_exclusion("BuffClass",buff)
	if not exclusion.is_empty():
		result["excluded"] = true
		result["declared_exclusion"] = exclusion
		blockers.append("source_declared_dummy:BuffClass")
		return {"result":result,"links":null,"index":0}
	result.group = _reference(blockers,"BuffGroup",buff.get("BuffGroupID"))
	return {"result":result,"links":SOURCE.related("BuffBonus","BuffClassID",buff_id),"index":0}

static func _advance(reading: Dictionary) -> bool:
	if reading.links == null: return true
	var result: Dictionary = reading.result
	var blockers: Array[String] = result.blockers
	if int(reading.index) >= (reading.links as Array).size():
		_finish(result)
		return true
	var link: Dictionary = reading.links[int(reading.index)]
	reading.index = int(reading.index) + 1
	var bonus_id: Variant = link.get("BonusID")
	var detail: Dictionary = {}
	if _integer(bonus_id) and float(bonus_id) >= 0:
		detail = BONUSES.describe(int(bonus_id))
	else:
		detail = {"bonus":{},"type":{},"unit":{},"application_type":{},"ui_units":[],
			"blockers":["invalid_source_reference:Bonus"],"ok":false,"reference_only":true,"can_execute":false}
	detail["link"] = link
	detail["conditions"] = _fields(link,["CharacterLevel","CharacterClass","MinSpellLevel"])
	result.bonuses.append(detail)
	for issue: String in detail.get("blockers",[]):
		blockers.append("BuffBonus:"+str(link.get("ID","unknown"))+":"+issue)
	var status: Dictionary = _status(detail,blockers)
	if not status.is_empty(): result.statuses.append(status)
	var invoke: Dictionary = _invoke(detail,blockers)
	if not invoke.is_empty(): result.invokes.append(invoke)
	return false

static func _finish(result: Dictionary) -> void:
	var buff: Dictionary = result.buff_class
	var blockers: Array[String] = result.blockers
	# These are verbatim fields, not duration, overlap, overwrite or expiry rules.
	result.lifecycle = _fields(buff,["IsImmuneToCancellation","IsImmuneToDead","IsEraseOnTimeEnd","IsAbsoluteTimeBuff",
		"IsEraseOnAttack","IsEraseOnAttacked","IsEraseOnMove","IsEraseOnSpellCastAndShieldIt",
		"IsEraseOnSkillCastAndShieldIt","IsEraseOnItemUse","IsEraseOnSpellAttacked","IsEraseOnSkillAttacked",
		"IsEraseOnCast","IsEraseOnHealed","IsEraseOnTargetChanged","IsEraseOnAttackedLimitations",
		"IsDecreaseStackOnTimeEnd"])
	result.conditions = _fields(buff,["IsGood","IsBuffGroup","BuffGroupID","BuffGroupPriority","MaxHPPercent",
		"EraseOnLevel","MaxStackCount","MPCostPercent","MinMPCost","IsOverlapByPlayer","IsObtainItemBuff"])
	# DescData/DescID text is not read; its native references stay in buff_class.
	result.ok = blockers.is_empty()
