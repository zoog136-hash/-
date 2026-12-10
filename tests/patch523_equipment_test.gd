extends SceneTree
const RULES = preload("res://scripts/crafting/patch523_rules.gd")
var failures: Array[String] = []
var checks: int = 0
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PATCH523_EQUIPMENT_FAIL: ", label)

func fixture_class(id: int) -> Dictionary:
	return {"ID":id,"TestItem":false}

func fixture_inputs(craft: int, rows: Array) -> Array:
	var result: Array = [{"ID":craft*100+1,"ItemCraftID":craft,"SlotIndex":0,"ItemClassID":26,"Amount":5,"Enchant":0,"ItemBlessCodeID":1}]
	for row: Array in rows:
		result.append({"ID":row[0],"ItemCraftID":craft,"SlotIndex":row[1],"ItemClassID":row[2],"Amount":row[3],"Enchant":row[4],"ItemBlessCodeID":row[5]})
	return result

func fixture_output(craft: int) -> Dictionary:
	return {"ItemCraftID":craft,"ItemCraftOutputTypeID":1,"ItemClassID":102,"Amount":1,"Enchant":7,"ItemBlessCodeID":1,"Probability":1000000}

func fixture_view(craft: int) -> Dictionary:
	return {"ItemCraftID":craft,"ItemClassID":102,"Amount":1,"Enchant":7,"ItemBlessCodeID":1,"ServerLimitSetID":0,"IsCoalitionItem":false,"NoRepeat":false,"IsBelowLevelLimit":false,"LevelLimitValue":0,"CraftTimeTypeID":1,"EffectiveFrom":1,"EffectiveTo":3,"PopupText":0,"AlwaysSuccess":1}

func _initialize() -> void: run.call_deferred()

## A seal record pinned the way a crafted output is stored
## (patch523_rules craft execution): bless state and raw bless on the native
## record, the supported seal rows and their basis, then the enhancement prep.
func crafted_pinned(rules: Object, source_id: String, bless: int) -> Dictionary:
	var pinned: Dictionary = rules.record(source_id).duplicate(true)
	if pinned.is_empty(): return {}
	pinned["bless_state"] = "blessed" if bless == 2 else "normal"
	if pinned.get("source_m_native_item", false): pinned["source_bless_raw"] = bless
	var seal_options: Dictionary = rules.supported_seal_options(source_id, bless)
	if not seal_options.is_empty():
		pinned["enhancement_options"] = seal_options
		pinned["patch523_effect_basis"] = {"sha256":rules.digest, "bless_code":2, "selection":"exact_level_only"}
	return RULES.ENHANCEMENT.prepare(rules, pinned, bless)

func run() -> void:
	var rules = RULES.new()
	# A pinned seal's enhancement tables after a JSON save/load: every number
	# comes back as a float. Equal numbers match at any depth; a different
	# number, an extra or missing key, or a different string still fails.
	var pinned_tables: Dictionary = {"3":{"melee_accuracy":5,"melee_damage":1,"xp_pct":5.0},"4":{"melee_accuracy":6,"ids":[2,3]}}
	var reloaded: Variant = JSON.parse_string(JSON.stringify(pinned_tables))
	check(RULES._saved_value_matches(reloaded,pinned_tables),"a pinned table matches its float-reloaded copy")
	var other_number: Dictionary = (reloaded as Dictionary).duplicate(true)
	other_number["3"]["melee_accuracy"] = 6.0
	check(not RULES._saved_value_matches(other_number,pinned_tables),"a different number (5 vs 6) still fails")
	var extra: Dictionary = (reloaded as Dictionary).duplicate(true)
	extra["3"]["sp"] = 1.0
	check(not RULES._saved_value_matches(extra,pinned_tables),"an extra key still fails")
	var missing: Dictionary = (reloaded as Dictionary).duplicate(true)
	(missing["4"] as Dictionary).erase("ids")
	check(not RULES._saved_value_matches(missing,pinned_tables),"a missing key still fails")
	check(not RULES._saved_value_matches({"a":"x"},{"a":"y"}) and not RULES._saved_value_matches([2.0,3.0],[2,4]),"different strings and array numbers still fail")
	# Explicit synthetic transaction fixture, not a source-game rule or price.
	var old: Dictionary = {"name":"fixture_old", "source":"lineagem_patch523", "source_m_native_item":true, "source_snapshot":"patch523", "sourceId":"m523:item:101", "source_item_class_id":101, "source_display_name":"fixture_old", "source_test_item":false, "source_class_ids":[0], "source_equip_slot_ids":[1], "slot":"earring", "weight":3}
	var fresh: Dictionary = {"name":"fixture_new", "source":"lineagem_patch523", "source_m_native_item":true, "source_snapshot":"patch523", "sourceId":"m523:item:102", "source_item_class_id":102, "source_display_name":"fixture_new", "source_test_item":false, "source_class_ids":[0], "source_equip_slot_ids":[1], "slot":"earring", "weight":3}
	var material: Dictionary = {"item":"fixture_old", "quantity":1, "source_id":"101", "level":8, "bless_code":2, "physical":true, "row_id":10, "slot_index":1}
	# Synthetic cached source join rows (ItemCraftInput/OutputView/View/
	# Restriction) so the recipe contract is exercised without the private pack.
	rules.data = {"items":{"26":{"item_class":fixture_class(26)},"101":{"catalog_record":old,"item_class":fixture_class(101)},"102":{"catalog_record":fresh,"item_class":fixture_class(102)}},
		"raw_recipes":{"inputs":{"17":fixture_inputs(17,[[10,1,101,1,8,2]]),"18":fixture_inputs(18,[[10,1,101,1,8,2],[20,1,101,1,7,1]])},
			"outputs":{"17":[fixture_output(17)],"18":[fixture_output(18)]},"views":{"17":[fixture_view(17)],"18":[fixture_view(18)]},"restrictions":{"17":[],"18":[]}}}
	rules.recipes = {"patch523:17":{"id":"patch523:17", "source_craft_id":17, "adena":5, "popup_text_id":0, "materials":[material],
		"result":{"item":"fixture_new", "quantity":1, "source_id":"102", "level":7, "bless_code":1, "physical":true}}}
	var physical: Dictionary = {"7":{"name":"fixture_old", "record":old, "sourceId":"m523:item:101", "level":8, "bless_state":"blessed", "element":"", "element_level":0}}
	var inventory: Dictionary = {"fixture_old":1}
	var items: Dictionary = {"fixture_old":old, "fixture_new":fresh}
	var before: String = JSON.stringify([inventory, physical])
	var staged: Dictionary = rules.execute("patch523:17",1,inventory,100,items,physical,{},3,100,8)
	check(bool(staged.get("ok",false)),"explicit source +8 Blessed -> +7 Normal transaction accepted")
	check(JSON.stringify([inventory, physical]) == before,"service does not mutate live state before durable save")
	if bool(staged.get("ok",false)):
		check(not staged.item_instances.has("7") and staged.item_instances.has("8"),"new physical ID, input consumed only in staged state")
		check(int(staged.item_instances["8"].level)==7 and RULES.bless_code(staged.item_instances["8"])==1,"output uses declared level and bless, not input state")
		check(int(staged.gold_after)==95 and int(staged.next_instance_id)==9,"exact wallet and monotonic counter")
	for changed: Dictionary in [{"level":7}, {"bless_state":"normal"}, {"sourceId":"999"}, {"record":{"source":"local","sourceId":"101"}}, {"element":"fire"}, {"custom_option":1}, {"source_smelt":{"unknown":1}}, {"record":{"name":"fixture_old","source":"inven","sourceId":"101","slot":"earring","custom":1}}, {"record":{"name":"fixture_old","source":"inven","sourceId":"101","slot":"earring","atk":999}}]:
		var invalid: Dictionary = physical.duplicate(true)
		invalid["7"].merge(changed,true)
		var rejected: Dictionary = rules.execute("patch523:17",1,inventory,100,items,invalid,{},3,100,8)
		check(not bool(rejected.get("ok",false)),"reject inexact/unknown physical state "+str(changed))
	for locks: Dictionary in [{"fixture_old":true}, {"fixture_old@@@7":true}]:
		check(not bool(rules.quote("patch523:17",1,inventory,100,items,physical,{},3,100,locks).get("ok",false)),"locked source materials protected")
	check(not bool(rules.quote("patch523:17",1,inventory,100,items,physical,{"earring":{"instance_id":"7"}},3,100).get("ok",false)),"worn source material protected")
	check(not bool(rules.quote("patch523:17",1,inventory,4,items,physical,{},3,100).get("ok",false)),"insufficient wallet rejected")
	check(not bool(rules.quote("patch523:17",1,inventory,100,items,physical,{},3,2).get("ok",false)),"overweight output rejected")
	for count: int in [0,21]:
		check(not bool(rules.quote("patch523:17",count,inventory,100,items,physical,{},3,100).get("ok",false)),"invalid batch rejected")
	check(rules.available_material(material,inventory,items,physical,{}, {},false)==1,"UI count agrees for exact source state")
	check(rules.available_material(material,inventory,items,physical,{}, {"fixture_old@@@7":true},false)==0,"UI excludes locked physical ID")
	var alternative: Dictionary = material.duplicate(true)
	alternative["row_id"] = 10
	var second: Dictionary = alternative.duplicate(true)
	second["row_id"] = 20
	second["level"] = 7
	second["bless_code"] = 1
	rules.recipes["patch523:18"] = rules.recipes["patch523:17"].duplicate(true)
	rules.recipes["patch523:18"]["id"] = "patch523:18"
	rules.recipes["patch523:18"]["source_craft_id"] = 18
	rules.recipes["patch523:18"]["material_slots"] = [{"slot_index":1,"candidates":[alternative,second]}]
	check(not bool(rules.quote("patch523:18",1,inventory,100,items,physical,{},3,100).get("ok",false)),"candidate material is never silently selected")
	check(not bool(rules.quote("patch523:18",1,inventory,100,items,physical,{},3,100,{}, {"1":999}).get("ok",false)),"forged candidate row is rejected")
	check(not bool(rules.quote("patch523:18",1,inventory,100,items,physical,{},3,100,{}, {"1":20}).get("ok",false)),"selected candidate still requires its exact physical state")
	check(bool(rules.execute("patch523:18",1,inventory,100,items,physical,{},3,100,8,{}, {"1":10}).get("ok",false)),"explicit valid candidate produces staged transaction")
	var indexed: Dictionary = physical.duplicate(true)
	indexed["7"].record["originalSourceOptions"] = []
	check(bool(rules.quote("patch523:17",1,inventory,100,items,indexed,{},3,100).get("ok",false)),"Main's immutable original-option metadata remains eligible")
	# The original rules are compiled from the installed original 523
	# definitions (the private rules-file install is retired, 2026-12-10).
	var pack: bool = not preload("res://scripts/resources/current523_definition_rows.gd").not_installed()
	if not pack:
		print("VALIDATION_SCOPE original 523 definitions not installed: the compiled original seal/craft rows are not checked here")
	var unbound = RULES.new()
	check(not unbound.load_original() and unbound.recipes.is_empty() and not str(unbound.problem).is_empty(),"a compile without a registered catalog is refused, never an almost empty success")
	var world: Node = null
	if pack:
		# The rules bind to the catalog records Main registers at boot, so they
		# are read from the actual Main (load_original_bound), not from a bare
		# compile without a registered catalog (patch523_rules.load_original
		# refuses that).
		world = (load("res://Main.tscn") as PackedScene).instantiate()
		root.add_child(world)
		world.set_process(false)
		world.save_timer = -100000
		check(preload("res://tests/qa_class_selection.gd").enter_game(world),"actual Main boots with the original pack")
		await process_frame
		rules = world.patch523_equipment
		check(str(rules.problem).is_empty() and rules.recipes.size() > 100,"Main compiled the rules from the installed original 523 definitions (%d recipes): %s" % [rules.recipes.size(), str(rules.problem)])
		var chain: Dictionary = rules.recipe_evidence(258618)
		check(chain.inputs.size()==8 and chain.outputs.size()==1,"all elemental earring candidates preserved")
		check(rules.recipes.has("patch523:258618") and not bool(rules.material_selection("patch523:258618").get("ok",false)),"elemental earring candidates require explicit row selection")
		check(not rules.recipes.has("patch523:261764"),"viewless limited seal recipe not exposed as guaranteed upgrade")
		check(rules.recipes.has("patch523:77552") and int(rules.recipes["patch523:77552"].result.bless_code)==2,"same-level seal blessing conversion linked")
		var effects: int = 0
		for item_id: int in [30671,130551]:
			for level_value: int in range(9):
				for blessing: int in [0,2]:
					effects += rules.effect_evidence(item_id,level_value,blessing).size()
		check(effects==161,"161 exact-level/bless seal effects accessible without cumulative summing")
		var normal: Dictionary = rules.enhancement_evidence(30671,320802,0,1,1)
		check(normal.groups==[81] and normal.probabilities.size()==1 and int(normal.probabilities[0].Success)==620000,"ordinary seal probability path and raw0 kept")
		var protection: Dictionary = rules.enhancement_evidence(30671,166044,4,1,1)
		check(protection.groups==[781] and not protection.probabilities.is_empty() and not protection.costs.is_empty() and int(protection.probabilities[0].Success)==150000 and int(protection.costs[0].ConsumeAmount)==3,"protected seal exact Normal branch and quantity")
		var blessed: Dictionary = rules.enhancement_evidence(30671,166044,4,2,1)
		check(not blessed.probabilities.is_empty() and int(blessed.probabilities[0].Success)==75000,"protected seal Blessed branch remains distinct")
		check(rules.effect_evidence(130551,0,2).is_empty(),"no invented Blessed recovery seal +0 effects")
		var seal: Dictionary = rules.supported_seal_options("30671",2)
		# Expected values are the original Blessed +8 rows of 수호의 인장 #30671
		# and 회복의 인장 #130551 (original definitions d5192c3c, read on the
		# installed pack): there is no catalog_v19 base to subtract any more.
		evidence["seal_rows_8"] = {"30671":seal.get("8",{}), "130551":rules.supported_seal_options("130551",2).get("8",{})}
		check(int(seal.get("8",{}).get("melee_accuracy",-1))==13 and int(seal.get("8",{}).get("melee_damage",-1))==7 and int(seal.get("8",{}).get("ranged_accuracy",-1))==13 and int(seal.get("8",{}).get("ranged_damage",-1))==7,"exact Blessed guard +8 uses its own original row")
		var recovery: Dictionary = rules.supported_seal_options("130551",2)
		check(not recovery.has("0") and int(recovery.get("8",{}).get("potion_heal_pct",-1))==20 and int(recovery.get("8",{}).get("potion_heal_flat",-1))==20 and int(recovery.get("8",{}).get("reduction",-1))==7,"exact recovery +8 adapters preserve ratio, flat and reduction")
		check(rules.supported_seal_options("30671",1).is_empty(),"unresolved raw0 matching never changes Normal1 stats")
		check(int(seal.get("8",{}).get("xp_pct",-1))==13 and int(seal.get("8",{}).get("ain_saving_pct",-1))==11 and int(seal.get("8",{}).get("stun_resistance",-1))==8,"guard source XP/saving/targeted stun values remain distinct")
		check(int(recovery.get("8",{}).get("potion_cooldown_pct",-1))==6 and int(recovery.get("8",{}).get("stun_resistance",-1))==8,"recovery source cooldown and targeted stun supported")
		# An older derived cache: the pre-"source_exact_level" basis name
		# "exact_level_only" with only the rows connected then. prepare()
		# rebuilds such a cache from the current original rows; a cache with
		# the current basis, digest and policy is kept as it is.
		var old_record: Dictionary = crafted_pinned(rules, "30671", 2)
		old_record["enhancement_options"] = {"8":{"melee_accuracy":int(seal.get("8",{}).get("melee_accuracy",-1))}}
		old_record["patch523_effect_basis"] = {"selection":"exact_level_only"}
		var old_physical: Dictionary = {"record":old_record,"bless_state":"blessed","level":8}
		var refreshed: bool = rules.refresh_derived_options(old_physical)
		evidence["derived_cache"] = {"refreshed":refreshed, "cached_after":old_physical.record.get("enhancement_options",{}).get("8",{}), "fresh":seal.get("8",{}), "bless_code":rules.bless_code(old_physical)}
		check(refreshed and int(old_physical.record.get("enhancement_options",{}).get("8",{}).get("xp_pct",-1))==int(seal.get("8",{}).get("xp_pct",-2)),"older matching derived cache safely gains newly connected source effects")
		if old_physical.record.get("enhancement_options",{}).get("8") is Dictionary: old_physical.record.enhancement_options["8"].melee_accuracy = 999
		check(not rules.refresh_derived_options(old_physical) and int(old_physical.record.get("enhancement_options",{}).get("8",{}).get("melee_accuracy",-1))==999,"custom derived record is never overwritten by source cache refresh")
		# Expected: the official craftsman table by original GradeID.
		# Craftsman qualification comes from the original equipment-group ->
		# probability-group mapping, never from GradeID alone: #426 생명의 단검
		# (Mythic, equipment group 234 -> probability group 214 "장인의 무기 마법
		# 주문서(신화)", rows at +9/+10/+11), #176582 (group 204, +9/+10), #322
		# (group 13, +9), while #425 바람칼날의 단검 (Mythic too) has equipment
		# group 41 -> groups 7/51 only, no craftsman group, and #362391 (Unique)
		# none. Read on the installed original pack.
		var craftsman: Dictionary = {}
		var craftsman_rules: Dictionary = {}
		for weapon: Array in [["322",[9]],["176582",[9,10]],["426",[9,10,11]],["425",[]],["362391",[]]]:
			var allowed: Array = []
			var per_level: Dictionary = {}
			for level_value: int in range(7,13):
				if world._enhancement_level_allowed("weapon","craftsman",level_value,rules.record(weapon[0])): allowed.append(level_value)
				var rule: Dictionary = world._source_enhancement_rule(rules.record(weapon[0]), level_value, "craftsman")
				per_level[str(level_value)] = {"success":rule.get("success"), "reason":rule.get("reason","")}
			craftsman[weapon[0]] = allowed
			craftsman_rules[weapon[0]] = per_level
		evidence["craftsman_levels"] = craftsman
		evidence["craftsman_source_rules"] = craftsman_rules
		check(craftsman["322"]==[9],"original craftsman group 13 weapon #322 is +9 only: "+str(craftsman["322"]))
		check(craftsman["176582"]==[9,10],"original craftsman group 204 weapon #176582 is +9/+10: "+str(craftsman["176582"]))
		check(craftsman["426"]==[9,10,11],"original Mythic craftsman group 214 weapon #426 is +9/+10/+11: "+str(craftsman["426"]))
		check(craftsman["425"].is_empty(),"Mythic #425 without an original craftsman group gets no craftsman level: "+str(craftsman["425"]))
		check(craftsman["362391"].is_empty(),"Unique weapon does not borrow standard craftsman qualification: "+str(craftsman["362391"]))
		var craft_chance: Dictionary = world._enhancement_chance("weapon",9,"craftsman",rules.record("426"))
		check(float(craft_chance.get("success",0.0)) > 0.0 and craft_chance.get("source_rule",false),"Mythic #426 craftsman chance comes from the original rule: "+str(craft_chance))
		var actions = preload("res://scripts/crafting/patch523_seal_actions.gd")
		var shine_key: String = str(rules.record("320802").get("name",""))
		var protect_key: String = str(rules.record("166044").get("name",""))
		var branch_refusals: Dictionary = {}
		for source_id: String in ["30671","130551"]:
			for level_value: int in range(8):
				var target: Dictionary = {"name":str(rules.record(source_id).get("name","")),"record":rules.record(source_id),"sourceId":str(rules.record(source_id).get("sourceId","")),"level":level_value,"bless_state":"normal"}
				var quote: Dictionary = actions.quote(rules,target,"320802",{shine_key:100},1000000,false)
				if not bool(quote.get("ok",false)): branch_refusals["normal:"+source_id+":"+str(level_value)] = str(quote.get("reason",""))
				check(bool(quote.get("ok",false)) and int(quote.get("count",0))==1,"normal seal exact source/official current-level branch "+source_id+":"+str(level_value)+" "+str(quote.get("reason","")))
			for blessing: int in [1,2]:
				for level_value: int in range(4,8):
					var target: Dictionary = {"name":str(rules.record(source_id).get("name","")),"record":crafted_pinned(rules,source_id,blessing),"sourceId":str(rules.record(source_id).get("sourceId","")),"level":level_value,"bless_state":"blessed" if blessing==2 else "normal"}
					var quote: Dictionary = actions.quote(rules,target,"166044",{protect_key:100},1000000,false)
					if not bool(quote.get("ok",false)): branch_refusals["protected:"+source_id+":"+str(blessing)+":"+str(level_value)] = str(quote.get("reason",""))
					check(bool(quote.get("ok",false)) and quote.get("protected",false) and int(quote.get("count",0))==[3,10,20,50][level_value-4],"protected seal exact state/consumption "+source_id+":"+str(blessing)+":"+str(level_value)+" "+str(quote.get("reason","")))
		evidence["seal_branch_refusals"] = branch_refusals
		var target: Dictionary = {"name":str(rules.record("30671").get("name","")),"record":rules.record("30671"),"sourceId":str(rules.record("30671").get("sourceId","")),"level":4,"bless_state":"normal"}
		for inventory_case: Dictionary in [{},{protect_key:2}]:
			check(not bool(actions.quote(rules,target,"166044",inventory_case,1000000,false).get("ok",false)),"insufficient protected scrolls rejected")
		check(not bool(actions.quote(rules,target,"166044",{protect_key:100},10999,false).get("ok",false)),"insufficient native fee rejected")
		check(not bool(actions.quote(rules,target,"166044",{protect_key:100},1000000,true).get("ok",false)),"locked native target/scroll rejected")
		var box_key: String = str(rules.record("30701").get("name",""))
		var box_ids: Array = ["30701"]
		for reward: Variant in (rules.data.get("guaranteed_boxes",{}).get("30701",{}) as Dictionary).get("rewards",[]):
			if reward is Dictionary and reward.has("ItemClassID"): box_ids.append(str(int(reward.ItemClassID)))
		var box_items: Dictionary = world._patch523_craft_items_for_ids(box_ids)
		var source_box: Dictionary = actions.open_box(rules,"30701",{box_key:1},{},1,0,1000,box_items,false)
		evidence["source_box"] = {"ok":source_box.get("ok",false),"reason":source_box.get("reason",""),"inventory":source_box.get("inventory",{}),"instances":source_box.get("item_instances",{}).size(),"box_item":box_items.get(box_key,{}).get("sourceId","")}
		check(bool(source_box.get("ok",false)) and int(source_box.get("inventory",{}).get(shine_key,0))==8 and source_box.get("item_instances",{}).size()==1,"box source rows are both guaranteed, not weighted alternatives")
		check(not bool(actions.open_box(rules,"30701",{box_key:1},{},1,1000,1000,box_items,false).get("ok",false)),"box weight guard preserves input")
		var use = preload("res://scripts/crafting/patch523_item_use.gd")
		var qualified: Dictionary=rules.record("111842")
		check(use.reason(qualified,35,1).is_empty() and not use.reason(qualified,35,3).is_empty(),"original class qualification tolerates JSON numeric representation")
		var teleport: Dictionary=rules.record("19232")
		check(not use.reason(teleport,67,1).is_empty() and use.reason(teleport,68,1).is_empty(),"actual source minimum use level is inclusive")
		if qualified.get("patch523_item_use") is Dictionary: qualified.patch523_item_use.min_level=-1
		check(not use.reason(qualified,35,1).is_empty(),"damaged use metadata denies activation")
		check(rules.valid_material({"item":"아데나","source_id":"26","quantity":500000000,"level":0,"bless_code":1,"physical":false,"wallet":true}),"original 500m wallet alternative is not blocked by the old material cap")
		var fragment_record: Dictionary=rules.record("323853")
		var fragments: Dictionary={str(fragment_record.get("name","")):10}
		var engraved_box: String=str(rules.record("323843").get("name",""))
		var plain_box: String=str(rules.record("327323").get("name",""))
		var mapped: Dictionary={str(fragment_record.get("name","")):fragment_record}
		for id: String in ["323843","327323"]: mapped[str(str(rules.record(id).get("name","")))]=rules.record(id)
		var normal_result: Dictionary=rules.execute("patch523:221973",1,fragments,0,mapped,{}, {},30,1000,1,{}, {},0)
		var critical_result: Dictionary=rules.execute("patch523:221973",1,fragments,0,mapped,{}, {},30,1000,1,{}, {},900000)
		evidence["dominance_outcomes"] = {"normal":[normal_result.get("ok",false),normal_result.get("reason",""),normal_result.get("inventory",{})],"critical":[critical_result.get("ok",false),critical_result.get("reason",""),critical_result.get("inventory",{})],"keys":[engraved_box,plain_box]}
		check(bool(normal_result.get("ok",false)) and not engraved_box.is_empty() and normal_result.get("inventory",{}).get(engraved_box,0)==1,"original normal outcome selects first interval")
		check(bool(critical_result.get("ok",false)) and not plain_box.is_empty() and critical_result.get("inventory",{}).get(plain_box,0)==1 and not critical_result.get("inventory",{}).has(engraved_box),"original critical boundary grants exactly one distinct unengraved result")
		check(not bool(rules.execute("patch523:221973",1,fragments,0,mapped,{}, {},30,1000,1).get("ok",false)),"random craft cannot execute without authoritative roll")
		check(not bool(rules.quote("patch523:221973",2,fragments,0,mapped,{}, {},30,1000).get("ok",false)),"random craft batch bound enforces one attempt")
	print("PATCH523_EQUIPMENT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"actual_source":pack,"evidence":evidence}))
	if world != null:
		world.queue_free()
		await process_frame
	quit(0 if failures.is_empty() else 1)
