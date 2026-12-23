extends SceneTree
## 요정 숲 방어전 win rewards on the original Mission_List_ElfDefense_Quest
## rows (요정 숲·영지 활동 -> 요정 숲 방어전 입장·보상 -> Btn_Reward of the
## original page, opened from ≡ by touch on actual Main with the pack; the
## page's own list of the same rows stays for a pack without that page):
## all twelve rows with the QuestView title, the goal text with this week's
## progress "(n/N)", one Common_Slot per QuestReward item and the authored
## states (진행 중 / 보상 받기 / 완료). Real taps: a locked row grants nothing,
## a reached row grants its items once (the same items the old buttons
## named), a second tap grants nothing, every claim button sits above the
## HUD quick-slot bar where it is tapped, and at the end of the scroll the
## page's 영지 퀘스트 travel buttons do too (the 가호 buttons are not shown,
## user decision 2026-12-23). A reward without a pack picture
## is named in Label_1 (TWILIGHT text) and ends left of its slot.
## Fixture (not an original value): this week's and the total wins set to 12.
## Headless (pack CI): the renewal window has no real layout without a
## display (its scale follows the final transform), so taps there call the
## claim button's own activation; the tap positions, the slot popup and the
## quick-slot clearance are checked with a display (GL 2000x897 and 1280x720).
## Pack-free: the goal text and state rules.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const ROWS=preload("res://scripts/content523/elf_reward_rows.gd")
const Content=preload("res://scripts/content523/content523.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const Shell=preload("res://tests/source_full_menu_shell_main_test.gd")
const BACK=preload("res://scripts/ui/back_key.gd")
const METRICS=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const ITEMS=preload("res://scripts/loot/patch523_item_inventory.gd")
## Expected per row: the existing claim's own staging, uncommitted (the same
## claim the old buttons used). 113892 드래곤의 다이아몬드 (각인) is given as
## the kept 549 드래곤의 다이아몬드 (user decision 2026-12-08); it refuses
## 잔당 토벌 시간 충전석 (이벤트) ("사용할 수 없는 물품입니다."), and such a row
## keeps 보상 받기 and its reward (reported).
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var hud: Node

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ELF_REWARD_ROWS_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func tap_at(point: Vector2) -> void:
	for down: bool in [true,false]:
		var event:=InputEventScreenTouch.new();event.index=0;event.pressed=down;event.position=point
		root.push_input(event,true)
		await process_frame
	await frames(8)

## The row with its QuestView title and goal amount, as the page builds it.
func viewed(row: Dictionary) -> Dictionary:
	var merged: Dictionary=row.duplicate()
	merged.merge(ROWS.quest_view(int(row.win_no)))
	return merged

func headless() -> bool:
	return DisplayServer.get_name()=="headless"

## A real tap with a display; headless, the source button's own activation.
func press(input: Control) -> void:
	if not headless():
		await tap_at(center(input))
		return
	var button: Variant=input.get_parent()
	if button!=null and "_activation" in button and button._activation.is_valid():button._activation.call()
	await frames(8)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*.5)

## Label_1's drawn right edge against the reward slot's left edge.
func label_clear_of_slot(cell: Node) -> Dictionary:
	var label: Variant=null
	for node: Node in cell.find_children("Label_1","",true,false):
		if node.has_meta("source_text"):label=node.get_meta("source_text")
	var slots: Array=cell.get_meta("slots",[])
	if label==null or slots.is_empty():return {"ok":false,"reason":"label or slot missing"}
	var placements: Array=label.line_placements()
	if placements.is_empty():return {"ok":false,"reason":"no line"}
	var width: float=METRICS.width(label.original_font,str(placements[0].text),int(label.original_options.fontSize))
	var block: Rect2=label.source_block()
	var drawn: Rect2=label.get_global_transform_with_canvas()*Rect2(float(placements[0].x),block.position.y,width,block.size.y)
	var slot_left: float=(slots[0] as Control).get_global_rect().position.x
	return {"ok":placements.size()==1 and drawn.end.x<=slot_left,"end":snappedf(drawn.end.x,0.1),"slot_left":snappedf(slot_left,0.1),"lines":placements.size()}

func pack_free() -> void:
	check(ROWS.goal_text({"goal":"요정 숲 방어전 승리 3회","goal_amount":3,"win_no":3},1)=="요정 숲 방어전 승리 3회 (1/3)","goal text with this week's progress")
	check(ROWS.goal_text({"goal":"요정 숲 방어전 승리 1회","goal_amount":1,"win_no":1},5)=="요정 숲 방어전 승리 1회 (1/1)","progress stops at the goal amount")
	check(ROWS.state_of({"reached":false,"claimed":false})=="progress" and ROWS.state_of({"reached":true,"claimed":false})=="claim" and ROWS.state_of({"reached":true,"claimed":true})=="complete","진행 중 / 보상 받기 / 완료")

func page() -> Control:
	return hud.workspace.find_child("Content523Panel",true,false)

func window() -> RefCounted:
	return hud.original_main_ui_controller.feature_window("elf_defense")

func list() -> Node:
	return window()._scene.find_child("ElfForest523Rewards",true,false) if window()!=null and window().is_open() else null

## One tap further: the page's entry button, then the original Btn_Reward.
func open_rows() -> bool:
	var inline: bool=page().find_child("ElfForest523Rewards",true,false)==null
	page()._elf_native_failed=true
	page().refresh()
	await frames(6)
	var own: Node=page().find_child("ElfForest523Rewards",true,false)
	check(inline and own!=null and own.get_child_count()==12,"the page's own twelve rows stay for a pack without the original page")
	page()._elf_native_failed=false
	page().refresh()
	await frames(6)
	var entry: Control=page().find_child("ElfForest523Open",true,false)
	if not check(entry!=null,"요정 숲 방어전 입장·보상"):return false
	await reveal(entry)
	if headless():(entry as Button).pressed.emit()
	else:await tap_at(center(entry))
	await frames(10)
	if not check(window()!=null and window().is_open(),"the original 요정 숲 방어전 page opens"):return false
	await open_layer()
	return check(window().rewards_open and list()!=null,"Btn_Reward shows the rows")

func open_layer() -> void:
	var found: Dictionary=window()._locate(window()._scene,window()._out,window().REWARD_BUTTON+"/Btn_Reward")
	await tap_at(center(Shell.area(found.player,found.offset)))
	await frames(6)

func open_page() -> bool:
	var controller: Object=hud.original_main_ui_controller
	var area: Control=Shell.area(controller._menu_scene,Menu.ALL)
	if not check(area!=null,"≡ menu area"):return false
	await tap_at(center(area))
	await frames(6)
	var tile: Control=hud.workspace.find_child("MenuTile_field_activities523",true,false)
	if not check(tile!=null,"요정 숲·영지 활동 tile"):return false
	var parent:=tile.get_parent()
	while parent!=null and parent!=hud:
		if parent is ScrollContainer:parent.ensure_control_visible(tile)
		parent=parent.get_parent()
	await frames(4)
	await tap_at(center(tile))
	await frames(20)
	return check(page()!=null and str(hud.active_section)=="field_activities523","the tile opens the page")

## Texts of a row cell's source text nodes by name.
func texts(cell: Node) -> Dictionary:
	var found: Dictionary={}
	_texts(cell,found)
	return found

func _texts(node: Node, found: Dictionary) -> void:
	if node.has_meta("source_text"):
		var label: Variant=node.get_meta("source_text")
		if is_instance_valid(label) and (node as CanvasItem).is_visible_in_tree():found[str(node.name)]=str(label.original_options.get("text",""))
	for child: Node in node.get_children():_texts(child,found)

func slots(cell: Node) -> int:
	var count: int=0
	for node: Node in cell.find_children("*","Node2D",true,false):
		if node.get("source_member")==ROWS.SLOT:count+=1
	return count

## Scrolls the page so `cell` shows, then the claim button's centre.
func reveal(cell: Control) -> void:
	var scroll: ScrollContainer=hud.workspace.find_child("Content523Scroll",true,false)
	if scroll!=null and scroll.is_ancestor_of(cell):scroll.ensure_control_visible(cell)
	await frames(6)

## The HUD quick-slot bar's top edge on the canvas (its slot buttons).
func quickbar_top() -> float:
	var top: float=INF
	for node: Node in hud.find_children("QuickPage_*","Button",true,false):
		if (node as Control).is_visible_in_tree():top=minf(top,(node as Control).get_global_rect().position.y)
	var view: Variant=hud.original_main_ui_controller.get("_quickslot_view")
	var scene: Variant=view.get("_scene") if view!=null else null
	if scene is Node2D:
		for sprite: Node in (scene as Node2D).find_children("*","Sprite2D",true,false):
			if (sprite as Sprite2D).is_visible_in_tree() and (sprite as Sprite2D).texture!=null:
				top=minf(top,((sprite as Sprite2D).get_global_transform_with_canvas()*(sprite as Sprite2D).get_rect()).position.y)
	return top

func main() -> void:
	if not await open_page() or not await open_rows():return
	var service: RefCounted=world.content523
	var rows: Array=service.elf_rewards()
	if not check(rows.size()==12,"twelve original win rewards: %d" % rows.size()):return
	var rewards: Node=list()
	if not check(rewards!=null and rewards.get_child_count()==12,"twelve Mission_List_ElfDefense_Quest rows"):return
	# Before any win: titles, goals (0/N), slots, 진행 중; a tap grants nothing.
	var shown: Array=[]
	for index: int in 12:
		var cell: Control=rewards.get_child(index)
		var row: Dictionary=rows[index]
		var found: Dictionary=texts(cell)
		shown.append(found)
		var unpictured: Array=cell.get_meta("unpictured",[])
		if unpictured.is_empty():
			check(str(found.get("Label_1","")).begins_with("요정 숲 방어전") and found.get("Label_2","")==ROWS.goal_text(viewed(row),0),"row %d: title and goal %s" % [int(row.win_no),str(found)])
		else:
			# A reward without a pack picture is named in Label_1 (TWILIGHT text).
			var names: Array=(row.rewards as Array).map(func(rw: Dictionary) -> String:return "%s ×%d" % [Content._item_name(ITEMS.kept_id(int(rw.class_id))),int(rw.amount)])
			check(found.get("Label_1","")==", ".join(unpictured) and unpictured.all(func(text: String) -> bool:return names.has(text)) and found.get("Label_2","")==ROWS.goal_text(viewed(row),0),"row %d: the unpictured reward is named %s" % [int(row.win_no),str(found)])
			var clear: Dictionary=label_clear_of_slot(cell)
			check(bool(clear.get("ok",false)),"row %d: the name ends left of the slot %s" % [int(row.win_no),str(clear)])
			evidence["named_rows"]=int(evidence.get("named_rows",0))+1
		check(slots(cell)==(row.rewards as Array).size(),"row %d: one slot per reward item" % int(row.win_no))
		check(found.has("Label_Progress") and not found.has("Label_Complete") and not found.has("Label"),"row %d: 진행 중 before a win %s" % [int(row.win_no),str(found)])
	evidence["rows"]=shown
	# A pictured reward slot opens the item's original information popup.
	var first: Control=rewards.get_child(2)
	await reveal(first)
	var slot_inputs: Array=first.get_meta("slots",[])
	if check(not slot_inputs.is_empty(),"row 3: a tappable reward slot") and not headless():
		var controller: Object=hud.original_main_ui_controller
		await tap_at(center(slot_inputs[0]))
		await frames(6)
		var popup: Variant=controller.call("item_tooltip") if controller.has_method("item_tooltip") else null
		evidence["slot_popup"]={"open":controller.item_tooltip_is_open(),"title":str(popup.get("title")) if popup!=null else ""}
		check(controller.item_tooltip_is_open(),"row 3: tapping the reward slot opens the item popup "+str(evidence.slot_popup))
		controller.close_item_tooltip()
		await frames(4)
	var locked: Control=rewards.get_child(0)
	await reveal(locked)
	var before: Dictionary=world.inventory.duplicate(true)
	if locked.has_meta("claim"):
		var hidden_button: Control=locked.get_meta("claim")
		check(not hidden_button.is_visible_in_tree(),"a locked row has no 보상 받기")
	var row_rect: Rect2=locked.get_global_rect()
	if headless():await press(locked.get_meta("claim"))
	else:await tap_at(row_rect.position+row_rect.size*Vector2(0.85,0.5))
	check(world.inventory==before and not bool(service.elf_rewards()[0].claimed),"a tap on a locked row grants nothing")
	# Fixture: twelve wins this week.
	var next: Dictionary=service._weekly(service.state.duplicate(true))
	next.elf.week_wins=12
	next.elf.wins=maxi(12,int(next.elf.get("wins",0)))
	service.state=next
	page().refresh()
	window().refresh()
	await frames(10)
	var claims: Array=[]
	for index: int in 12:
		rewards=list()
		if not check(rewards!=null and rewards.get_child_count()==12,"the original rows after the wins"):break
		var cell: Control=rewards.get_child(index)
		var row: Dictionary=service.elf_rewards()[index]
		var expected: Array=Array(service._stage_items(row.rewards,true).get("granted",[]))
		await reveal(cell)
		var button: Control=cell.get_meta("claim") if cell.has_meta("claim") else null
		if not check(button!=null and button.is_visible_in_tree(),"row %d: 보상 받기 after the wins" % int(row.win_no)):continue
		var point: Vector2=center(button)
		var bar: float=quickbar_top()
		if not headless():check(point.y<bar,"row %d: 보상 받기 at y %.1f is above the quick-slot bar (%.1f)" % [int(row.win_no),point.y,bar])
		var scroll_now: ScrollContainer=hud.workspace.find_child("Content523Scroll",true,false)
		var layout: Dictionary={"cell":str(Rect2i(cell.get_global_rect())),"scroll":str(Rect2i(scroll_now.get_global_rect())) if scroll_now!=null else "","window":str(Rect2i(hud.workspace.get_global_rect())),"viewport":str(root.get_visible_rect().size)}
		await press(button)
		var result: Dictionary=page().last_result
		claims.append({"win":int(row.win_no),"granted":result.get("granted",[]),"expected":expected,"reason":str(result.get("reason","")),"message":str(hud.message_label.text),"y":snappedf(point.y,0.1),"layout":layout})
		if expected.is_empty():
			check(not result.get("ok",true) and str(result.get("reason","")).contains("보상 보존") and not bool(service.elf_rewards()[index].claimed),"row %d: the existing claim refuses it and keeps the reward: %s" % [int(row.win_no),str(claims.back())])
			evidence["refused_rows"]=Array(evidence.get("refused_rows",[]))+[int(row.win_no)]
			continue
		check(result.get("ok",false) and Array(result.get("granted",[]))==expected and bool(service.elf_rewards()[index].claimed),"row %d grants its items once: %s" % [int(row.win_no),str(claims.back())])
		# The rebuilt row shows 완료; tapping the same point again grants nothing.
		var again: Dictionary=world.inventory.duplicate(true)
		if headless():
			var rebuilt: Control=list().get_child(index) if list()!=null else null
			if rebuilt!=null and rebuilt.has_meta("claim"):await press(rebuilt.get_meta("claim"))
		else:await tap_at(point)
		check(world.inventory==again,"row %d: a second tap grants nothing" % int(row.win_no))
		if list()==null:continue
		var done: Dictionary=texts(list().get_child(index))
		check(done.has("Label_Complete") and not done.has("Label_Progress"),"row %d shows 완료 %s" % [int(row.win_no),str(done)])
	evidence["claims"]=claims
	# Every reward row of the layer stays above the bar; then, back on
	# 요정 숲·영지 활동, the bottom of its scroll does too.
	var scroll: ScrollContainer=hud.workspace.find_child("Content523Scroll",true,false)
	if scroll!=null and not headless():
		var bar: float=quickbar_top()
		var low: Array=[]
		check(list()!=null and list().get_child_count()==12,"the layer still shows the twelve rows")
		for cell: Control in (list().get_children() if list()!=null else []):
			var rect: Rect2=cell.get_global_rect()
			if root.get_visible_rect().intersects(rect) and rect.end.y>bar:low.append({"cell":str(cell.name),"bottom":snappedf(rect.end.y,0.1)})
		BACK.press_escape(root)
		await frames(6)
		BACK.press_escape(root)
		await frames(10)
		check(hud.workspace.visible and not window().is_open(),"back to the page")
		scroll.scroll_vertical=int(scroll.get_v_scroll_bar().max_value)
		await frames(6)
		# The page's own travel buttons at the end of the scroll (no tap).
		var own: Array=[]
		for button: Node in page().find_children("*","Button",true,false):
			var name: String=str(button.name)
			if not name.begins_with("TerritoryQuest523Go_"):continue
			var rect: Rect2=(button as Control).get_global_rect()
			var visible_part: bool=scroll.get_global_rect().intersects(rect)
			own.append({"button":name,"y":snappedf(rect.get_center().y,0.1),"shown":visible_part})
			if visible_part:check(rect.get_center().y<bar and scroll.get_global_rect().has_point(rect.get_center()),"%s is tappable above the quick-slot bar at the end of the scroll (%s)" % [name,str(rect)])
		check(own.any(func(item: Dictionary) -> bool:return bool(item.shown)),"the 영지 퀘스트 travel buttons show at the end of the scroll")
		var page_buttons: Array=[]
		for button: Node in (page().find_children("*","Button",true,false) if page()!=null else []):page_buttons.append(str(button.name))
		evidence["bottom_state"]={"bar_top":snappedf(bar,0.1),"rows_below_bar":low,"own_buttons":own,"page":str(page().get_path()) if page()!=null else "",'page_buttons':page_buttons.slice(0,40),"scroll":str(scroll.get_global_rect()),"window":str(hud.workspace.get_global_rect())}
		check(low.is_empty(),"at the bottom scroll state no reward row lies under the quick-slot bar: "+str(evidence.bottom_state))

func finish(ran: bool) -> void:
	print("ELF_REWARD_ROWS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran,"evidence":evidence},ran,"the original 요정 숲 방어전 reward rows on actual Main")))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	pack_free()
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	hud=world.hud
	var controller: Object=hud.get("original_main_ui_controller")
	var mounted: bool=is_instance_valid(controller) and controller.get("_pack")!=null and controller.get("_menu_scene")!=null and world.get("content523")!=null
	if not mounted:
		await finish(false)
		return
	await frames(30)
	await main()
	await finish(true)
