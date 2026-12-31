extends "res://tests/spirit_school_change_main_test.gd"
## 마법사 디버프 선택 restored (user decision 2026-12-31): Skill_All
## Menu_Button/Btn_MagicMaster -> ChangeProperty_Listview.csb Nd_MagicMaster.
## Original evidence: DescData 837172 "발동형 디버프 선택 가능" (매직
## 마스터(에이션트) 47402); GameClassSpellGroup 61/71/81/91 (class 3, groups 501
## 디지즈 / 511 슬로 / 521 위크니스 / 531 사일런스, each needs its own learned
## skill); GameClassSpellGroupCostView (500,000 adena x count or one candle).
## The odds and the debuffs themselves: tests/skill_effects523/wizard.gd.
const ANCIENT := "매직 마스터(에이션트)"
const SILENCE: int = 531
const DISEASE: int = 501

func run() -> void:
	snapshot_user("user://")
	check(SKILL_WINDOW.group_button("마법사") == "Btn_MagicMaster" and SKILL_WINDOW.GROUP_CONVERSION_JOBS == ["요정", "마법사", "투사"], "both original buttons are shown")
	root.size = Vector2i(2408,1080)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world,"마법사"),"normal Main entry as 마법사"):
		await frames(10)
		var ctl: Variant = world.hud.get("original_main_ui_controller")
		pack_mode = PRESENCE.definitions() and is_instance_valid(ctl) and ctl.get("_pack") != null and world.spell_group_conversion.problem.is_empty()
		if pack_mode: await _choice_route()
	for failure: String in failures: printerr("MAGIC_MASTER_CHOICE_FAIL ",failure)
	print("MAGIC_MASTER_CHOICE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack_mode":pack_mode,"evidence":evidence}, pack_mode, "디버프 on Skill_All as a level 90 마법사")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _shown(view: Node, name: String) -> bool:
	return view._scene.find_children(name,"Node2D",true,false).any(func(node: Node) -> bool: return node.is_visible_in_tree())

func _choice_route() -> void:
	var catalog = world.original_skills.catalog
	var groups = world.spell_group_conversion
	world.level = 90
	world.gold = 10000000
	world._update_hud()
	for old: String in ["매직 마스터", ANCIENT, "사일런스", "디지즈"]: catalog.learned.erase(str(catalog.record_for(old).id))
	check(await _open_conversion("Btn_MagicMaster") == null and str(world.hud.message_label.text).contains(ANCIENT),"without 에이션트 the button says what it needs: " + world.hud.message_label.text)
	for name: String in ["매직 마스터", ANCIENT, "사일런스"]: catalog.learned[str(catalog.record_for(name).id)] = 1
	catalog.revision += 1
	var view: Node = await _open_conversion("Btn_MagicMaster")
	if not check(view != null and is_instance_valid(view._scene),"a touch on 디버프 opens the original panel"): return
	check(view._labels.size() == 4 and view._choices == [SILENCE],"four debuffs, one learned: %s" % [view._choices])
	check(_shown(view,"Nd_MagicMaster") and view._scene.find_children("First","Node2D",true,false).is_empty() and _shown(view,"Skill_Silence_Off") and not _shown(view,"Skill_Silence_On") and not _shown(view,"Skill_Silence_Disable"),"the 마법사 side, 사일런스 can be picked")
	for other: String in ["Slow","Weakness","Disease"]: check(_shown(view,"Skill_%s_Disable" % other) and not _shown(view,"Skill_%s_Off" % other),"%s is 미습득" % other)
	for mark: String in ["Silence","Slow","Weakness","Disease"]: check(not _shown(view,"Apply_" + mark),"nothing applied yet: " + mark)
	check(view._rows[26].source_nodes[1344].get_meta("source_text").original_options.text == "1000만 / 50만","the adena held and the first price: " + str(view._rows[26].source_nodes[1344].get_meta("source_text").original_options.text))
	await _hit(view._scene,"Skill_Silence_Off")
	check(view._selected == SILENCE and _shown(view,"Skill_Silence_On"),"사일런스 chosen")
	var gold: int = world.gold
	if not await _accept(view,26): return
	check(groups.current_group() == SILENCE and int(groups.state.classes["마법사"].count) == 1 and gold - world.gold == _cost_row(SILENCE,1,26) and _cost_row(SILENCE,1,26) == 500000 and _cost_row(SILENCE,1,1122) == 1,"paid %d, one candle instead" % (gold - world.gold))
	check(world.original_skills.invokes.of("spell").map(func(invoke: Dictionary) -> int: return int(invoke.cast_spell)) == [101751],"its debuff is on at once")
	# --- save, reload, second change ---------------------------------------
	check(world._save_game(true) == OK,"saved")
	world._load_game(true)
	await frames(4)
	check(not world.source_save_blocked and groups.current_group() == SILENCE and int(groups.state.classes["마법사"].count) == 1,"the reload keeps the choice")
	check(world.original_skills.invokes.of("spell").map(func(invoke: Dictionary) -> int: return int(invoke.cast_spell)) == [101751],"and its debuff")
	catalog.learned[str(catalog.record_for("디지즈").id)] = 1
	catalog.revision += 1
	view = await _open_conversion("Btn_MagicMaster")
	if not check(view != null,"opens again"): return
	check(_shown(view,"Apply_Silence") and not _shown(view,"Apply_Disease") and _shown(view,"Skill_Disease_Off"),"적용중 under 사일런스; 디지즈 can be picked now")
	await _hit(view._scene,"Skill_Disease_Off")
	gold = world.gold
	if not await _accept(view,26): return
	check(groups.current_group() == DISEASE and gold - world.gold == _cost_row(DISEASE,2,26) and _cost_row(DISEASE,2,26) == 1000000,"the second change costs %d" % (gold - world.gold))
	check(world.original_skills.invokes.of("spell").map(func(invoke: Dictionary) -> int: return int(invoke.cast_spell)) == [101761],"디지즈 in the place of 사일런스")
