extends "res://tests/skill_merge_probability_main_test.gd"
## A window that is still open when its World goes must go with it (캐릭터
## 선택, 재시작): actual Main, freed with the window open, for the card fusion
## window (its card grid used to hold it) with the 합성 확률 popup over it, a
## result window with its closing callback, and the 혈맹 window (its name field
## used to strand its editor, which held the window). Four Worlds
## with the fusion window open leave no more objects than four without, and
## leaving writes no save and gives nothing.
const FUSION=preload("res://scripts/ui/original_ui/source_main_card_fusion_window.gd")
const LEAVE: Array[String]=["none","popup","popup","popup","popup","none","none","result","clan"]
var objects: Dictionary={}
var done_calls: Array[int]=[0]

func ck(ok: bool, note: String) -> bool:
	checks+=1
	if not ok:
		failures.append(note)
		printerr("FEATURE_WINDOW_WORLD_RELEASE_FAIL: ",note)
	return ok

func run() -> void:
	if not DEF.not_installed():
		snapshot_user("user://")
		for full: String in user_files:
			if full.get_file().begins_with("twilight_v20_save"):DirAccess.remove_absolute(full)
		root.size=Vector2i(2000,897)
		ran=true
		for index: int in LEAVE.size():
			if not await leave_with(LEAVE[index],index):break
		if objects.size()==LEAVE.size():
			# The first World fills the shared caches; the later ones compare.
			var plain: int=int(objects[6])-int(objects[5])
			var open: int=int(objects[4])-int(objects[2])
			ck(open<=2*plain+40,"two more Worlds left with the window open keep %d objects, one without it %d" % [open,plain])
		restore_user("user://")
	print("FEATURE_WINDOW_WORLD_RELEASE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":objects},ran,"windows left open when actual Main goes")))
	quit(0 if failures.is_empty() else 1)

func leave_with(what: String, index: int) -> bool:
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer=-100000
	if not ck(QA.enter_game(w,"마법사"),"actual mage Main"):return false
	await process_frame
	quiet_field()
	hud=w.hud
	for frame: int in 3:await process_frame
	var controller: Node=hud.original_main_ui_controller
	if what=="popup":
		hud.open_card_fusion("변신")
		window=controller.feature_window("card_fusion")
		if window!=null:
			window._probability()
			ck(window.probability_scene()!=null,"the 합성 확률 popup is open")
	elif what=="result":
		var record: Dictionary=w.card_draw_fusion.pools["변신"]["고급"][0].record
		controller.try_open_overlay_window("fusion_result",[[record.duplicate(true)],"변신",true,func() -> void:done_calls[0]+=1])
		window=controller.feature_window("fusion_result")
	elif what=="clan":
		controller.try_open_clan_window(w)
		window=controller._clan_window
	if what!="none" and not ck(window!=null and window.is_open(),what+": the window is open"):return false
	await process_frame
	var held: Dictionary={"controller":weakref(controller)}
	if window!=null:held["window"]=weakref(window)
	if what=="popup":held["popup"]=weakref(window._probability_popup)
	var before: Array=[FileAccess.get_sha256(w.save_path()),w.gold,w.inventory.hash(),JSON.stringify(w.card_draw_fusion.export_state()).hash()]
	var after: Array=[]
	# Read after every child of the World has left the tree.
	w.tree_exited.connect(func() -> void:after.assign([FileAccess.get_sha256(w.save_path()),w.gold,w.inventory.hash(),JSON.stringify(w.card_draw_fusion.export_state()).hash()]))
	window=null
	hud=null
	controller=null
	w.queue_free()
	for frame: int in 5:await process_frame
	w=null
	ck(after==before,"%s: leaving changes no save, gold, bag or card" % what)
	for name: String in held:ck(held[name].get_ref()==null,"%s: the %s is gone with the World" % [what,name])
	if what=="result":ck(done_calls[0]==0,"the result's closing callback does not run while the World goes")
	objects[index]=int(Performance.get_monitor(Performance.OBJECT_COUNT))
	return true
