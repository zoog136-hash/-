extends VBoxContainer
## AI 유저 창(전체 메뉴 → AI 유저). TWILIGHT 전용 기능이라 원본 CSB 창이 없으며
## 기본 컨트롤로 그립니다. 내 성향·PK, AI 혈맹 적대 선포/해제, 현재 필드의
## AI 유저(이름 색·관계), AI 유저 표시 켜기/끄기를 보여 줍니다.
const UI = preload("res://scripts/ui/renewal_theme.gd")
const STATE = preload("res://scripts/ai_users/ai_user_state.gd")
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
	toggle.disabled=siege.active()
	_label("켄트성 모의 공성전 · 현재 필드에서 AI와 5분 전투",body,15,UI.GOLD)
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
		var button: Button = _button("적대 해제" if declared else "적대 선포", "AiClanWar_" + clan_id, line, func() -> void:
			owner_service.declare_war(clan_id, not declared)
			refresh())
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
