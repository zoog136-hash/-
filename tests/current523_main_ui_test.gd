extends SceneTree
## The original main HUD comes from the 523 client UI add-on: the add-on's
## "ui" section becomes the main UI selection, the HUD binds it and its
## components (EXP, HP/MP, attack pad, top menu, wallet, ...) mount over the
## running game.
## Real input: -- --source523-pack=<installed pack with the UI add-on> [--shot=<png>].
## Without it: add-on selection rules only (no original files).
const PACK = preload("res://scripts/boot/source523_pack.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const SELECTION = preload("res://scripts/ui/original_ui/source_main_selection.gd")
const SOURCE_PACK = preload("res://scripts/ui/original_ui/source_pack.gd")
const BLESSING = preload("res://scripts/ui/original_ui/source_main_blessing_bindings.gd")
const VITALS = preload("res://scripts/ui/original_ui/source_main_vitals_bindings.gd")
## Components whose mount result update_player reports, and their fields.
const COMPONENTS := {"exp":"last_result","hp_mp":"_char_result","combat":"_combat_result","menu":"_menu_result","wallet":"_wallet_result","blessing":"_blessing_result","map_name":"_map_name_result","target":"_target_result","primary_stats":"_primary_stats_result","quickslot":"_quickslot_result","inventory":"_inventory_result","inventory_name":"_inventory_name_result","inventory_lock":"_inventory_lock_result","character":"_character_result","auto_message":"_auto_message_result","system_message":"_system_message_result","joystick":"_joystick_result"}
## The core HUD must mount; the rest is reported.
const REQUIRED := ["exp","hp_mp","combat","menu"]
var checks: int = 0
var failures: Array[String] = []
var world: Node

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func arg(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

func _finish(extra: Dictionary = {}) -> void:
	var result: Dictionary = {"checks":checks,"failures":failures}
	result.merge(extra)
	print("CURRENT523_MAIN_UI_RESULT " + JSON.stringify(PRESENCE.partial(result, bool(result.get("real_input_checked", true)), "installed pack UI add-on on actual Main")))
	quit(0 if failures.is_empty() else 1)

## A real touch at the centre of an original button's own touch area.
## 지역 정보: the visible rows are there at once with their places and list
## length; the rows below and the item pictures follow in the next frames.
func _check_area_info(tab: Object) -> void:
	var picked: int = int(tab._selected)
	var chosen: Dictionary = {}
	for area: Dictionary in tab.AREAS.areas(tab._world_id):
		var found: Array = tab.AREAS.monsters(tab._world_id, int(area.area_id), tab._field.get_ref())
		if found.size() > 12 and tab.AREAS.drops(int(found[0].npc_id)).size() > 8: chosen = {"id": int(area.area_id), "monsters": found}; break
	check(not chosen.is_empty(), "an area with a long monster list")
	if chosen.is_empty(): return
	tab._selected = chosen.id
	tab._popup_monster = -1
	check(tab.open_area_info().get("ok", false), "지역 정보 opens")
	var lists: Dictionary = tab._popup_content
	var first: Vector2 = lists.drops.rows[0][1].position
	var length: float = lists.monsters.min
	check(lists.monsters.rows.size() >= 5 and lists.monsters.rows.size() < chosen.monsters.size() and length < 0.0, "only the visible monsters are built in the opening frame: %d of %d" % [lists.monsters.rows.size(), chosen.monsters.size()])
	for _frame: int in 120:
		await process_frame
		if tab._popup_waiting.is_empty(): break
	var drops: int = tab.AREAS.drops(tab._popup_monster).size()
	var pictures: int = 0
	for row: Array in lists.drops.rows:
		var slot: Dictionary = tab.NamedTree.locate(row[1], row[2], "Common_Slot/Sp_IconSample")
		if slot.get("ok", false) and slot.player.source_nodes[slot.offset].visible: pictures += 1
	check(lists.monsters.rows.size() == chosen.monsters.size() and lists.drops.rows.size() == drops and pictures > 0, "every row and the item pictures follow: %d rows, %d pictures" % [lists.drops.rows.size(), pictures])
	check(lists.drops.rows[0][1].position == first and is_equal_approx(lists.monsters.min, length), "nothing moves when they arrive")
	tab.close_area_info()
	check(tab._popup_waiting.is_empty() and not tab.area_info_open(), "closing leaves nothing to build")
	tab._selected = picked

func _touch(node: CanvasItem) -> bool:
	if not node.has_meta("source_button"): return false
	var area: Variant = node.get_meta("source_button").get("_input_area")
	if not area is Control or not (area as Control).is_visible_in_tree(): return false
	var point: Vector2 = (area as Control).get_global_transform_with_canvas() * ((area as Control).size * 0.5)
	for pressed: bool in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.pressed = pressed
		touch.position = point
		root.push_input(touch, true)
		await process_frame
	await process_frame
	return true

static func _reason(value: Dictionary) -> String:
	var text: String = str(value.get("code", value.get("error", value.get("reason", value.get("status", "not_mounted")))))
	for key: String in ["details","offset","member","missing_source_offsets"]:
		if value.has(key): text += " %s=%s" % [key, str(value[key])]
	return text.left(300)

func _initialize() -> void:
	_run.call_deferred()

func _rules() -> void:
	var sha: String = "ab".repeat(32)
	var descriptor: Dictionary = {"tables":{"path":"tables/source.zip"},"images":{"root":"images","manifest_sha256":"cd".repeat(32)},
		"bank":{"manifest":"bank/manifest.json","manifest_sha256":"ef".repeat(32)},"maps":{"root":"maps","manifest_sha256":"01".repeat(32)},"tiles":{"root":"tiles","manifest_sha256":"23".repeat(32)}}
	var addon: Dictionary = {"ui":{"root":"ui","manifest":"ui/original_ui.json","manifest_sha256":sha}}
	var selected: Dictionary = PACK.selections("/pack", descriptor, addon)
	check(selected.environment.get("TWILIGHT_SOURCE_UI") == "/pack/ui" and selected.environment.get("TWILIGHT_SOURCE_UI_SHA256") == sha, "the UI add-on selects the main UI pack")
	check(not PACK.selections("/pack", descriptor).environment.has("TWILIGHT_SOURCE_UI"), "no add-on, no main UI selection")
	check(PACK.missing_addons(descriptor, addon) == ["world_links","world_map"], "the installer still asks for the travel definitions and the world map")
	check(PACK.missing_addons(descriptor, {}) == ["world_links","ui","world_map"], "every add-on is asked for on a bare pack")
	check(PACK.missing_addons(descriptor, addon.merged({"world_links":{},"world_map":{}})).is_empty(), "nothing is asked for when all are installed")
	_scope_offsets()
	_callbacks_survive()
	_world_map_settings()

## The add-on's world-map contract becomes the world-map input's settings.
func _world_map_settings() -> void:
	var dir: String = ProjectSettings.globalize_path("user://current523_main_ui_fixture")
	DirAccess.make_dir_recursive_absolute(dir)
	var raw: PackedByteArray = JSON.stringify({"schema":PACK.WORLD_MAP_SCHEMA,"image_infos":[],"offered_worlds":{"4":{"world_id":5,"label":"아덴대륙"}},"coordinate_policy":"OWN_SOURCE_CELL_CENTER_FIELD_RATIO_V1","ratio_scale":1.0,"source_anchor_offset":[0.5,0.5]}).to_utf8_buffer()
	var file := FileAccess.open(dir.path_join("contract.json"), FileAccess.WRITE)
	file.store_buffer(raw)
	file.close()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(raw)
	var sha: String = digest.finish().hex_encode()
	var cfg: String = "user://current523_main_ui_fixture/world_map.cfg"
	check(not PACK.write_world_map({"contract_path":dir.path_join("contract.json"),"contract_sha256":"00".repeat(32)}, cfg).ok, "a contract with another pin is not selected")
	check(PACK.write_world_map({"contract_path":dir.path_join("contract.json"),"contract_sha256":sha}, cfg).ok, "the world-map contract is selected")
	var config := ConfigFile.new()
	check(config.load(cfg) == OK and config.get_value("world_map","enabled") == true and config.get_value("world_map","offered_worlds",{}).get("4",{}).get("world_id") == 5 and config.get_value("world_map","contract_sha256") == sha, "the settings carry the contract pin and the Land 4 offer")
	var addon: Dictionary = {"world_map":{"root":"world_map","manifest":"world_map/contract.json","manifest_sha256":sha}}
	var descriptor: Dictionary = {"tables":{"path":"t.zip"},"images":{"root":"i","manifest_sha256":sha},"bank":{"manifest":"b/m.json","manifest_sha256":sha},"maps":{"root":"m","manifest_sha256":sha},"tiles":{"root":"t","manifest_sha256":sha}}
	check(PACK.selections("/pack", descriptor, addon).get("world_map",{}).get("contract_path") == "/pack/world_map/contract.json", "the add-on's contract path is selected")

## A pack's partial node scopes load from JSON as floats; consumers ask with
## int source offsets, so the opened pack must hold ints.
func _scope_offsets() -> void:
	var dir: String = ProjectSettings.globalize_path("user://current523_main_ui_fixture")
	DirAccess.make_dir_recursive_absolute(dir.path_join("originals/UI/Main"))
	var raw: PackedByteArray = "fixture-csb".to_utf8_buffer()
	var original := FileAccess.open(dir.path_join("originals/UI/Main/Fixture.csb"), FileAccess.WRITE)
	original.store_buffer(raw)
	original.close()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(raw)
	var sha: String = digest.finish().hex_encode()
	var member: String = "UI/Main/Fixture.csb"
	var manifest: Dictionary = {"schema":"twilight-original-ui-v1","entries":[],"atlases":{},"blockers":[],
		"files":{member:{"sha256":sha,"bytes":raw.size()}},
		"scenes":{member:{"_source_sha256":sha,"_decode_blockers":[],"_partial_source_scene":true,"_selected_source_offsets":[12,34],"nodeTree":{}}},
		"node_scopes":{member:[12,34]}}
	var text: PackedByteArray = JSON.stringify(manifest).to_utf8_buffer()
	var file := FileAccess.open(dir.path_join("original_ui.json"), FileAccess.WRITE)
	file.store_buffer(text)
	file.close()
	digest = HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(text)
	var pack = SOURCE_PACK.new()
	var opened: Dictionary = pack.open(dir, digest.finish().hex_encode())
	check(opened.get("ok", false), "the fixture UI pack opens: " + str(opened))
	if opened.get("ok", false):
		check(pack.manifest.node_scopes[member].has(34) and pack.scene(member)._selected_source_offsets.has(12), "partial node scopes answer int offsets")

## Button callbacks must outlive the contract that built them (a Callable
## alone does not keep its RefCounted input object alive).
func _callbacks_survive() -> void:
	var pack := FakePack.new()
	pack.manifest = {"files":{VITALS.CHAR_MEMBER:{"sha256":VITALS.CHAR_SHA256},BLESSING.WALLET:{"sha256":BLESSING.WALLET_SHA},BLESSING.MEMBER:{"sha256":BLESSING.SHA256},BLESSING.SLOT:{"sha256":BLESSING.SLOT_SHA}}}
	var hud := FakeHud.new()
	root.add_child(hud)
	var vitals: Dictionary = VITALS.build_char_info(pack, hud, {"hp":5,"max_hp":10,"mp":1,"max_mp":2,"level":3})
	check(vitals.get("ok", false), "fixture vitals contract: " + str(vitals))
	if vitals.get("ok", false):
		var button: Callable = vitals.bindings[20552].activate
		check(button.is_valid() and button.call().get("ok", false) and hud.opened, "the HP/MP status button still reaches the HUD")
	var blessing: Dictionary = BLESSING.build(pack, hud)
	check(blessing.get("ok", false), "fixture blessing contract: " + str(blessing))
	if blessing.get("ok", false):
		var button: Callable = blessing.bindings[BLESSING.PROJECT].bindings[BLESSING.BUTTON].activate
		check(button.is_valid() and button.call().get("ok", false) and hud.toggled, "the blessing button still reaches the HUD")
	# Free now: the no-input run quits before a queued free would happen.
	hud.v20_leaf_button.free()
	hud.v20_ain_panel.free()
	hud.free()

class FakePack extends RefCounted:
	var manifest: Dictionary = {}

class FakeHud extends Node:
	signal inventory_pressed
	var opened: bool = false
	var toggled: bool = false
	var v20_ain_state: Dictionary = {"blessing":7}
	var v20_leaf_button := Button.new()
	var v20_ain_panel := Control.new()
	func open_character() -> void: opened = true
	func _toggle_ain_window() -> void: toggled = true

func _run() -> void:
	_rules()
	var base: String = arg("--source523-pack=")
	if base.is_empty():
		_finish({"real_input_checked":false})
		return
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	var addons: Dictionary = PACK.read_addons(base) if read.ok else {}
	check(read.ok and PACK.section_of(read.descriptor, addons, "ui") is Dictionary, "the installed pack carries the UI, itself or as an add-on")
	check(read.ok and PACK.apply(PACK.selections(base, read.descriptor, addons)).ok, "installed pack applied")
	HOST.refresh()
	var selected: Dictionary = SELECTION.selected_pack()
	check(selected.get("ok", false) and selected.get("selected", false), "the main UI pack opens: " + str(selected.get("code", selected.get("reason", ""))))
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	var hud: Node = null
	for _frame: int in 1200:
		hud = world.get("hud")
		if bool(world.get("current523_aden_play_active")) and is_instance_valid(hud) and is_instance_valid(hud.get("original_main_ui_controller")) and bool(hud.get("original_main_ui_controller").get("_has_player_values")): break
		await process_frame
	check(bool(world.get("current523_aden_play_active")), "523 play mode is active: " + str(world.get("current523_aden_play_problem")))
	var controller: Node = hud.get("original_main_ui_controller") if is_instance_valid(hud) else null
	check(is_instance_valid(controller), "the HUD bound the original main UI: " + (str(hud.get("original_main_ui_status")) if is_instance_valid(hud) else "no hud"))
	# Let the deferred components (target, auto message, wallet) settle.
	for _frame: int in 60: await process_frame
	var mounted: Dictionary = {}
	if is_instance_valid(controller):
		for component: String in COMPONENTS:
			var value: Variant = controller.get(COMPONENTS[component])
			mounted[component] = "ok" if value is Dictionary and value.get("ok", false) else (_reason(value) if value is Dictionary and not value.is_empty() else "not_attempted")
		for component: String in REQUIRED:
			check(mounted.get(component) == "ok", "the original %s component mounts: %s" % [component, mounted.get(component)])
	if is_instance_valid(controller) and mounted.get("blessing") == "ok":
		var original_state: Dictionary = hud.v20_ain_state.duplicate(true)
		for stage: int in [0,1,2,0]:
			hud.v20_ain_state.stage = stage
			hud.v20_ain_state.blessing = 0 if stage<2 else 201
			controller._refresh_blessing(hud)
			check(controller.source_blessing_status().get("icon_stage_connected",false),"current original stage sprite is connected")
			if not is_instance_valid(controller._blessing_scene):break
			var slot: Dictionary = controller._blessing_scene.project_player([BLESSING.PROJECT,BLESSING.SLOT_PROJECT])
			check(slot.get("ok",false),"original blessing slot is mounted")
			if not slot.get("ok",false):break
			for index: int in controller._blessing_icons:
				var icon: Node2D = slot.player.source_nodes[controller._blessing_icons[index]]
				check(icon.is_visible_in_tree()==(stage==index),"only stage %d is actually visible on the original HUD" % stage)
		hud.v20_ain_state = original_state
		controller._refresh_blessing(hud)
	# 복구 알림 (Hud_DeathPenalty) beside the top menu: hidden without a loss,
	# shown for an unclaimed one (an in-memory record, never saved).
	var injected: Dictionary = {}
	if is_instance_valid(controller) and mounted.get("menu") == "ok":
		check(controller.get("death_alarm_result") is Dictionary and controller.get("death_alarm_result").get("ok", false), "the 복구 알림 mounts with the top menu: " + str(controller.get("death_alarm_result")))
		var alarm: Variant = controller.call("death_alarm")
		var service: Variant = world.get("death_recovery")
		if alarm != null and service != null:
			check(not bool(alarm.refresh().get("shown", true)) or not service.active_losses("exp").is_empty() or not service.active_losses("item").is_empty(), "no unclaimed loss: no 복구 알림")
			injected = {"id":"alarm-test","at":service.now(),"exp_claimed":false,"item_claimed":true}
			service.state.records.append(injected)
			controller.call("refresh_menu_state")
			check(bool(alarm.last_state.get("shown", false)) and (alarm.scene().source_nodes.get(alarm.PLAIN[0]) as CanvasItem).is_visible_in_tree(), "an unclaimed loss shows the 복구 알림: " + str(alarm.last_state))
	# 무게패널티 (Label_Penalty) follows the carried weight from 50%. Since
	# 8999577d (2026-12-12) the exact carried_points (fractional source
	# weight) win over the rounded current_weight when the bag supplies them.
	var penalty_state: Dictionary = {}
	if is_instance_valid(controller) and mounted.get("menu") == "ok":
		var menu_scene: Variant = controller.get("_menu_scene")
		var penalty: Variant = menu_scene.source_nodes.get(32008) if is_instance_valid(menu_scene) else null
		var bag: Variant = hud.get("lineage_inventory_ui")
		if penalty is CanvasItem and is_instance_valid(bag):
			penalty_state = bag.character_state.duplicate()
			bag.character_state.merge({"current_weight": 160, "carried_points": 160.0, "max_weight": 100}, true)
			controller.call("refresh_menu_state")
			check((penalty as CanvasItem).is_visible_in_tree() and str(penalty.get_meta("source_text").original_options.get("text")) == "행동불가", "160% carried shows 행동불가 in 무게패널티")
			bag.character_state.merge({"current_weight": 10, "carried_points": 10.0, "max_weight": 100}, true)
			controller.call("refresh_menu_state")
			check(not (penalty as CanvasItem).is_visible_in_tree(), "10% carried hides 무게패널티")
			bag.character_state.merge({"current_weight": 60, "carried_points": 60.0, "max_weight": 100}, true)
			controller.call("refresh_menu_state")
		else:
			check(false, "the 무게패널티 label is in the top menu scope")
	var shot: String = arg("--shot=")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		# The picture is of the playing HUD, not the first-run class picker.
		if bool(hud.get("class_picker_initial")): hud.call("complete_class_selection")
		for _frame: int in 30: await process_frame
		preload("res://scripts/ui/screen_capture.gd").save_screen(root.get_viewport(), shot)
	if not penalty_state.is_empty():
		hud.get("lineage_inventory_ui").character_state.merge(penalty_state, true)
		controller.call("refresh_menu_state")
	if not injected.is_empty():
		world.get("death_recovery").state.records.erase(injected)
		controller.call("refresh_menu_state")
	var map: Dictionary = {}
	if addons.has("world_map") and is_instance_valid(controller):
		map["input"] = world.get("current523_world_map_status")
		check(bool(controller.call("has_world_map_binding")), "the original world map is bound: " + str(map.input))
		if bool(hud.get("class_picker_initial")): hud.call("complete_class_selection")
		var opened: Dictionary = controller.call("toggle_world_map")
		map["open"] = opened.get("ok", false)
		check(opened.get("ok", false) and bool(controller.call("world_map_is_open")), "the original world map opens on 523 Aden: " + _reason(opened))
		if not opened.get("ok", false):
			map["open_result"] = JSON.stringify(opened).left(700)
		map["offered_world_id"] = opened.get("offered_world_id")
		# The player taps the offered World row: the 523 World image is shown.
		var presenter: Variant = controller.get("_world_map")
		var chosen: Dictionary = presenter.get("_bindings").call("select_world", int(opened.get("offered_world_id", 0))) if is_instance_valid(presenter) and opened.get("ok", false) else {}
		map["image_applied"] = chosen.get("image_applied", false)
		check(bool(chosen.get("image_applied", false)), "the 523 World image is shown: " + _reason(chosen))
		for _frame: int in 30: await process_frame
		# Map_All's tab bar: the shown World's tab is On; a touch on 공성전
		# opens the castle's own picture, and the World's tab leads back.
		if is_instance_valid(presenter) and opened.get("ok", false):
			var bindings: Variant = presenter.get("_bindings")
			var current: String = str(bindings.get("map_tab"))
			var map_all: Dictionary = presenter.get("_scene").project_player([132])
			var nodes: Dictionary = map_all.player.source_nodes if map_all.get("ok", false) else {}
			var on_node: Variant = nodes.get(int(bindings.MAP_TABS.get(current, [0])[0]))
			check(current in ["Island", "Aden", "Dungeon"] and on_node is CanvasItem and (on_node as CanvasItem).is_visible_in_tree(), "the map's own World tab is On: " + current)
			var siege: Variant = nodes.get(int(bindings.MAP_TABS.Siege[2]))
			check(siege is CanvasItem and (siege as CanvasItem).is_visible_in_tree() and await _touch(siege), "the 공성전 tab is shown and touched")
			var siege_view: Variant = presenter.call("overview")
			check(siege_view != null and siege_view.mode == "Siege" and siege_view.is_open() and str(siege_view.siege_texts()[0]).begins_with("켄트 성 · 소유 혈맹 : ") and str(siege_view.siege_texts()[1]).contains("쟁탈까지 남은시간 : "), "without a siege the 공성전 tab shows the castle, its owner and the time to the next one: " + (str(siege_view.siege_texts()) if siege_view != null else ""))
			var own: Variant = nodes.get(int(bindings.MAP_TABS.get(current, [0, 0, 0])[2]))
			check(own is CanvasItem and (own as CanvasItem).is_visible_in_tree() and await _touch(own) and not siege_view.is_open(), "the World's own tab is touched and leads back")
			# NPC filters (상인 / 창고 / 신녀 / 기타): markers of the town's NPCs.
			var tab: Variant = presenter.call("area_tab")
			if tab != null:
				# The whole picture keeps the 필드 / 던전 / 마을 / 거점 filters;
				# zoomed in (Nd_Page +) the NPC filters and markers replace them.
				var area_player: Variant = presenter.get("_area")
				var land: Variant = area_player.source_nodes.get(tab._offset("CheckBox_Land"))
				var plus: Variant = area_player.source_nodes.get(tab._offset("Nd_Page/Btn_Plus"))
				check(tab.npc_markers.is_empty() and land is CanvasItem and (land as CanvasItem).is_visible_in_tree(), "the whole map shows the area filters, no NPC markers")
				check(plus is CanvasItem and await _touch(plus) and tab.zoom_level() == 1 and not (land as CanvasItem).is_visible_in_tree(), "touching + zooms in and swaps the filter row")
				var shown: Array = tab.npc_markers.map(func(marker: Dictionary) -> String: return str(marker.kind))
				check(shown.has("shop") and not shown.has("etc"), "the town's 상인 / 창고 markers are on the zoomed map: " + str(shown.size()))
				var etc_off: Variant = area_player.source_nodes.get(tab._offset("CheckBox_Area/Btn_Etc_Off")) if is_instance_valid(area_player) else null
				var before: int = tab.npc_markers.size()
				check(etc_off is CanvasItem and await _touch(etc_off) and bool(tab.npc_shown.etc) and tab.npc_markers.size() > before, "touching 기타 adds the other NPCs' markers: %d -> %d" % [before, tab.npc_markers.size()])
				var shop_on: Variant = area_player.source_nodes.get(tab._offset("CheckBox_Area/Btn_Shop_On"))
				check(shop_on is CanvasItem and await _touch(shop_on) and not tab.npc_markers.any(func(marker: Dictionary) -> bool: return marker.kind == "shop"), "touching 상인 hides the shop markers")
				await _check_area_info(tab)
			# 월드맵 / 던전: the original Map_Tab_World / Map_Tab_Dungeon with the
			# UIMapShortcut markers; a marker tap offers the area's move.
			var overview: Variant = presenter.call("overview")
			var world_off: Variant = nodes.get(int(bindings.MAP_TABS.World[2]))
			check(overview != null and world_off is CanvasItem and await _touch(world_off) and overview.is_open() and overview.mode == "World", "touching 월드맵 opens Map_Tab_World: " + (str(overview.last_result) if overview != null else "none"))
			if overview != null and overview.is_open():
				var kinds: Dictionary = {}
				for marker: Dictionary in overview.markers: kinds[marker.kind] = true
				check(kinds.has("village") and kinds.has("field") and kinds.has("dungeon"), "the world map marks 마을 / 필드 / 던전: %d markers" % overview.markers.size())
				check(not (presenter.get("_area") as CanvasItem).is_visible_in_tree(), "the area view hides")
				if not shot.is_empty() and DisplayServer.get_name() != "headless":
					for _frame: int in 10: await process_frame
					preload("res://scripts/ui/screen_capture.gd").save_screen(root.get_viewport(), shot.get_basename() + "_world.png")
				check((nodes.get(int(bindings.MAP_TABS.World[0])) as CanvasItem).is_visible_in_tree() and not (nodes.get(int(bindings.MAP_TABS.World[2])) as CanvasItem).is_visible_in_tree(), "월드맵 is On: " + str(bindings.shown_tab))
				# A marker inside the view: pan it there, then touch it.
				var target: Dictionary = {}
				var view: Control = overview.scroll_control()
				var view_rect: Rect2 = Rect2(view.get_global_transform_with_canvas().origin, view.size * view.get_global_transform_with_canvas().get_scale())
				for marker: Dictionary in overview.markers:
					if marker.kind == "village" and view_rect.grow(-40).has_point((marker.node as Node2D).get_global_transform_with_canvas().origin):
						target = marker
						break
				check(not target.is_empty(), "a 마을 marker is in the view")
				if not target.is_empty():
					var point: Vector2 = (target.node as Node2D).get_global_transform_with_canvas().origin
					for pressed: bool in [true, false]:
						var touch := InputEventScreenTouch.new()
						touch.pressed = pressed
						touch.position = point
						root.push_input(touch, true)
						await process_frame
					check(int(overview.last_result.get("price", -1)) >= 0 and str(overview.last_result.get("offered", "")) != "" or str(overview.last_result.get("message", "")).contains(str(target.name)), "touching a 마을 marker offers its move: " + str(overview.last_result))
					var confirm: Variant = hud.get_node_or_null("Root/TwilightConfirmation")
					if confirm != null: confirm.queue_free()
					await process_frame
				var village_on: Variant = null
				var located: Dictionary = overview._tree.locate(overview.scene(), overview._out, "Nd_CheckBox/Btn_Village_On") if overview.scene() != null else {}
				if located.get("ok", false): village_on = located.player.source_nodes.get(located.offset)
				var before_markers: int = overview.markers.size()
				check(village_on is CanvasItem and await _touch(village_on) and overview.markers.size() < before_markers and not overview.markers.any(func(marker: Dictionary) -> bool: return marker.kind == "village"), "touching 마을 hides the village markers")
				overview.toggle("village")
			var dungeon_off: Variant = nodes.get(int(bindings.MAP_TABS.Dungeon[2]))
			if bindings.map_tab != "Dungeon":
				check(dungeon_off is CanvasItem and await _touch(dungeon_off) and overview.is_open() and overview.mode == "Dungeon" and overview.markers.size() > 0 and overview.markers.all(func(marker: Dictionary) -> bool: return marker.kind == "dungeon"), "touching 던전 opens Map_Tab_Dungeon with the dungeon entrances: %d" % (overview.markers.size() if overview != null else -1))
			var home_on: Variant = nodes.get(int(bindings.MAP_TABS[bindings.map_tab][2]))
			check(home_on is CanvasItem and await _touch(home_on) and not overview.is_open() and (presenter.get("_area") as CanvasItem).is_visible_in_tree(), "touching the map's own tab returns to the area view")
		if not shot.is_empty() and DisplayServer.get_name() != "headless":
			preload("res://scripts/ui/screen_capture.gd").save_screen(root.get_viewport(), shot.get_basename() + "_map.png")
		controller.call("close_world_map")
	_finish({"real_input_checked":true,"components":mounted,"world_map":map})
