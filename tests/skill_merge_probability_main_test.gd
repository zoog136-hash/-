extends SceneTree
## 스킬 카드 합성 확률: the original Common_Compose popup on actual Main, by
## touch at 2000x897 (메뉴 -> 스킬 카드 -> 합성 -> 합성 확률). Each source grade
## lists exactly the cards the merge draws from, with the shares of its uniform
## draw; looking spends, rolls and saves nothing. Without the pack only the
## share rule runs.
## -- --capture-dir=<dir> saves screenshots (never commit them).
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_skill_card_window.gd")
const POPUP=preload("res://scripts/ui/original_ui/source_main_compose_probability_window.gd")
const GRADE_FX=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const INFO: String=WINDOW.COMPOSE_INFO
## Material grade -> the original chance as the sentence shows it.
const CHANCES={1:"1",4:"12",5:"11"}
const COMMON_CARD: int=14991
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var capture_dir: String=""
var ran: bool=false
var w: Node
var hud: Node
var window: RefCounted
var user_files: Dictionary={}

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	run.call_deferred()

func ck(ok: bool, note: String) -> bool:
	checks+=1
	if not ok:
		failures.append(note)
		printerr("SKILL_MERGE_PROBABILITY_FAIL: ",note)
	return ok

func run() -> void:
	for count: int in [1,2,3,6,7]:
		var cards: Array=range(count).map(func(i: int) -> Dictionary:return {"card_id":i+1,"name":"카드 %d" % i})
		var found: Array=POPUP.shares(cards,4)
		ck(found.size()==count and absf(total(found)-100.0)<0.0000001 and found.all(func(row: Dictionary) -> bool:return is_equal_approx(row.percent,100.0/count) and row.grade_id==4),"%d equal shares sum to 100%%" % count)
	ck(POPUP.shares([],4).is_empty() and POPUP.share_text(100.0/6.0)=="16.66667%" and POPUP.share_text(100.0)=="100.00000%","the authored five decimals, rounded at the sixth")
	if not DEF.not_installed():
		snapshot_user("user://")
		for full: String in user_files:
			if full.get_file().begins_with("twilight_v20_save"):DirAccess.remove_absolute(full)
		await main_flow()
		if is_instance_valid(w):
			w.queue_free()
			await process_frame
		restore_user("user://")
	print("SKILL_MERGE_PROBABILITY_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},ran,"합성 확률 popup on actual Main")))
	quit(0 if failures.is_empty() else 1)

func total(rows: Array) -> float:
	var sum: float=0.0
	for row: Dictionary in rows:sum+=float(row.percent)
	return sum

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full, FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func touch(point: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=3;event.pressed=pressed;event.position=point
		root.push_input(event,true)
		await process_frame
	await process_frame

func centre(area: Control) -> Vector2:
	return area.get_global_transform_with_canvas()*(area.size*0.5)

func area_of(owner: RefCounted, suffix: String) -> Control:
	var located: Dictionary=owner._locate(owner._scene,owner._out,suffix)
	if not located.get("ok",false):return null
	var node: Node=located.player.source_nodes[located.offset]
	return node.get_meta("source_button")._input_area if node.has_meta("source_button") else null

func press(owner: RefCounted, suffix: String) -> bool:
	var area: Control=area_of(owner,suffix)
	if not ck(is_instance_valid(area) and area.is_visible_in_tree(),"visible control "+suffix):return false
	await touch(centre(area))
	return true

func back_key() -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=KEY_ESCAPE;event.physical_keycode=KEY_ESCAPE;event.pressed=pressed
		root.push_input(event,true)
		await process_frame

func capture(label: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(capture_dir)
	root.get_texture().get_image().save_png(capture_dir.path_join(label+".png"))

func popup() -> RefCounted:
	return window._probability

func popup_open() -> bool:
	return window.probability_scene()!=null

func label(owner_scene: Node2D, node_name: String) -> Node:
	for node: Node in owner_scene.find_children(node_name,"Node2D",true,false):
		if node.has_meta("source_text"):return node
	return null

func text(node: Node) -> String:
	return str(node.get_meta("source_text").original_options.text) if node!=null else ""

func bound_text(suffix: String) -> String:
	var located: Dictionary=popup()._locate(popup()._scene,popup()._out,suffix)
	return text(located.player.source_nodes[located.offset]) if located.get("ok",false) else "(missing) "+suffix

func list_path() -> String:
	return POPUP.LIST

func list_rows() -> Array:
	return popup()._list(popup()._scene,popup()._out,list_path()).content.get_children()

func list_key() -> String:
	return str(popup()._list(popup()._scene,popup()._out,list_path()).key)

## The grade row at `index` of the 합성 tab, tapped at its own button.
func tap_grade(index: int) -> bool:
	var rows: Array=window._list(window._scene,window._out,"SkillCard_Tab_Compose/ListView_Class").content.get_children()
	for node: Node in rows[index].find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var area: Control=node.get_meta("source_button")._input_area
		if is_instance_valid(area) and area.is_visible_in_tree():
			await touch(centre(area))
			return true
	return ck(false,"grade row %d has a button" % index)

func shown() -> String:
	return str(hud.message_label.text)

func answer(accept: bool) -> void:
	for i: int in 8:
		var dialog: Variant=hud.get_node_or_null("Root/TwilightConfirmation")
		if not is_instance_valid(dialog) or dialog.is_queued_for_deletion():return
		await touch(centre(dialog.confirm_button if accept else dialog.cancel_button))

## Everything a look must leave alone.
func state() -> Dictionary:
	var cards: RefCounted=w.skill_cards523
	return {"cards":cards.export_state().duplicate(true) if cards.export_state() is Dictionary else cards.export_state(),"revision":cards.revision,"rng":cards.rng.state,"quotes":cards._quotes.duplicate(true),
		"gold":w.gold,"inventory":w.inventory.duplicate(true),"registered":window.registered.duplicate(),"save":FileAccess.get_sha256(w.save_path())}

## An rng state whose next merge succeeds at `probability` with card `index`.
func seed_for(index: int, count: int, probability: int) -> int:
	var rng:=RandomNumberGenerator.new()
	for value: int in range(1,200000):
		rng.seed=value
		var before: int=rng.state
		if rng.randi_range(0,999999)<probability and rng.randi_range(0,count-1)==index:return before
	return 0

## No field fight: a monster's hit makes the automatic potion change the bag
## and the save while a popup is looked at.
func quiet_field() -> void:
	w.field_population.set_process(false)
	w.player.set_physics_process(false)
	w.monsters_root.process_mode=Node.PROCESS_MODE_DISABLED

func main_flow() -> void:
	root.size=Vector2i(2000,897)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer=-100000
	if not ck(QA.enter_game(w,"마법사"),"actual mage Main"):return
	await process_frame
	quiet_field()
	hud=w.hud
	# Tables without the UI pack: no original window to look at.
	if not is_instance_valid(hud.original_main_ui_controller):return
	var feature: RefCounted=w.skill_cards523
	# The 메뉴 tile is the entry a player has.
	hud.toggle_menu()
	for frame: int in 3:await process_frame
	var tile: Control=hud.workspace.find_child("MenuTile_skill_card523",true,false)
	if not ck(is_instance_valid(tile) and tile.is_visible_in_tree(),"the 스킬 카드 menu tile"):return
	hud.menu_scroll_view.ensure_control_visible(tile)
	await process_frame
	await touch(centre(tile))
	window=hud.original_main_ui_controller.feature_window("skill_cards")
	if not ck(window!=null and window.is_open(),"the tile opens the original skill card window"):return
	ran=true
	if not await press(window,"Nd_SkillCard_Tab/Btn_Compose_Off"):return
	ck(window.tab=="compose" and window.registered.is_empty(),"the 합성 tab without a registered card")
	# Every grade, with no material held or registered.
	var before: Dictionary=state()
	var grades: Array=WINDOW.MERGE_TARGET.keys()
	for index: int in grades.size():
		await check_grade(index,int(grades[index]))
	ck(state()==before,"looking at every grade spends, quotes, rolls and saves nothing")
	await long_list()
	await tap_grade(0)
	await leaks()
	ck(state()==before,"ten more looks change nothing")
	await fixed()
	await merges(feature)
	if not is_instance_valid(window) or not window.is_open():return
	if ck(await press(window,INFO+"Btn_Probability") and popup_open(),"the popup opens again after the merges"):
		hud._close_workspace()
		await process_frame
		ck(not window.is_open() and not popup_open(),"closing the workspace closes the popup too")

func check_grade(index: int, source: int) -> void:
	var name: String=str(WINDOW.GRADES[source])
	if not await tap_grade(index):return
	if not ck(window.compose_grade==source,"touching the grade row selects "+name):return
	var started: int=Time.get_ticks_usec()
	if not await press(window,INFO+"Btn_Probability"):return
	if not ck(popup_open(),name+": 합성 확률 opens the original popup"):return
	evidence["open_frames_ms_"+name]=snappedf((Time.get_ticks_usec()-started)/1000.0,0.1)
	evidence["nodes_"+name]=popup()._scene.find_children("*","",true,false).size()
	var sentence: String=str(DEF.row("UITextData_Korean",49984).Description).replace("{0}",CHANCES[source])
	ck(bound_text(POPUP.CHANCE)==sentence and sentence.contains(CHANCES[source]+"%"),name+": success sentence: "+bound_text(POPUP.CHANCE))
	ck(shown()!=sentence,name+": no message line beside the popup")
	ck(bound_text("Nd_Info/Label_Title")==DEF.row("UITextData_Korean",53924).Description and bound_text("Nd_Info/Panel_Probability/Label_Title")==DEF.row("UITextData_Korean",57213).Description,name+": the authored titles")
	ck(not popup()._locate(popup()._scene,popup()._out,"Nd_TryInfo/Label_Title").get("ok",false),name+": no try reward page")
	var notice: Array=DEF.rows("UIStaticTextData_Korean").filter(func(row: Dictionary) -> bool:return row.TextDesc=="COMMON_COMPOSE\\ND_NOTICE\\LABEL") if index==0 else []
	if index==0:ck(notice.size()==1 and bound_text(POPUP.NOTICE)==notice[0].Text,"the notice is the client's text table row")
	# The pool the merge itself draws from.
	var target: int=int(WINDOW.MERGE_TARGET[source])
	var pool: Array=w.skill_cards523.merge_candidates(target)
	var rows: Array=list_rows()
	if not ck(not pool.is_empty() and rows.size()==pool.size()+1,name+": one title row and one row per candidate: %d / %d" % [rows.size(),pool.size()]):return
	ck(text(label(rows[0],"Label_Class"))=="[%s]" % name and text(label(rows[0],"Label"))==DEF.row("UITextData_Korean",54064).Description,name+": the title row: "+text(label(rows[0],"Label_Class")))
	var sum: float=0.0
	var tint: Array=GRADE_FX.name_rgb({"grade_id":target})
	for i: int in pool.size():
		var card: Node=label(rows[i+1],"Label")
		var share: String=text(label(rows[i+1],"Label_Probability"))
		ck(text(card)==pool[i].name and share=="%.5f%%" % (100.0/pool.size()),"%s: %s %s" % [name,text(card),share])
		ck(card.get_meta("source_rgba").slice(0,3).map(func(v: Variant) -> int:return int(v))==tint and tint.size()==3,name+": the card name in its grade colour")
		sum+=share.trim_suffix("%").to_float()
	ck(absf(total(popup().rows)-100.0)<0.0000001 and absf(sum-100.0)<=0.000005*pool.size()+0.0000001,"%s: the shares sum to 100%% (shown %.5f)" % [name,sum])
	evidence["candidates_"+name]=pool.size()
	await capture("probability_%d" % source)
	await drag(-400.0)
	var view: Dictionary=popup()._scrolls[list_key()]
	ck(is_equal_approx(view.value,view.min),name+": the list is at its end")
	# Presses beside the popup and on every control of the window behind it.
	var held: Array=[window.tab,window.compose_grade,window.registered.duplicate(),window.fixed_mode,window._scene]
	var points: Array[Vector2]=[Vector2(6,6),Vector2(1990,890)]
	for suffix: String in ["Nd_TopMenu/Btn_Close","Nd_SkillCard_Tab/Btn_Skill_Off",INFO+"Btn_Auto",INFO+"Btn_Compose",INFO+"Btn_Probability",INFO+"Nd_TabMenu/Btn_Fixed_Off"]:
		var area: Control=area_of(window,suffix)
		if ck(is_instance_valid(area),"the window behind has "+suffix):points.append(centre(area))
	for point: Vector2 in points:await touch(point)
	ck(window.is_open() and popup_open() and held==[window.tab,window.compose_grade,window.registered,window.fixed_mode,window._scene],name+": no touch reaches the window behind")
	# 닫 기 on even rows, the back key on odd ones: only the popup closes.
	if index%2==0:await press(popup(),"Btn_Cancel")
	else:await back_key()
	ck(not popup_open() and window.is_open() and window.tab=="compose" and window.compose_grade==source and hud.active_section=="skill_card523",name+": only the popup closes")

func drag(distance: float) -> void:
	var located: Dictionary=popup()._list(popup()._scene,popup()._out,list_path())
	var at: Vector2=(located.content as Node2D).get_parent().get_global_transform_with_canvas()*Vector2(located.size.x*0.5,-located.size.y*0.5)
	var press_event:=InputEventScreenTouch.new()
	press_event.index=3;press_event.pressed=true;press_event.position=at
	root.push_input(press_event,true)
	await process_frame
	for step: int in 4:
		var move:=InputEventScreenDrag.new()
		move.index=3;move.relative=Vector2(0,distance*0.25);at+=move.relative;move.position=at
		root.push_input(move,true)
		await process_frame
	var release:=InputEventScreenTouch.new()
	release.index=3;release.pressed=false;release.position=at
	root.push_input(release,true)
	await process_frame

## No class has a pool longer than the authored list, so a long one is made up.
func long_list() -> void:
	var cards: Array=range(40).map(func(i: int) -> Dictionary:return {"card_id":i+1,"name":"긴 목록 %d" % i})
	var opened: Dictionary=popup().open(window._parent.get_ref(),"긴 목록",1,"일반",popup().shares(cards,4))
	if not ck(opened.get("ok",false),"a forty-card list opens"):return
	await process_frame
	var view: Dictionary=popup()._scrolls[list_key()]
	ck(float(view.min)<-600.0,"forty cards are longer than the authored list")
	for i: int in 12:
		if is_equal_approx(view.value,view.min):break
		await drag(-280.0)
	ck(is_equal_approx(view.value,view.min) and popup_open(),"touch drags reach the last card: %s / %s" % [view.value,view.min])
	await capture("probability_long_end")
	await press(popup(),"Btn_Cancel")
	ck(not popup_open() and window.is_open(),"the long list closes")

func leaks() -> void:
	var counts: Array=[]
	var ms: Array=[]
	for cycle: int in 11:
		var started: int=Time.get_ticks_usec()
		window._merge_probability()
		ms.append(snappedf((Time.get_ticks_usec()-started)/1000.0,0.1))
		if not ck(popup_open(),"cycle %d opens" % cycle):return
		await process_frame
		if cycle%2==0:await press(popup(),"Btn_Cancel")
		else:await back_key()
		for frame: int in 2:await process_frame
		ck(not popup_open() and window.is_open(),"cycle %d closes" % cycle)
		counts.append([window._parent.get_ref().find_children("*","",true,false).size(),int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))])
	ck(counts[10]==counts[0],"ten open / close cycles leave no node: "+str([counts[0],counts[10]]))
	evidence["reopen_ms"]=ms

## 확정 합성 keeps its one sentence.
func fixed() -> void:
	if not await press(window,INFO+"Nd_TabMenu/Btn_Fixed_Off"):return
	ck(window.fixed_mode,"the 확정 합성 tab")
	await press(window,INFO+"Btn_Probability")
	ck(not popup_open() and shown().begins_with("확정 합성 (일반 ") and shown().contains("100%"),"확정 합성 keeps its sentence: "+shown())
	await press(window,INFO+"Nd_TabMenu/Btn_Normal_Off")
	ck(not window.fixed_mode,"back on 일반 합성")

## The listed cards are the ones really drawn: one winning draw per listed
## position through the feature's own rng, then the whole route by touch.
func merges(feature: RefCounted) -> void:
	for source: int in [4,5]:
		var target: int=int(WINDOW.MERGE_TARGET[source])
		var rule: Dictionary=feature.merge_rule(source)
		var pool: Array=feature.merge_candidates(target)
		var cost: int=int(rule.SourceAmount)
		var material: int=int(feature.merge_candidates(source)[0].card_id)
		var cards: Array=[]
		cards.resize(cost*pool.size()+1)
		cards.fill(material)
		if not ck(feature.acquire(cards).get("ok",false),"materials of grade %d" % source):return
		var drawn: Array=[]
		for index: int in pool.size():
			feature.rng.state=seed_for(index,pool.size(),int(rule.SuccessProbability))
			var quote: Dictionary=feature.merge_quote(source)
			var done: Dictionary=feature.merge_execute(str(quote.get("token","")))
			drawn.append(int(done.get("result",{}).get("card_id",0)))
		ck(drawn==pool.map(func(card: Dictionary) -> int:return int(card.card_id)),"grade %d: every listed card is one equal draw: %s" % [source,str(drawn)])
	var common: Array=[]
	common.resize(10)
	common.fill(COMMON_CARD)
	if not ck(feature.acquire(common).get("ok",false),"nine common duplicates"):return
	window._stage()
	if not await press(window,INFO+"Btn_Auto"):return
	ck(window._registered_count()==8,"eight cards registered")
	# With materials held a stray quote would be made: nothing may change.
	var registered: Dictionary=window.registered.duplicate()
	var looked: Dictionary=state()
	await press(window,INFO+"Btn_Probability")
	ck(popup_open(),"the popup opens over registered cards")
	await press(popup(),"Btn_Cancel")
	ck(window.registered==registered and feature.spare(COMMON_CARD)==9,"the registered cards stay")
	ck(state()==looked,"a look with registered cards makes no quote and spends, rolls and saves nothing")
	var rule: Dictionary=feature.merge_rule(1)
	feature.rng.state=1
	var losing:=RandomNumberGenerator.new()
	for value: int in range(1,1000):
		losing.seed=value
		var before: int=losing.state
		if losing.randi_range(0,999999)>=int(rule.SuccessProbability):
			feature.rng.state=before
			break
	await press(window,INFO+"Btn_Compose")
	ck(hud.get_node_or_null("Root/TwilightConfirmation")!=null,"합 성 still asks")
	await answer(true)
	ck(feature.spare(COMMON_CARD)==1 and not window._fusion_result.get("success",true),"the merge still runs: eight cards spent on the seeded failure")
	window._fusion_opened=true
	window._dismiss_fusion()
	ck(window.registered.is_empty() and window.is_open(),"back on the 합성 tab")
