extends VBoxContainer
## 혈맹 관리 창 (전체 메뉴 → 혈맹 관리): 혈맹원·직위, 가입 신청, 적대·동맹,
## 혈맹 레이드. Rules: clan523_society.gd / clan523_raid.gd; the other members
## are TWILIGHT AI users. Plain controls (no original CSB tabs connected).
const UI = preload("res://scripts/ui/renewal_theme.gd")
const STATE = preload("res://scripts/ai_users/ai_user_state.gd")
const SOCIETY = preload("res://scripts/clan523/clan523_society.gd")
const RAID = preload("res://scripts/clan523/clan523_raid.gd")
var hud: Node
var scroll_host: ScrollContainer
var body: VBoxContainer
var last_result: Dictionary = {}
var _timer: Timer

func configure(owner: Node, host: ScrollContainer = null) -> void:
	hud = owner
	scroll_host = host
	name = "ClanManagePanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	add_child(body)
	_timer = Timer.new()
	_timer.wait_time = 1.0
	_timer.autostart = true
	_timer.timeout.connect(_tick)
	add_child(_timer)
	refresh()

func service() -> Object:
	var world: Node = hud.get_parent() if hud != null else null
	return world.get("ai_users") if world != null else null

func _label(text: String, parent: Node, size: int = 14, color: Color = UI.TEXT) -> Label:
	var label: Label = UI.label(text, size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _button(text: String, node_name: String, parent: Node, callback: Callable, enabled: bool = true) -> Button:
	var value: Button = UI.button(text, func() -> void:
		if scroll_host == null or hud == null or not hud.workspace.was_scroll_dragged(scroll_host): callback.call(), Vector2(0, 40))
	value.name = node_name
	value.disabled = not enabled
	value.custom_minimum_size.x = 92
	value.size_flags_horizontal = Control.SIZE_SHRINK_END
	parent.add_child(value)
	if scroll_host != null and hud != null: hud.workspace.register_scroll_drag(scroll_host, value)
	return value

func _line() -> HBoxContainer:
	var line := HBoxContainer.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(line)
	return line

func _act(kind: String, id: String, value: int = 0) -> void:
	last_result = service().clan_action(kind, id, value)
	refresh()

func _raid_start(raid_id: int) -> void:
	last_result = service().raid.start(raid_id)
	if not last_result.get("ok", false) and hud != null and hud.has_method("show_message"): hud.show_message(str(last_result.get("reason","")))
	refresh()

func _raid_abandon() -> void:
	last_result = service().raid.abandon()
	refresh()

## Only the raid timer line changes every second.
func _tick() -> void:
	var owner_service: Object = service()
	if owner_service == null or not is_visible_in_tree(): return
	var status: Label = body.find_child("ClanRaidStatus", true, false)
	if status != null: status.text = _raid_status_text(owner_service.raid.snapshot())

func _raid_status_text(snap: Dictionary) -> String:
	if snap.active.is_empty(): return "진행 중인 레이드 없음"
	var raid: Dictionary = {}
	for row: Dictionary in snap.raids:
		if int(row.id) == int(snap.active.get("id",0)): raid = row
	var hp: String = "보스 HP %d / %d" % [int(snap.boss_hp), int(snap.boss_max)] if int(snap.boss_max) > 0 else "보스 소환 대기 (사냥터에서 다시 나타납니다)"
	return "진행 중: %s · 남은 시간 %d분 %02d초 · %s" % [str(raid.get("name","")), int(snap.remaining) / 60, int(snap.remaining) % 60, hp]

func refresh() -> void:
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var owner_service: Object = service()
	if owner_service == null:
		_label("혈맹 기능을 불러오지 못했습니다", body, 14, UI.GOLD)
		return
	var society: RefCounted = owner_service.society()
	var snap: Dictionary = society.snapshot()
	if not snap.ok:
		_label("원본 혈맹 표를 읽지 못했습니다: " + str(snap.problem), body, 14, UI.GOLD)
		return
	if not snap.has_clan:
		_label("혈맹이 없습니다. 전체 메뉴 → 혈맹에서 먼저 창설하세요.", body, 14, UI.GOLD)
		_diplomacy(owner_service, society)
		return
	if not last_result.is_empty():
		_label(str(last_result.get("reason","")), body, 13, UI.TEXT if last_result.get("ok", false) else Color(1.0, 0.6, 0.5))
	var policies: Dictionary = snap.policies
	_label("혈맹원 %d / %d명 (군주 포함) · 오늘 가입 %d / %d명" % [int(snap.member_count), int(policies.MaxMemberCount),
		int(snap.today_joins), int(policies.MaxTodayJoinMemberCount)], body, 15, UI.GOLD)
	var limits: Array[String] = []
	for rank: Dictionary in snap.ranks:
		limits.append("%s %s" % [str(rank.name), "%d명" % int(rank.limit) if int(rank.limit) > 0 else "제한 없음"])
	_label("직위(원본 ClanMemberRank): " + " · ".join(limits), body, 12, UI.MUTED)
	_label("나 · 군주", body, 14, UI.TEXT)
	var assignable: Array = snap.ranks.filter(func(rank: Dictionary) -> bool: return int(rank.id) != int(SOCIETY.rules().owner_rank))
	for row: Dictionary in snap.members:
		var line: HBoxContainer = _line()
		_label("%s Lv.%d %s · %s" % [str(row.name), int(row.level), str(row["class"]), str(row.rank_name)], line, 14)
		var id: String = str(row.id)
		var current: int = int(row.rank)
		var index: int = -1
		for i: int in assignable.size():
			if int(assignable[i].id) == current: index = i
		var next_rank: Dictionary = assignable[(index + 1) % assignable.size()] if not assignable.is_empty() else {}
		if not next_rank.is_empty():
			var rank_id: int = int(next_rank.id)
			_button("→ " + str(next_rank.name), "ClanRank_" + id, line, func() -> void: _act("rank", id, rank_id))
		_button("추방", "ClanExpel_" + id, line, func() -> void: _act("expel", id))
	if snap.members.is_empty(): _label("아직 혈맹원이 없습니다. AI 유저들이 가입을 신청합니다.", body, 13, UI.MUTED)
	_label("가입 신청 %d / %d건 (가입 %d레벨 이상 · 추방 후 재가입 %d분)" % [snap.requests.size(), int(policies.MaxEnterMemberCount),
		int(policies.JoinLevelCondition), int(policies.RejoinDuration)], body, 15, UI.GOLD)
	for row: Dictionary in snap.requests:
		var line: HBoxContainer = _line()
		var problem: String = str(row.problem)
		_label("%s Lv.%d %s%s" % [str(row.name), int(row.level), str(row["class"]), "" if problem.is_empty() else " · " + problem], line, 14)
		var id: String = str(row.id)
		_button("수락", "ClanAccept_" + id, line, func() -> void: _act("accept", id), problem.is_empty())
		_button("거절", "ClanReject_" + id, line, func() -> void: _act("reject", id))
	if snap.requests.is_empty(): _label("대기 중인 가입 신청이 없습니다", body, 13, UI.MUTED)
	_diplomacy(owner_service, society)
	_raids(owner_service)

func _diplomacy(owner_service: Object, society: RefCounted) -> void:
	var policies: Dictionary = SOCIETY.rules().get("policies", {})
	_label("적대 · 동맹 (적대 %d개 · 동맹 %d개까지 · 적대 해제는 선포 1일 후)" % [int(policies.get("MaxEnemyClanCount",0)), int(policies.get("MaxAllyClanCount",0))], body, 15, UI.GOLD)
	for raw: Variant in STATE.rules().get("clans", []):
		var clan_id: String = str(raw.get("id",""))
		var line: HBoxContainer = _line()
		var state_text: String = "적대" if owner_service.state.declared(clan_id) else ("동맹" if owner_service.state.allied(clan_id) else "중립")
		var disposition: String = {"hostile_to_player":"적대 혈맹","justice":"정의","pker":"PK 혈맹","peaceful":"평화"}.get(str(raw.get("disposition","")), "")
		var wait: int = society.withdraw_wait(clan_id)
		_label("%s · %s · %s%s" % [str(raw.get("name","")), disposition, state_text, " (해제까지 %s)" % SOCIETY.duration_text(wait) if wait > 0 else ""], line, 14,
			Color(1.0, 0.5, 0.45) if state_text == "적대" else (Color(0.55, 0.85, 1.0) if state_text == "동맹" else UI.TEXT))
		if owner_service.state.declared(clan_id):
			_button("적대 해제", "ClanWithdraw_" + clan_id, line, func() -> void: _act("withdraw", clan_id), wait <= 0)
		elif owner_service.state.allied(clan_id):
			_button("동맹 해제", "ClanBreak_" + clan_id, line, func() -> void: _act("break", clan_id))
		else:
			_button("적대 선포", "ClanEnemy_" + clan_id, line, func() -> void: _act("enemy", clan_id))
			if society.has_clan(): _button("동맹 요청", "ClanAlly_" + clan_id, line, func() -> void: _act("ally", clan_id))

func _raids(owner_service: Object) -> void:
	var snap: Dictionary = owner_service.raid.snapshot()
	_label("혈맹 레이드", body, 15, UI.GOLD)
	if not snap.ok:
		_label("원본 레이드 표를 읽지 못했습니다: " + str(snap.problem), body, 13, UI.MUTED)
		return
	var status: Label = _label(_raid_status_text(snap), body, 14, UI.TEXT)
	status.name = "ClanRaidStatus"
	if not snap.active.is_empty():
		var line: HBoxContainer = _line()
		_label("레이드를 포기하면 열쇠는 돌아오지 않습니다", line, 12, UI.MUTED)
		_button("포기", "ClanRaidAbandon", line, _raid_abandon)
	_label("보스는 지금 있는 사냥터에 나타나고 혈맹원(최대 %d명)이 함께 싸웁니다. 제한 시간 안에 처치하면 1위 보상을 받습니다." % maxi(0, int(RAID.definition().get("party",1)) - 1), body, 12, UI.MUTED)
	for row: Dictionary in snap.raids:
		var line: HBoxContainer = _line()
		var reward: String = ""
		if not row.rewards.is_empty(): reward = " · 보상 " + str(row.rewards[0].get("name",""))
		var record_text: String = " · 성공 %d회 (최고 %d분 %02d초)" % [int(row.clears), int(row.best) / 60, int(row.best) % 60] if int(row.best) >= 0 else ""
		var info: String = "%s [%s] · 혈맹 Lv.%d · %s %d개 (보유 %d) · %d분 · HP %d%s%s" % [str(row.name), str(row.grade), int(row.min_level), str(row.cost_name),
			int(row.cost), int(row.have), int(row.time_limit) / 60, int(row.boss_hp), reward, record_text]
		if not str(row.held).is_empty(): info += " · " + str(row.held)
		elif not bool(row.ready): info += " · " + str(row.reason)
		_label(info, line, 13, UI.TEXT if bool(row.ready) else UI.MUTED)
		var raid_id: int = int(row.id)
		_button("시작", "ClanRaidStart_%d" % raid_id, line, func() -> void: _raid_start(raid_id), bool(row.ready))
