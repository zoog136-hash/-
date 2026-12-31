extends "res://tests/skill_material_engraved_main_test.gd"
## 요정 정령 속성 변경 restored "원본처럼" (user answer 2026-12-11, replacing the
## 2026-11-21 removal of the screen for it).
## Original evidence:
## - entry: Skill_All Menu_Button/Btn_Property (속성 변경, Com_Icn_Property_On/Off)
##   in FloatingUi/Skill_All.csb, shown to the 요정 (GameClassSpellGroup rows 1-4:
##   GameClassID 2 -> SpellGroup 3 불 / 4 땅 / 5 물 / 6 바람);
## - cost: GameClassSpellGroupCostView, per target group and change count 1-50:
##   아데나 (ItemClass 26) 250,000 x count up to 5,000,000, or 회상의 촛불
##   (ItemClass 1122) x1; ItemClass 32801 (혈맹상점 촛불) is a TestItem;
## - old school: learned skills stay learned; an IsRequireSpellGroupMastery
##   spell of another group cannot be used (UIErrorTextData 25078 "속성이 맞지않아
##   스킬을 사용할 수 없습니다.", ErrorMessage protocol 154 code 21) and cannot be
##   learned (581).
## With the real pack, on the actual Main: a level 69 water 요정 buys
## 정령의 수정 (네이쳐스 블레싱) (#954, water) and 정령의 수정 (스톰 샷) (#343,
## wind) at the 거래소, learns the water one and is refused the wind one; a
## touch on Skill_All 속성 변경 opens the conversion, the wind school is bought
## for the original first-change cost; 스톰 샷 is learned; the water skill
## stays learned but refuses a cast with the original sentence; a save and a
## reload keep the school, count, skills, bag and adena; switching back costs
## the original second-change amount and restores the water skill.
## Without the pack (CI) the restored entry and the refusal wiring are checked.
const MARKET := preload("res://scripts/exchange/trade523_market.gd")
const STACK := preload("res://scripts/loot/current523_native_stack.gd")
const ROWS := preload("res://scripts/resources/current523_definition_rows.gd")
const TEXT := preload("res://scripts/ui/use_refusal_text.gd")
const SKILL_WINDOW := preload("res://scripts/ui/original_ui/source_main_skill_window.gd")
const WATER_GROUP: int = 5
const WIND_GROUP: int = 6
const WATER_ITEM: int = 954
const WIND_ITEM: int = 343
var evidence: Dictionary = {}

func run() -> void:
	snapshot_user("user://")
	_rules()
	root.size = Vector2i(2408,1080)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world,"요정"),"normal Main entry as 요정"):
		await frames(10)
		var ctl: Variant = world.hud.get("original_main_ui_controller")
		pack_mode = PRESENCE.definitions() and is_instance_valid(ctl) and ctl.get("_pack") != null and not ROWS.rows("UITradeMarketCategory").is_empty() and world.spell_group_conversion.problem.is_empty()
		evidence["pack_mode"] = pack_mode
		if pack_mode: await _pack_route()
	for failure: String in failures: printerr("SPIRIT_SCHOOL_CHANGE_FAIL ",failure)
	print("SPIRIT_SCHOOL_CHANGE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack_mode":pack_mode,"evidence":evidence}, pack_mode, "속성 변경 on Skill_All as a level 69 water 요정")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _rules() -> void:
	var payment = preload("res://scripts/ui/spell_group_conversion_view.gd")
	check(payment.PAYMENTS == {26:"아데나",1122:"회상의 촛불"},"no test candle or item ID labels")
	var service = preload("res://scripts/skills/spell_group_conversion.gd").new()
	service.items = {1122:{},32801:{}}
	check(payment.methods(service) == [26,1122],"test material cannot appear even with a record")
	service.policy.payment_mode = "adena_only"
	check(payment.methods(service) == [26],"respect adena-only policy")
	var layout = preload("res://scripts/ui/original_ui/source_elf_property.gd")
	var pins: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(layout.INDEX))
	check(pins.source_manifest_sha256 == layout.COMPLETE.MANIFEST_SHA and pins.compiled_layouts.size() == 2 and pins.compiled_layouts.has(layout.ROW) and pins.compiled_layouts.has(layout.MEMBER),"paid selector and payment row belong to the complete UI")
	var window_script: Script = SKILL_WINDOW
	check(window_script.get_script_constant_map().get("GROUP_CONVERSION_JOBS",[]) == ["요정","마법사","투사"],"the original 속성 변경 (Btn_Property) is shown to the 요정 again, 디버프 to the 마법사 (2026-12-31)")
	var hud_text: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_text.contains("func open_spell_group_conversion() -> void:"),"the original button has its own HUD entry")
	var hud_script: Script = load("res://scripts/ui/renewal_hud.gd")
	check(hud_script.get_script_constant_map().get("RETIRED_SECTIONS",[]).has("spell_groups"),"the TWILIGHT 전체 메뉴 tile stays retired")
	check(TEXT.skill("속성 계열 제한") == "속성이 맞지않아 스킬을 사용할 수 없습니다." and TEXT.skill("속성 계열 또는 사용 무기 제한") == "필요 장비를 착용하지 않았습니다.","a skill of another school shows the original 25078 sentence; a weapon limit keeps its own")

func _cost_row(group: int, count: int, item: int) -> int:
	for row: Dictionary in ROWS.rows("GameClassSpellGroupCostView"):
		if int(row.SpellGroupID) == group and int(row.ChangeCount) == count and int(row.ItemClassID) == item: return int(row.ItemAmount)
	return -1

func _pack_route() -> void:
	var catalog = world.original_skills.catalog
	var groups = world.spell_group_conversion
	var first_cost: int = _cost_row(WIND_GROUP,1,26)
	var second_cost: int = _cost_row(WATER_GROUP,2,26)
	evidence["original_costs"] = {"wind_count1_adena":first_cost,"water_count2_adena":second_cost,"wind_count1_candle":_cost_row(WIND_GROUP,1,1122),"wind_count20_adena":_cost_row(WIND_GROUP,20,26),"wind_count50_adena":_cost_row(WIND_GROUP,50,26)}
	check(first_cost == 250000 and second_cost == 500000 and _cost_row(WIND_GROUP,1,1122) == 1,"original change costs: count 1 250,000 adena or one 회상의 촛불, count 2 500,000")
	check(str(ROWS.row("UIErrorTextData_Korean",25078).get("Description","")).strip_edges() == "속성이 맞지않아 스킬을 사용할 수 없습니다.","the original 25078 sentence")
	world.level = 69
	world._update_hud()
	check(int(groups.current_group()) == WATER_GROUP and int(groups.state.classes.get("요정",{}).get("count",0)) == 0,"a level 69 요정 of the water school, no change yet")
	# --- buy both crystals at the 거래소 -----------------------------------------
	var market = MARKET.new()
	if not check(market.configure(world).get("ok",false),"the production 거래소 runtime configures"): return
	world.inventory["다이아"] = 100000000
	var names: Dictionary = {}
	for item_id: int in [WATER_ITEM,WIND_ITEM]:
		var listed: Array = market.listings(item_id)
		if not check(not listed.is_empty(),"ItemClass %d is offered at the 거래소" % item_id): return
		check(market.buy(str(listed[0].key)).get("ok",false),"ItemClass %d bought at the 거래소" % item_id)
		for key: String in world.inventory:
			if key.ends_with(" · 원본#%d" % item_id): names[item_id] = key
	if not check(names.size() == 2,"both crystals in the bag"): return
	var water_key: String = _skill_of(str(names[WATER_ITEM]))
	var wind_key: String = _skill_of(str(names[WIND_ITEM]))
	evidence["skills"] = {"water":water_key,"water_name":str(catalog.record_for(water_key).get("name","")),"wind":wind_key,"wind_name":str(catalog.record_for(wind_key).get("name",""))}
	if not check(not water_key.is_empty() and not wind_key.is_empty(),"both crystals resolve to a skill %s" % str(evidence.skills)): return
	# --- water school: the water crystal learns, the wind one is refused ------
	await _two_touches(str(names[WATER_ITEM]))
	check(int(catalog.learned.get(water_key,0)) > 0 and catalog.enabled(catalog.record_for(water_key)),"the water crystal teaches %s, usable in the water school" % str(evidence.skills.water_name))
	for attempt: int in 3:
		world.hud.message_label.text = ""
		await _two_touches(str(names[WIND_ITEM]))
		evidence["wind_refusal_water_school"] = str(world.hud.message_label.text)
		if str(evidence.wind_refusal_water_school).begins_with("현재 속성 상태에서는 배울 수 없습니다."): break
		await frames(10)
	check(int(catalog.learned.get(wind_key,0)) == 0 and int(world.inventory.get(str(names[WIND_ITEM]),0)) == 1 and str(evidence.wind_refusal_water_school).begins_with("현재 속성 상태에서는 배울 수 없습니다."),"스톰 샷 is refused in the water school with the original 581 sentence (#1678) and the crystal is kept (%s)" % evidence.wind_refusal_water_school)
	# --- 속성 변경 from the original Skill_All --------------------------------
	world.gold = 10000000
	var gold_before: int = int(world.gold)
	world._on_quickslot_assignment_requested(0,"skill",water_key)
	var slot: Dictionary = world.quickslots[0].duplicate(true)
	check(slot.get("skill_id",slot.get("id","")) in [water_key,evidence.skills.water_name],"learned skill registered")
	var view: Node = await _open_conversion()
	if not check(view != null,"a touch on Skill_All 속성 변경 opens the original payment list"): return
	check(view._labels.size() == 4 and view._rows.keys() == [26,1122],"four schools, only adena and the normal candle")
	for item: int in [26,1122]:
		var slot_scene = view._rows[item].project_player([2180]).player
		check(slot_scene.source_nodes[15012].is_visible_in_tree() and not slot_scene.source_nodes[15012].get_meta("source_asset_pending",true),"original ItemClass icon "+str(item))
	_check_mark(view,"WaterOff")
	check(view._rows[26].source_nodes[1344].get_meta("source_text").original_options.text == "1000만 / 25만","actual adena balance and count-one price")
	check(view._rows[1122].source_nodes[1344].get_meta("source_text").original_options.text == "0 / 1","no candle, one required")
	await _hit(view._scene,"FireOff")
	check(view._selected == 3,"fire chosen")
	await _hit(view._scene,"GroundOff")
	check(view._selected == 4,"ground chosen")
	await _hit(view._scene,"WaterOff")
	check(await _review(view,26) == null,"cannot purchase the current school")
	await _hit(view._scene,"WindOff")
	check(view._selected == WIND_GROUP,"wind chosen")
	check(await _review(view,1122) == null,"no candle in bag")
	var dialog: Control = await _review(view,26)
	if not check(is_instance_valid(dialog),"original confirmation"):return
	await tap(center(dialog.cancel_button))
	check(groups.current_group() == WATER_GROUP and world.gold == gold_before,"cancel leaves adena and school unchanged")
	await _hit(view._scene,"Btn_Cancel_Win")
	check(not is_instance_valid(view),"close selector")
	view = await _open_conversion()
	if not check(view != null,"reopen after cancel"): return
	await _hit(view._scene,"WindOff")
	if not await _accept(view,26):return
	evidence["switch_to_wind"] = {"gold_paid":gold_before-int(world.gold)}
	check(int(groups.current_group()) == WIND_GROUP and int(groups.state.classes["요정"].count) == 1 and gold_before-int(world.gold) == first_cost and str(catalog.schools.get("요정","")) == "wind","the wind school is bought for the original first-change cost %s" % str(evidence.switch_to_wind))
	if world.hud.workspace.visible: world.hud._close_workspace()
	await frames(2)
	# --- the wind crystal learns; the water skill is kept but locked ---------
	await _two_touches(str(names[WIND_ITEM]))
	check(int(catalog.learned.get(wind_key,0)) > 0 and int(world.inventory.get(str(names[WIND_ITEM]),0)) == 0 and catalog.enabled(catalog.record_for(wind_key)),"스톰 샷 is learned in the wind school")
	var water_record: Dictionary = catalog.record_for(water_key)
	check(int(catalog.learned.get(water_key,0)) > 0 and not catalog.enabled(water_record) and catalog.school_locked(water_record),"the water skill stays learned and is locked in the wind school")
	world.hud.message_label.text = ""
	world.skill_global_cooldown = 0.0
	var origin: Vector2 = world.player.global_position
	if world._skill_zone_blocked():
		# A safe village admits the caster's own support (heal/buff) since
		# #1868 (approved #1864, skill_service.village_support): the locked
		# water heal then meets the school lock first. Any other skill still
		# gets the village refusal first.
		var village_support: bool = world.original_skills.village_support(catalog.resolve(water_record)) and world._village_support_allowed()
		var village_text: String = "속성이 맞지않아 스킬을 사용할 수 없습니다." if village_support else "이 지역에서는 스킬을 사용할 수 없습니다"
		check(not world.original_skills.cast(water_record,true) and world.hud.message_label.text == village_text,"village refusal has priority over everything but the caster's own support (%s: %s)" % [str(village_support),world.hud.message_label.text])
		world.hud.message_label.text = ""
		var field = world.field_map
		var cell = field.coordinates.origin + world._world_to_cell(origin)
		for village in field._villages():
			if not village.has_point(cell):continue
			for edge in [Vector2i(cell.x,village.position.y-3),Vector2i(cell.x,village.end.y+2),Vector2i(village.position.x-3,cell.y),Vector2i(village.end.x+2,cell.y)]:
				var offer = field.nearest_clear_point(field.coordinates.to_world(Vector2(edge)),8,func(pos):return not field.is_safe(pos))
				if offer.ok:
					world.player.global_position = offer.position
					break
			if not world._skill_zone_blocked():break
		# Partial QA land packs need not contain a clear point on the village edge.
		for spawn in world.field_population.slots:
			if not world._skill_zone_blocked(): break
			if not spawn.region.get("source_rect") is Rect2i:continue
			var pt = field.coordinates.to_world(Vector2(spawn.region.source_rect.get_center()))
			if not field.walkable(pt) or field.is_safe(pt):continue
			var offer = field.nearest_clear_point(pt,4,func(pos):return not field.is_safe(pos))
			if offer.ok:world.player.global_position = offer.position
	check(not world._skill_zone_blocked(),"walkable outside village before checking school (safe=%s hidden=%s)" % [world.field_map.is_safe(world.player.global_position),world._source_combat_targets_hidden()])
	world.hud.message_label.text = ""
	check(not world.original_skills.cast(water_record,true),"the water skill does not cast in the wind school")
	world.player.global_position = origin
	evidence["water_cast_in_wind"] = str(world.hud.message_label.text)
	check(str(world.hud.message_label.text) == "속성이 맞지않아 스킬을 사용할 수 없습니다.","its refusal is the original 25078 sentence (%s)" % evidence.water_cast_in_wind)
	# --- save and reload -------------------------------------------------------
	var held: Dictionary = {"gold":int(world.gold),"inventory":world.inventory.duplicate(true),"learned":catalog.learned.duplicate(true)}
	check(world._save_game(true) == OK,"the changed school is saved")
	world._load_game(true)
	await frames(4)
	check(not world.source_save_blocked and int(groups.current_group()) == WIND_GROUP and int(groups.state.classes.get("요정",{}).get("count",0)) == 1 and str(catalog.schools.get("요정","")) == "wind","the reload keeps the wind school and the change count")
	var diff: Dictionary = {"gold":[int(held.gold),int(world.gold)],"inventory":{},"learned":{}}
	for key: String in _keys(held.inventory,world.inventory):
		if int(held.inventory.get(key,0)) != int(world.inventory.get(key,0)): diff.inventory[key] = [held.inventory.get(key),world.inventory.get(key)]
	for key: String in _keys(held.learned,catalog.learned):
		if int(held.learned.get(key,0)) != int(catalog.learned.get(key,0)): diff.learned[key] = [held.learned.get(key),catalog.learned.get(key)]
	evidence["reload_diff"] = diff
	check(int(world.gold) == int(held.gold) and diff.inventory.is_empty() and diff.learned.is_empty(),"the reload keeps the adena, the bag and the learned skills %s" % str(diff))
	# --- switching back: the original second-change cost --------------------
	gold_before = int(world.gold)
	view = await _open_conversion()
	if not check(view != null,"속성 변경 opens again after the reload"): return
	_check_mark(view,"WindOff")
	check(world.quickslots[0] == slot,"water slot retained through switch and reload")
	await _hit(view._scene,"WaterOff")
	if not await _accept(view,26):return
	evidence["switch_back"] = {"gold_paid":gold_before-int(world.gold)}
	check(int(groups.current_group()) == WATER_GROUP and int(groups.state.classes["요정"].count) == 2 and gold_before-int(world.gold) == second_cost,"switching back costs the original second-change amount %s" % str(evidence.switch_back))
	check(catalog.enabled(catalog.record_for(water_key)) and not catalog.enabled(catalog.record_for(wind_key)) and int(catalog.learned.get(wind_key,0)) > 0,"back in the water school: the water skill is usable again, 스톰 샷 stays learned and locked")
	if world.hud.workspace.visible: world.hud._close_workspace()
	evidence["memory_bytes"] = {"spell_group_state":var_to_bytes(groups.state).size()}

	await _candles(slot)

var write_attempts := 0

func _deny(_path: String, _payload: Dictionary) -> Error:
	write_attempts += 1
	return ERR_CANT_CREATE

func _candles(slot: Dictionary) -> void:
	var groups = world.spell_group_conversion
	var grants := [{"item_class_id":1122,"amount":2,"bless_raw":1,"enchant":0}]
	var inv = preload("res://scripts/loot/patch523_item_inventory.gd")
	if not check(inv.commit(world,grants,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"grant a real two-unit candle receipt"):return
	var ids: Array = groups.material_instances(1122,1)
	if not check(ids.size() == 1,"eligible stack"):return
	var uid: String = ids[0]
	var key: String = world.item_instances[uid].name
	var gold: int = world.gold
	var learned: Dictionary = world.original_skills.catalog.learned.duplicate(true)
	world.ui_preferences.item_locks[key+"@@@"+uid] = true
	var view: Node = await _open_conversion()
	if not check(view != null,"selector after grant"):return
	await _hit(view._scene,"WindOff")
	check(await _review(view,1122) == null and world.inventory[key] == 2,"locked candle rejected")
	await _hit(view._scene,"Btn_Cancel_Win")
	world.ui_preferences.item_locks.erase(key+"@@@"+uid)
	view = await _open_conversion()
	if not check(view != null,"selector after unlock"):return
	await _hit(view._scene,"WindOff")
	var dialog: Control = await _review(view,1122)
	if not check(dialog != null,"review exact candle"):return
	world.ui_preferences.item_locks[key+"@@@"+uid] = true
	await tap(center(dialog.confirm_button))
	check(groups.current_group() == WATER_GROUP and world.inventory[key] == 2,"recheck lock after quote")
	world.ui_preferences.item_locks.erase(key+"@@@"+uid)
	await _hit(view._scene,"WindOn")
	check(world._save_game(true) == OK,"pre-failure checkpoint")
	var before := FileAccess.get_sha256(world.save_path())
	world.equipment_collections.test_save_writer = _deny
	var submitted := await _accept(view,1122)
	world.equipment_collections.test_save_writer = Callable()
	if not submitted:return
	check(write_attempts == 1 and FileAccess.get_sha256(world.save_path()) == before and groups.current_group() == WATER_GROUP and world.inventory[key] == 2 and STACK.proof(world,uid).remaining == 2,"write failure kept both units, state and disk")
	if not await _accept(view,1122):return
	check(groups.current_group() == WIND_GROUP and world.gold == gold and world.inventory.get(key) == 1 and STACK.proof(world,uid).get("remaining") == 1,"retry spends one candle and no adena")
	world._load_game(true)
	await frames(4)
	check(not world.source_save_blocked and groups.current_group() == WIND_GROUP and groups.state.classes["요정"].count == 3 and world.inventory.get(key) == 1 and STACK.proof(world,uid).get("remaining") == 1,"candle receipt and group survive reload")
	view = await _open_conversion()
	if not check(view != null,"reopen with last candle"):return
	await _hit(view._scene,"WaterOff")
	if not await _accept(view,1122):return
	world._load_game(true)
	await frames(4)
	check(not world.source_save_blocked and groups.current_group() == WATER_GROUP and groups.state.classes["요정"].count == 4 and world.gold == gold and not world.inventory.has(key) and not world.item_instances.has(uid),"last candle charged once and persisted")
	check(world.quickslots[0] == slot and world.original_skills.catalog.learned == learned,"skills and slot preserved")

func _check_mark(view: Node, element: String) -> void:
	var x: float = view._scene.find_child(element,true,false).global_position.x
	var marks := 0
	for name: String in ["Fire","Ground","Water","Wind"]:
		var badge: Node = view._scene.find_child("Apply_"+name,true,false)
		if not badge.is_visible_in_tree():continue
		marks += 1
		check(absf(badge.find_child("Text",true,false).global_position.x - x) < 6,"applied badge under "+element)
	check(marks == 1,"one active property")

func _hit(scene: Node, button: String) -> void:
	for node: Node in scene.find_children(button,"Node2D",true,false):
		if node.has_meta("source_button") and node.is_visible_in_tree():
			await tap(center(node.get_meta("source_button")._input_area))
			return
	check(false,"visible button "+button)

func _review(view: Node,item: int) -> Control:
	await _hit(view._rows[item],"Btn_Confirm")
	return world.hud.get_node_or_null("Root/TwilightConfirmation")

func _accept(view: Node,item: int) -> bool:
	var dialog: Control = await _review(view,item)
	if not check(is_instance_valid(dialog),"confirmation for " + str(item)):return false
	await tap(center(dialog.confirm_button))
	await frames(2)
	return true

static func _keys(a: Dictionary, b: Dictionary) -> Array:
	var out: Dictionary = {}
	for key: Variant in a: out[str(key)] = true
	for key: Variant in b: out[str(key)] = true
	return out.keys()

func _skill_of(name: String) -> String:
	var spec: Dictionary = STACK.profile(world._find_catalog_item_record(name)).get("spec",{})
	return str(BOOK.resolve(BOOK._adapter(world.original_skills.catalog),spec).get("local_skill_id",""))

## Skill_All -> a real touch on Menu_Button/Btn_Property -> the mounted view.
func _open_conversion(button: String = "Btn_Property") -> Node:
	world.hud.open_skills()
	await frames(6)
	var ctl: Variant = world.hud.get("original_main_ui_controller")
	var window: Variant = ctl.get("_skill_window") if is_instance_valid(ctl) else null
	if window == null or not is_instance_valid(window._scene): return null
	var area: Control = null
	for node: Node in window._scene.find_children(button,"Node2D",true,false):
		if node.has_meta("source_button") and node.is_visible_in_tree(): area = node.get_meta("source_button")._input_area
	evidence["property_button_visible"] = area != null
	if area == null: return null
	await tap(center(area))
	await frames(4)
	return world.hud.get_node_or_null("Root/SpellGroupConversionView")

func _two_touches(name: String) -> bool:
	if not await open_bag(): return false
	world.hud.refresh_inventory(world.inventory); await frames(2)
	var ref: String = bag_reference(name)
	var at: Vector2 = await bag_point(ref) if not ref.is_empty() else Vector2.INF
	if at.is_finite():
		await tap(at); await frames(2); await tap(at); await frames(4)
	if world.hud.original_inventory_is_open(): world.hud.toggle_inventory()
	await frames(2)
	return at.is_finite()
