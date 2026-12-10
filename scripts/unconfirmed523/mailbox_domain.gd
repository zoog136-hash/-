extends RefCounted
## Offline 우편함 (original Post_All 우편 tab) inside the unconfirmed523
## save. A mail holds rewards that a content owner already resolved (kind
## item / currency / blessing / experience, the same reward dictionaries
## runtime._reward stages). Only a privileged host call (deposit) adds a
## mail; the UI can only claim (one mail or all), and runtime.execute applies
## the rewards to the bag and removes the mail in the same save. No original
## table names a mail's validity or count limit here (LetterConstantData has
## no readable type names), so mails do not expire and are not capped.
const VERSION: int = 1
const KINDS: Array[String] = ["item","currency","blessing","experience"]
const MAX_MAILS: int = 100000

func setup(_source: Object) -> void:
	pass

func initial_state() -> Dictionary:
	return {"version": VERSION, "next_id": 1, "mails": []}

func validate_state(value: Variant) -> String:
	if not value is Dictionary:
		return "우편함 저장 형식 오류"
	var state: Dictionary = value
	if state.get("version") != VERSION or not _whole(state.get("next_id"), 1) or not state.get("mails") is Array or (state.mails as Array).size() > MAX_MAILS:
		return "우편함 저장 구조 오류"
	var ids: Dictionary = {}
	var sources: Dictionary = {}
	for mail: Variant in state.mails:
		var error: String = _mail_error(mail)
		if not error.is_empty():
			return error
		if ids.has(int(mail.id)) or int(mail.id) >= int(state.next_id):
			return "우편 번호 중복 오류"
		ids[int(mail.id)] = true
		if not str(mail.source).is_empty():
			if sources.has(str(mail.source)):
				return "우편 지급 영수증 중복 오류"
			sources[str(mail.source)] = true
	return ""

static func _mail_error(mail: Variant) -> String:
	if not mail is Dictionary or not _whole(mail.get("id"), 1) or not mail.get("from") is String or not mail.get("title") is String \
			or not mail.get("source") is String or not _whole(mail.get("sent_at"), 0) or not mail.get("rewards") is Array or (mail.rewards as Array).is_empty():
		return "우편 형식 오류"
	for reward: Variant in mail.rewards:
		if not reward is Dictionary or str(reward.get("kind", "")) not in KINDS or not _whole(reward.get("id", 0), 0) or not _whole(reward.get("amount"), 1):
			return "우편 보상 형식 오류"
	return ""

## Mails newest first (the list the window shows).
func mails(state: Dictionary) -> Array:
	var result: Array = (state.get("mails", []) as Array).duplicate(true)
	result.reverse()
	return result

func view(_context: Dictionary, state: Dictionary) -> Dictionary:
	var rows: Array = []
	for mail: Dictionary in mails(state):
		rows.append({"id": "mail:%d" % int(mail.id), "label": str(mail.title), "detail": str(mail.from),
			"actions": [{"label": "받기", "request": {"action": "mail_claim", "mail_id": int(mail.id)}}]})
	return {"title": "우편", "notes": [], "rows": rows}

func propose(request: Dictionary, _context: Dictionary, state: Dictionary) -> Dictionary:
	var error: String = validate_state(state)
	if not error.is_empty():
		return _failure(error)
	var next: Dictionary = state.duplicate(true)
	match str(request.get("action", "")):
		"mail_claim":
			if not _whole(request.get("mail_id"), 1):
				return _failure("우편 번호가 올바르지 않습니다.")
			for index: int in range((next.mails as Array).size()):
				if int(next.mails[index].id) == int(request.mail_id):
					var rewards: Array = (next.mails[index].rewards as Array).duplicate(true)
					(next.mails as Array).remove_at(index)
					return {"ok": true, "state": next, "costs": [], "rewards": rewards}
			return _failure("이미 받았거나 없는 우편입니다.")
		"mail_claim_all":
			var rewards: Array = []
			for mail: Dictionary in next.mails:
				rewards.append_array((mail.rewards as Array).duplicate(true))
			if rewards.is_empty():
				return _failure("받을 우편이 없습니다.")
			next.mails = []
			return {"ok": true, "state": next, "costs": [], "rewards": rewards}
	return _failure("지원하지 않는 우편 작업입니다.")

## Privileged host adapter (never exposed through propose): adds one mail of
## already resolved rewards. `source` is the content's receipt (unique among
## the stored mails; an empty source is not deduplicated).
func deposit(state: Dictionary, from: String, title: String, rewards: Array, source: String, sent_at: int) -> Dictionary:
	var error: String = validate_state(state)
	if not error.is_empty():
		return _failure(error)
	var next: Dictionary = state.duplicate(true)
	var mail: Dictionary = {"id": int(next.next_id), "from": from, "title": title, "source": source, "sent_at": maxi(sent_at, 0), "rewards": rewards.duplicate(true)}
	error = _mail_error(mail)
	if not error.is_empty():
		return _failure(error)
	if not source.is_empty():
		for stored: Dictionary in next.mails:
			if str(stored.source) == source:
				return _failure("이미 보낸 우편입니다.")
	(next.mails as Array).append(mail)
	next.next_id = int(next.next_id) + 1
	error = validate_state(next)
	if not error.is_empty():
		return _failure(error)
	return {"ok": true, "state": next, "mail_id": int(mail.id)}

static func _whole(value: Variant, minimum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value)) and value >= minimum

static func _failure(error: String) -> Dictionary:
	return {"ok": false, "error": error}
