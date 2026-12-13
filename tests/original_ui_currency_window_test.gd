extends SceneTree
## The original 523 재화 정보 window (source_main_currency_window.gd) and the
## HUD wallet's Btn_Info. Without arguments (no original files): the balances
## are the existing ones (world gold, renewal_hud.currency_balances) in the
## HUD's own order, the wallet contract stays read-only without a window and
## binds Btn_Info (with its arrow icon) when the window exists. Real input:
## -- --pack=<private original main UI pack directory>: Gem_All mounts one
## Gem_List row per currency and the wallet mounts with its info button.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_currency_window.gd")
const WALLET=preload("res://scripts/ui/original_ui/source_main_wallet_bindings.gd")
const SCENE=preload("res://scripts/ui/original_ui/sprite_scene.gd")
var checks: int=0
var failures: Array[String]=[]

## Every read of a scene record counts: scene() and scope_input() (the
## node-scoped renderer and window kit read through scope_input since #1205,
## e9f96358) both read the same "s:<member>" record.
class CountedPack extends "res://scripts/ui/original_ui/source_pack.gd":
	var scene_reads: Dictionary={}
	func scene(member: String) -> Dictionary:
		scene_reads[member]=int(scene_reads.get(member,0))+1
		return super.scene(member)
	func scope_input(member: String) -> Dictionary:
		scene_reads[member]=int(scene_reads.get(member,0))+1
		return super.scope_input(member)

class FakeWorld extends Node:
	var gold: int=1234567
	func _find_catalog_item_record(_name: String) -> Dictionary:
		return {}

class FakeHud extends Node:
	var currency_balances: Dictionary={"다이아":42,"명예 코인":7,"변신 제작 코인":1,"마법인형 제작 코인":0,"성물 제작 코인":3}
	var opened: int=0
	func open_currency_info() -> void:
		opened+=1

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _host() -> Dictionary:
	var world:=FakeWorld.new()
	var hud:=FakeHud.new()
	world.add_child(hud)
	root.add_child(world)
	return {"world":world,"hud":hud}

func _run() -> void:
	var host: Dictionary=_host()
	var window=WINDOW.new()
	window._hud=weakref(host.hud)
	check(window.balances()=={"아데나":1234567,"다이아":42,"명예 코인":7,"변신 제작 코인":1,"마법인형 제작 코인":0,"성물 제작 코인":3},"the existing balances in the HUD order: "+str(window.balances()))
	check(WINDOW._number(1234567)=="1,234,567","amount text")
	var renewal: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	var controller: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_hud.gd")
	check(renewal.contains("func open_currency_info") and renewal.contains("_open_original_feature(\"currency_info\")") and controller.contains("Callable(self,\"_wallet_info\")"),"the wallet Btn_Info opens the original window")
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	host.world.queue_free()
	if "--wallet-touch" in OS.get_cmdline_user_args():await _wallet_touch()
	print("ORIGINAL_UI_CURRENCY_WINDOW_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty() or ("--wallet-touch" in OS.get_cmdline_user_args() and failures.is_empty())}))
	quit(0 if failures.is_empty() else 1)

func _real_pack(pack_dir: String) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack:=CountedPack.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded))
	if not loaded.get("ok",false):return
	var host: Dictionary=_host()
	var read_only: Dictionary=WALLET.build(pack,10,{"다이아":2})
	check(read_only.get("ok",false) and not read_only.source_node_offsets.has(WALLET.INFO_BUTTON) and read_only.unresolved_fields.has("original_info_button_action"),"without the window the wallet stays read-only")
	var opened: Array=[0]
	var contract: Dictionary=WALLET.build(pack,10,{"다이아":2},func() -> Dictionary:
		opened[0]+=1
		return {"ok":true})
	check(contract.get("ok",false) and contract.source_node_offsets.has(WALLET.INFO_BUTTON) and contract.bindings[WALLET.INFO_BUTTON].role=="button","the wallet binds Btn_Info")
	var wallet=SCENE.new()
	var configured: Dictionary=wallet.configure_project(pack,"UI/HUDScene.csb",1540,contract.bindings,contract.source_node_offsets)
	check(configured.get("ok",false),"the wallet mounts with its info button: "+str(configured).left(300))
	wallet.free()
	var parent:=Node2D.new()
	root.add_child(parent)
	var window=WINDOW.new()
	check(window.configure(pack,host.hud).get("ok",false),"window configures")
	pack.scene_reads.clear()
	var shown: Dictionary=window.open(parent)
	check(shown.get("handled",false) and int(shown.filled.rows)==6,"Gem_All mounts one row per currency: "+str(shown).left(300))
	check(int(pack.scene_reads.get(WINDOW.ROW,0)) in [1,2],"six rows share one metadata read, plus at most one scoped renderer read")
	pack.scene_reads.clear()
	host.world.gold=7654321
	var refreshed: Dictionary=window.refresh()
	check(refreshed.get("ok",false) and int(refreshed.get("filled",{}).get("amounts",{}).get("아데나",0))==7654321,"a new stage takes live balances")
	var displayed: Array[String]=[]
	if window.is_open():
		for label: Node in window._scene.find_children("OriginalText","Node2D",true,false):displayed.append(str(label.original_options.text))
		for label: Node in window._scene.find_children("OriginalBitmapText","Node2D",true,false):displayed.append(str(label._options.text))
	check("765만4321" in displayed,"the original text node receives the updated balance in 만 units")
	check(int(pack.scene_reads.get(WINDOW.ROW,0)) in [1,2],"the next stage reads the row afresh and shares it within the stage")
	window.close()
	await process_frame
	parent.queue_free()
	host.world.queue_free()
	if "--wallet-touch" in OS.get_cmdline_user_args():await _wallet_touch()

# --wallet-touch on an empty profile with original 523 definitions, images and UI.
func _tap(control: Control) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree():return false
	var point: Vector2=control.get_global_transform_with_canvas()*(control.size*0.5)
	if not root.get_visible_rect().has_point(point):return false
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.pressed=pressed
		event.position=point
		root.push_input(event,true)
		await process_frame
	for frame: int in 3:await process_frame
	return true

func _wallet_touch() -> void:
	if FileAccess.file_exists("user://twilight_v20_save.json"):
		check(false,"empty wallet profile required")
		return
	root.size=Vector2i(1280,720)
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	if not preload("res://tests/qa_class_selection.gd").enter_game(world,"기사"):
		check(false,"actual Main entry")
		world.queue_free()
		return
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	for frame: int in 5:await process_frame
	var controller: Node=world.hud.original_main_ui_controller
	if not is_instance_valid(controller):
		check(false,"original UI required")
	else:
		var before: PackedByteArray=var_to_bytes([world.gold,world.inventory,world.quickslots])
		var disk: String=FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
		for visit: int in 2:
			var area: Control=preload("res://tests/source_full_menu_shell_main_test.gd").area(controller._wallet_scene,WALLET.INFO_BUTTON)
			check(await _tap(area),"tap original Btn_Info")
			var window: Object=controller.feature_window("currency_info")
			if window==null or not window.is_open():
				check(false,"wallet opens Gem_All")
				break
			var filled: Dictionary=window.last_result.filled
			check(filled.rows==6 and filled.icons==6,"all six currency pictures, got %s"%filled.icons)
			check(filled.amounts==window.balances(),"live currency amounts")
			var ids: Array=[]
			var close: Control
			for node: Node in window._scene.find_children("*","Node2D",true,false):
				if node.has_meta("source523_original_asset") and node.is_visible_in_tree():
					var id: int=int(node.get_meta("source523_original_asset").get("provenance",{}).get("asset_id",0))
					if id in [30962,49701]:ids.append(id)
				if node.has_meta("source_button"):
					var button: Variant=node.get_meta("source_button")
					var callback: Callable=button._activation
					if callback.is_valid() and callback.get_method()==&"_close_requested":close=button._input_area
			check(ids==[30962,49701],"visible Adena and Gem assets in row order "+str(ids))
			check(await _tap(close) and not window.is_open(),"close currency panel")
			check(before==var_to_bytes([world.gold,world.inventory,world.quickslots]),"balances and quickslots unchanged")
			check(disk==(FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""),"save unchanged")
	world.queue_free()
	await process_frame
