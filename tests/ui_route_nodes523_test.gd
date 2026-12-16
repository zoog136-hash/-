extends SceneTree
## Read-only menu reopens in an isolated profile. Prepare the existing
## attendance auto-claim and half-elixir source/context writes before taking
## the save baseline, then exercise every menu's actual pressed connection.
## Never accept a confirmation or trigger the save/export commands.
## A tagged frame is not proof that its contents use authored controls.
const QA=preload("res://tests/qa_class_selection.gd")
const EXCLUDED=["save","save_export","class_select"]
const FIRST_OPEN_SETUP=["attendance","half_elixir"]
var failures: Array[String]=[]
var files: Dictionary={}
var baseline: Dictionary={}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if FileAccess.file_exists("user://twilight_v20_save.json"):
		quit(2)
		return
	root.size=Vector2i(1280,720)
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	if not QA.enter_game(world,"기사"):
		quit(3)
		return
	await process_frame
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	var hud: Node=world.hud
	var controller: Node=hud.original_main_ui_controller
	if is_instance_valid(controller):files=controller._pack.manifest.get("files",{})
	# These original windows intentionally save on first open: attendance
	# receives today's offered reward, and half-elixir links its source and
	# default context. Use their real routes, then keep both in the read-only
	# sweep below so a repeated claim or repeated initialization still fails.
	var prepared: Dictionary={}
	for section: String in FIRST_OPEN_SETUP:
		var before: String=FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
		hud._navigate(section)
		await process_frame
		await process_frame
		hud._close_workspace()
		await process_frame
		var after_setup: String=FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
		prepared[section]={"save_changed":after_setup!=before}
	var saved: String=FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
	var seen: Dictionary={}
	_visible(hud,seen)
	baseline=seen
	hud.toggle_menu()
	await process_frame
	var sections: Array[String]=[]
	for tile: Control in hud.menu_tiles:
		var section: String=String(tile.name).trim_prefix("MenuTile_")
		if section in hud.RETIRED_SECTIONS:failures.append("retired menu "+section)
		if section not in EXCLUDED:sections.append(section)
	if sections.is_empty():failures.append("empty menu")
	var rows: Dictionary={}
	var save_changes: Array[String]=[]
	for section: String in sections:
		if hud.active_section!="menu":
			hud.toggle_menu()
			await process_frame
		var button: Button=null
		for tile: Control in hud.menu_tiles:
			if tile.name=="MenuTile_"+section:
				button=tile as Button
				break
		if button==null or button.disabled:
			rows[section]=["unchecked",0,0]
			continue
		var before: String=FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
		button.pressed.emit()
		await process_frame
		await process_frame
		rows[section]=_inspect(hud) if hud.active_section!="menu" or not hud.workspace.visible else ["unchecked",0,0]
		hud._close_workspace()
		await process_frame
		var after_section: String=FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
		if after_section!=before:save_changes.append(section)
	var after: String=FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
	if after!=saved or not save_changes.is_empty():failures.append("menu inspection changed the save: "+str(save_changes))
	print("UI_ROUTE_NODES ",JSON.stringify({"pack":not files.is_empty(),"prepared":prepared,"rows":rows}))
	print("UI_ROUTE_RESULT ",JSON.stringify({"checks":rows.size(),"failures":failures}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func _visible(node: Node, found: Dictionary) -> void:
	if node.is_queued_for_deletion() or (node is CanvasItem and not node.is_visible_in_tree()):return
	if not baseline.has(node.get_instance_id()):found[node.get_instance_id()]=node
	for child: Node in node.get_children():_visible(child,found)

func _inspect(hud: Node) -> Array:
	var visible_nodes: Dictionary={}
	_visible(hud,visible_nodes)
	var verified: int=0
	var controls: int=0
	var tagged: int=0
	var common: bool=false
	for node: Node in visible_nodes.values():
		if node.has_meta("original_ui_source"):
			var source: Dictionary=node.get_meta("original_ui_source")
			var member: String=str(source.get("scene",""))
			tagged+=1
			if source.has("node_offset") and str(files.get(member,{}).get("sha256","")).length()==64:verified+=1
		elif node is BaseButton or node is Label or node is RichTextLabel or node is LineEdit or node is SpinBox or node is Tree or node is ItemList:
			controls+=1
		if node is PanelContainer or node is Panel:
			var frame: StyleBox=node.get_theme_stylebox("panel")
			if frame is StyleBoxTexture and frame.texture!=null and frame.has_meta("original_ui_source"):common=true
	var kind: String="unchecked"
	if controls>0:kind="mixed" if tagged>0 or common else "local"
	elif verified>0:kind="source_nodes"
	return [kind,verified,controls]
