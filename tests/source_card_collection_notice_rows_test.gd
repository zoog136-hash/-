extends SceneTree

const WINDOW=preload("res://scripts/ui/original_ui/source_main_card_collection_window.gd")
const PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
var checks: int=0
var failures: Array[String]=[]

class Runtime extends RefCounted:
	var rows: Array=[]
	func snapshot(_category: String, _focus: String="") -> Array: return rows
	func displayed_effects(row: Dictionary, _potential: bool=false) -> Array: return row.effects
	var totals: Dictionary = {}

class World extends Node:
	var card_collections := Runtime.new()

class Hud extends Node:
	var catalog_data: Dictionary = {"변신":[]}
	var card_collection_state: Dictionary = {}
	var unread: Dictionary = {}
	func collection_row_unseen(kind: String, identity: String) -> bool: return kind=="card" and unread.has(identity)
	func acknowledge_collection_row(kind: String, identity: String) -> void:
		if kind=="card":unread.erase(identity)

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok: failures.append(label); printerr("COLLECTION_NOTICE_ROWS_FAIL ",label)
	return ok

func run() -> void:
	var path: String=OS.get_cmdline_user_args()[0]
	var receipt: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path.path_join("receipt.json")))
	var pack=PACK.new()
	if not check(pack.open(path,str(receipt.manifest_sha256)).get("ok",false),"actual source UI49 opens"): finish(); return
	var world := World.new()
	var hud := Hud.new()
	var canvas := Node2D.new()
	root.add_child(world)
	world.add_child(hud)
	hud.add_child(canvas)
	for index: int in range(40):
		var identity: String="row_%02d"%index
		world.card_collections.rows.append({"id":identity,"name":"fixture_%02d"%index,"category":"변신","grade":"일반","completed":true,"effects":[],"requirements":[],"cards":[]})
		hud.unread[identity]=true
	var view=WINDOW.new()
	if not check(view.configure(pack,hud).get("ok",false) and view.open(canvas,"변신").get("ok",false),"actual original card collection opens"):finish();return
	var list_key: String=""
	for key: String in view._scrolls:
		if view._scrolls[key].has("collection_rows"):list_key=key
	if not check(not list_key.is_empty(),"card collection anchors the original scrolling list"):finish();return
	var list: Dictionary=view._scrolls[list_key]
	var outside: int=ceili(float(list.size.y)/float(list.pitch))
	var outside_id: String="row_%02d"%outside
	check(list.built.has(outside) and not view._seen_new_rows.has(outside_id),"the first prefetched offscreen row has not been read")
	check(view._seen_new_rows.has("row_00") and hud.unread.has("row_00"),"the visible row is tracked and stays new while open")
	var search: Dictionary=view._search()
	var editor: LineEdit=view._search_editor
	check(search.get("ok",false) and is_instance_valid(editor),"original search creates its existing native text editor")
	view.close()
	await process_frame
	await process_frame
	check(not is_instance_valid(editor) and view._search_editor==null and not view.is_open(),"close releases the editor and closes the window")
	check(not hud.unread.has("row_00") and hud.unread.has(outside_id) and hud.unread.has("row_39"),"only exposed rows were acknowledged")
	if not check(view.open(canvas,"변신").get("ok",false),"original collection reopens"):finish();return
	check(view.set_query("fixture_39").get("ok",false) and view._seen_new_rows.has("row_39"),"search exposes the last unread row in the actual original list")
	view.close()
	check(not hud.unread.has("row_39") and hud.unread.has("row_34"),"the searched row alone became read")
	world.queue_free()
	await process_frame
	finish()

func finish() -> void:
	print("SOURCE_CARD_COLLECTION_NOTICE_ROWS_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
