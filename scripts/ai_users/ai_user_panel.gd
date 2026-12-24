extends VBoxContainer
## AI 유저 창(전체 메뉴 → AI 유저). TWILIGHT 전용 기능이라 원본 CSB 창이 없으며
## 기본 컨트롤로 그립니다. 내 성향·PK, AI 혈맹 적대 선포/해제, 현재 필드의
## AI 유저(이름 색·관계), AI 유저 표시 켜기/끄기를 보여 줍니다.
const UI = preload("res://scripts/ui/renewal_theme.gd")
const STATE = preload("res://scripts/ai_users/ai_user_state.gd")
const MANAGE = preload("res://scripts/clan523/clan523_manage_panel.gd")
var hud: Node
var scroll_host: ScrollContainer
var body: VBoxContainer

func configure(owner: Node, host: ScrollContainer = null) -> void:
	hud = owner
	scroll_host = host
	name = "AiUserPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	add_child(body)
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

func _button(text: String, node_name: String, parent: Node, callback: Callable) -> Button:
	var value: Button = UI.button(text, func() -> void:
		if scroll_host == null or hud == null or not hud.workspace.was_scroll_dragged(scroll_host): callback.call(), Vector2(0, 40))
	if scroll_host!=null and hud!=null:
		value.set_script(preload("res://scripts/growth/growth_touch_button.gd"))
		value.scroll_host=hud.workspace
		value.scroll_area=scroll_host
	value.name = node_name
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(value)
	if scroll_host != null and hud != null: hud.workspace.register_scroll_drag(scroll_host, value)
	return value

func refresh() -> void:
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var owner_service: Object = service()
	if owner_service == null:
		_label("AI 유저 기능을 불러오지 못했습니다", body, 14, UI.GOLD)
		return
	var state = owner_service.state
	var me: int = state.alignment(STATE.PLAYER)
	_label("내 성향: %s · PK %d회 · PvP 처치 %d / 사망 %d" % [STATE.alignment_label(me), int(state.state.player.pk),
		int(state.state.player.pvp_kills), int(state.state.player.pvp_deaths)], body, 15, STATE.name_color(state.name_state(STATE.PLAYER)))
	_label("마을(안전 지역)에서는 PvP가 없습니다. 무고한 유저를 먼저 공격하면 보라색 이름, 죽이면 성향이 떨어져 붉은 이름이 됩니다. PvP로 죽으면 경험치만 잃습니다.", body, 12, UI.MUTED)
	var w: Node = owner_service.world
	if w != null and w.has_method("_pvp_stat"):
		var pvp_label: Label = _label("내 PvP 수치 (원본처럼 PvP 전용 · 몬스터에는 미적용): 추가 대미지 근%d/원%d/마%d · 리덕션 %d · 대미지 감소 %d%% · 리덕션 무시 %d · 회피 근%d/원%d · 회피 무시 근%d/원%d" % [
			int(w._pvp_stat("pvp_melee_damage")), int(w._pvp_stat("pvp_ranged_damage")), int(w._pvp_stat("pvp_magic_damage")),
			int(w._pvp_stat("pvp_damage_reduction")), int(w._pvp_stat("pvp_damage_reduction_pct")), int(w._pvp_stat("pvp_reduction_ignore")),
			w.pvp_evasion_stat("melee"), w.pvp_evasion_stat("ranged"), w.pvp_evasion_ignore_stat("melee"), w.pvp_evasion_ignore_stat("ranged")], body, 12, UI.TEXT)
		pvp_label.name = "AiUserPvpStats"
	var toggle: Button = _button("AI 유저 표시: %s" % ("켜짐" if owner_service.enabled() else "꺼짐"), "AiUsersToggle", body, func() -> void:
		owner_service.set_enabled(not owner_service.enabled())
		refresh())
	toggle.toggle_mode = false
	var siege: RefCounted=owner_service.siege
	toggle.disabled=siege.active() or owner_service.siege_running()
	_castle_section()
	_label("연습 · 켄트성 모의 공성전 · 현재 필드에서 AI와 5분 전투",body,15,UI.GOLD)
	if siege.active():
		var step: String=siege.TITLES[siege.run.stage]
		var remaining: int=maxi(0,int(siege.run.deadline)-owner_service.state.now())
		_label("%s · 남은 시간 %d초"%[step,remaining],body)
		if siege.waiting:
			_button("저장·전장 재시도","SiegeRetry",body,func()->void:
				siege.retry()
				refresh())
		elif siege.run.stage=="crown":
			_button("수호탑 옆에서 면류관 획득","SiegeCrown",body,func()->void:
				hud.show_message(siege.claim())
				hud._close_workspace())
		_button("공성 포기 및 복귀","SiegeLeave",body,func()->void:
			hud.show_message(siege.finish(false,"포기"))
			hud._close_workspace())
	else:
		if not siege.result.is_empty():
			_label("직전 결과 · %s"%("점령 성공" if siege.result.outcome=="win" else "패배"),body)
		_label("성문과 수호탑 파괴 후 이 창에서 면류관을 획득하세요. 15초간 점령하면 승리합니다.",body,12,UI.MUTED)
		_button("공성전 시작","SiegeStart",body,func()->void:
			hud._close_workspace()
			siege.request_start())
	_label("AI 혈맹", body, 15, UI.GOLD)
	for row: Dictionary in owner_service.clan_rows():
		var line := HBoxContainer.new()
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(line)
		var disposition: String = {"hostile_to_player":"적대 혈맹","justice":"정의","pker":"PK 혈맹","peaceful":"평화"}.get(str(row.disposition), "")
		_label("%s · %s%s" % [str(row.name), disposition, " · 전쟁 중" if bool(row.at_war) else ""], line, 14, Color(1.0, 0.5, 0.45) if bool(row.at_war) else UI.TEXT)
		var clan_id: String = str(row.id)
		var declared: bool = bool(row.declared)
		var society: RefCounted = owner_service.society()
		var wait: int = society.withdraw_wait(clan_id) if declared else 0
		if wait > 0: _label("해제까지 %s" % society.duration_text(wait), line, 12, UI.MUTED)
		var change: Callable = func(_count: int = 1) -> void:
			owner_service.declare_war(clan_id, not declared)
			if is_inside_tree(): refresh()
		var button: Button = _button("적대 해제" if declared else "적대 선포", "AiClanWar_" + clan_id, line, func() -> void:
			if declared: change.call()
			else: MANAGE.confirm_enemy(hud, society, row, change))
		button.disabled = wait > 0
		button.custom_minimum_size.x = 110
		button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_label("현재 필드의 AI 유저", body, 15, UI.GOLD)
	var shown: int = 0
	for id: String in owner_service.actors:
		var info: Dictionary = owner_service.describe(id)
		var relation: String = {"hostile":"적대","friendly":"우호"}.get(str(info.relation), "중립")
		var clan: String = "[%s] " % str(info.clan) if not str(info.clan).is_empty() else ""
		_label("%s%s Lv.%d %s · %s · %s%s" % [clan, str(info.name), int(info.level), str(info["class"]), STATE.alignment_label(int(info.alignment)),
			relation, " · PK %d" % int(info.pk) if int(info.pk) > 0 else ""], body, 13, STATE.name_color(str(info.name_state)))
		shown += 1
	if shown == 0: _label("이 지역에는 AI 유저가 없습니다 (사냥 필드에만 나타납니다)", body, 13, UI.MUTED)
	if not owner_service.events.is_empty():
		_label("최근 기록", body, 15, UI.GOLD)
		var recent: Array = owner_service.events.slice(maxi(0, owner_service.events.size() - 8))
		recent.reverse()
		for event: Dictionary in recent: _label(str(event.get("text","")), body, 12, UI.MUTED)

## 켄트 성 공성전 (scripts/siege523/castle_war.gd): declaration, course and travel.
func _castle_section() -> void:
	for war: RefCounted in service().wars:_castle(war,"" if war.castle==3 else "_%d"%war.castle)
	_label("선포(일 19:00~20:00) → 성문 파괴(기란·아덴은 외성문과 내성문) → 아덴은 석상 4개 → 수호탑 파괴 → 변신을 풀고 면류관 획득 → 20분 수호. 성을 가진 쪽이 그대로 30분을 지키면 수성입니다. 성문과 탑은 한 번 맞을 때마다 HP가 1씩(아덴 성은 4씩) 줄어듭니다.",body,12,UI.MUTED)

func _castle(war: RefCounted, tag: String) -> void:
	var now: Dictionary=war.status()
	_label("%s 공성전 · %s"%[war.rules().get("name","켄트 성"),war.RULES.when(war.castle)],body,15,UI.GOLD)
	if not now.ok:
		_label(str(now.reason),body,13,UI.MUTED)
		return
	var act:=func(result: Dictionary)->void:
		hud.show_message(str(result.reason))
		refresh()
	_label("성주: %s 혈맹%s"%[now.owner," · 연속 수성 %d회"%now.defended if now.mine and now.defended>0 else ""],body)
	if now.running:
		_label("진행 중 · 남은 시간 %s · 면류관 %s · 점령까지 %s"%[war.RULES.clock(now.left),"수호탑 자리에 떨어짐" if now.crown else now.holder+" 혈맹",war.RULES.clock(now.hold)],body)
		if war.active():
			var hp: Array=[]
			for kind: String in war.solid():
				var object: Variant=war.objects.get(kind)
				hp.append("%s %s"%[war.title_of(kind),"파괴" if not is_instance_valid(object) else "%d/%d"%[object.hp,object.max_hp]])
			_label(" · ".join(hp),body,13)
		if now.crown and not war.player_holds():
			_button("수호탑 자리에서 면류관 획득","CastleCrown"+tag,body,func()->void:
				hud.show_message(str(war.claim().reason))
				hud._close_workspace())
		for place: String in (["gate","tower"] if war.player_holds() else ["left","center","right"]):
			_button("%s(으)로 이동 · %d 아데나"%[war.RULES.PLACE_NAMES[place],war.rules().travel],"CastleTravel_"+place+tag,body,func()->void:
				hud._close_workspace()
				var moved: Dictionary=await war.travel(place)
				if is_instance_valid(hud):hud.show_message(str(moved.reason)))
	else:
		_label("다음 공성까지 %s%s"%[war.RULES.clock(now.next)," · 선포함" if now.declared else ""],body)
		var problem: String=war.declare_problem()
		if now.declared:
			_button("공성 선포 취소 (비용 반환)","CastleWithdraw"+tag,body,func()->void:act.call(war.withdraw()))
		elif problem.is_empty():
			_button("공성 선포 · %d %s"%[war.cost(),war.wallet_name()],"CastleDeclare"+tag,body,func()->void:act.call(war.declare()))
		else:_label(problem,body,13,UI.MUTED)
	if not (now.last as Dictionary).is_empty():_label("지난 공성: %s 혈맹 승리 (%s)"%[war.side_name(str(now.last.winner)),str(now.last.reason)],body,12,UI.MUTED)
	_button("%s 관리 · 성주 혜택"%war.rules().get("name","성"),"CastleManage"+tag,body,func()->void:hud.open_kent_castle523(war.castle))
