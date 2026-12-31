extends SceneTree
## Hud_TopMenu 복구 알림 (source_main_death_alarm): counts of unclaimed
## experience / item losses, the imminent variant with its countdown, and,
## with -- --pack=<private original main UI pack directory>, the mounted
## original alarm opening 사망 복구 by a real touch.
const ALARM=preload("res://scripts/ui/original_ui/source_main_death_alarm.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const MENU=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
var checks: int=0
var failures: Array[String]=[]
var touched: int=0

class FakeDeath extends RefCounted:
	var clock: int=1000000
	var state: Dictionary={"records":[]}
	var opened: int=0
	func now() -> int:return clock
	func active_losses(kind: String) -> Array:
		var out: Array=[]
		for entry: Dictionary in state.records:
			if not bool(entry[kind+"_claimed"]) and clock-int(entry.at)<259200:out.append(str(entry.id))
		return out
	func open_ui() -> void:opened+=1

class FakeWorld extends Node:
	var death_recovery:=FakeDeath.new()

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_UI_DEATH_ALARM_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var death:=FakeDeath.new()
	check(ALARM.losses(death)=={"exp":0,"item":0,"expires_in":-1},"no death: nothing to recover")
	death.state.records.append({"id":"1","at":death.clock-1000,"exp_claimed":false,"item_claimed":true})
	death.state.records.append({"id":"2","at":death.clock-259000,"exp_claimed":false,"item_claimed":false})
	death.state.records.append({"id":"3","at":death.clock-300000,"exp_claimed":false,"item_claimed":false})
	var counted: Dictionary=ALARM.losses(death)
	check(int(counted.exp)==2 and int(counted.item)==1,"unclaimed losses within 3 days count per kind: "+str(counted))
	check(int(counted.expires_in)==200,"the first loss expires in 200 s: "+str(counted))
	# Top menu 무게패널티 (Label_Penalty): hidden under 50%, 행동불가 above the
	# 83% limit (weight_penalty523), except for its exempt owners.
	check(not MENU.penalty_for(49,100).shown,"under 50% carried: no 무게패널티 label")
	check(MENU.penalty_for(50,100).shown and MENU.penalty_for(83,100).text=="무게패널티 없음","50-83%: 무게패널티 없음")
	check(MENU.penalty_for(8301,10000).text=="행동불가" and MENU.penalty_for(200,100).text=="행동불가" and MENU.penalty_for(200,100,true).text=="무게패널티 없음","above 83%: 행동불가")
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	print("ORIGINAL_UI_DEATH_ALARM_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"touched":touched,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

func _real_pack(pack_dir: String) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	var pack=SOURCE_PACK.new()
	check(receipt is Dictionary and pack.open(pack_dir,str(receipt.manifest_sha256)).get("ok",false),"the private pack opens")
	var world:=FakeWorld.new()
	var hud:=Node.new()
	world.add_child(hud)
	root.add_child(world)
	root.size=Vector2i(1600,720)
	var menu:=Node2D.new()
	menu.position=Vector2(1200,120)
	root.add_child(menu)
	var alarm=ALARM.new()
	check(alarm.configure(pack,hud).get("ok",false),"the alarm member is in the pack")
	var mounted: Dictionary=alarm.mount(menu)
	check(mounted.get("ok",false),"the alarm mounts at the top menu's ProjectNode: "+str(mounted))
	if not mounted.get("ok",false):return
	var scene: Node2D=alarm.scene()
	var plain: Node2D=scene.source_nodes.get(ALARM.PLAIN[0])
	var imminent: Node2D=scene.source_nodes.get(ALARM.IMMINENT[0])
	var state: Dictionary=alarm.refresh()
	check(not state.shown and not plain.is_visible_in_tree() and not imminent.is_visible_in_tree(),"no loss: no alarm")
	var death: FakeDeath=world.death_recovery
	death.state.records.append({"id":"1","at":death.clock-1000,"exp_claimed":false,"item_claimed":false})
	state=alarm.refresh()
	check(state.shown and not state.imminent and plain.is_visible_in_tree() and not imminent.is_visible_in_tree(),"a loss shows the 복구 알림")
	check(_text(scene,ALARM.PLAIN[3])=="1건 남음" and _text(scene,ALARM.PLAIN[4])=="1건 남음","the tooltip counts the 경험치 / 아이템 losses")
	death.state.records.append({"id":"2","at":death.clock-500,"exp_claimed":false,"item_claimed":true})
	state=alarm.refresh()
	check(state.tooltip and (scene.source_nodes.get(ALARM.PLAIN[2]) as Node2D).is_visible_in_tree() and _text(scene,ALARM.PLAIN[3])=="2건 남음","a new loss shows the tooltip with the new count")
	await process_frame
	# FieldMinimap is Z 35 + 36, the top menu's coordinates Z 35, a window 35 + 150.
	for tooltip: int in [ALARM.PLAIN[2],ALARM.IMMINENT[2]]:
		var z: int=35+(scene.source_nodes.get(tooltip) as Node2D).z_index
		check(z>71 and z<185,"the tooltip is drawn over the field map and under the windows: %d" % z)
	check(await _tap(scene,ALARM.PLAIN[1]) and death.opened==1,"touching 복구 알림 opens 사망 복구")
	death.clock+=259200-1000-120
	state=alarm.refresh()
	check(state.imminent and imminent.is_visible_in_tree() and not plain.is_visible_in_tree(),"under an hour left: the 복구 종료 시간 임박 alarm")
	check(_text(scene,ALARM.IMMINENT[5])=="02:00","the countdown shows the time left: "+_text(scene,ALARM.IMMINENT[5]))
	await process_frame
	check(await _tap(scene,ALARM.IMMINENT[1]) and death.opened==2,"touching the imminent alarm opens 사망 복구")
	for entry: Dictionary in death.state.records:
		entry.exp_claimed=true
		entry.item_claimed=true
	state=alarm.refresh()
	check(not state.shown and not plain.is_visible_in_tree() and not imminent.is_visible_in_tree(),"all recovered: the alarm hides")
	menu.queue_free()
	world.queue_free()

func _text(scene: Node2D, offset: int) -> String:
	var node: Node=scene.source_nodes.get(offset)
	if node==null:return ""
	if node.has_meta("source_text"):return str(node.get_meta("source_text").original_options.get("text",""))
	if node.has_meta("source_bitmap_text"):return str(node.get_meta("source_bitmap_text")._options.get("text",""))
	return ""

func _tap(scene: Node2D, offset: int) -> bool:
	var node: Node=scene.source_nodes.get(offset)
	if not is_instance_valid(node) or not (node as CanvasItem).is_visible_in_tree() or not node.has_meta("source_button"):return false
	var area: Control=node.get_meta("source_button").get("_input_area")
	if not is_instance_valid(area) or not area.is_visible_in_tree():return false
	var point: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
	for pressed: bool in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.pressed=pressed
		touch.position=point
		root.push_input(touch,true)
		await process_frame
	await process_frame
	touched+=1
	return true
