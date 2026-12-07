extends RefCounted
## The saved 강화 실패 이력 (TWILIGHT record): every committed equipment
## enchant roll that did not succeed (유지 / 하락 / 소실) with the item, its
## grade, the levels and the time. Shown by FailHistory_All's 일반 장비 복구
## list (opened from Enchant_All 실패이력 조회). Read-only history: the 523
## tables hold no equipment restoration rule (cost / item), so nothing is
## restored from it; the client's own notice calls the list "추후 활용 예정".
const SAVE_KEY="enhancement_fail_log523"
const LIMIT: int=200
const RESULTS: Array[String]=["maintain","decrease","destroy","fail"]
## Original grade names -> GradeID (FailHistory groups rows by grade).
const GRADE_IDS: Dictionary={"일반":1,"고급":2,"희귀":3,"영웅":4,"전설":5,"신화":32,"유일":52}

## A new record of a failed roll (null for a success or an unknown result).
static func entry(result: String, name: String, record: Dictionary, from_level: int, to_level: int, elemental: bool, time: int) -> Variant:
	if result not in RESULTS:return null
	return {"result":result,"name":name.get_slice(" · 원본#",0),"grade":int(GRADE_IDS.get(str(record.get("grade","")),0)),
		"item_class_id":int(record.get("source_item_class_id",0)),"from":from_level,"to":to_level,"elemental":elemental,"time":time}

## `log` with `item` appended (newest last, at most LIMIT kept).
static func appended(log: Array, item: Dictionary) -> Array:
	var next: Array=log.duplicate(true)
	next.append(item.duplicate(true))
	while next.size()>LIMIT:next.pop_front()
	return next

## The saved value restored: only well-formed records, at most LIMIT.
static func restore(raw: Variant) -> Array:
	var kept: Array=[]
	if not raw is Array:return kept
	for value: Variant in raw:
		if not value is Dictionary:continue
		var item: Dictionary=value
		if str(item.get("result","")) not in RESULTS or not item.get("name") is String:continue
		if not (typeof(item.get("time")) in [TYPE_INT,TYPE_FLOAT] and typeof(item.get("from")) in [TYPE_INT,TYPE_FLOAT] and typeof(item.get("to")) in [TYPE_INT,TYPE_FLOAT]):continue
		kept.append({"result":str(item.result),"name":str(item.name),"grade":int(item.get("grade",0)),"item_class_id":int(item.get("item_class_id",0)),
			"from":int(item.from),"to":int(item.to),"elemental":bool(item.get("elemental",false)),"time":int(item.time)})
	return kept.slice(maxi(0,kept.size()-LIMIT))

## The FailHistory line of one record: "+5 이름 · 소실" etc.
static func line(item: Dictionary) -> String:
	var from_level: int=int(item.get("from",0))
	var to_level: int=int(item.get("to",0))
	var step: String="%d단" if bool(item.get("elemental",false)) else "+%d"
	var shown: String=(step % from_level)+" "+str(item.get("name",""))
	if bool(item.get("elemental",false)):shown+=" (속성)"
	match str(item.get("result","")):
		"destroy":return shown+" · 소실"
		"decrease":return shown+" · "+(step % to_level)+" 하락"
	return shown+" · 유지"
