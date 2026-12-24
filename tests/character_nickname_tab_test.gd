extends SceneTree
## The original 호칭 tab of CharacterInfo_All (Tab/Btn_NickName, the
## CharacterInfo_NickName page) was never shown (user 2026-12-07 "세부 UI까지
## 전부 적용해"). It now lists the held titles (작위 title, saved personal
## names, the held possession title) on original Btn_Select rows, a row tap
## shows that title through the title runtime (save + HUD badge), 호칭 리스트
## opens the 작위 window and 개인 호칭 the personal editor.
##   godot --headless --path <repo> --script res://tests/character_nickname_tab_test.gd
##   [-- --source523-pack=<installed pack with the UI add-on>]  real touches
const VIEW = preload("res://scripts/ui/original_ui/source_main_character_view.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const ALL := "UI/FloatingUi/CharacterInfo_All.csb"
const PP=preload("res://scripts/ui/original_ui/source_personal_title_page.gd")
const NICK := "UI/FloatingUi/CharacterInfo_NickName.csb"
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("CHARACTER_NICKNAME_TAB_FAIL: " + label)

func arg(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

class FakePersonal extends RefCounted:
	func data(value: Dictionary) -> Dictionary: return value.personal

class FakeSource extends RefCounted:
	var problem: String = ""
	var stages: Array = [{"id":1,"name":"남작I","display_name":"남작"}]

class FakeTitles extends RefCounted:
	var source = FakeSource.new()
	var personal = FakePersonal.new()
	var state: Dictionary = {"achieved":[1],"display":true,"personal":{"names":["별빛","새벽"],"active":1}}
	func totals() -> Dictionary: return {"PVEDamageReduction":2.0}
	func effect_label(_kind: String) -> String: return "PVE 대미지 감소"

class FakeAppellation extends RefCounted:
	func active() -> Dictionary: return {"name":"용사의 칭호","values":{"xp":3}}

class FakeWorld extends Node:
	var titles = FakeTitles.new()
	var item_appellation523 = FakeAppellation.new()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_model()
	var base: String = arg("--source523-pack=")
	if not base.is_empty(): await _real_touches(base)
	print("CHARACTER_NICKNAME_TAB_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"real_input_checked":not base.is_empty()}, not base.is_empty(), "original nickname tab touches on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _model() -> void:
	var world := FakeWorld.new()
	var rows: Array = VIEW.nickname_rows(world)
	check(rows.size() == 4, "the 작위 title, two personal names and the held title are rows: " + str(rows))
	check(VIEW.nickname_page(rows,false).map(func(r): return r.kind) == ["stage","held"], "page A common titles")
	var personal := VIEW.nickname_page(rows,true)
	check(personal.size()==2 and personal[1].index==1 and personal[1].active,"page B retains original slots and active title")
	if rows.size() == 4:
		check(rows[0].kind == "stage" and rows[0].name == "남작" and rows[0].active == false and rows[0].buff == ["PVE 대미지 감소", "+2"], "the 작위 row: display name, not in use (a personal name is), its first effect")
		check(rows[2].kind == "personal" and rows[2].active == true and rows[2].info == "사용 중", "the active personal name says 사용 중")
		check(rows[3].kind == "held" and rows[3].buff == ["경험치", "+3"], "the held title row and its effect")
	world.titles.state.display = false
	check(VIEW.nickname_rows(world).filter(func(r: Dictionary) -> bool: return r.kind != "held" and r.active).is_empty(), "with the title hidden no 작위/personal row is in use")
	world.free()

## --- Real touches on the installed pack ---------------------------------

func frames(n: int) -> void:
	for i: int in n: await process_frame

func tap(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = at; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(5)

func find_source(node: Node, scene: String, offset: int) -> Node:
	if node.has_meta("original_ui_source"):
		var meta: Dictionary = node.get_meta("original_ui_source")
		if int(meta.get("node_offset", -1)) == offset and (scene.is_empty() or str(meta.get("scene", "")) == scene) and node is CanvasItem and (node as CanvasItem).is_visible_in_tree(): return node
	for child: Node in node.get_children():
		var found: Node = find_source(child, scene, offset)
		if found != null: return found
	return null

func find_all(node: Node, scene: String, offset: int, out: Array[Node]) -> void:
	if node.has_meta("original_ui_source"):
		var meta: Dictionary = node.get_meta("original_ui_source")
		if int(meta.get("node_offset", -1)) == offset and str(meta.get("scene", "")) == scene and node is CanvasItem and (node as CanvasItem).is_visible_in_tree(): out.append(node)
	for child: Node in node.get_children(): find_all(child, scene, offset, out)

func center_of(node: Node) -> Vector2:
	var queue: Array[Node] = [node]
	while not queue.is_empty():
		var n: Node = queue.pop_front()
		var area: Variant = n.get("_input_area")
		if area is Control and is_instance_valid(area): return (area as Control).get_global_transform_with_canvas() * ((area as Control).size * 0.5)
		queue.append_array(n.get_children())
	return Vector2(-1, -1)

func tap_node(node: Node) -> bool:
	if node == null: return false
	await tap(center_of(node))
	return true

func tap_source(scene: String, offset: int) -> bool:
	return await tap_node(find_source(root, scene, offset))

func text_of(node: Node) -> String:
	if node == null: return ""
	if node.has_meta("source_text"):
		var label: Variant = node.get_meta("source_text")
		if label != null and label.get("original_options") is Dictionary: return str(label.original_options.get("text", ""))
	for child: Node in node.get_children():
		var found: String = text_of(child)
		if not found.is_empty(): return found
	return ""

func swipe(point: Vector2, dx: float, canceled: bool=false) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = point
	touch.pressed = true
	root.push_input(touch,true)
	await process_frame
	for i in range(1,5):
		var drag := InputEventScreenDrag.new()
		drag.relative = Vector2(dx/4,0)
		drag.position = point+drag.relative*i
		root.push_input(drag,true)
		await process_frame
	touch = InputEventScreenTouch.new()
	touch.canceled = canceled
	touch.position = point+Vector2(dx,0)
	root.push_input(touch,true)
	await frames(5)

func dots(personal: bool) -> bool:
	var visible: Array = []
	for offset in [5692,5356,4800,4468]:
		if find_source(root,NICK,offset) != null: visible.append(offset)
	return visible == ([5356,4800] if personal else [5692,4468])

func _real_touches(base: String) -> void:
	if FileAccess.file_exists("user://twilight_v20_save.json") or OS.get_environment("XDG_DATA_HOME").is_empty():
		check(false,"use a disposable blank XDG profile")
		return
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	check(read.ok and PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base))).ok, "installed pack applied")
	HOST.refresh()
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	var hud: Node = null
	for _frame: int in 1500:
		hud = world.get("hud")
		if bool(world.get("current523_aden_play_active")) and is_instance_valid(hud) and is_instance_valid(hud.get("original_main_ui_controller")) and bool(hud.get("original_main_ui_controller").get("_has_player_values")): break
		await process_frame
	var controller: Node = hud.get("original_main_ui_controller") if is_instance_valid(hud) else null
	check(is_instance_valid(controller), "the original main UI is bound")
	if not is_instance_valid(controller):
		world.free()
		return
	if bool(hud.get("class_picker_initial")): hud.call("complete_class_selection")
	await frames(30)
	var titles: Object = world.get("titles")
	var usable: bool = titles != null and str(titles.source.problem).is_empty() and not titles.source.stages.is_empty()
	check(usable, "the 작위 definitions are installed")
	if not usable:
		world.free()
		return
	# A character holding the first 작위 stage, its title hidden.
	titles.state.achieved = [int(titles.source.stages[0].id)]
	titles.state.display = false
	hud.call("_navigate", "character")
	await frames(5)
	check(controller.character_is_open(), "the menu's 캐릭터 tile opens the original window")
	check(find_source(root, ALL, 4096) != null, "the 호칭 tab (Btn_NickName_Off) is on the window")
	check(await tap_source(ALL, 4096), "the 호칭 tab is tapped")
	check(find_source(root, ALL, 6192) != null and find_source(root, ALL, 9064) != null and find_source(root, ALL, 14056) != null, "호칭 is the selected tab; 장비/스탯 show their unselected faces")
	check(find_source(root, NICK, 17052) != null and find_source(root, NICK, 8324) != null and find_source(root, NICK, 372) != null, "the CharacterInfo_NickName page (list frame, 호칭 리스트, 개인 호칭) is drawn")
	var rows: Array = VIEW.nickname_rows(world)
	var panel: Node=controller._character_view.presentation().scene
	world._update_hud()
	await frames(3)
	check(controller._character_view.presentation().scene==panel,"a stat update leaves the nickname panel in place")
	var shown: Array[Node] = []
	find_all(root, NICK, VIEW.NICK_ROW, shown)
	check(shown.size() == mini(rows.size(), VIEW.NICK_ROWS_MAX) and shown.size() >= 1, "one Btn_Select row per held title: %d of %d" % [shown.size(), rows.size()])
	var names: Array[Node] = []
	find_all(root, NICK, VIEW.NICK_NAME, names)
	check(not names.is_empty() and text_of(names[0]) == str(rows[0].name), "the first row names the 작위 title: " + (text_of(names[0]) if not names.is_empty() else ""))
	var infos: Array[Node] = []
	find_all(root, NICK, VIEW.NICK_INFO, infos)
	check(not infos.is_empty() and text_of(infos[0]) == "작위 호칭", "the hidden title's row is not 사용 중")
	check(find_source(root, NICK, 10448) == null, "no 사용중인 호칭이 없습니다 message with a row listed")
	# Tap the 작위 row: the title is shown (saved), the row says 사용 중.
	var revision: int = int(titles.state.revision)
	check(await tap_node(shown[0]), "the 작위 row is tapped")
	await frames(5)
	check(bool(titles.state.display) and int(titles.state.revision) == revision + 1, "the row tap shows the 작위 title through the title runtime (saved)")
	infos.clear()
	find_all(root, NICK, VIEW.NICK_INFO, infos)
	check(not infos.is_empty() and text_of(infos[0]) == "사용 중", "the page is rebuilt: the row says 사용 중")
	check(not str(titles.display_name()).is_empty(), "the HUD badge name is the 작위 display name")
	# Swipe from a live button. No title action on release or cancellation.
	revision = int(titles.state.revision)
	check(dots(false),"initial A indicators")
	var row_point := center_of(find_source(root,NICK,VIEW.NICK_ROW))
	await swipe(row_point,-115,true)
	check(dots(false) and titles.state.revision==revision,"canceled swipe keeps A")
	await swipe(row_point,-115)
	check(dots(true) and titles.state.revision==revision and find_source(root,NICK,VIEW.NICK_ROW)==null and (text_of(find_source(root,PP.PAGE,596))+text_of(find_source(root,NICK,10448))).contains("남작"),"locked B notice, no editable rows")
	var pages := find_source(root,NICK,16236)
	if pages!=null:
		await swipe(center_of(pages),115)
	check(dots(false) and titles.state.revision==revision,"empty page swipe returns to A")
	# Isolated contiguous achievement prefix. Use the existing editor service
	# for both slots, then select the second through the rendered button.
	titles.state.achieved.clear()
	for stage in titles.source.stages:
		titles.state.achieved.append(int(stage.id))
		if titles.personal.unlocked(titles.state): break
	check(titles.personal.edit(0,"별빛",int(titles.state.revision)).ok and titles.personal.edit(1,"새벽",int(titles.state.revision)).ok,"two owned personal titles")
	revision = int(titles.state.revision)
	await swipe(row_point,-115)
	shown.clear()
	var native:=find_source(root,PP.ROW,4832)!=null
	if native:
		find_all(root,PP.ROW,2204,shown)
		shown=shown.filter(func(node:Node):return find_source(node.get_parent(),PP.ROW,4832)!=null)
	else:find_all(root,NICK,VIEW.NICK_ROW,shown)
	check(find_source(root,NICK,2600)!=null and find_source(root,NICK,1708)==null,"개인 호칭 is drawn unchecked with none applied")
	check(dots(true) and shown.size()==2 and titles.state.revision==revision,"B filters out stage, no accidental toggle")
	if shown.size()==2:
		await tap_node(shown[1])
		check(titles.state.revision==revision+1 and titles.display_name()=="새벽" and titles.personal.data(titles.state).active==1 and dots(true),"slot 1 activated once and refresh stays on B")
		check(find_source(root,NICK,1708)!=null and find_source(root,NICK,2600)==null,"개인 호칭 is drawn checked while one is applied")
		infos.clear()
		if native:
			find_all(root,PP.ROW,4036,infos)
			check(infos.size()==1 and text_of(infos[0])=="적용 중","original indicator after refresh")
		else:
			find_all(root,NICK,VIEW.NICK_INFO,infos)
			check(infos.size()==2 and text_of(infos[1])=="사용 중","selected row after refresh")
	# 장비 정보 / 스탯 정보 tabs leave the 호칭 page.
	check(await tap_source(ALL, 9064), "the 스탯 정보 tab is tapped from 호칭")
	check(find_source(root, "UI/FloatingUi/CharacterInfo_StatInfo.csb", 41648) != null and find_source(root, NICK, 17052) == null, "스탯 정보 replaces the 호칭 page")
	check(await tap_source(ALL, 4096) and (find_source(root,PP.ROW,4832)!=null if native else find_source(root, NICK, 17052) != null), "호칭 again from 스탯 정보")
	check(dots(true) and titles.display_name()=="새벽","B and the selection survive the stat tab")
	await swipe(row_point,115)
	check(dots(false) and titles.display_name()=="새벽","swipe back does not equip a common title")
	# 호칭 리스트 opens the original 작위 window.
	check(await tap_source(NICK, 8324), "호칭 리스트 is tapped")
	await frames(5)
	check(not controller.character_is_open(), "호칭 리스트 leaves the character window")
	check(controller.feature_window_is_open("titles") or (hud.get("workspace") as Control).visible, "호칭 리스트 opens the 작위 window")
	hud.call("_close_workspace")
	controller.close_feature_windows()
	await frames(3)
	# 개인 호칭 opens the personal title editor.
	hud.call("_navigate", "character")
	await frames(5)
	await tap_source(ALL, 4096)
	check(await tap_source(NICK, 372), "개인 호칭 is tapped")
	await frames(5)
	var editor: Node = world.find_child("Title523View", true, false)
	if native:
		check(editor==null and dots(true),"original editor page replaces the custom window")
		await verify_personal(controller._character_view.personal_page,titles,world)
	else:
		check(editor != null and bool(editor.get("personal_open")) and (hud.get("workspace") as Control).visible, "개인 호칭 opens the personal title editor")
	hud.call("_close_workspace")
	world.free()
	await frames(3)

func verify_personal(page:RefCounted,titles:Object,world:Node)->void:
	var changes:Array[Node]=[]
	find_all(root,PP.ROW,244,changes)
	check(changes.size()==3 and page.row_scenes.size()==5,"two edit slots and the next free slot")
	if changes.size()!=3:return
	var before:=int(titles.state.revision)
	var disk:=FileAccess.get_sha256(world.save_path())
	await tap_node(changes[2])
	check(is_instance_valid(page.popup),"settings mounted")
	if not is_instance_valid(page.popup):return
	check(await tap_source(PP.FORM,35604) and int(page._color)==int(titles.source.personal.colors[0].id),"white still locked")
	page.editor.text="새이름"
	check(await tap_source(PP.FORM,1992) and int(titles.state.revision)==before and FileAccess.get_sha256(world.save_path())==disk,"cancel without a write")
	await tap_node(changes[2])
	if not is_instance_valid(page.popup):check(false,"open again");return
	var field:Control=page.editor
	await tap(field.get_global_transform_with_canvas()*(field.size*0.5))
	check(field.has_focus(),"authored field receives keyboard focus")
	field.text="별빛"
	check(await tap_source(PP.FORM,1252) and is_instance_valid(page.popup) and titles.state.revision==before,"duplicate stays editable")
	field.text="새이름"
	world.equipment_collections.test_save_writer=func(_path:String,_payload:Dictionary)->Error:return ERR_CANT_CREATE
	await tap_source(PP.FORM,1252)
	world.equipment_collections.test_save_writer=Callable()
	check(is_instance_valid(page.popup) and field.text=="새이름" and FileAccess.get_sha256(world.save_path())==disk,"failed write preserves draft")
	await tap_source(PP.FORM,1252)
	check(titles.personal.data(titles.state).names==["별빛","새벽","새이름"] and titles.display_name()=="새벽" and not is_instance_valid(page.popup),"save without activating")

	# Move the disposable character to the exact source threshold for yellow.
	titles.state.achieved.clear()
	for stage in titles.source.stages:
		titles.state.achieved.append(int(stage.id))
		if int(stage.id)==338:break
	titles.state.revision+=1
	titles.state.personal.changed_at_ms=0
	world.hud.original_main_ui_controller._character_view.refresh()
	await frames(4)
	changes.clear()
	find_all(root,PP.ROW,244,changes)
	if changes.size()!=4:check(false,"new slot and three names");return
	await tap_node(changes[2])
	check(await tap_source(PP.FORM,13824) and page.editor.get_theme_color("font_color").is_equal_approx(Color("#ffde00")),"yellow preview")
	disk=FileAccess.get_sha256(world.save_path())
	await tap_source(PP.FORM,1252)
	check(FileAccess.get_sha256(world.save_path())==disk and titles.display_name()=="새벽","colour draft is not applied or saved before selection")
	var options:Array[Node]=[]
	find_all(root,PP.ROW,2204,options)
	if options.size()<3:check(false,"third name selectable");return
	await tap_node(options[2])
	check(titles.display_name()=="새이름" and titles.personal.data(titles.state).color_rule==62 and world.title_badge.text=="새이름","selected name and original yellow rule applied")
	var deletes:Array[Node]=[]
	find_all(root,PP.ROW,1212,deletes)
	if deletes.size()!=3:check(false,"delete only populated rows");return
	disk=FileAccess.get_sha256(world.save_path())
	for yes in [false,true]:
		await tap_node(deletes[0])
		var dialog:Control=world.hud.get_node_or_null("Root/TwilightConfirmation")
		if dialog==null:check(false,"confirm removal");return
		var target:Control=dialog.confirm_button if yes else dialog.cancel_button
		await tap(target.get_global_transform_with_canvas()*(target.size*0.5))
		if not yes:check(FileAccess.get_sha256(world.save_path())==disk,"cancel deletion")
	check(titles.personal.data(titles.state).names==["새벽","새이름"] and titles.display_name()=="새이름","delete one different name without losing selection")
	world.hud._close_workspace()
	world._load_game(true)
	await frames(5)
	check(world.titles.display_name()=="새이름" and world.titles.personal.data(world.titles.state).color_rule==62 and world.titles.personal.data(world.titles.state).names==["새벽","새이름"],"selection and removal reload")
	print("PERSONAL_PAGE_RESULT ",world.titles.state.revision)
