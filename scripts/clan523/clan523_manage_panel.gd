extends VBoxContainer
## 혈맹 관리 창 (전체 메뉴 → 혈맹 관리): 혈맹원·직위, 가입 신청, 적대·동맹,
## 혈맹 레이드. Rules: clan523_society.gd / clan523_raid.gd; the other members
## are TWILIGHT AI users. The dedicated roster tabs also have 523 layouts.
const UI = preload("res://scripts/ui/renewal_theme.gd")
const STATE = preload("res://scripts/ai_users/ai_user_state.gd")
const SOCIETY = preload("res://scripts/clan523/clan523_society.gd")
const RAID = preload("res://scripts/clan523/clan523_raid.gd")
var hud: Node
var scroll_host: ScrollContainer
var body: VBoxContainer
var last_result: Dictionary = {}
var _timer: Timer
var _section: String="all"
var _active_raid: int=0
var _requests: int=0
const SECTIONS={"all":"전체","members":"혈맹원","requests":"가입 신청","diplomacy":"외교","raids":"레이드","benefits":"혜택"}
const CLAN=preload("res://scripts/clan523/clan523.gd")
const Review=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")

func configure(owner: Node, host: ScrollContainer = null, section: String = "all") -> void:
	_section=section if SECTIONS.has(section) else "all"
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
	if scroll_host!=null and hud!=null:
		value.set_script(preload("res://scripts/growth/growth_touch_button.gd"))
		value.scroll_host=hud.workspace
		value.scroll_area=scroll_host
	value.name = node_name
	if node_name.begins_with("ClanReject_") or node_name.begins_with("ClanBreak_") or node_name.begins_with("ClanWithdraw_") or node_name.begins_with("ClanExpel_") or node_name=="ClanRaidAbandon":
		value.theme_type_variation=UI.CANCEL_BUTTON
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

## 추방 asks with the original box, as on the original 혈맹원 tab.
func _expel(id: String) -> void:
	Review.request(hud,"혈맹원 추방","%s 님을 추방하시겠습니까?" % str(service().state.member(id).get("name","")),"추방",func(_count: int) -> void:
		if is_inside_tree():_act("expel",id))

## A declaration stays for EnemyDiplomacyDeleteTimeLimit (one day): name it
## before the war starts. No original confirmation text is known.
static func confirm_enemy(owner: Object, society: RefCounted, clan: Dictionary, accept: Callable) -> void:
	var wait: int=int(SOCIETY.rules().get("policies",{}).get("EnemyDiplomacyDeleteTimeLimit",0)) if society.has_clan() else 0
	Review.request(owner,"적대 등록","%s 혈맹에 적대를 선포하시겠습니까?%s" % [str(clan.get("name","")),"\n선포 후 %s 동안 해제할 수 없습니다." % ("%d시간" % (wait/3600)) if wait>0 else ""],"선포",accept)

func _raid_start(raid_id: int) -> void:
	last_result = service().raid.start(raid_id)
	if not last_result.get("ok", false) and hud != null and hud.has_method("show_message"): hud.show_message(str(last_result.get("reason","")))
	refresh()

func _raid_abandon() -> void:
	last_result = service().raid.abandon()
	refresh()

func _section_requested(section: String) -> void:
	# Keep the local overview, diplomacy, raid and benefit routes intact.
	# Reuse the same validated roster and fallback as the Clan_All tabs.
	if section in ["members","requests"] and service()!=null and service().society().has_clan():
		var controller: Variant=hud.get("original_main_ui_controller")
		if is_instance_valid(controller) and controller.has_method("clan_window") and not OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS").is_empty():
			var owner:=hud
			owner.open_clan523()
			var window: RefCounted=controller.clan_window()
			if window!=null and window.is_open():
				window.open_roster(section)
			else:
				owner.open_clan_manage523(section)
			return
	_section=section
	last_result={}
	refresh()
	if is_instance_valid(scroll_host):scroll_host.scroll_vertical=0

func _claim(raid_id: int) -> void:
	last_result=service().raid.claim_reward(raid_id)
	refresh()

func _tabs() -> void:
	var tabs:=HFlowContainer.new()
	tabs.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	_button("혈맹 정보","ClanOverview",tabs,func() -> void: hud.call("_navigate","clan523"))
	for section: String in SECTIONS:
		var title: String=SECTIONS[section]
		if section=="requests" and _requests>0:title+=" (%d)" % _requests
		_button(title,"ClanSection_"+section,tabs,_section_requested.bind(section),_section!=section)

func _benefits() -> void:
	var data: Dictionary=CLAN.definition()
	if not data.get("ok",false):
		_label(str(data.get("problem","혈맹 혜택 정보 없음")),body)
		return
	var level: int=int(hud.get_parent().clan523.level())
	for at: int in range(1,int(data.max_level)+1):
		var line: String=str(data.benefits.get(at,{}).get("text","")).strip_edges()
		if line=="-":line=""
		var effects: Dictionary=data.buffs.get(at,{}).get("effects",{})
		var values: PackedStringArray=[]
		for key: String in effects:
			values.append("%s %+d%s" % [str(CLAN.LABELS.get(key,key)).trim_suffix(" %"),int(effects[key]),"%" if key=="xp" else ""])
		var label: Label=_label("%sLv.%d  %s" % ["현재  " if at==level else "",at,line],body,15,UI.GOLD if at==level else UI.TEXT)
		label.name="ClanBenefit_%d" % at
		if not values.is_empty():_label(" · ".join(values),body,13,UI.MUTED)

## Rebuild only on a roster or raid transition, never for each timer tick.
func _tick() -> void:
	var owner_service: Object = service()
	if owner_service == null or not is_visible_in_tree(): return
	if _requests!=owner_service.state.state.requests.size():
		refresh()
		return
	if _section not in ["all","raids"]:return
	var status: Label = body.find_child("ClanRaidStatus", true, false)
	if status==null:return
	var snap: Dictionary=owner_service.raid.status()
	if _active_raid!=int(snap.active.get("id",0)):
		refresh()
		return
	var text: String=_raid_status_text(snap)
	if text!=status.text:status.text=text

func _raid_status_text(snap: Dictionary) -> String:
	if snap.active.is_empty(): return "진행 중인 레이드 없음"
	var hp: String = "보스 HP %d / %d" % [int(snap.boss_hp), int(snap.boss_max)] if int(snap.boss_max) > 0 else "보스 소환 대기 (사냥터에서 다시 나타납니다)"
	return "진행 중: %s · 남은 시간 %d분 %02d초 · %s" % [str(snap.get("name","")), int(snap.remaining) / 60, int(snap.remaining) % 60, hp]

func refresh() -> void:
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var owner_service: Object = service()
	if owner_service == null:
		_label("혈맹 기능을 불러오지 못했습니다", body, 14, UI.GOLD)
		return
	var society: RefCounted = owner_service.society()
	_requests=owner_service.state.state.requests.size()
	_tabs()
	if _section=="benefits":
		_benefits()
		return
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
	if _section in ["all","members"]:_members(snap)
	if _section in ["all","requests"]:_applications(snap)
	if _section in ["all","diplomacy"]:_diplomacy(owner_service,society)
	if _section in ["all","raids"]:_raids(owner_service)

func _members(snap: Dictionary) -> void:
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
		_button("추방", "ClanExpel_" + id, line, _expel.bind(id))
	if snap.members.is_empty(): _label("아직 혈맹원이 없습니다. AI 유저들이 가입을 신청합니다.", body, 13, UI.MUTED)

func _applications(snap: Dictionary) -> void:
	var policies: Dictionary=snap.policies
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

func _diplomacy(owner_service: Object, society: RefCounted) -> void:
	var policies: Dictionary = SOCIETY.rules().get("policies", {})
	_label("적대 · 동맹 (적대 %d개 · 동맹 %d개까지 · 적대 해제는 선포 1일 후)" % [int(policies.get("MaxEnemyClanCount",0)), int(policies.get("MaxAllyClanCount",0))], body, 15, UI.GOLD)
	# 전쟁 중 is read where the AI 유저 screen reads it (a hostile clan fights
	# without our declaration).
	var at_war: Dictionary={}
	for row: Dictionary in owner_service.clan_rows():at_war[str(row.id)]=bool(row.at_war)
	for raw: Variant in STATE.rules().get("clans", []):
		var clan_id: String = str(raw.get("id",""))
		var line: HBoxContainer = _line()
		var state_text: String = "적대" if owner_service.state.declared(clan_id) else ("동맹" if owner_service.state.allied(clan_id) else ("전쟁 중" if at_war.get(clan_id,false) else "중립"))
		var disposition: String = {"hostile_to_player":"적대 혈맹","justice":"정의","pker":"PK 혈맹","peaceful":"평화"}.get(str(raw.get("disposition","")), "")
		var wait: int = society.withdraw_wait(clan_id)
		_label("%s · %s · %s%s" % [str(raw.get("name","")), disposition, state_text, " (해제까지 %s)" % SOCIETY.duration_text(wait) if wait > 0 else ""], line, 14,
			Color(1.0, 0.5, 0.45) if state_text in ["적대","전쟁 중"] else (Color(0.55, 0.85, 1.0) if state_text == "동맹" else UI.TEXT))
		if owner_service.state.declared(clan_id):
			_button("적대 해제", "ClanWithdraw_" + clan_id, line, func() -> void: _act("withdraw", clan_id), wait <= 0)
		elif owner_service.state.allied(clan_id):
			_button("동맹 해제", "ClanBreak_" + clan_id, line, func() -> void: _act("break", clan_id))
		else:
			_button("적대 선포", "ClanEnemy_" + clan_id, line, func() -> void:
				confirm_enemy(hud,society,raw,func(_count: int) -> void:
					if is_inside_tree():_act("enemy",clan_id)))
			if society.has_clan(): _button("동맹 요청", "ClanAlly_" + clan_id, line, func() -> void: _act("ally", clan_id))

func _raids(owner_service: Object) -> void:
	var snap: Dictionary = owner_service.raid.snapshot()
	_label("혈맹 레이드", body, 15, UI.GOLD)
	if not snap.ok:
		_label("원본 레이드 표를 읽지 못했습니다: " + str(snap.problem), body, 13, UI.MUTED)
		return
	_active_raid=int(snap.active.get("id",0))
	var status: Label = _label(_raid_status_text(snap), body, 14, UI.TEXT)
	status.name = "ClanRaidStatus"
	if not snap.active.is_empty():
		var line: HBoxContainer = _line()
		_label("레이드를 포기하면 열쇠는 돌아오지 않습니다", line, 12, UI.MUTED)
		_button("포기", "ClanRaidAbandon", line, _raid_abandon)
	# A raid starts from the original popup; its reward, record, 포기 and
	# waiting rewards stay here.
	var controller: Variant=hud.get("original_main_ui_controller")
	var native: bool=is_instance_valid(controller) and controller.has_method("feature_window_available") and controller.feature_window_available("clan_raid")
	if native:_button("레이드 목록","ClanRaidList",_line(),hud.open_clan_raid523)
	_label("보스는 지금 있는 사냥터에 나타나고 혈맹원(최대 %d명)이 함께 싸웁니다. 제한 시간 안에 처치하면 1위 보상과 S등급 보상을 받습니다. 레이드마다 계정당 일주일에 한 번 클리어할 수 있고(실패하면 열쇠로 다시 도전), 매주 월요일 05:10에 초기화됩니다." % maxi(0, int(RAID.definition().get("party",1)) - 1), body, 12, UI.MUTED)
	for row: Dictionary in snap.raids:
		# Another server group's raid (ServerLimitset) is never open here.
		if int(row.pending)<=0 and not str(row.held).is_empty():continue
		var line: HBoxContainer = _line()
		var reward: String = ""
		var given: Array=RAID.clear_rewards(row).map(func(item: Dictionary) -> String:return "%s ×%d" % [str(item.name),int(item.amount)])
		if not given.is_empty():reward=" · 보상 "+", ".join(given)
		var record_text: String = " · 성공 %d회 (최고 %d분 %02d초)" % [int(row.clears), int(row.best) / 60, int(row.best) % 60] if int(row.best) >= 0 else ""
		var info: String = "%s [%s] · 혈맹 Lv.%d · %s %d개 (보유 %d) · %d분%s%s" % [str(row.name), str(row.grade), int(row.min_level), str(row.cost_name),
			int(row.cost), int(row.have), int(row.time_limit) / 60, reward, record_text]
		if not str(row.box_notice).is_empty(): info += " · " + str(row.box_notice)
		if str(row.held).is_empty() and not bool(row.ready): info += " · " + str(row.reason)
		_label(info, line, 13, UI.TEXT if bool(row.ready) else UI.MUTED)
		var raid_id: int = int(row.id)
		if int(row.pending)>0:
			_button("받기 (%d)" % int(row.pending),"ClanRaidClaim_%d" % raid_id,line,_claim.bind(raid_id))
		if not native:_button("시작", "ClanRaidStart_%d" % raid_id, line, func() -> void: _raid_start(raid_id), bool(row.ready))
