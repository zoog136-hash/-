extends "res://tests/eva_auto_potion523_main_test.gd"

const OPTIONS = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const TOOLTIP = preload("res://scripts/ui/original_ui/source_main_item_tooltip.gd")
const RANK_INVOKES = preload("res://scripts/crafting/patch523_accessory_rank_invokes.gd")

const EARRING := 630
const PROC_EARRING := 632
const BRACELET := 149303
const BELT := 681

func run() -> void:
	check(TOOLTIP.accessory_rows({"mpRecoveryTick":1, "melee_crit":2, "defense":5, "sp":0}) ==
		[["MP 회복","+1"], ["근거리 치명타","+2%"], ["AC","-5"]], "typed accessory stats are formatted with their units")
	var option: Dictionary = JSON.parse_string('{"ID":11,"InvokeOptionTypeID":3,"AttackTypeID":0,"Param1":20,"BySpellAttack":false}')
	for field: String in ["Param2","Param3","Param4","Param5","Param6","MaterialTypeID","MaterialAmount","IsAmmoAttack","WeaponGroupID","ShieldTypeID","SuccessedInvokeOptionID","TargetKind","SiegeTargetKind"]:
		option[field] = 0
	check(typeof(option.AttackTypeID) == TYPE_FLOAT and not RANK_INVOKES.recovered_effect(23652,option,{"UnitID":3},{"Value":20000}).is_empty(),
		"whole JSON IDs recover an otherwise valid original damage effect")
	option.AttackTypeID = 0.5
	check(RANK_INVOKES.recovered_effect(23652,option,{"UnitID":3},{"Value":20000}).is_empty(), "a fractional attack type does not become any attack")
	option.AttackTypeID = 0
	option.InvokeOptionTypeID = "3"
	check(RANK_INVOKES.recovered_effect(23652,option,{"UnitID":3},{"Value":20000}).is_empty(), "an option type string does not become fixed damage")
	if "--runtime" in OS.get_cmdline_user_args():
		var isolated: bool = OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") and not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH)
		if check(isolated, "isolated profile") and check(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA, "pinned original definitions"):
			root.size = Vector2i(1280, 574)
			var source_rank: Array = RANK_INVOKES._read_rank(str(PROC_EARRING), 1, 5)
			check(source_rank.size() == 1 and source_rank[0].row_id == 23652 and source_rank[0].option.ID == 11,
				"verified original group selects the exact earring row before Main")
			if await start_main():
				await exercise_accessories()
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("SOURCE_ACCESSORY_ENCHANT_EFFECTS_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func exercise_accessories() -> void:
	if not check(is_instance_valid(hud.original_main_ui_controller), "real original inventory"): return
	world.level = 90
	var items: Array = []
	for id: int in [EARRING, PROC_EARRING, BRACELET, BELT]:
		items.append({"item_class_id":id,"amount":1,"bless_raw":1,"enchant":5})
	if not check(INV.commit(world,items,{"kind":"qa_original_accessory_enchant"}), "grant four exact source equipment records in fixture: "+hud.message_label.text): return
	var mp := func() -> int:
		world._refresh_equipment_effects()
		return int(world.equipment_effects.mp_tick_amount)
	await exercise_item(EARRING, "earring1", mp, 1, [["MP 회복","+1"]])
	var crit := func() -> Vector3i:
		return Vector3i(world._player_critical_rate("melee"), world._player_critical_rate("ranged"), world._player_critical_rate("magic"))
	await exercise_item(BRACELET, "bracelet", crit, Vector3i(2,2,2), [["근거리 치명타","+2%"], ["원거리 치명타","+2%"], ["마법 치명타","+2%"]])
	var damage := func() -> int: return int(world._equipment_inven_sum("pve_damage_reduction"))
	await exercise_item(BELT, "belt", damage, 1, [["PVE 리덕션","+1"]])
	var proc_count := func() -> int:
		return OPTIONS.active(world,"attack_fixed_damage").filter(func(row: Dictionary) -> bool:
			return row.option.ID == 11 and row.option.Param1 == 20 and row.probability == 20000).size()
	await exercise_item(PROC_EARRING, "earring1", proc_count, 1, [["근거리 대미지","+3"], ["원거리 대미지","+3"]])
	await extra_details()

func extra_details() -> void:
	# Only expected source type IDs live in the fixture. The value is read
	# from the selected +5 rank and the name, unit and sign from its view.
	var types: Dictionary={
		226348:{"melee_evasion_ignore":4052,"ranged_evasion_ignore":3752},
		290842:{"pvp_damage_reduction":301,"pvp_melee_damage":311,"pvp_ranged_damage":341,"pvp_magic_damage":351}}
	var grants: Array=[]
	for id: int in types:grants.append({"item_class_id":id,"amount":1,"bless_raw":1,"enchant":5})
	if not check(INV.commit(world,grants,{"kind":"qa_original_accessory_enchant"}),"extra stat samples"):return
	hud._close_workspace()
	await process_frame
	for id: int in types:
		var reference: String=ref_for(id)
		var uid:=reference.get_slice("@@@",1)
		if not check(not uid.is_empty() and world.item_instances[uid].level==5,"accessory identity #%d" % id):return
		var control: Control=await locate(reference)
		if not check(is_instance_valid(control),"original bag slot #%d" % id):return
		var point: Vector2=center(control)
		touch(point,true)
		await create_timer(preload("res://scripts/ui/reference_layout.gd").TOUCH_HOLD_SECONDS+0.25).timeout
		touch(point,false)
		await process_frame
		var info: RefCounted=hud.original_main_ui_controller.item_tooltip()
		if not check(is_instance_valid(info) and info.is_open() and str(info.get("reference"))==reference,"selected held item #%d" % id):return
		var rows: Array=info.last_result.get("rows",[])
		var stored: Dictionary=world.patch523_equipment.equipment_runtime_of(str(id)).extra_options["1"]["5"]
		for key: String in types[id]:
			var expected:=preload("res://scripts/ui/original_ui/source_item_option_rows.gd").line_of({"BonusTypeID":types[id][key],"Value":stored[key]})
			check(not expected.is_empty() and [expected.name,expected.value] in rows and not str(rows).contains(key),"original flat option "+key)
		hud.original_main_ui_controller.close_item_tooltip()
		await process_frame

func exercise_item(id: int, slot: String, value: Callable, delta: Variant, expected_rows: Array) -> void:
	var ref: String = ref_for(id)
	var uid: String = ref.get_slice("@@@",1)
	if not check(not uid.is_empty() and world.item_instances[uid].level == 5, "original +5 physical accessory #%d" % id): return
	var show: Control = await locate(ref)
	if not check(is_instance_valid(show), "original visible bag entry #%d" % id): return
	var point: Vector2 = center(show)
	touch(point, true)
	await create_timer(preload("res://scripts/ui/reference_layout.gd").TOUCH_HOLD_SECONDS + 0.25).timeout
	touch(point, false)
	await process_frame
	var info: RefCounted = hud.original_main_ui_controller.item_tooltip()
	if not check(is_instance_valid(info) and info.is_open(),"original detail after hold #%d" % id): return
	var rows: Array = info.last_result.get("rows",[])
	check(str(info.get("reference")) == ref and info.is_open() and info.last_result.get("extra_rows",0) == rows.size()-1,
		"long press mounts the original tooltip rows #%d" % id)
	for pair: Array in expected_rows:
		check(pair in rows, "visible original-tooltip effect #%d: %s" % [id,str(pair)])
	if id == PROC_EARRING:
		var described: bool = rows.any(func(row: Array) -> bool: return "적중 추가 피해 20" in str(row[1]))
		check(described, "tooltip describes the exact attack proc")
		if not described:
			var raw: Dictionary = world.item_instances[uid].record
			var prepared: Dictionary = world._physical_enhancement_record({"instance_id":uid})
			print("ACCESSORY_LIVE_RANK_CONTEXT ", JSON.stringify({"archive":raw.get("source_definition_archive") == SOURCE.identity(),
				"kind":world._enhancement_kind_for_record(raw),"item":world.PATCH523_ENHANCE.item_id(raw),
				"basis":prepared.get("patch523_effect_basis",{}).get("selection"),"rank_effects":OPTIONS.level_effects(prepared,5).size()}))
	hud.original_main_ui_controller.close_item_tooltip()
	var before: Variant = value.call()
	if not await use_equipment(ref, "장착"): return
	var equipped: Dictionary = world.equipped_items.get(slot,{})
	check(equipped.get("instance_id") == uid, "actual bag action equips exact physical ID #%d" % id)
	var expected: Variant=before+delta
	if id==BRACELET:
		# Check the raw bonus separately from the class-limited sheet.
		var worn: Dictionary=world._equipment_record_for_stats(slot,equipped)
		check(Vector3i(world._record_critical_bonus(worn,"melee"),world._record_critical_bonus(worn,"ranged"),
			world._record_critical_bonus(worn,"magic"))==delta,"all three bracelet bonuses before class caps")
		var cap: int=world._class_bonus_cap("MagicCritical",world.CLASS_CAP_GAP_CRITICAL)
		if cap>=0:expected.z=mini(cap,expected.z)
	check(value.call()==expected,"exact effective rank-five delta once #%d: %s -> %s" % [id,str(expected),str(value.call())])
	if id == PROC_EARRING:
		var baked: Dictionary = world.patch523_equipment.equipment_runtime_of(str(id))
		var match_row:=func(effect: Dictionary) -> bool: return effect.row_id==23652
		var stored: Array=baked.invokes["1"]["5"].filter(match_row)
		check(stored.size()<=1,"no duplicate earring invoke in the installed model")
		var exact: Dictionary=world._physical_enhancement_record({"instance_id":uid})
		# Exercise both real pack variants even if this installation already
		# has the source row. Recovery must add a missing row once, idempotently.
		var missing: Dictionary=exact.duplicate(true)
		missing.patch523_invoke_options["5"]=[]
		var recovered:=RANK_INVOKES.for_physical_rank(world.patch523_equipment,missing,1,5)
		var repeated:=RANK_INVOKES.for_physical_rank(world.patch523_equipment,recovered,1,5)
		for record: Dictionary in [exact,recovered,repeated]:
			var active: Array=record.patch523_invoke_options["5"].filter(match_row)
			check(active.size()==1 and active[0].option.ID==11 and active[0].probability==20000,"one exact selected rank effect")
		check_proc()
	if not check(world._save_game(true) == OK, "worn rank saved #%d" % id): return
	world._load_game(true)
	await process_frame
	check(world.equipped_items.get(slot,{}).get("instance_id") == uid and value.call() == expected,
		"reload recomputes the same rank bonus without duplication #%d" % id)
	if await use_equipment(ref,"해제"):
		check(not world._is_instance_equipped(uid) and value.call() == before, "actual unequip removes only that item's effects #%d" % id)

func locate(reference_value: String) -> Control:
	if not hud.original_inventory_is_open():
		hud.toggle_inventory()
		await process_frame
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	hud.original_inventory_scroll_by(4096.0)
	for _step: int in range(10):
		var control: Control = view._hits.get(reference_value,{}).get("control")
		if is_instance_valid(control) and view.hit_at(center(control)).get("reference") == reference_value:
			return control
		hud.original_inventory_scroll_by(-164.0)
		await process_frame
	return null

func use_equipment(reference_value: String, label: String) -> bool:
	var control: Control = await locate(reference_value)
	if not check(is_instance_valid(control),"visible bag entry for "+label): return false
	hud.pointer_transfer.reset_tap_history()
	hud.lineage_inventory_ui.disarm_item_action()
	var point: Vector2 = center(control)
	touch(point,true)
	touch(point,false)
	if not check(hud.lineage_inventory_ui.item_action_label(reference_value) == label, "ordinary bag touch arms "+label): return false
	touch(point,true)
	touch(point,false)
	await process_frame
	return true

func check_proc() -> void:
	var target: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"Accessory proc fixture","hp":1000000,"ac":0},world.player,world,null)
	target.set_physics_process(false)
	target.global_position = world.player.global_position + Vector2(14,0)
	var found: bool = false
	for sample: int in range(256):
		world.rng.seed = sample
		var before: int = target.damage_hit_count
		OPTIONS.on_hit(world,target,"melee",true,false)
		if OPTIONS.fired.size() == 1 and OPTIONS.fired[0].option.ID == 11:
			found = target.damage_hit_count == before+1
			break
	check(found,"original worn black earring proc resolves exactly one extra hit through the combat consumer")
	target.queue_free()
