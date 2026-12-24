extends VBoxContainer
## Field activities. Escaros entry itself is on the original dungeon
## card; this panel only exposes its field actions after arrival. No
## debugger coordinates or synthetic original-looking art.
const UI = preload("res://scripts/ui/renewal_theme.gd")
const Content = preload("res://scripts/content523/content523.gd")
const ESCAROS = preload("res://scripts/content523/escaros523.gd")
var hud: Node
var scroll_host: ScrollContainer
var status: Label
var body: VBoxContainer
var _entry_revision: int=0
var last_result: Dictionary = {}

func configure(owner: Node, host: ScrollContainer = null) -> void:
	hud = owner
	scroll_host = host
	name = "Content523Panel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status = UI.label("",14,UI.GOLD)
	status.name = "Content523Status"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(body)
	refresh()

func world() -> Node:
	return hud.get_parent() if hud != null else null

func _label(text: String, size: int = 14, color: Color = UI.TEXT) -> Label:
	var label: Label = UI.label(text,size,color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(label)
	return label

func _button(text: String, node_name: String, callback: Callable, enabled: bool = true) -> Button:
	var value: Button = UI.button(text,func() -> void:
		if scroll_host == null or hud == null or not hud.workspace.was_scroll_dragged(scroll_host): callback.call(),Vector2(0,42))
	if scroll_host!=null and hud!=null:
		value.set_script(preload("res://scripts/growth/growth_touch_button.gd"))
		value.scroll_host=hud.workspace
		value.scroll_area=scroll_host
	value.name = node_name
	value.disabled = not enabled
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(value)
	if scroll_host != null and hud != null: hud.workspace.register_scroll_drag(scroll_host,value)
	return value

func _act(result: Dictionary) -> void:
	last_result = result
	var text: String = "완료" if result.get("ok",false) else str(result.get("reason","실패"))
	if result.has("reward"): text += " · " + str(result.reward)
	if result.has("granted"): text += " · " + ", ".join(result.granted)
	_tell(text)
	refresh()
	status.text = text

## The original page over this one writes its answers in its own text.
func _tell(text: String) -> void:
	if hud == null or not hud.has_method("show_message"): return
	var controller: Variant = hud.get("original_main_ui_controller")
	if is_instance_valid(controller) and controller.has_method("feature_window_is_open") and controller.feature_window_is_open("elf_defense"): return
	hud.show_message(text)

func refresh() -> void:
	_entry_revision+=1
	# The outgoing nodes stay siblings until the frame ends: rename them so
	# the rebuilt cards, reward rows and buttons keep their own names.
	for child: Node in body.get_children():
		if child is CanvasItem: (child as CanvasItem).hide()
		child.name="Retiring_%d" % child.get_instance_id()
		child.queue_free()
	var w: Node = world()
	if w == null or w.get("content523") == null: _label("게임 연결 없음"); return
	var service: RefCounted = w.content523
	var m: Dictionary = Content.models()
	status.text = service.status_line()
	if not str(service.problem).is_empty(): _label("진행 기록을 불러올 수 없습니다.",14,UI.MUTED)
	var here: Dictionary=service.here()
	var land: int=int(here.get("land_id",0))
	if m.escaros.get("ok",false) and (m.escaros.get("lands",[]) as Array).any(func(row: Dictionary) -> bool:return int(row.get("id",0))==land):
		_escaros(service,m.escaros)
	_elf(service,m.elf)
	_quests(service,m.tq)

## One button per destination. The village has several EarthObjectSpawn
## teleporters that go to the same place for the same cost (뷔오 ×5 and the
## 영광의 협곡 포털 to the 영광의 협곡 field, 루아 ×2 to 오렌 마을): their
## buttons are merged (TWILIGHT choice, 2026-12-23: no original screen
## lists the teleporters; each is an NPC in the world). The button shows
## the member it would use, so the name found next to the player stays on
## it (the 포털 when it is the nearest). Merged only when the
## route is the same in everything but its id: the destination Land and
## box, the cost and currency, and the level and other conditions. Groups in
## model order (spawn id), members by spawn id.
static func teleporter_groups(teleporters: Array, land_id: int) -> Array:
	var groups: Array = []
	var keys: Dictionary = {}
	for teleporter: Dictionary in teleporters:
		if int(teleporter.land_id) != land_id: continue
		var r: Dictionary = teleporter.route
		var key: String = JSON.stringify([int(r.land_id),r.box,int(r.cost),int(r.currency),int(r.min_level),int(r.max_level),r.other_prerequisites])
		if not keys.has(key):
			keys[key] = groups.size()
			groups.append([])
		(groups[int(keys[key])] as Array).append(teleporter)
	return groups

## The member a merged button uses from `cell`: the nearest one within its
## own Range, else the nearest one (whose refusal is today's "더 가까이"),
## ties by spawn id. use_teleporter is then called with its spawn id, so its
## own conditions, cost and Range decide.
static func pick_teleporter(group: Array, cell: Variant) -> Dictionary:
	var best: Dictionary = {}
	var best_in: bool = false
	var best_distance: int = 0
	for teleporter: Dictionary in group:
		var distance: int = ESCAROS.cell_distance(cell,teleporter.cell) if cell is Array and (cell as Array).size() >= 2 else 1 << 30
		var reach: int = int(teleporter.get("range",0))
		var within: bool = reach > 0 and distance <= reach
		if best.is_empty() or (within and not best_in) or (within == best_in and distance < best_distance):
			best = teleporter
			best_in = within
			best_distance = distance
	return best

func _escaros(service: RefCounted, model: Dictionary) -> void:
	_label("에스카로스",17,UI.GOLD)
	var at: Dictionary = service.here()
	if not at.is_empty():
		for group: Array in teleporter_groups(model.teleporters,int(at.land_id)):
			var shown: Dictionary = pick_teleporter(group,at.cell)
			var r: Dictionary = shown.route
			_button("%s(%s) → %s (아데나 %d)" % [str(shown.name),str(shown.object_name),str(r.land_name),int(r.cost)],"Escaros523Teleport_%d" % int(group[0].spawn_id),func() -> void:
				var now: Dictionary = service.here()
				_act(service.use_teleporter(int(pick_teleporter(group,now.get("cell",at.cell)).spawn_id))))
	_label("오늘의 랜드마크",15,UI.GOLD)
	# With the UI pack a landmark opens the original LandMark_Popup_Story
	# (its story and 보상 받기); the reward and the distance stay here.
	var popup_ready: bool = _landmark_popup() != null
	for landmark: Dictionary in service.landmarks_view():
		var state_text: String = "조사 완료" if landmark.found else ("조사 가능" if landmark.near else ("%d칸" % int(landmark.distance) if int(landmark.distance) >= 0 else "다른 지역"))
		var reward: Dictionary = landmark.reward
		var view: Dictionary = landmark.duplicate(true)
		view["story"] = str(model.get("landmarks",{}).get(int(landmark.id),{}).get("story",""))
		_button("%s · %s %d · %s" % [str(landmark.name),"아인하사드" if str(reward.type) == "Einasad" else str(reward.type),int(reward.amount),state_text],
			"Escaros523Landmark_%d" % int(landmark.id),func() -> void: _open_landmark(service,view),popup_ready or (landmark.near and not landmark.found))
	var touch: Dictionary = service.touchdowns()
	var parts: Array = []
	for artifact: Dictionary in model.artifacts:
		parts.append("%d라운드 %s %d회" % [int(artifact.round),str(artifact.name),int(touch.get(str(int(artifact.id)),0))])
	_label("터치다운 · 현재 %d라운드\n%s" % [service.current_round()," · ".join(parts)])
	# The original ranking (EscarosArtifactRankReward, ranks 1-500 with the
	# same reward per artifact) needs other players: no rank is shown or said
	# here (user decision 2026-12-23); the claim rule stays content523's.
	for row: Dictionary in service.rank_rewards():
		var rw: Dictionary = row.reward
		_button("%d라운드 %s 터치다운 보상 · 이번 주 %d회 · %s ×%d%s" % [int(row.round),str(row.name),int(row.touches),Content._item_name(int(rw.get("class_id",0))),int(rw.get("amount",0))," · 받음" if row.claimed else ""],
			"Escaros523Rank_%d" % int(row.artifact),func() -> void: _act(_touchdown_text(service.claim_rank_reward(int(row.artifact)))),int(row.touches)>0 and not bool(row.claimed))
	for buff: Dictionary in service.artifact_buffs():
		_label("버프 %s · 경험치 +%d%% · 남은 %d분 %d초" % [str(buff.name),service.buff_value("xp"),int(buff.left)/60,int(buff.left)%60])

## The claim's own refusal without the word rank (순위): the reward is the
## touchdown reward here.
static func _touchdown_text(result: Dictionary) -> Dictionary:
	var shown: Dictionary = result.duplicate()
	if shown.has("reason"): shown["reason"] = str(shown.reason).replace("순위 보상","터치다운 보상")
	return shown

var _landmark_kit: RefCounted = null

## The original landmark popup, or null without the UI pack.
func _landmark_popup() -> RefCounted:
	if _landmark_kit != null: return _landmark_kit
	var controller: Variant = hud.get("original_main_ui_controller") if hud != null else null
	if not is_instance_valid(controller) or controller.get("_pack") == null or not is_instance_valid(controller.get("_coordinates")): return null
	var kit: RefCounted = (load("res://scripts/content523/landmark_story_popup.gd") as Script).new()
	if not kit.configure(controller._pack,hud).get("ok",false): return null
	_landmark_kit = kit
	return kit

func _open_landmark(service: RefCounted, view: Dictionary) -> void:
	var kit: RefCounted = _landmark_popup()
	var examine := func(id: int) -> Dictionary:
		_act(service.examine_landmark(id))
		return last_result
	if kit == null:
		examine.call(int(view.id))
		return
	var opened: Dictionary = kit.open(hud.get_node("Root"),hud.original_main_ui_controller._coordinates,view,examine,hud.workspace)
	if not opened.get("ok",false): examine.call(int(view.id))

func landmark_popup_is_open() -> bool:
	return _landmark_kit != null and _landmark_kit.is_open()

## The back key's inner layer: true when it closed the landmark popup.
func close_popup() -> bool:
	if not landmark_popup_is_open(): return false
	_landmark_kit.close()
	return true

func _exit_tree() -> void:
	if _landmark_kit != null: _landmark_kit.close()

func _enter_grade(revision: int, id: int) -> void:
	if revision!=_entry_revision:return
	if not is_visible_in_tree() or is_queued_for_deletion():return
	if scroll_host!=null and hud.workspace.was_scroll_dragged(scroll_host):return
	enter_elf_grade(id)

func enter_elf_grade(id: int) -> Dictionary:
	var result: Dictionary=world().content523.enter_elf(id)
	if not result.get("ok",false):
		last_result=result
		status.text=str(result.get("reason","입장 불가"))
		_tell(status.text)
		return result
	_act(result)
	return result

func claim_elf_win(win_no: int) -> Dictionary:
	_act(world().content523.claim_elf_reward(win_no))
	return last_result

## What the original page (source_main_elf_defense_window.gd) shows: the same
## model rows, progress and rules as this page's own section.
func elf_view() -> Dictionary:
	var w: Node=world()
	var model: Dictionary=Content.models().elf
	if w==null or w.get("content523")==null or not model.get("ok",false):return {}
	var service: RefCounted=w.content523
	return {"grades":model.grades,"wins":int(service.state.elf.get("wins",0)),"level":int(w.level),
		"week_wins":_week_wins(service),"rewards":service.elf_rewards(),"payable":_payable.bind(service),
		"place":_elf_place(model),"goal":ELF_GOAL,"progress":_elf_progress(service)}

const ELF_GOAL := "해당 지역의 몬스터를 모두 처치"

func _week_wins(service: RefCounted) -> int:
	return int(service._weekly(service.state.duplicate(true)).elf.week_wins)

func _elf_place(model: Dictionary) -> String:
	var route: Dictionary=model.grades[0].route
	return "%s · Lv %d" % [str(route.land_name).rsplit("]",true,1)[-1].strip_edges(),int(route.min_level)]

func _elf_progress(service: RefCounted) -> String:
	var run: Dictionary=service.elf_run()
	return "누적 승리 %d회 · 이번 주 %d회(보상은 매주 수요일 05시 초기화)%s" % [int(service.state.elf.get("wins",0)),_week_wins(service),(" · 진행 %d/%d" % [int(run.kills),int(run.target)]) if not run.is_empty() else ""]

## The claim's own staging, not committed: whether it would give anything.
func _payable(row: Dictionary, service: RefCounted) -> bool:
	return not (service._stage_items(row.rewards,true).granted as Array).is_empty()

## The original page could not open: this page's own section stays.
var _elf_native_failed: bool=false

func _elf_native_ready() -> bool:
	var controller: Variant=hud.get("original_main_ui_controller") if hud!=null else null
	return not _elf_native_failed and is_instance_valid(controller) and controller.has_method("feature_window_available") and controller.feature_window_available("elf_defense")

func _open_elf_page() -> void:
	if hud.open_elf_defense523(self):return
	_elf_native_failed=true
	refresh()

func _elf(service: RefCounted, model: Dictionary) -> void:
	var heading:=_label("요정 숲 방어전",17,UI.GOLD)
	if not model.get("ok",false): _label(str(model.get("problem",""))); return
	var wins: int = int(service.state.elf.get("wins",0))
	_label("%s · 승리: %s" % [_elf_progress(service),ELF_GOAL])
	if _elf_native_ready():
		heading.text+=" · "+_elf_place(model)
		# The cards and the win rewards are on the original page.
		var waiting: bool=(service.elf_rewards() as Array).any(func(row: Dictionary) -> bool:return bool(row.reached) and not bool(row.claimed) and _payable(row,service))
		_button("요정 숲 방어전 입장·보상"+(" · 받을 보상 있음" if waiting else ""),"ElfForest523Open",_open_elf_page)
		return
	var revision:=_entry_revision
	var enter:=func(id: int) -> void: _enter_grade(revision,id)
	var cards:=preload("res://scripts/content523/elf_entry_cards.gd").build(hud.original_main_ui_controller,model.grades,wins,int(world().level),enter)
	if cards!=null:
		heading.text+=" · "+_elf_place(model)
		body.add_child(cards)
		if scroll_host!=null:
			for cell: Control in cards.get_children():
				hud.workspace.register_scroll_drag(scroll_host,cell.get_child(0).get_meta("entrance"))
	else:
		for grade: Dictionary in model.grades:
			var r: Dictionary = grade.route
			var open: bool = int(grade.grade_no) <= wins
			_button("%d단계 %s · %s · %d레벨 · 아데나 %d%s" % [int(grade.grade_no),str(grade.name),str(r.land_name),int(r.min_level),int(r.cost),"" if open else " · %d승 필요" % int(grade.grade_no)],
				"ElfForest523Enter_%d" % int(grade.id),func() -> void: _act(service.enter_elf(int(grade.id))),open)
	# Win rewards on the original Mission_List_ElfDefense_Quest rows; the
	# own buttons stay for a game without the UI pack.
	var reward_rows: Array = service.elf_rewards()
	var week_wins: int = _week_wins(service)
	var claim:=func(win_no: int) -> Dictionary:
		if revision!=_entry_revision or (scroll_host!=null and hud.workspace.was_scroll_dragged(scroll_host)):return {"ok":true,"ignored":true}
		return claim_elf_win(win_no)
	var rewards:=preload("res://scripts/content523/elf_reward_rows.gd").build(hud.original_main_ui_controller,hud,reward_rows,week_wins,claim)
	if rewards!=null:
		body.add_child(rewards)
		if scroll_host!=null:
			for cell: Control in rewards.get_children():
				if cell.has_meta("claim"):hud.workspace.register_scroll_drag(scroll_host,cell.get_meta("claim"))
				for slot: Control in cell.get_meta("slots",[]):hud.workspace.register_scroll_drag(scroll_host,slot)
	else:
		for row: Dictionary in reward_rows:
			var names: Array = (row.rewards as Array).map(func(rw: Dictionary) -> String: return "%s ×%d" % [Content._item_name(int(rw.class_id)),int(rw.amount)])
			_button("%d승 보상 · %s%s" % [int(row.win_no),", ".join(names)," · 받음" if row.claimed else ""],"ElfForest523Reward_%d" % int(row.win_no),
				func() -> void: _act(service.claim_elf_reward(int(row.win_no))),bool(row.reached) and not bool(row.claimed))
	# The 가호 choice buttons and their note are not shown (user decision
	# 2026-12-23, UI audit C): a saved choice (state.elf.blessing) is kept as
	# it is; content523.choose_blessing is unchanged.

func _quests(service: RefCounted, model: Dictionary) -> void:
	_label("영지 퀘스트",17,UI.GOLD)
	if not model.get("ok",false): _label(str(model.get("problem",""))); return
	var progress: Dictionary = service.quest_progress()
	if not progress.is_empty():
		_label("진행 중: %s %d/%d · 남은 %d초" % [str(progress.area),int(progress.count),int(progress.need),int(progress.left)])
		_button("영지 퀘스트 완료","TerritoryQuest523Complete",func() -> void: _act(service.complete_quest()),bool(progress.done))
	for id: int in model.order:
		var quest: Dictionary = model.quests[id]
		if quest.box == [0,0,0,0]: continue
		var goal: String = ", ".join(quest.goals.map(func(g: Dictionary) -> String: return str(g.text)))
		if quest.playable:
			var key: String = str(id)
			var done: bool = int(service.state.tq.done.get(key,-1)) == service.period()
			_button("%s · %s · %d초%s" % [str(quest.land_name),goal,int(quest.timeout)," · 오늘 완료" if done else ""],"TerritoryQuest523Go_%d" % id,
				func() -> void: _act(service.travel({"land_id":int(quest.land_id),"box":quest.box,"targets":1,"other_prerequisites":[],"min_level":0,"max_level":0,"currency":1,"cost":0})),not done)
		# A quest that cannot be played offline (other players, rank) is not
		# listed (user decision 2026-12-23, UI audit D); its rules are unchanged.
