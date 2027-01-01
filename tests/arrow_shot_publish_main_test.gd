extends "res://tests/aimed_cast_publish_main_test.gd"
## Each shot of 트리플 애로우 published the bag, the switches, the potion and the
## sheet again for three arrows less (world.gd publish_arrow_shot). Actual Main:
## what is shown after the light publish, and in a bag opened right after it, is
## what a full publish shows; anything else that moved since the last publish
## takes the ordinary way.
const MARK = preload("res://scripts/loot/ownership_mark.gd")
const ARROW := "화살"

func prepare() -> void:
	settle()
	world.inventory[ARROW] = 500
	MARK.touch(world)
	world._update_hud()

func shoot(amount: int = 3) -> int:
	var before: int = world.ownership_revision
	MARK.touch(world)
	world.inventory[ARROW] = int(world.inventory[ARROW]) - amount
	world.mp -= 15
	world.hp -= 4
	return before

func same(label: String) -> void:
	var first: Dictionary = shown()
	world._update_hud()
	var last: Dictionary = shown()
	var different: Array = first.keys().filter(func(key: String) -> bool: return first[key] != last.get(key))
	check(different.is_empty() and first.size() == last.size(), "%s: as after a full publish (differs: %s)" % [label, different.slice(0, 8).map(func(key: String) -> Array: return [key, str(first[key]).left(60), str(last.get(key)).left(60)])])

func bag_rows() -> Array:
	var controller: Variant = world.hud.get("original_main_ui_controller")
	if is_instance_valid(controller) and controller.inventory_is_open():
		return [world.hud.lineage_inventory_ui.inventory.get(ARROW), str(controller._inventory_model_signature()), world.hud.lineage_inventory_ui.weight_label.text if "weight_label" in world.hud.lineage_inventory_ui else ""]
	return world.hud.lineage_inventory_ui.inventory_panel.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)

func cases() -> void:
	prepare()
	check(str(world.hud.character_state.weapon_ammo) == ARROW, "the bow wears the arrows: " + str(world.hud.character_state.weapon_ammo))
	for shot: int in 5:
		var before: int = shoot(1 + shot)
		check(world.publish_arrow_shot(ARROW, before), "shot %d takes the light publish" % shot)
		check(int(world.hud.character_state.weapon_ammo_count) == int(world.inventory[ARROW]) and int(world.hud.lineage_inventory_ui.inventory[ARROW]) == int(world.inventory[ARROW]), "its arrows are counted")
	same("five shots in a row")
	for shot: int in 2: check(world.publish_arrow_shot(ARROW, shoot()), "and more")
	same("after a full publish too")
	# The bag opened right after a shot.
	check(world.publish_arrow_shot(ARROW, shoot()), "one before the bag")
	world._open_inventory()
	for i: int in 3: await process_frame
	var opened: Array = bag_rows()
	check(not world.publish_arrow_shot(ARROW, shoot(0)), "an open bag is drawn the ordinary way")
	world._update_hud()
	for i: int in 3: await process_frame
	check(not opened.is_empty() and opened == bag_rows(), "the opened bag shows the rows of a full publish %s / %s" % [opened.slice(0, 12), bag_rows().slice(0, 12)])
	world._open_inventory()
	for i: int in 3: await process_frame
	prepare()
	check(world.publish_arrow_shot(ARROW, shoot()), "closed again, the light one")
	# Anything else since the last publish.
	prepare()
	var before: int = shoot()
	world.inventory["시험 재료"] = 4
	MARK.touch(world)
	check(not world.publish_arrow_shot(ARROW, before + 1), "another bag change takes the ordinary way")
	prepare()
	before = shoot()
	world.equipment_records_dirty = true
	check(not world.publish_arrow_shot(ARROW, before), "an equipment change does")
	prepare()
	before = shoot()
	world.stat_hud_refresh_pending = true
	check(not world.publish_arrow_shot(ARROW, before), "a pending publish does")
	world.stat_hud_refresh_pending = false
	prepare()
	check(not world.publish_arrow_shot("다른 화살", shoot()), "other arrows than the shown ones do")
	prepare()
	before = shoot()
	world.unconfirmed523.totals["melee_damage:flat"] = 77.0
	check(not world.publish_arrow_shot(ARROW, before), "a bonus that ended since does")
	check(not world._try_publish_skill_material_hud(), "and the publish after it still sees the bonus gone")
	# Arrows put back to the number of the last full publish.
	prepare()
	for shot: int in 2: check(world.publish_arrow_shot(ARROW, shoot()), "two shots")
	world.inventory[ARROW] = 500
	MARK.touch(world)
	check(world._try_publish_skill_material_hud(), "six arrows picked up")
	check(world.hud.quickslot_captions[1].text == "500", "the slot counts them: " + world.hud.quickslot_captions[1].text)
	same("arrows back to the old number")
	# The ordinary way right after a light one starts from a true state.
	prepare()
	check(world.publish_arrow_shot(ARROW, shoot()), "a shot")
	before = shoot()
	world.arrow_shot_publish = false
	check(not world.publish_arrow_shot(ARROW, before) and world._try_publish_skill_material_hud(), "then one the ordinary way")
	world.arrow_shot_publish = true
	same("both ways in turn")

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -1e9
	check(QA.enter_game(world, "요정"), "actual Main entry")
	if not world.CURRENT523_DEFINITION_ROWS.verified_key().is_empty(): await QA.wait_for_aden_source(self, world)
	for i: int in 6: await process_frame
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	skills = world.original_skills
	target = MONSTER.instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"시험 표적", "hp":100000, "lv":50, "atk":0, "def":0}, world.player, world, null)
	target.set_physics_process(false)
	var bow: Dictionary = {"name":"시험 활", "type":"활", "slot":"weapon", "instance_id":""}
	world.equipped_items["weapon"] = bow
	world.equipped_ammo = ARROW
	world.ammo_unequipped = false
	world._invalidate_equipment_static()
	var triple: Array = skills.catalog.records.filter(func(record: Dictionary) -> bool: return str(record.name) == "트리플 애로우")
	if not triple.is_empty():
		skills.catalog.learned[str(triple[0].id)] = 1
		world._on_quickslot_assignment_requested(0, "skill", "트리플 애로우")
	world.quickslots[1] = {"kind":"item", "id":ARROW}
	world.quickslots[2] = {"kind":"item", "id":"빨간 물약"}
	await cases()
	world.queue_free()
	await process_frame
	print("ARROW_SHOT_PUBLISH_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
