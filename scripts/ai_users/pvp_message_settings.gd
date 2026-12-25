extends RefCounted
## The PVP 메시지 설정 of one character and the 상세 of a PvP record, as they are
## saved inside the ai_users key. Both are optional: a save without them opens
## with the defaults and with "-". A damaged value falls back alone.
const KEY := "pvp_message"
const OCCASIONS := ["win", "loss", "taunt"]
const EFFECTS := ["Fx_NeonSign", "Fx_Line", "Fx_SpotLight"]
## EmoticonTypeID values of EmoticonTypeClassLink.
const TYPES := [3, 4, 5, 6]
const LINE_MAX := 16
const DETAIL := "detail"
const ATTACKERS_MAX := 4 # the killer and the three scored 도움
const NUMBER_MAX := 999999999

## The state the scene is authored in: both checkboxes and 이모티콘 출력 on,
## 메시지 출력 off, the first effect. The emoticons and where the two prepared
## lines stand are TWILIGHT estimates (`rules`: ai_user_rules.json pvp_messages).
static func defaults(rules: Dictionary) -> Dictionary:
	var emoticons: Dictionary = rules.get("default_emoticons", {})
	return {"pvp":true,"taunt":true,"emote":true,"text":false,"effect":1,
		"em":[int(emoticons.get("win", 6)),int(emoticons.get("loss", 5)),int(emoticons.get("taunt", 3))],"msg":["","",""]}

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and absf(float(value)) <= NUMBER_MAX

## One line of at most `limit` characters without control characters.
static func line(value: Variant, limit: int = LINE_MAX) -> String:
	if not value is String: return ""
	var shown: String = ""
	for index: int in mini((value as String).length(), 256):
		var code: int = (value as String).unicode_at(index)
		if code >= 32 and code != 127 and not (code >= 0x80 and code < 0xA0) and code not in [0x2028, 0x2029]: shown += (value as String)[index]
	return shown.left(limit).strip_edges()

static func clean(raw: Variant, rules: Dictionary) -> Dictionary:
	var result: Dictionary = defaults(rules)
	if not raw is Dictionary: return result
	for field: String in ["pvp","taunt","emote","text"]:
		if raw.get(field) is bool: result[field] = raw[field]
	if _number(raw.get("effect")) and int(raw.effect) in range(1, EFFECTS.size() + 1): result.effect = int(raw.effect)
	for field: String in ["em","msg"]:
		if not raw.get(field) is Array: continue
		for index: int in mini(OCCASIONS.size(), (raw[field] as Array).size()):
			var value: Variant = raw[field][index]
			if field == "msg": result.msg[index] = line(value)
			elif _number(value) and int(value) in TYPES: result.em[index] = int(value)
	return result

## What the save holds: {} while everything is the default.
static func stored(raw: Variant, rules: Dictionary) -> Dictionary:
	var value: Dictionary = clean(raw, rules)
	return {} if value == defaults(rules) else value

## --- 상세 of one record ------------------------------------------------------
## {"a":[[id, damage, score]], "x": lost experience, "e": 추가 손실}: the killer
## first, then the 도움 in their order; x and e in 0.1 % of the level's
## requirement. A part that is not known is left out.

static func detail(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not raw is Dictionary: return result
	if raw.get("a") is Array:
		var rows: Array = []
		for entry: Variant in raw.a:
			if rows.size() >= ATTACKERS_MAX: break
			if not entry is Array or entry.size() != 3 or not entry[0] is String or (entry[0] as String).is_empty() or (entry[0] as String).length() > 32: continue
			rows.append([entry[0],_amount(entry[1]),_amount(entry[2])])
		if not rows.is_empty(): result["a"] = rows
	for field: String in ["x","e"]:
		if _number(raw.get(field)) and int(raw[field]) >= 0 and int(raw[field]) <= 1000: result[field] = int(raw[field])
	return result

## -1: not known.
static func _amount(value: Variant) -> int:
	return int(value) if _number(value) and int(value) >= 0 else -1
