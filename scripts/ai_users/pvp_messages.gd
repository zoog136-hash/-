extends RefCounted
## The messages of a PvP kill and the 조롱 of the PVP북 (docs/ai_users.md).
## They are words and pictures only: nothing here changes a fight, a score, a
## grudge or the ranking. A 조롱 costs what its original PVPBook row says, once
## and in the same written save (like pvp_revenge.gd).
const SOURCE := preload("res://scripts/ai_users/pvp_message_source523.gd")
const SETTINGS := preload("res://scripts/ai_users/pvp_message_settings.gd")
const PAYMENT := preload("res://scripts/maps/current523_map_travel_payment.gd")
const TELEPORT := preload("res://scripts/maps/current523_map_teleport.gd")
const BASE508 := preload("res://scripts/lineagem_base508.gd")
const IDENTITY := preload("res://scripts/ui/source523_item_identity.gd")
const RELEASE_TEXT := preload("res://scripts/ui/release_text.gd")
const NOTICE := preload("res://scripts/ui/original_ui/source_pvp_notice.gd")
const ERRORS := "UIErrorTextData_Korean"
## ErrorMessage ProtocolID 1902 (code 2, 4, 6, 7, 10).
const FAILED := [4371, "추가 대응에 실패했습니다."]
const LATE := [4391, "추가 대응 시간이 만료되어 추가 대응을 할 수 없습니다."]
const NO_ADENA := [4411, "아데나가 부족합니다."]
const NO_GEMS := [4421, "다이아가 부족합니다. 다이아는 상점에서 구매할 수 있습니다."]
## UITextData_Korean 42104, the words of the PVP 메시지 설정 for an empty field.
const NO_TEXT := [42104, "승리 또는 패배, 조롱 메세지를 입력해주세요."]
const UNABLE := [4451, "행동할 수 없는 상태입니다."]
const ASK_NORMAL := [12991, "이 메시지를 상대방의 혈맹원과 친구들에게 보내시겠습니까?"]
## The only original words about who sees a 전체 조롱: Nd_Global/Label_Notice of
## PVPBook_Popup_Mockery.
const ASK_GLOBAL := "위 메시지 및 채팅 메시지가 서버 전체에 보입니다."

var _service: WeakRef

func _init(service: RefCounted) -> void: _service = weakref(service)

func service() -> Object: return _service.get_ref()
func world() -> Node: return service().world
func state() -> Object: return service().state

static func words(entry: Array) -> String:
	return SOURCE.TEXT.text(ERRORS, entry[0], entry[1]).replace("\r\n", "\n")

static func _no(entry: Array) -> Dictionary: return {"ok":false,"reason":words(entry)}

static func rule(key: String, fallback: Variant) -> Variant:
	return preload("res://scripts/ai_users/ai_user_state.gd").rule("pvp_messages", key, fallback)

## Reads the emoticon rows of the AI users' classes behind the loading screen:
## the first kill would read them in the middle of a fight.
func prepare() -> void:
	for row: Dictionary in state().rules().get("classes", []):
		for gender: int in [1, 2]: SOURCE.emoticons(BASE508.source_class_id(str(row.get("name", ""))), gender)

# ---------------------------------------------------------------- who says what

func settings() -> Dictionary: return state().message_settings()

func save_settings(value: Dictionary) -> void:
	if SETTINGS.clean(value, state().rules().get("pvp_messages", {})) == settings(): return
	state().set_message_settings(value)
	if world().has_method("_request_deferred_save"): world()._request_deferred_save()

func player_name() -> String:
	var name: Variant = world().get("character_display_name")
	return str(name) if name != null and not str(name).is_empty() else "-"

## [class id, gender] whose emoticons a user may send.
func look(id: String) -> Vector2i:
	if id == service().PLAYER: return Vector2i(BASE508.source_class_id(str(world().get("job_class"))), int(world().get("source_gender_id")) if world().get("source_gender_id") != null else 0)
	var who: Dictionary = state().member(id)
	# The gender his body is drawn with (ai_user_actor.gd).
	return Vector2i(BASE508.source_class_id(str(state().class_record(str(who.get("class_id", ""))).get("name", ""))), int(who.get("gender", 1 + absi(hash(id)) % 2)))

func player_choices() -> Array:
	var who: Vector2i = look(service().PLAYER)
	return SOURCE.emoticons(who.x, who.y)

## {"name","text","emoticon" (a choice of SOURCE.emoticons or {}),"effect" 1..3},
## {} when this side sends nothing. `occasion`: 0 win, 1 loss, 2 조롱.
func message(id: String, occasion: int) -> Dictionary:
	var who: Vector2i = look(id)
	if id != service().PLAYER:
		var fixed: Dictionary = ai_choice(id)
		var line: Array = SOURCE.WIN if occasion == 0 else SOURCE.LOSS
		var own: Array = SOURCE.emoticons(who.x, who.y)
		return {"name":str(state().member(id).get("name", "-")),"text":SOURCE.words(line[0], line[1]),"effect":fixed.effect,
			"emoticon":own[fixed.emoticon % own.size()] if not own.is_empty() else {}}
	var mine: Dictionary = settings()
	if not bool(mine.taunt if occasion == 2 else mine.pvp): return {}
	var said: Dictionary = {"name":player_name(),"text":str(mine.msg[occasion]) if mine.text else "","effect":int(mine.effect),
		"emoticon":SOURCE.emoticon(who.x, who.y, int(mine.em[occasion])) if mine.emote else {}}
	return said if not (said.text as String).is_empty() or not (said.emoticon as Dictionary).is_empty() else {}

## An AI user's emoticon and effect never change: they come from his id.
static func ai_choice(id: String) -> Dictionary:
	var number: int = absi(hash("pvp_message:" + id))
	return {"emoticon":number % 12,"effect":1 + (number / 12) % SETTINGS.EFFECTS.size()}

## The 승리 message of the AI user who killed the player, for the death popup.
func killer_message(name: String) -> Dictionary:
	for id: String in state().state.roster:
		if str(state().state.roster[id].get("name", "")) == name: return message(id, 0)
	return {}

# ---------------------------------------------------------------- showing

## The player killed `actor`: his own 승리 message and the other's 패배 message.
func on_kill(actor: Node2D, id: String) -> void:
	_say(world().get("player"), message(service().PLAYER, 0))
	_say(actor, message(id, 1))

## `id` killed the player. His 승리 message stands on the death popup.
func on_death(id: String) -> void:
	_log(message(id, 0))
	_say(world().get("player"), message(service().PLAYER, 1))

func _say(speaker: Variant, said: Dictionary) -> void:
	if said.is_empty(): return
	_log(said)
	if is_instance_valid(speaker): NOTICE.say(world(), speaker, said)

func _log(said: Dictionary, prefix: String = "") -> void:
	var line: String = _chat_line(said, prefix)
	if not line.is_empty() and world().get("hud") != null: world().hud.append_log(line)

## "" when there is nothing to write. The log rewrites developer wording; a
## typed line it would change stays out.
static func _chat_line(said: Dictionary, prefix: String) -> String:
	if str(said.get("text", "")).is_empty(): return ""
	var line: String = "%s: %s%s" % [said.name, prefix, said.text]
	return line if IDENTITY.screen_text(RELEASE_TEXT.notice(line)) == line else ""

## The 전체 조롱 sells a chat message: without one to `name` it is not offered.
func can_chat(name: String) -> bool: return not _chat_line(message(service().PLAYER, 2), chat_name(name)).is_empty()

# ---------------------------------------------------------------- 조롱

## "A가 B를 처치하였습니다." (UITextData_Korean 43644, 43654).
static func kill_line(killer: String, victim: String) -> String:
	return " ".join([[43644, "%param%(이)(가)", killer], [43654, "%param%(을)(를) 처치하였습니다.", victim]].map(func(part: Array) -> String:
		return IDENTITY.particles(SOURCE.words(part[0], part[1]), part[2]).replace("%param%", part[2])))

## Seconds left to answer a record of the book, 0 when it is over. A record that
## lies in the future (a clock set back) waits, as the 복수 does.
func seconds_left(record: Dictionary) -> int:
	var age: int = state().now() - int(record.get("at", 0))
	return maxi(0, int(rule("mockery_seconds", 43200)) - age) if age >= 0 else 0

func _record(id: String, at: int) -> Dictionary:
	for record: Dictionary in state().state.pvp_book:
		if str(record.id) == id and int(record.at) == at and str(record.kind) == "kill": return record
	return {}

## {"ok","cost","gems" (bool),"changes"} or {"ok":false,"reason"}. Changes nothing.
func quote(id: String, at: int, global_mockery: bool) -> Dictionary:
	var record: Dictionary = _record(id, at)
	if record.is_empty() or seconds_left(record) <= 0: return _no(LATE)
	var w: Node = world()
	if int(w.hp) <= 0 or (w.get("death_recovery") != null and w.death_recovery.blocked()): return _no(UNABLE)
	if global_mockery and not can_chat(str(record.name)): return {"ok":false,"reason":SOURCE.words(NO_TEXT[0], NO_TEXT[1])}
	var price: Dictionary = SOURCE.cost(global_mockery)
	if price.is_empty() or (int(price.gems) > 0) == (int(price.adena) > 0): return _no(FAILED)
	var gems: bool = int(price.gems) > 0
	var cost: int = int(price.gems) if gems else int(price.adena)
	if int(w.inventory.get(TELEPORT.DIAMOND, 0) if gems else w.gold) < cost: return _no(NO_GEMS if gems else NO_ADENA)
	var paid: Dictionary = TELEPORT.gem_quote(w, cost) if gems else PAYMENT.quote(w, cost)
	if not paid.get("ok", false): return _no(UNABLE)
	return {"ok":true,"cost":cost,"gems":gems,"changes":paid.changes,"record":record}

## The confirmation's text: who will see it, broken at a word in the middle
## (the box breaks a long line anywhere), and the price as the 복수 writes it.
static func question(global_mockery: bool, cost: int) -> String:
	var seen: String = ASK_GLOBAL if global_mockery else SOURCE.words(ASK_NORMAL[0], ASK_NORMAL[1])
	var gap: int = seen.find(" ", seen.length() / 2)
	if gap > 0: seen[gap] = "\n"
	return "%s\n비용 : %s %d" % [seen, TELEPORT.DIAMOND if global_mockery else "아데나", cost]

## Pays and sends a confirmed 조롱; `cost` is the price that was shown. Nothing
## is paid unless the save is written.
func mock(id: String, at: int, global_mockery: bool, cost: int) -> Dictionary:
	var offer: Dictionary = quote(id, at, global_mockery)
	if not offer.ok: return offer
	if int(offer.cost) != cost: return _no(FAILED)
	var w: Node = world()
	if w._save_game_durable(true, offer.changes) != OK:
		if w.failed_save_left_file_unchanged(): return _no(FAILED)
		# The file may already hold the payment: only a reload can tell.
		w.quest_service.save_blocked = true
		return {"ok":false,"uncertain":true,"reason":"저장 결과를 확인할 수 없습니다. 게임을 다시 시작해 주세요."}
	if offer.gems: w.inventory = (offer.changes.inventory as Dictionary).duplicate(true)
	else: w.gold = int(offer.changes.gold)
	w.deferred_save.cancel()
	if offer.gems and w.hud.has_method("refresh_inventory"): w.hud.refresh_inventory(w.inventory)
	w._update_hud("pvp_messages.mock")
	var name: String = str(offer.record.name)
	var said: Dictionary = message(service().PLAYER, 2)
	w.hud.append_log("%s · %s · %s %d" % [SOURCE.words(20573, "상대방 조롱"), name, TELEPORT.DIAMOND if offer.gems else "아데나", offer.cost])
	if not said.is_empty():
		# Only the 전체 조롱 has a chat message.
		if global_mockery: _log(said, chat_name(name))
		if is_instance_valid(w.get("player")): NOTICE.say(w, w.player, said)
	NOTICE.banner(w, kill_line(player_name(), name))
	return {"ok":true,"saved":true,"cost":offer.cost,"gems":offer.gems}

## "(상대이름), " before the chat message of a 전체 조롱 (UITextData_Korean 42094).
static func chat_name(name: String) -> String:
	return SOURCE.words(42094, "(상대이름), ").replace("(상대이름)", name).strip_edges() + " "
