extends "res://tests/source_inventory_controls_main_test.gd"
## Isolated Main -> HUD -> 요정 숲·영지 활동 -> the original 요정 숲 방어전 page
## (its cards), and the page's own card list that stays for a pack without
## that page. Never change a real profile.
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const Dungeon=preload("res://scripts/ui/original_ui/source_main_dungeon_window.gd")
const ElfCards=preload("res://scripts/content523/elf_entry_cards.gd")
const Content=preload("res://scripts/content523/content523.gd")

func result_marker() -> String:return "ELF_ENTRY_RESULT"
func pack_part_ran(source: String) -> bool:return installed_exact
func pack_part() -> String:return "523 original PvE cards, touch and travel"
func pack_part_other() -> String:return "A2 UI52, 523 definitions, mission picture and Map/13558"
func fallback() -> void:
	ck(ElfCards.build(null,[],0,0,Callable())==null,"no controller, no synthetic cards")

func open_field() -> Node:
	if not await tap(area(controller._menu_scene.source_nodes[Menu.ALL]),"all menu"):return null
	await frames()
	var tile: Control=h.workspace.find_child("MenuTile_field_activities523",true,false)
	if not ck(is_instance_valid(tile),"field activities tile"):return null
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames()
	if not await tap(tile,"field activities"):return null
	await frames()
	await frames()
	var panel: Node=h.workspace.find_child("Content523Panel",true,false)
	if not ck(panel!=null and h.active_section=="field_activities523","field panel"):return null
	return panel

func window() -> RefCounted:return controller.feature_window("elf_defense")

## One tap further: the page's entry button opens the original page.
func open_original(panel: Node) -> Node:
	var entry: Control=panel.find_child("ElfForest523Open",true,false)
	if not ck(is_instance_valid(entry),"the original page's entry button"):return null
	panel.scroll_host.ensure_control_visible(entry)
	await frames()
	if not await tap(entry,"original page entry"):return null
	await frames()
	await frames()
	if not ck(window()!=null and window().is_open() and not h.workspace.visible,"the original page opens over the page"):return null
	return window()._scene.find_child("ElfForest523Cards",true,false)

func exact(_source: String) -> void:
	await QA.wait_for_aden_source(self,w)
	controller=h.original_main_ui_controller
	if not ck(is_instance_valid(controller),"original controller"):return
	var unlocked: bool="--unlocked" in OS.get_cmdline_user_args()
	if unlocked:w.content523.state.elf.wins=5
	w.gold=100000
	w.level=90
	w._update_hud()
	if not ck(w._save_game(true)==OK,"isolated save"):return
	var disk:=FileAccess.get_sha256(w.save_path())
	var panel:=await open_field()
	if panel==null:return
	var grades: Array=Content.models().elf.grades
	if not ck(grades.size()==6,"six original choices"):return
	if "--expect-missing-picture" in OS.get_cmdline_user_args():
		if not await tap(panel.find_child("ElfForest523Open",true,false),"original page entry"):return
		await frames()
		ck(h.workspace.visible and not window().is_open(),"no original page without its pictures")
	else:
		panel._elf_native_failed=true
		panel.refresh()
		await frames()
	var cards: Node=panel.find_child("ElfForest523Cards",true,false)
	if "--expect-missing-picture" in OS.get_cmdline_user_args():
		ck(cards==null,"no placeholder cards")
		for grade: Dictionary in grades:
			ck(panel.find_child("ElfForest523Enter_%d"%int(grade.id),true,false) is Button,"legacy entry preserved")
		return
	if not check_cards(cards,grades,unlocked):return
	await drag_card(panel,cards)
	panel._elf_native_failed=false
	panel.refresh()
	await frames()
	if not check_cards(await open_original(panel),grades,unlocked):return
	await drag_original(panel)
	# The page under it comes back, and its X closes it.
	window()._close_requested()
	await frames()
	if not await tap(h.workspace._close_button,"cancel"):return
	await frames()
	ck(not h.workspace.visible and disk==FileAccess.get_sha256(w.save_path()),"cancel without save")
	panel=await open_field()
	if panel==null or await open_original(panel)==null:return
	if not unlocked:
		for i: int in range(1,6):
			if not ck(await choose(panel,i),"locked grade touch"):return
			ck(str(panel.last_result.get("reason","")).contains("승리") and w.gold==100000 and w.content523.elf_run().is_empty() and disk==FileAccess.get_sha256(w.save_path()),"wins gate before payment")
	var count:=6 if unlocked else 1
	for i: int in count:
		if i>0:
			panel=await open_field()
			if panel==null or await open_original(panel)==null:return
		if not ck(await choose(panel,i),"unlocked grade touch"):return
		if not ck(panel.last_result.get("ok",false),"travel "+str(panel.last_result)):return
		var land:=51122+i*10
		var balance:=100000-(i+1)*10000
		ck(int(w.content523.here().get("land_id",0))==land and w.gold==balance,"arrive and pay once")
		ck(not window().is_open() and not h.workspace.visible,"an entry closes the windows")
		print("ELF_ARRIVAL ",land," ",w.gold," ",w.content523.elf_run())
	w._load_game(true)
	await frames()
	var run_state: Dictionary=w.content523.elf_run()
	ck(not w.source_save_blocked and w.gold==100000-count*10000 and run_state.get("land")==grades[count-1].route.land_id and run_state.get("grade")==grades[count-1].id and w.content523.state.elf.entries==count,"reload paid entry")
	installed_exact=true

func check_cards(cards: Node, grades: Array, unlocked: bool) -> bool:
	if not ck(cards!=null and cards.get_child_count()==grades.size(),"six original cards"):return false
	for i: int in grades.size():
		var row: Node=cards.get_child(i).get_child(0)
		ck(row.source_member==Dungeon.SPECIAL_ROW and row.source_nodes[28700].get_meta("source_image").texture!=null,"real mission scene and image")
		ck(int(grades[i].route.land_id)==51122+i*10 and int(grades[i].route.cost)==10000,"grade route and cost")
		ck(row.source_nodes.has(3292)==(i>0 and not unlocked),"lock reflects wins")
		var title: Node=row.source_nodes[1508].get_meta("source_text")
		ck(str(title.original_options.text)==grades[i].title and title.source_lines.size()==1,"original grade fits title")
		ck(row.source_nodes[16436].get_meta("source_text").original_options.text=="10,000","real cost")
		ck(area(row.source_nodes[27952])==row.get_meta("entrance"),"authored button")
	return true

func choose(panel: Node, index: int) -> bool:
	if not ck(is_instance_valid(panel) and window().is_open(),"the original page is open"):return false
	var list: Node=window()._scene.find_child("ElfForest523Cards",true,false)
	if not ck(list!=null and list.get_child_count()>index,"current choices"):return false
	var cell: Control=list.get_child(index)
	var target: Control=cell.get_child(0).get_meta("entrance")
	if not ck(root.get_visible_rect().has_point(target.get_global_transform()*(target.size*0.5)),"on-screen tap"):return false
	if not await tap(target,"grade %d"%index):return false
	await frames()
	await frames()
	return true

func drag_original(panel: Node) -> void:
	await drag(window()._scene.find_child("ElfForest523Cards",true,false))
	ck(window().is_open() and panel.last_result.is_empty() and w.gold==100000 and w.content523.elf_run().is_empty(),"a drag on an original card enters nothing")

func drag_card(panel: Node, cards: Node) -> void:
	await drag(cards)
	ck(panel.scroll_host.scroll_vertical>0 and panel.last_result.is_empty() and w.gold==100000,"button drag scrolls only")

func drag(cards: Node) -> void:
	var button: Control=cards.get_child(0).get_child(0).get_meta("entrance")
	var start:=button.get_global_transform_with_canvas()*(button.size*0.5)
	var down:=InputEventScreenTouch.new()
	down.index=3
	down.position=start
	down.pressed=true
	root.push_input(down,true)
	await process_frame
	var move:=InputEventScreenDrag.new()
	move.index=3
	move.relative=Vector2(0,-45)
	move.position=start+move.relative
	root.push_input(move,true)
	await process_frame
	var up:=InputEventScreenTouch.new()
	up.index=3
	up.position=move.position
	root.push_input(up,true)
	await frames()
