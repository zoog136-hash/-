extends "res://tests/source_full_menu_shell_main_test.gd"
## Real Main menu, source UI49 controls and 523 region rows. The map-image
## offer is a fixture so the test needs no separate world-picture pack.

const DEFINITIONS=preload("res://scripts/resources/current523_definition_rows.gd")
const TAB=preload("res://scripts/ui/original_ui/source_main_map_area_tab.gd")
const WORLD_ID: int=5

class AreaOffer extends RefCounted:
	func world_candidates(_field: Object) -> Dictionary:
		return {"ok":true,"candidates":[{"world_id":WORLD_ID,"world_namespace":"UIMapWorld.ID"}]}

	func apply_field_world(_view: Node, _field: Object, _world_id: int, _cell: Variant=null) -> Dictionary:
		return {"ok":false,"texture_assigned":false}

class MapField extends RefCounted:
	var definition: Dictionary={"source_map_id":4}
	var data: Dictionary={}
	var coordinates: Variant=null

var world: Node
var field:=MapField.new()
var view: Node
var tab: RefCounted

func run() -> void:
	root.size=Vector2i(2048,919)
	if ck(not FileAccess.file_exists("user://twilight_v20_save.json"),"a fresh isolated character is required"):
		world=load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene=world
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world.background_save_enabled=false
		world.background_transactions_enabled=false
		world.deferred_save_enabled=true
		world.save_timer=-100000.0
		if ck(QA.enter_game(world),"actual Main class confirmation"):
			await frames()
			if ck(DEFINITIONS.identity().get("source_sha256")==DEFINITIONS.SOURCE_SHA and is_instance_valid(world.hud.original_main_ui_controller),
					"the pinned 523 definitions and source UI are mounted"):
				await exercise_favorites()
		world.queue_free()
		await frames()
	print("ORIGINAL_UI_MAP_FAVORITES_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func exercise_favorites() -> void:
	var hud: Node=world.hud
	var controller: Node=hud.original_main_ui_controller
	var context:=func() -> Dictionary:return {"ok":true,"field_map":field,"offered_world_id":WORLD_ID,"world_label":"아덴"}
	var input:=func(_event: InputEvent, _context: Dictionary) -> Dictionary:return {"ok":false}
	if not ck(controller.bind_world_map(AreaOffer.new(),context,input).get("ok",false),"normal HUD presenter configured"):return
	# The original HUD opens the world map from the minimap (field_minimap's
	# tap); the TWILIGHT 월드맵 menu tile left the original menu (user decision
	# 2026-12-10, renewal_hud.HUD_DUPLICATE_TILES).
	if not await tap(area(controller._menu_scene,TOP.ALL)):return
	ck(hud.menu_page.find_child("MenuTile_map",true,false)==null,"the original menu has no 월드맵 tile")
	hud.call("_close_workspace")
	await frames()
	if not ck(hud.open_world_map_from_minimap(),"the minimap route opens the map"):return
	await frames()
	view=controller.get("_world_map")
	if not ck(view.is_open() and not hud.workspace.visible,"the minimap's world map opens the native Map_All"):return
	tab=view.area_tab()
	if not ck(tab!=null and tab.rows().size()>1,"the original area list is mounted"):return
	var position: Vector2=world.player.global_position
	var funds: int=world.gold
	var original_selection: int=int(tab.get("_selected"))
	var old_land: String=world.active_map_id
	if not await tap(area(view._area,tab._offset("Btn_CheckBox/Btn_Collection"))):return
	ck(tab.get("_favorites_only") and tab.rows().is_empty(),"favorites starts empty and hides the ordinary rows")
	if not await tap(area(view._area,tab._offset("Btn_CheckBox/Btn_All"))):return
	var first: Dictionary=tab.rows().front()
	var second: Dictionary=tab.rows()[1]
	var id: int=int(first.area_id)
	var other_id: int=int(second.area_id)
	var key: String="%d:%d" % [WORLD_ID,id]
	var other_key: String="%d:%d" % [WORLD_ID,other_id]
	var star: Node2D=first.scene.find_child("MapAreaFavorite",true,false)
	if not ck(star!=null and star.get_node("FavoriteStar").texture==controller._pack.texture(TAB.STAR_REF,true),"the row uses the exact installed star frame"):return
	await swipe_from(star.get("_input_area"))
	ck(tab.get("_scroll")<0.0 and not tab._favorites().has(key),"dragging on a star scrolls without bookmarking")
	controller.close_world_map()
	if not ck(hud.open_world_map_from_minimap(),"normal minimap route reopens the map"):return
	await frames()
	if not await tap(star_area(id)):return
	ck(tab._favorites().get(key)==true and int(tab.get("_selected"))==original_selection,"star adds one exact area without selecting the row")
	if not await tap(star_area(other_id)):return
	ck(tab._favorites().size()==2 and tab._favorites().get(other_key)==true,"a second area gets its own original ID")
	if not await tap(area(view._area,tab._offset("Btn_CheckBox/Btn_Collection"))):return
	ck(tab.rows().map(func(row: Dictionary) -> int:return int(row.area_id))==[id,other_id],"favorites shows only the two saved rows")
	var selected: Dictionary=tab.rows()[1]
	if not await tap(area(selected.scene,7440) if int(tab.get("_selected"))!=other_id else area(selected.scene,4508)):return
	ck(int(tab.get("_selected"))==other_id,"a favorite row still uses the original area selection action")
	ck(world.gold==funds and world.active_map_id==old_land and world.player.global_position==position,
		"bookmarking, filtering and selecting never spend currency or leave the field")
	if not ck(world.deferred_save.pending(),"bookmark taps requested the existing deferred save"):return
	world._tick_automatic_save(world.deferred_save.interval)
	await frames()
	var saved: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	if not ck(saved is Dictionary and saved.get("ui_preferences",{}).get(TAB.FAVORITES_KEY)=={key:true,other_key:true},
			"the deferred game save stores exactly the two preferences"):return
	controller.close_world_map()
	world._load_game(true)
	await frames()
	if not ck(hud.open_world_map_from_minimap(),"same character reopens the map after loading"):return
	await frames()
	if not await tap(area(view._area,tab._offset("Btn_CheckBox/Btn_Collection"))):return
	ck(tab._favorites().get(key)==true and tab._favorites().get(other_key)==true and tab.rows().size()==2,
		"saved favorites are displayed after reload")
	if not await tap(star_area(id)):return
	ck(not tab._favorites().has(key) and tab.rows().size()==1 and int(tab.rows()[0].area_id)==other_id,
		"removing the star leaves the other favorite available")
	if not await tap(star_area(other_id)):return
	ck(tab.rows().is_empty() and tab._favorites().is_empty(),"removing the last star displays the empty filter")
	if not await tap(area(view._area,tab._offset("Btn_CheckBox/Btn_All"))):return
	ck(not tab.get("_favorites_only") and tab.rows().size()>1,"the original all button returns to the normal area filter")
	controller.close_world_map()

func star_area(id: int) -> Control:
	for row: Dictionary in tab.rows():
		if int(row.area_id)==id:
			var button: Node2D=row.scene.find_child("MapAreaFavorite",true,false)
			return button.get("_input_area") if button!=null else null
	return null
