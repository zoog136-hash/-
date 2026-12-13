extends "res://tests/original_ui_minimap_memory_main_test.gd"
## Installed UI52, disposable single-character profile. No direct action calls.
var window: RefCounted
var refused:=0

func press_face(member: String, offset: int, index:=0) -> bool:
	var options:Array[Node]=[]
	if is_instance_valid(window._scene):original_buttons(window._scene,member,offset,options)
	if not ck(options.size()>index,"visible button %s/%d [%d]" % [member,offset,index]):return false
	await tap_physical(options[index]._input_area)
	return true

func open_marks() -> bool:
	var shortcut:Array[Node]=[]
	original_buttons(source._coordinates,MAP.MINIMAP_MEMBER,SOURCE_POINT,shortcut)
	if not ck(shortcut.size()==1,"HUD shortcut"):return false
	await tap_physical(shortcut[0]._input_area)
	window=source.feature_window("memory_places")
	if not await press_face(MEMORY.ROW,-1,1):return false
	if not await press_face(MEMORY.ROOT,17376):return false
	return ck(window.is_open() and window._destination==1,"edit stays inside Memory_All")

func drag_first() -> void:
	var start:Array[Node]=[]
	var targets:Array[Node]=[]
	original_buttons(window._scene,MEMORY.ROW,588,start)
	original_buttons(window._scene,MEMORY.ROW,4912,targets)
	if not ck(start.size()==1 and targets.size()==2,"one move handle and two destinations"):return
	var a: Control=start[0]._input_area
	var b: Control=targets[0]._input_area
	var first: Vector2=a.get_global_transform_with_canvas()*(a.size*.5)
	var last: Vector2=b.get_global_transform_with_canvas()*(b.size*.5)
	viewport_touch(first,true)
	await process_frame
	var drag:=InputEventScreenDrag.new()
	drag.index=6
	drag.position=root.get_final_transform()*last
	drag.relative=root.get_final_transform().basis_xform(last-first)
	root.push_input(drag,false)
	await process_frame
	viewport_touch(last,false)
	await frames()

func refuse(_path:String,_payload:Dictionary)->Error:
	refused+=1
	return ERR_CANT_CREATE

func examine() -> void:
	await super.examine()
	if not failures.is_empty():return
	root.size=Vector2i(2048,919)
	await frames()
	var travel=world.growth.travel
	var marks:Array=travel.marks()
	var last:Dictionary=marks[0].duplicate(true)
	# Duplicate labels deliberately exercise record identity, not name matching.
	last.position=[50,60]
	marks.append(last)
	# Use the same numeric coordinate types produced by a JSON load.
	marks=JSON.parse_string(JSON.stringify(marks))
	world.growth.state.teleport_bookmarks=marks.duplicate(true)
	if not ck(world._save_game(true)==OK,"valid synthetic checkpoint"):return
	var revision:int=world.growth.state.revision
	var before:=FileAccess.get_sha256(world.save_path())
	var location:Vector2=world.player.global_position
	var gold:int=world.gold
	if not await open_marks():return
	await press_face(MEMORY.ROOT,7304)
	ck(window._destination==-1 and world.growth.state.revision==revision and FileAccess.get_sha256(world.save_path())==before,"unchanged save exits without writing")
	await press_face(MEMORY.ROOT,17376)
	await drag_first()
	ck(window._destination==0 and travel.marks()==marks,"drag previews only")
	await press_face(MEMORY.ROOT,6532)
	ck(window._destination==-1 and travel.marks()==marks,"cancel restores order")
	await press_face(MEMORY.ROOT,17376)
	await press_face(MEMORY.ROW,4912,1)
	ck(window._destination==2,"tap can move to a later row")
	var close:Dictionary=window._locate(window._scene,window._out,"Btn_Close")
	await tap_physical(area(close.player,close.offset))
	if not ck(not window.is_open() and travel.marks()==marks and FileAccess.get_sha256(world.save_path())==before,"close drops preview"):return
	if not await open_marks():return
	await drag_first()
	world.equipment_collections.test_save_writer=refuse
	await press_face(MEMORY.ROOT,7304)
	world.equipment_collections.test_save_writer=Callable()
	ck(refused==1 and window._destination==0 and travel.marks()==marks and FileAccess.get_sha256(world.save_path())==before,"rejected write preserves save and draft")
	await press_face(MEMORY.ROOT,7304)
	var expected:Array=[marks[1],marks[0],marks[2]]
	ck(travel.marks()==expected and window.selected==0 and world.growth.state.revision==revision+1,"retry commits exactly one ordered move")
	ck(not travel.reorder(2,1,revision).ok and travel.marks()==expected,"stale revision cannot replace the order")
	ck(world.gold==gold and world.player.global_position==location and world.player.click_path.is_empty(),"no fee, travel or field input")
	world.growth.state.teleport_bookmarks=[]
	world._load_game(true)
	ck(world.growth.travel.marks()==expected,"ordered records survive reload")
