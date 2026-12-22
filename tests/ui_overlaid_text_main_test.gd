extends SceneTree
## Our own text and doubled rows over original windows (UI audit items 15,
## 29, 42), on actual Main with the private UI pack (--source523-pack), by
## real screen touches from the HUD menu:
## - 설정 > 정보 (Option_Tab_Info): the authored Logo shares the 쿠폰 slot and
##   Google (결제) shares the 접속 종료 slot; one row per slot is drawn (쿠폰,
##   접속 종료), so the logo no longer covers the coupon field and 캐릭터 선택
##   no longer lies over GOOGLE 결제 계정 변경. 쿠폰 확인 still reaches
##   World.redeem_promo_code and 캐릭터 선택 still reaches
##   World.return_to_character_lobby.
##   The 버전 정보 text fits its authored 500x45 Text_Desc (no cut line) and
##   stays left of 만든 사람들.
## - 거래소 (Trade_All): Btn_Server_On/Label keeps its authored text (the
##   client's "서버 거래소", UIStaticTextData TRADE_ALL\ND_TOPMENU\
##   BTN_SERVER_ON\LABEL), not the TWILIGHT "로컬 거래소".
## - 질서의 연금 (Refine_All): Label_Notice, the original 연금술 시스템 메세지
##   slot, carries no developer ContentsControl note.
## With a GL display the windows are captured (`-- --overlay-capture-dir=`;
## original pixels: keep them out of the repository).
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const Shell=preload("res://tests/source_full_menu_shell_main_test.gd")
const TREE=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const METRICS=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const INFO: String="Option_Tab_Info/RightContents/"
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var hud: Node
var controller: Node
var capture_dir: String=""

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("UI_OVERLAID_TEXT_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func tap(control: Control, label: String) -> bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),"visible: "+label):return false
	var point: Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	if not check(root.get_visible_rect().has_point(point),"on screen: "+label):return false
	for down: bool in [true,false]:
		var event:=InputEventScreenTouch.new();event.pressed=down;event.position=point
		root.push_input(event,true)
		await process_frame
	await frames(8)
	return true

func find_button(node: Node,method: String,argument: String="") -> Control:
	if node is CanvasItem and not node.is_visible_in_tree():return null
	if node.has_meta("source_button"):
		var btn: Variant=node.get_meta("source_button")
		if is_instance_valid(btn) and "_activation" in btn and btn._activation.is_valid() and btn._input_available():
			if str(btn._activation.get_method())==method and (argument.is_empty() or argument in str(btn._activation.get_bound_arguments())):return btn._input_area
	for child: Node in node.get_children():
		var item:=find_button(child,method,argument)
		if item!=null:return item
	return null

func capture(name: String) -> void:
	# frame_post_draw is never emitted under --headless: check first, then wait.
	if DisplayServer.get_name()=="headless" or capture_dir.is_empty():return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(capture_dir)
	root.get_texture().get_image().save_png(capture_dir.path_join(name+".png"))

func menu_tile(id: String) -> bool:
	hud._close_workspace()
	await frames()
	if not await tap(Shell.area(controller._menu_scene,Menu.ALL),"menu for "+id):return false
	var tile: Control=hud.workspace.find_child("MenuTile_"+id,true,false)
	if not check(tile!=null,"menu tile "+id):return false
	var parent:=tile.get_parent()
	while parent!=null and parent!=hud:
		if parent is ScrollContainer:parent.ensure_control_visible(tile)
		parent=parent.get_parent()
	await frames(4)
	return await tap(tile,"menu tile "+id)

func node_of(scene: Node2D, map: Dictionary, suffix: String) -> Node2D:
	var located: Dictionary=TREE.locate(scene,map,suffix)
	return located.player.source_nodes[located.offset] if located.get("ok",false) else null

func drawn(scene: Node2D, map: Dictionary, suffix: String) -> bool:
	var node: Node2D=node_of(scene,map,suffix)
	return node!=null and node.is_visible_in_tree()

func label_of(scene: Node2D, map: Dictionary, suffix: String) -> Node2D:
	var node: Node2D=node_of(scene,map,suffix)
	return node.get_meta("source_text") if node!=null and node.has_meta("source_text") else null

func settings() -> void:
	if not await menu_tile("settings"):return
	var window: RefCounted=controller.feature_window("options")
	if not check(window!=null and window.is_open(),"설정 opens Option_All by touch"):return
	if not await tap(find_button(hud,"_tab_requested","info"),"정보 tab"):return
	await frames(10)
	var scene: Node2D=window._scene
	var map: Dictionary=window._out
	var rows: Dictionary={}
	for row: String in ["Logo","Coupon","Google","Contact","Version","Btn_Credit"]:rows[row]=drawn(scene,map,INFO+row)
	evidence["info_rows_drawn"]=rows
	check(not rows.Logo and rows.Coupon,"the 쿠폰 slot draws 쿠폰 only (no logo over the field)")
	check(not rows.Google and rows.Contact,"the 접속 종료 slot draws 접속 종료 only (no 결제 row under 캐릭터 선택)")
	var title: Node2D=label_of(scene,map,INFO+"Contact/Text_Title")
	check(title!=null and str(title.original_options.text)=="접속 종료","the slot's title is the authored 접속 종료")
	# 버전 정보 fits the authored Text_Desc and stays left of 만든 사람들.
	var version: Node2D=label_of(scene,map,INFO+"Version/Text_Desc")
	if check(version!=null,"버전 정보 text"):
		var lines: int=version.source_lines.size()
		var fits: bool=lines*version.source_line_height()<=version.original_size.y+0.5
		var widest: float=0.0
		for line: String in version.source_lines:widest=maxf(widest,METRICS.width(version.original_font,line,int(version.original_options.fontSize)))
		var credit: Control=find_button(hud,"_say")
		var right: float=(version.get_global_transform_with_canvas()*Vector2((version.original_size.x+widest)/2.0,0.0)).x
		var credit_left: float=credit.get_global_rect().position.x if credit!=null else INF
		evidence["version"]={"text":str(version.original_options.text),"lines":lines,"fits_box":fits,"right_px":snappedf(right,0.1),"credit_left_px":snappedf(credit_left,0.1)}
		check(fits,"버전 정보 has no cut line (%s)" % str(evidence.version))
		check(right<=credit_left,"버전 정보 stays left of 만든 사람들 (%s)" % str(evidence.version))
	await capture("settings_info")
	# 쿠폰: the authored 확 인 still redeems through World.redeem_promo_code.
	var before: String=str(hud.message_label.text)
	window._coupon_editor.text="NOT-A-CODE"
	if await tap(find_button(hud,"_coupon_requested"),"쿠폰 확 인"):
		check(str(hud.message_label.text)!=before and not str(hud.message_label.text).is_empty(),"쿠폰 확 인 answers through the redeem path (%s)" % str(hud.message_label.text))
	# 캐릭터 선택 (last: it leaves the game): World.return_to_character_lobby
	# starts, or answers why this profile keeps its character.
	if await tap(find_button(hud,"_lobby_requested"),"캐릭터 선택"):
		var answered: bool=bool(world.get("returning_to_character_lobby")) or str(hud.message_label.text).contains("캐릭터")
		evidence["lobby"]={"returning":world.get("returning_to_character_lobby"),"message":str(hud.message_label.text)}
		check(answered and not window.is_open(),"캐릭터 선택 reaches the character lobby return (%s)" % str(evidence.lobby))

func exchange() -> void:
	if not await menu_tile("exchange"):return
	await frames(10)
	var window: RefCounted=controller.feature_window("trade")
	if not check(window!=null and window.get("_scene")!=null,"거래소 opens Trade_All by touch"):return
	var label: Node2D=label_of(window._scene,window._out,"Nd_TopMenu/Btn_Server_On/Label")
	var authored: String=""
	for row: Dictionary in DEF.rows("UIStaticTextData_Korean"):
		if str(row.get("TextDesc",""))=="TRADE_ALL\\ND_TOPMENU\\BTN_SERVER_ON\\LABEL":authored=str(row.get("Text",""))
	var shown: String=str(label.original_options.text) if label!=null else ""
	evidence["exchange_title"]={"shown":shown,"authored_table":authored}
	check(shown!="로컬 거래소" and not shown.is_empty(),"the 거래소 top label is not the TWILIGHT 로컬 거래소 (%s)" % shown)
	check(authored.is_empty() or shown==authored,"the 거래소 top label is the client's text (%s / %s)" % [shown,authored])
	await capture("exchange")
	hud._close_workspace()
	await frames()

func refine() -> void:
	# 질서의 연금 opens from 연금술 > 질서 (renewal_hud.ORIGINAL_ROUTE_TILES).
	if not await menu_tile("refine523"):return
	await frames(6)
	if not await tap(find_button(hud,"_choose_order"),"연금술 > 질서"):return
	await frames(10)
	var window: RefCounted=controller.get("_refine_window")
	if not check(window!=null and window.get("_scene")!=null,"질서의 연금 opens Refine_All by touch"):return
	var text: String=""
	var shown: bool=false
	for node: Node in window._scene.find_children("Label_Notice","",true,false):
		if node is CanvasItem and node.has_meta("source_text"):
			text=str(node.get_meta("source_text").original_options.text)
			shown=(node as CanvasItem).is_visible_in_tree()
	evidence["refine_notice"]={"text":text,"drawn":shown}
	check(not text.contains("ContentsControl") and not text.contains("원본 523"),"Label_Notice carries no developer note (%s)" % text)
	await capture("bless_refine")
	hud._close_workspace()
	await frames()

func finish(mounted: bool) -> void:
	var result: Dictionary={"checks":checks,"failures":failures,"mounted":mounted,"evidence":evidence}
	print("UI_OVERLAID_TEXT_RESULT ",JSON.stringify(PRESENCE.skipped(result,mounted,"original 설정 / 거래소 / 질서의 연금 windows on actual Main")))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--overlay-capture-dir="):capture_dir=arg.trim_prefix("--overlay-capture-dir=")
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	hud=world.hud
	controller=hud.get("original_main_ui_controller")
	var mounted: bool=is_instance_valid(controller) and controller.get("_pack")!=null and controller.get("_menu_scene")!=null
	if not mounted:
		await finish(false)
		return
	await frames(30)
	await exchange()
	await refine()
	await settings()
	await finish(true)
