extends SceneTree
## 에스카로스 on the 요정 숲·영지 활동 page (actual Main with the pack, in the
## Escaros village after a real entry): a landmark button opens the original
## LandMark_Popup_Story (name, original story, 보상 받기 normal only when the
## landmark can be examined now, close), the back key closes the popup before
## the page, and 보상 받기 is the existing examine_landmark. The touchdown reward
## buttons read "N라운드 <artifact> 터치다운 보상 · 이번 주 n회 · <item> ×k" and
## neither they nor the claim's refusal name a rank. The claims are unchanged:
## the same conditions, the same items and the same number of claims (a
## landmark once a day, a touchdown reward once a week per artifact) as the
## service called directly, and the same content523 state saved.
## Fixtures (not original values): level 90 and adena for the entry, the
## player moved next to the landmark, one touchdown this week.
## Headless: buttons by their own activation; with a display, taps.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const Content=preload("res://scripts/content523/content523.gd")
const Panel523=preload("res://scripts/content523/content523_panel.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const Shell=preload("res://tests/source_full_menu_shell_main_test.gd")
const BACK=preload("res://scripts/ui/back_key.gd")
const SAVE_JSON=preload("res://scripts/save/save_json.gd")
const NEAR_ID=4
const ARTIFACT=4
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var hud: Node

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ESCAROS_LANDMARK_FAIL: ",label)
	return ok

## The story's text blocks read as one text inside the ListView: every
## block is in the authored text's own space at its x, and the drawn lines of
## all blocks follow one another at the authored line pitch (no block lies
## over another, none leaves a gap). Scrolled to the top the first line is
## inside the list's clip and the last is clipped; scrolled to the end the
## last line is inside.
func story_layout() -> void:
	var blocks: Array[Node2D]=[]
	for text: Node in kit()._scene.find_children("OriginalText","",true,false):
		if text.get_parent().get_parent().name=="Label_Story":blocks.append(text)
	if not check(blocks.size()==1,"the authored story text"):return
	var first: Node2D=blocks[0]
	for text: Node in first.get_children():
		if str(text.name).begins_with("OriginalTextContinued"):blocks.append(text)
	if not check(blocks.size()==kit().story_blocks and blocks.size()>=2,"the long story is in %d blocks" % blocks.size()):return
	var options: Dictionary=first.get("original_options")
	var pitch: float=float(first.call("source_line_height"))+float(options.get("_line_spacing",0.0))
	# Every drawn line in the authored text's own space (copies are its
	# children, so they also take its colour and the opening fade).
	var lines: Array=[]
	for block: Node2D in blocks:
		var offset: float=0.0 if block==first else block.position.y
		for placement: Dictionary in block.call("line_placements"):
			lines.append({"block":block,"x":float(placement.x),"y":float(placement.y),"at":offset+float(placement.y),"text":str(placement.text)})
	var stacked: bool=lines.size()>=2
	for index: int in range(1,blocks.size()):
		var block: Node2D=blocks[index]
		stacked=stacked and is_zero_approx(block.position.x) and block.rotation==0.0 and block.scale==Vector2.ONE and block.modulate==Color.WHITE and block.self_modulate==first.self_modulate and block.material==first.material and block.visible
	for index: int in range(1,lines.size()):
		stacked=stacked and absf(float(lines[index].at)-float(lines[index-1].at)-pitch)<0.01
	evidence["story_layout"]={"blocks":blocks.map(func(b: Node2D) -> String:return "%s %s %s" % [b.name,b.position,b.get("original_size")]),"lines":lines.size(),"pitch":pitch,"first":lines[0].at if not lines.is_empty() else 0.0,"last":lines[-1].at if not lines.is_empty() else 0.0}
	check(stacked,"every line follows the previous one at the authored pitch, at the story's x, drawn like the authored text: "+str(evidence.story_layout))
	var clip: Control=null
	var up: Node=first.get_parent()
	while up!=null and clip==null:
		if up is Control and (up as Control).clip_contents:clip=up
		up=up.get_parent()
	if not check(clip!=null,"the story is inside the ListView's clip"):return
	var key: String=str(kit()._scrolls.keys()[0]) if kit()._scrolls.size()==1 else ""
	if not check(not key.is_empty(),"the story list scrolls"):return
	# A line's baseline and a point most of a line above it, on screen.
	var inside:=func(line: Dictionary) -> bool:
		var area: Rect2=clip.get_global_rect()
		var t: Transform2D=(line.block as Node2D).get_global_transform()
		return area.has_point(t*Vector2(float(line.x)+1.0,float(line.y))) and area.has_point(t*Vector2(float(line.x)+1.0,float(line.y)-pitch*0.6))
	kit()._scroll_to(key,0.0)
	await frames(2)
	check(inside.call(lines[0]) and not inside.call(lines[-1]),"at the top the first line shows and the last is clipped")
	kit()._scroll_to(key,float(kit()._scrolls[key].min))
	await frames(2)
	check(inside.call(lines[-1]) and not inside.call(lines[0]),"scrolled to the end the last line shows: "+str(lines[-1].text))
	kit()._scroll_to(key,0.0)
	await frames(2)

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func headless() -> bool:
	return DisplayServer.get_name()=="headless"

func tap_at(point: Vector2) -> void:
	for down: bool in [true,false]:
		var event:=InputEventScreenTouch.new();event.index=0;event.pressed=down;event.position=point
		root.push_input(event,true)
		await process_frame
	await frames(8)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*.5)

func page() -> Control:
	return hud.workspace.find_child("Content523Panel",true,false)

func button(name: String) -> Button:
	return page().find_child(name,true,false) as Button if page()!=null else null

func press_button(target: Button) -> void:
	if target==null:return
	var scroll: ScrollContainer=hud.workspace.find_child("Content523Scroll",true,false)
	if scroll!=null:scroll.ensure_control_visible(target)
	await frames(4)
	if headless():target.pressed.emit()
	else:await tap_at(center(target))
	await frames(8)

## A shown source button of the popup whose activation is `method`.
func source_button(node: Node, method: String) -> Object:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():return null
	if node.has_meta("source_button"):
		var source: Variant=node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method())==method:return source
	for child: Node in node.get_children():
		var found: Object=source_button(child,method)
		if found!=null:return found
	return null

func press_source(source: Object) -> void:
	if headless():source._activation.call()
	else:await tap_at(center(source._input_area))
	await frames(8)

func source_texts(node: Node, found: Dictionary) -> void:
	if node.has_meta("source_text"):
		var label: Variant=node.get_meta("source_text")
		if is_instance_valid(label):found[str(node.name)]=str(label.original_options.get("text",""))
	for child: Node in node.get_children():source_texts(child,found)

func kit() -> RefCounted:
	return page().get("_landmark_kit") if page()!=null else null

func open_page() -> bool:
	var area: Control=Shell.area(hud.original_main_ui_controller._menu_scene,Menu.ALL)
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

## The state the claims write: content523's state and the blessing.
func snapshot(service: RefCounted) -> Dictionary:
	return {"content":SAVE_JSON.stringify({"v":service.export_state()}),"blessing":int(world.ain_service.export_state().get("blessing",0)),"bag":world.inventory.duplicate(true)}

func restore(service: RefCounted, saved: Dictionary, ain: Dictionary, bag: Dictionary, instances: Dictionary) -> void:
	service.state=saved.duplicate(true)
	world.ain_service.import_state(ain.duplicate(true))
	world.inventory=bag.duplicate(true)
	world.item_instances=instances.duplicate(true)

func main() -> void:
	var service: RefCounted=world.content523
	var entered: Dictionary=await service.enter_escaros_loading()
	if not check(entered.get("ok",false),"entered Escaros: "+str(entered)):return
	await frames(60)
	var model: Dictionary=Content.models().escaros
	var near: Dictionary=model.landmarks.get(NEAR_ID,{})
	if not check(not near.is_empty() and int(near.land_id)==int(service.here().get("land_id",0)),"the landmark is in this land"):return
	world.player.global_position=service._world_point(near.cell)
	await frames(4)
	# Teleporters of this land (reported: one button per EarthObjectSpawn).
	var teleporters: Array=[]
	for t: Dictionary in model.teleporters:
		if int(t.land_id)==int(service.here().land_id):teleporters.append({"spawn":int(t.spawn_id),"name":str(t.name),"object":str(t.object_name),"cell":t.cell,"to":int(t.route.land_id),"box":t.route.box,"cost":int(t.route.cost)})
	evidence["teleporters"]=teleporters
	# The reference: the claims called directly.
	var saved: Dictionary=service.state.duplicate(true)
	var ain: Dictionary=world.ain_service.export_state().duplicate(true)
	var bag: Dictionary=world.inventory.duplicate(true)
	var instances: Dictionary=world.item_instances.duplicate(true)
	var direct_first: Dictionary=service.examine_landmark(NEAR_ID)
	var direct_again: Dictionary=service.examine_landmark(NEAR_ID)
	var week: Dictionary=service._weekly(service.state.duplicate(true))
	week.escaros.week_touch[str(ARTIFACT)]=1
	service.state=week
	var direct_rank: Dictionary=service.claim_rank_reward(ARTIFACT)
	var direct_rank_again: Dictionary=service.claim_rank_reward(ARTIFACT)
	var direct: Dictionary=snapshot(service)
	check(direct_first.get("ok",false) and not direct_again.get("ok",true) and direct_rank.get("ok",false) and not direct_rank_again.get("ok",true),"the direct claims: once a day, once a week")
	restore(service,saved,ain,bag,instances)
	# The page.
	if not await open_page():return
	var landmark_button: Button=button("Escaros523Landmark_%d" % NEAR_ID)
	if not check(landmark_button!=null and not landmark_button.disabled,"the landmark button opens the popup"):return
	check(landmark_button.text.contains("아인하사드 100"),"the page button keeps the reward: "+landmark_button.text)
	await press_button(landmark_button)
	check(kit()!=null and kit().is_open() and is_zero_approx(hud.workspace.modulate.a),"the page fades out under the floating popup")
	if not check(kit()!=null and kit().is_open(),"LandMark_Popup_Story is open: %s %s" % [str(kit().last_result).left(400) if kit()!=null else "no kit",str(page().last_result).left(200)]):return
	var shown: Dictionary={}
	source_texts(kit()._scene,shown)
	evidence["popup"]=shown
	check(shown.get("Label_Title","")==str(near.name),"its title is the landmark: "+str(shown.get("Label_Title","")))
	var story: String=""
	for text: Node in kit()._scene.find_children("OriginalText*","",true,false):
		var value: String=str(text.get("original_options").get("text",""))
		if value!=str(near.name) and value!="보상 받기":story+=value
	var squeeze:=func(value: String) -> String:return value.replace("\r","").replace("\n","").replace(" ","")
	evidence["story_blocks"]=kit().story_blocks
	check(not str(near.story).is_empty() and squeeze.call(story)==squeeze.call(str(near.story)),"its story is the whole original story (%d blocks)" % kit().story_blocks)
	check(source_button(kit()._scene,"_claim")!=null and kit()._spec()["Nd_LandMark/Btn_Ok_Normal"].visible,"보상 받기 is ready next to the landmark")
	await story_layout()
	# The back key closes the popup first, then the page stays.
	BACK.press_escape(root)
	await frames(6)
	check(not kit().is_open() and page()!=null and str(hud.active_section)=="field_activities523" and is_equal_approx(hud.workspace.modulate.a,1.0),"the back key closes the popup, the page stays and shows again")
	await press_button(button("Escaros523Landmark_%d" % NEAR_ID))
	var claim: Object=source_button(kit()._scene,"_claim")
	if not check(claim!=null,"보상 받기 shown"):return
	await press_source(claim)
	check(not kit().is_open() and page().last_result.get("ok",false),"보상 받기 examines the landmark: "+str(page().last_result))
	# Again today: the popup shows the disabled 보상 받기 and the same refusal.
	await press_button(button("Escaros523Landmark_%d" % NEAR_ID))
	check(kit().is_open() and kit()._spec()["Nd_LandMark/Btn_Ok_Disabled"].visible and not kit()._spec()["Nd_LandMark/Btn_Ok_Normal"].visible,"today's second look: 보상 받기 disabled")
	var before_again: Dictionary=snapshot(service)
	var disabled: Object=source_button(kit()._scene,"_claim")
	if disabled!=null:await press_source(disabled)
	check(snapshot(service)==before_again and str(page().last_result.get("reason",""))==str(direct_again.get("reason","")) and str(hud.message_label.text).contains(str(direct_again.get("reason",""))),"the disabled button answers with the existing refusal: "+str(page().last_result))
	if kit().is_open():BACK.press_escape(root)
	await frames(6)
	# A landmark elsewhere: disabled, its own refusal, nothing paid.
	var far_id: int=-1
	for view: Dictionary in service.landmarks_view():
		if not bool(view.near) and not bool(view.found):far_id=int(view.id);break
	if far_id>=0:
		await press_button(button("Escaros523Landmark_%d" % far_id))
		var before_far: Dictionary=snapshot(service)
		var far_claim: Object=source_button(kit()._scene,"_claim")
		check(kit().is_open() and kit()._spec()["Nd_LandMark/Btn_Ok_Disabled"].visible,"a far landmark: 보상 받기 disabled")
		if far_claim!=null:await press_source(far_claim)
		check(snapshot(service)==before_far and str(page().last_result.get("reason","")).contains("가까이"),"a far landmark pays nothing: "+str(page().last_result))
		if kit().is_open():BACK.press_escape(root)
		await frames(6)
	# The touchdown reward: one touch this week.
	var touched: Dictionary=service._weekly(service.state.duplicate(true))
	touched.escaros.week_touch[str(ARTIFACT)]=1
	service.state=touched
	page().refresh()
	await frames(6)
	var rank: Button=button("Escaros523Rank_%d" % ARTIFACT)
	if not check(rank!=null,"the touchdown reward button"):return
	var artifact: Dictionary={}
	for a: Dictionary in model.artifacts:
		if int(a.id)==ARTIFACT:artifact=a
	var reward: Dictionary=model.rank_reward_by_artifact.get(str(ARTIFACT),{})
	var expected: String="%d라운드 %s 터치다운 보상 · 이번 주 1회 · %s ×%d" % [int(artifact.round),str(artifact.name),Content._item_name(int(reward.class_id)),int(reward.amount)]
	evidence["rank_text"]=rank.text
	check(rank.text==expected and not rank.text.contains("순위") and not rank.text.contains("위 ·") and not rank.text.ends_with("위"),"the button names no rank: "+rank.text)
	await press_button(rank)
	check(page().last_result.get("ok",false) and Array(page().last_result.get("granted",[]))==Array(direct_rank.get("granted",[])),"the same items as the direct claim: "+str(page().last_result.get("granted",[])))
	await press_button(button("Escaros523Rank_%d" % ARTIFACT))
	var refused: String=str(hud.message_label.text)
	check(not refused.contains("순위") and bool(service.rank_rewards()[0].claimed),"a second claim is refused without naming a rank: "+refused)
	check(Panel523._touchdown_text({"reason":"이번 주 순위 보상을 이미 받았습니다"}).reason=="이번 주 터치다운 보상을 이미 받았습니다","the refusal's wording")
	# The same state as the direct claims, and that is what is saved.
	var ui: Dictionary=snapshot(service)
	check(ui.content==direct.content and ui.blessing==direct.blessing and ui.bag==direct.bag,"the page writes the same content523 state, blessing and bag as the direct claims")
	check(world._save_game(true)==OK,"saved")
	var file: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(file is Dictionary and SAVE_JSON.stringify({"v":file.get(Content.SAVE_KEY,{})})==SAVE_JSON.stringify({"v":JSON.parse_string(JSON.stringify(service.export_state()))}),"the saved content523 state is the service's")

func finish(ran: bool) -> void:
	print("ESCAROS_LANDMARK_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran,"evidence":evidence},ran,"the Escaros landmark popup on actual Main")))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	check(Panel523._touchdown_text({"ok":false,"reason":"이번 주 순위 보상을 이미 받았습니다"}).reason=="이번 주 터치다운 보상을 이미 받았습니다","the refusal without the word rank (pack-free)")
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	hud=world.hud
	await frames(30)
	if not is_instance_valid(hud.original_main_ui_controller) or not Content.models().get("escaros",{}).get("ok",false):
		await finish(false)
		return
	world.level=maxi(int(world.level),90)
	world.gold=maxi(int(world.gold),10000000)
	await main()
	await finish(true)
