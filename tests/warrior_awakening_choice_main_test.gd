extends "res://tests/spirit_school_change_main_test.gd"
## 투사 각성 선택 (user decision 2026-12-31): 드래곤 마스터리 29112 "4대 드래곤의
## 각성 효과 중 하나를 선택". GameClassSpellGroup 18/28/38/48 (class 5, groups 408
## 발라카스 / 418 파푸리온 / 428 안타라스 / 438 린드비오르) have no cost row: free.
const MASTERY := "드래곤 마스터리"
const DRAGONS: Dictionary = {"각성(발라카스)":[408, "Fire"], "각성(파푸리온)":[418, "Water"], "각성(안타라스)":[428, "Ground"], "각성(린드비오르)":[438, "Wind"]}

func run() -> void:
	snapshot_user("user://")
	check(SKILL_WINDOW.group_button("투사") == "Btn_Property", "the 투사 has a button")
	root.size = Vector2i(2408,1080)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world,"투사"),"normal Main entry as 투사"):
		await frames(10)
		var ctl: Variant = world.hud.get("original_main_ui_controller")
		pack_mode = PRESENCE.definitions() and is_instance_valid(ctl) and ctl.get("_pack") != null and world.spell_group_conversion.problem.is_empty()
		if pack_mode: await _awakenings()
	for failure: String in failures: printerr("WARRIOR_AWAKENING_FAIL ",failure)
	print("WARRIOR_AWAKENING_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack_mode":pack_mode,"evidence":evidence}, pack_mode, "투사 각성 선택은 원본 창과 계열 표가 있어야 열 수 있다")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _shown(view: Node, name: String) -> bool:
	return view._scene.find_children(name,"Node2D",true,false).any(func(node: Node) -> bool: return node.is_visible_in_tree())

func _awakenings() -> void:
	var catalog = world.original_skills.catalog
	var groups = world.spell_group_conversion
	world.level = 90
	world.gold = 0
	world._update_hud()
	var on := func() -> Array: return DRAGONS.keys().filter(func(name: String) -> bool: return catalog.enabled(catalog.record_for(name)))
	for name: String in DRAGONS: catalog.learned[str(catalog.record_for(name).id)] = 1
	catalog.learned.erase(str(catalog.record_for(MASTERY).id))
	catalog.revision += 1
	check(await _open_conversion("Btn_Property") == null and str(world.hud.message_label.text).contains(MASTERY),"without the mastery the button says what it needs: " + str(world.hud.message_label.text))
	check(not groups.quote(408).get("error","").is_empty(),"nor is a choice taken")
	catalog.learned[str(catalog.record_for(MASTERY).id)] = 1
	catalog.revision += 1
	check(groups.current_group() == 0 and on.call() == [],"nothing is chosen by itself: %s" % [on.call()])
	var before: Dictionary = {}
	for name: String in DRAGONS:
		var row: Array = DRAGONS[name]
		var view: Node = await _open_conversion("Btn_Property")
		if not check(view != null and is_instance_valid(view._scene),"the button opens the panel"): return
		check(view._labels.size() == 4 and view._rows.size() == 1 and view._choices.size() == 4,"four dragons, one free row")
		check(view._labels[row[0]] == name.trim_prefix("각성(").trim_suffix(")"),"named by its dragon: %s" % view._labels[row[0]])
		if before.has("mark"): check(_shown(view,"Apply_" + before.mark),"적용중 under the one in use")
		await _hit(view._scene,row[1] + "Off")
		check(view._selected == row[0] and _shown(view,row[1] + "On"),"%s chosen" % name)
		check(view._rows[26].source_nodes[1344].get_meta("source_text").original_options.text == "무료","its price reads 무료")
		if not await _accept(view,26): return
		check(groups.current_group() == row[0] and world.gold == 0 and on.call() == [name],"%s alone, for free: %s" % [name, on.call()])
		before.mark = {"Fire":"Fire","Water":"Ground","Wind":"Water","Ground":"Wind"}[row[1]]
	var chosen: int = groups.current_group()
	check(world._save_game(true) == OK,"saved")
	groups.state = {"schema":1, "source_snapshot":"patch523", "classes":{}}
	world._load_game(true)
	await frames(4)
	check(not world.source_save_blocked and groups.current_group() == chosen and on.call().size() == 1,"the reload keeps the choice")
	await _two(on)
	# A save from before the choice existed.
	var old: Dictionary = groups.export_state()
	old.classes.erase("투사")
	groups.restore(old)
	check(not groups.save_blocked and groups.current_group() == 0,"an old save has none, and none is made up")

## 드래곤 마스터리(임팩트): "두 가지 각성 효과 선택 가능".
func _two(on: Callable) -> void:
	var catalog = world.original_skills.catalog
	var groups = world.spell_group_conversion
	var impact: String = catalog.source523.record_for_spell(67051)
	var names := {408:"각성(발라카스)",418:"각성(파푸리온)",428:"각성(안타라스)",438:"각성(린드비오르)"}
	var buttons := {408:"Fire",418:"Water",428:"Ground",438:"Wind"}
	var marks := {408:"Fire",418:"Ground",438:"Water",428:"Wind"}
	var single: Dictionary = groups.export_state()
	check(not single.classes["투사"].has("second"),"one choice writes no second field: %s" % single.classes["투사"])
	catalog.learned[impact] = 1
	catalog.revision += 1
	var first: int = groups.current_group()
	check(groups.current_groups() == [first],"임팩트 alone adds nothing")
	var order: Array = names.keys().filter(func(id: int) -> bool: return id != first)
	var held: Array = [first]
	for id: int in order:
		var view: Node = await _open_conversion("Btn_Property")
		if not check(view != null and is_instance_valid(view._scene),"the panel opens"): return
		for mark: int in marks: check(_shown(view,"Apply_" + marks[mark]) == held.has(mark),"적용중 of %s: %s" % [names[mark], held.has(mark)])
		await _hit(view._scene,buttons[id] + "Off")
		if not await _accept(view,26): return
		held = held.slice(-1) + [id]
		check(groups.current_groups() == held and on.call().size() == 2 and held.all(func(one: int) -> bool: return on.call().has(names[one])),"two at once, the older one gives way: %s" % [on.call()])
	check(not groups.quote(held[0]).get("error","").is_empty() and not groups.quote(held[1]).get("error","").is_empty(),"neither is chosen twice")
	check(world._save_game(true) == OK,"saved")
	groups.state = {"schema":1, "source_snapshot":"patch523", "classes":{}}
	world._load_game(true)
	await frames(4)
	check(not world.source_save_blocked and groups.current_groups() == held,"the reload keeps both")
	# Without 임팩트 the second rests; it is back with it.
	catalog.learned.erase(impact)
	catalog.revision += 1
	check(groups.current_groups() == [held[0]] and on.call() == [names[held[0]]] and int(groups.state.classes["투사"].second) == held[1],"without 임팩트 the first alone")
	catalog.learned[impact] = 1
	catalog.revision += 1
	check(groups.current_groups() == held,"with it again both")
	# A second that is no group of the class is none, and the save stays good.
	var kept: Dictionary = groups.export_state()
	for wrong: Variant in [5, 999999, "x", null, -1.5, held[1] + 0.7, held[0]]:
		var odd: Dictionary = kept.duplicate(true)
		odd.classes["투사"].second = wrong
		groups.restore(odd)
		check(not groups.save_blocked and groups.current_groups() == [held[0]],"second %s is no choice" % [wrong])
	# What a version without the field reads: validate() asks for group and count only.
	groups.restore(single)
	check(groups.current_groups() == [first],"a save with one choice is as it was")
	catalog.learned.erase(impact)
	catalog.revision += 1
