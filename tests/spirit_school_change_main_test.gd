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
	var window_script: Script = SKILL_WINDOW
	check(window_script.get_script_constant_map().get("GROUP_CONVERSION_JOBS",[]) == ["요정"],"the original 속성 변경 (Btn_Property) is shown to the 요정 again")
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
	if names.size() != 2: return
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
	var view: Node = await _open_conversion()
	if not check(view != null,"a touch on Skill_All 속성 변경 opens the conversion"): return
	check(view.choices.item_count == 4,"the four original 요정 groups are offered")
	_select(view,WATER_GROUP)
	check(not view.dialog.visible and view.confirm.disabled,"the current school cannot be bought again (%s)" % str(view.message.text))
	_select(view,WIND_GROUP)
	view.payment.select(0);view.refresh_quote()
	view.confirm.pressed.emit()
	check(view.dialog.visible,"the confirmation shows")
	view.dialog.get_ok_button().pressed.emit()
	await frames(3)
	evidence["switch_to_wind"] = {"message":str(view.message.text),"gold_paid":gold_before-int(world.gold)}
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
	check(not world.original_skills.cast(water_record,true),"the water skill does not cast in the wind school")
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
	_select(view,WATER_GROUP)
	view.payment.select(0);view.refresh_quote()
	view.confirm.pressed.emit()
	view.dialog.get_ok_button().pressed.emit()
	await frames(3)
	evidence["switch_back"] = {"message":str(view.message.text),"gold_paid":gold_before-int(world.gold)}
	check(int(groups.current_group()) == WATER_GROUP and int(groups.state.classes["요정"].count) == 2 and gold_before-int(world.gold) == second_cost,"switching back costs the original second-change amount %s" % str(evidence.switch_back))
	check(catalog.enabled(catalog.record_for(water_key)) and not catalog.enabled(catalog.record_for(wind_key)) and int(catalog.learned.get(wind_key,0)) > 0,"back in the water school: the water skill is usable again, 스톰 샷 stays learned and locked")
	if world.hud.workspace.visible: world.hud._close_workspace()
	evidence["memory_bytes"] = {"spell_group_state":var_to_bytes(groups.state).size()}

static func _keys(a: Dictionary, b: Dictionary) -> Array:
	var out: Dictionary = {}
	for key: Variant in a: out[str(key)] = true
	for key: Variant in b: out[str(key)] = true
	return out.keys()

func _skill_of(name: String) -> String:
	var spec: Dictionary = STACK.profile(world._find_catalog_item_record(name)).get("spec",{})
	return str(BOOK.resolve(BOOK._adapter(world.original_skills.catalog),spec).get("local_skill_id",""))

func _select(view: Node, group: int) -> void:
	for index: int in view.choices.item_count:
		if view.choices.get_item_id(index) == group: view.choices.select(index)
	view.refresh_quote()

## Skill_All -> a real touch on Menu_Button/Btn_Property -> the mounted view.
func _open_conversion() -> Node:
	world.hud.open_skills()
	await frames(6)
	var ctl: Variant = world.hud.get("original_main_ui_controller")
	var window: Variant = ctl.get("_skill_window") if is_instance_valid(ctl) else null
	if window == null or not is_instance_valid(window._scene): return null
	var area: Control = null
	for node: Node in window._scene.find_children("Btn_Property","Node2D",true,false):
		if node.has_meta("source_button") and node.is_visible_in_tree(): area = node.get_meta("source_button")._input_area
	evidence["property_button_visible"] = area != null
	if area == null: return null
	await tap(center(area))
	await frames(4)
	return world.hud.workspace.find_child("SpellGroupConversionView",true,false)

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
