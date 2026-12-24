extends SceneTree
## Original 523 용해 (BlessPowderAmount -> 축복의 가루) and 질서의 연금
## (RefineItem/RefineInput/RefineOutput/RefineConstants). Without the original
## definition ZIP only the refusal rules run. With it the table lookups are
## checked against the rows themselves and, in actual Main, granted equipment
## is dissolved and refined (forced success and failure rolls), then the save
## is reloaded.
const RULES = preload("res://scripts/refine523/bless_refine523_rules.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SERVICE = preload("res://scripts/refine523/bless_refine523_service.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
## 트리스탄의 라이플 (safe 6), 마족의 체인소드 (safe 0), 무관의 장검, 마족의 검.
const MEASURED_ADVANCED: Array = [[96554,0,0,90],[96554,0,6,90],[96554,0,7,180],[96554,0,10,1440],
	[114072,0,2,90],[114072,0,3,180],[114072,0,6,1440],[430,1,7,270],[3192,3,3,1050]]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label); printerr("BLESS_REFINE523_FAIL: ",label)

func _initialize() -> void: call_deferred("run")

func rules() -> void:
	check(RULES.percent_text(105300)=="10%" and RULES.percent_text(200000)=="20%" and RULES.percent_text(999999)=="99%", "success percent is shown with decimals cut off")
	check(RULES.registration({"input":{"MinAmount":1,"MaxAmount":2,"MinProbability":1,"MaxProbability":2}},"between").get("code")=="amount_between", "an amount between the table endpoints is refused")
	var low: Dictionary = RULES.registration({"input":{"MinAmount":10000,"MaxAmount":20000,"MinProbability":100000,"MaxProbability":200000}},"min")
	var high: Dictionary = RULES.registration({"input":{"MinAmount":10000,"MaxAmount":20000,"MinProbability":100000,"MaxProbability":200000}},"max")
	check(low.amount==10000 and low.probability==100000 and high.amount==20000 and high.probability==200000, "the endpoints register the table amount and probability")
	# TWILIGHT 근사: a straight line between the endpoints (docs #11).
	var table_input: Dictionary = {"input":{"MinAmount":10000,"MaxAmount":20000,"MinProbability":100000,"MaxProbability":200000}}
	var mid: Dictionary = RULES.registration(table_input,"amount:15000")
	check(mid.get("ok",false) and mid.amount==15000 and mid.probability==150000 and mid.approximation=="TWILIGHT_LINEAR_BETWEEN_ENDPOINTS", "15,000 powder registers 15% (straight line) "+str(mid))
	var odd: Dictionary = RULES.registration({"input":{"MinAmount":10000,"MaxAmount":19000,"MinProbability":105300,"MaxProbability":200000}},"amount:10001")
	check(odd.get("ok",false) and odd.probability==105310, "the line rounds down to the table unit "+str(odd))
	check(RULES.registration(table_input,"amount:9999").get("code")=="amount_range" and RULES.registration(table_input,"amount:20001").get("code")=="amount_range", "amounts outside the endpoints are refused")
	check(RULES.registration(table_input,"amount:x").get("code")=="amount_between", "a malformed amount is refused")
	var special: Dictionary = RULES.special_registration({"special_inputs":[{"ItemClassID":9,"MinAmount":1,"MaxAmount":2,"MinProbability":10000,"MaxProbability":20000}]},2)
	check(special.get("ok",false) and special.probability==20000 and special.item_class_id==9, "special input 2 -> +2%% (TWILIGHT 근사) "+str(special))
	# 보고서2 NEW01/NEW02: original consumption formulas (virtual vectors, not item data).
	check(RULES.normal_amount(101,10,3)==336 and (101*110/100)*3==333, "일반 용해 = (base + ceilf(f32 rate×base)) × 수량: 101,10%,×3 -> 336 (old integer cut 333)")
	check(RULES.normal_amount(101,5)==107 and RULES.normal_amount(100,10)==110 and RULES.normal_amount(100,0)==100 and RULES.normal_amount(1,10)==2, "101×5% rounds the share up -> 107; 100×10% stays 110; 1×10% -> 2")
	check(RULES.normal_amount(100,15)==116 and RULES.normal_amount(6000,15)==6901, "float32 0.15f×100 = 15.000001f -> ceil 16 (원본 float32 규칙 그대로, 정수 계산이면 115)")
	check(RULES.normal_amount(5,20)==6, "float32 share 0.2f×5 = 1.0f -> ceil 1 (a double would give 2)")
	check(RULES.advanced_amount(100,2.0,7,5,9)==409 and RULES.advanced_amount(100,2.0,3,5,9)==109 and RULES.advanced_amount(100,2.0,7,5,9,3)==1227, "상급: 100×2^(7−5)+9 = 409, at/below safe 109, ×3 수량 1227")
	check(RULES.advanced_amount(180,1.3,3,0,870)==1265 and RULES.advanced_amount(4000,2.0,6,6,90)==4090, "상급: 180×1.3^3 cut 395 + 870 (희귀 장신구); 영웅 무기 6강(safe 6)+속성1단 = 4090 (인벤 예)")
	check(RULES.advanced_amount(1,2.0,80,0,0)==-1, "an int64 overflow is refused, not wrapped")
	if SOURCE.not_installed():
		check(not RULES.installed() and RULES.dissolve_yield(1,0,0).get("code")=="source_not_installed" and RULES.refine_entry(1,0).get("code")=="source_not_installed", "without the original archive both features are held")

func soluble_weapon(grade: int) -> int:
	for row: Dictionary in SOURCE.rows_matching("ItemClass","GradeID",{grade:true}):
		if row.get("IsSoluble")==true and row.get("TestItem")==false and int(row.get("CategoryID",0))==1 and str(row.get("ServiceRegionCode",""))=="" : return int(row.ID)
	return 0

func expected_amount(grade: int, enchant: int) -> int:
	for row: Dictionary in SOURCE.rows("BlessPowderAmount"):
		if int(row.GradeID)==grade and int(row.Enchant)==enchant: return int(row.Amount)
	return -1

func table() -> void:
	var grades: Dictionary = {}
	for row: Dictionary in SOURCE.rows("BlessPowderAmount"): grades[int(row.GradeID)] = true
	var checked: int = 0
	for grade: int in grades:
		var item: int = soluble_weapon(grade)
		if item==0: continue
		for enchant: int in [0,5,20]:
			var yielded: Dictionary = RULES.dissolve_yield(item,enchant,0)
			check(yielded.get("ok",false) and int(yielded.amount)==expected_amount(grade,enchant) and int(yielded.item_class_id)==RULES.BLESS_POWDER_ITEM, "dissolve amount grade %d +%d" % [grade,enchant])
			checked += 1
		check(RULES.dissolve_yield(item,21,0).get("code")=="amount_row_missing", "no row past +20 for grade %d" % grade)
		var element: Dictionary = RULES.dissolve_yield(item,0,4)
		check(element.get("ok",false) and int(element.amount)==RULES.normal_amount(expected_amount(grade,0),15) and int(element.amplify_percent)==15, "elemental +4 adds ceilf(BlessPowderAmplifyRate 15%%) grade %d: %s" % [grade,str(element.get("amount",element.get("reason","")))])
	evidence["dissolve_rows_checked"] = checked
	# 상급·최상급 용해 (TWILIGHT 근사): Amount + Increment[elemental level].
	var advanced: Dictionary = {}
	for row: Dictionary in SOURCE.rows("AdvancedBlessPowderAmount"):
		var method: int = int(row.DissolutionMethodType); var category: int = int(row.ItemCategory); var grade: int = int(row.GradeID)
		var item: int = 0
		for candidate: Dictionary in SOURCE.rows_matching("ItemClass","GradeID",{grade:true}):
			if candidate.get("IsSoluble")==true and candidate.get("TestItem")==false and int(candidate.get("CategoryID",0))==category and str(candidate.get("ServiceRegionCode",""))=="": item = int(candidate.ID); break
		if item==0: continue
		var plain: Dictionary = RULES.advanced_dissolve_yield(item,0,method)
		var elemental: Dictionary = RULES.advanced_dissolve_yield(item,3,method)
		advanced["%d/%d/%d" % [method,category,grade]] = [plain.get("amount",plain.get("code")),elemental.get("amount",elemental.get("code"))]
		check(plain.get("ok",false) and int(plain.amount)==int(row.Amount), "advanced dissolve base = table Amount %s" % str(advanced))
		if method==24: check(elemental.get("ok",false) and int(elemental.amount)==int(row.Amount)+870, "상급 용해 +0 + 속성 3단 = Amount + 870")
		# Enchant above safe multiplies by Multiplier per step (원본 safe/pow).
		var helper: int = RULES.item_safe_enchant(item,int(row.ItemEnchantScrollID))
		var safe: int = maxi(int(row.MinSafeEnchantLevel),helper)
		var above: Dictionary = RULES.advanced_dissolve_yield(item,0,method,safe+2)
		var at_safe: Dictionary = RULES.advanced_dissolve_yield(item,0,method,safe)
		check(at_safe.get("ok",false) and int(at_safe.amount)==int(row.Amount) and above.get("ok",false) and int(above.amount)==int(float(row.Amount)*pow(RULES._f32(float(row.Multiplier)),2.0)) and int(above.safe)==safe, "상급 %d/%d/%d: safe %d (helper %d) -> +2 = Amount×Multiplier² %s" % [method,category,grade,safe,helper,str(above.get("amount",above.get("code")))])
		advanced["%d/%d/%d" % [method,category,grade]].append_array([safe,above.get("amount",above.get("code"))])
		if method==24 and category==1 and grade==4 and helper==6:
			check(int(RULES.advanced_dissolve_yield(item,1,method,6).get("amount",-1))==4090, "영웅 무기 6강 + 속성 1단 = 4090 (인벤 예와 일치)")
			evidence["hero_weapon_4090"] = item
	evidence["advanced_dissolve"] = advanced
	# Yields measured in the original (official CM test 2018-10-26, 인벤
	# 2021-07-26; docs "상급 용해 수량 확인"): [item, element, enchant, powder].
	for measured: Array in MEASURED_ADVANCED:
		var measured_yield: Dictionary = RULES.advanced_dissolve_yield(int(measured[0]),int(measured[1]),24,int(measured[2]))
		check(int(measured_yield.get("amount",-1))==int(measured[3]), "상급 용해 #%d +%d 속성 %d단 = %d: %s" % [measured[0],measured[2],measured[1],measured[3],str(measured_yield.get("amount",measured_yield.get("code")))])
	check(advanced.size()>=10, "advanced rows resolve to real soluble items: %d" % advanced.size())
	check(int(RULES.solvent(118682).get("method",0))==24 and int(RULES.solvent(118682).get("output_item_class_id",0))==117544 and int(RULES.solvent(192664).get("method",0))==34 and int(RULES.solvent(192664).get("output_item_class_id",0))==192654, "상급/최상급 용해제 -> method and output from ItemBonus")
	for solvent_id: int in [117534,118682,149423,192664]:
		var definition: Dictionary=preload("res://scripts/loot/patch523_monster_drops.gd").definition_id(str(solvent_id))
		var spec: Dictionary=SERVICE.solvent_use_profile(definition)
		check(int(spec.get("item_class_id",0))==solvent_id,"verified method24/34 opens existing chooser, expiry remains separate #" + str(solvent_id))
	var normal: Dictionary=SERVICE.solvent_use_profile(DROPS.definition_id("183"))
	check(normal.get("method")==14 and normal.get("output_item_class_id")==RULES.BLESS_POWDER_ITEM,"method 14 selects the ordinary dissolution table and powder")
	var target: Dictionary = SOURCE.row_at("RefineItem",0)
	var entry: Dictionary = RULES.refine_entry(int(target.ItemClassID),int(target.Enchant))
	check(entry.get("ok",false) and int(entry.group_id)==int(target.RefineItemGroupID), "a RefineItem row resolves its group")
	if entry.get("ok",false):
		check(int(entry.input.ItemClassID)==RULES.ADVANCED_BLESS_POWDER_ITEM and int(entry.cost)==int(RULES.constant("RefineConstants","RefineCost")), "the main input is 상급 축복의 가루 and the cost is RefineCost")
		evidence["refine_first"] = {"target":int(target.ItemClassID),"enchant":int(target.Enchant),"min":int(entry.input.MinAmount),"max":int(entry.input.MaxAmount),"min_probability":int(entry.input.MinProbability),"max_probability":int(entry.input.MaxProbability),"output":int(entry.outputs[0].ItemClassID),"output_enchant":int(entry.outputs[0].Enchant),"cost":int(entry.cost),"special_inputs":entry.special_inputs.size()}
	check(RULES.refine_entry(int(target.ItemClassID),99).get("code")=="not_refine_target", "an enchant without a RefineItem row is not a target")
	var resolved: int = 0
	for index: int in SOURCE.row_count("RefineItem"):
		var row: Dictionary = SOURCE.row_at("RefineItem",index)
		if RULES.refine_entry(int(row.ItemClassID),int(row.Enchant)).get("ok",false): resolved += 1
	check(resolved==SOURCE.row_count("RefineItem"), "every RefineItem row resolves to a complete recipe")
	evidence["refine_rows_resolved"] = resolved
	evidence["refine_contents_enabled"] = RULES.refine_contents_enabled()

func physical_of(world: Node, item_class_id: int) -> Array:
	var result: Array = []
	for uid: String in world.item_instances:
		var entry: Variant = world.item_instances[uid]
		if entry is Dictionary and entry.get("record") is Dictionary and int(entry.record.get("source_item_class_id",0))==item_class_id and not entry.has(STACK.RECEIPT): result.append(uid)
	result.sort()
	return result

func grant(world: Node, grants: Array) -> bool:
	var staged: Dictionary = SUPPLY.stage(world,grants,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not staged.get("ok",false): printerr("grant: ",staged); return false
	if world._save_game(true,staged.overrides)!=OK: return false
	world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances; world.gold = int(staged.overrides.gold)
	return true

## A seed whose first transaction roll is (or is not) below `probability`.
func seed_for(probability: int, success: bool) -> int:
	var rng := RandomNumberGenerator.new()
	for value: int in range(1,100000):
		rng.seed = value
		if (rng.randi_range(0,RULES.SCALE-1)<probability)==success: return value
	return 0

func runtime() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false)
	world._clear_monsters(); world._clear_drops()
	if "--order-census" in OS.get_cmdline_user_args():_census(world)
	world.inventory = {}; world.item_instances = {}; world.equipped_items = {}
	var weapon: int = soluble_weapon(3)
	var target: Dictionary = SOURCE.row_at("RefineItem",0)
	var target_id: int = int(target.ItemClassID)
	var entry: Dictionary = RULES.refine_entry(target_id,int(target.Enchant))
	check(grant(world,[{"item_class_id":weapon,"amount":1,"bless_raw":1,"enchant":0},{"item_class_id":weapon,"amount":1,"bless_raw":1,"enchant":5},{"item_class_id":target_id,"amount":2,"bless_raw":1,"enchant":int(target.Enchant)},{"item_class_id":RULES.ADVANCED_BLESS_POWDER_ITEM,"amount":int(entry.input.MinAmount)+int(entry.input.MaxAmount),"bless_raw":1,"enchant":0},{"item_class_id":26,"amount":int(entry.cost)*2,"bless_raw":1,"enchant":0}]), "original equipment, 상급 축복의 가루 and Adena granted")
	var weapons: Array = physical_of(world,weapon)
	check(weapons.size()==2, "two physical weapons to dissolve")
	# Dissolution.
	var powder_name: String = str(world.source_item_definition(RULES.BLESS_POWDER_ITEM).get("native_record",{}).get("name",""))
	var before_powder: int = int(world.inventory.get(powder_name,0))
	var expected: int = expected_amount(3,0)+expected_amount(3,5)
	var locked_name: String = str(world.item_instances[weapons[0]].name)
	world.ui_preferences.item_locks[locked_name+"@@@"+str(weapons[0])] = true
	check(SERVICE.dissolve(world,weapons).get("code")=="locked", "a locked item is not dissolved")
	world.ui_preferences.item_locks.erase(locked_name+"@@@"+str(weapons[0]))
	# Through the menu window: tick both weapons and press 용해.
	world.hud.call("_navigate","bless_refine523")
	var panel: Node = world.hud.workspace.find_child("BlessRefine523Panel",true,false)
	check(panel!=null, "the 용해·질서의 연금 window opens from the HUD")
	var dissolved: Dictionary = {}
	if panel!=null:
		for uid: String in weapons:
			var box: CheckBox = panel.find_child("Dissolve_"+uid,true,false) as CheckBox
			check(box!=null, "the window lists dissolvable weapon "+uid)
			if box!=null: box.button_pressed = true
		check(panel.find_child("RefineMin_"+str(physical_of(world,target_id)[0]),true,false)!=null, "the window lists the refine target with its min/max buttons")
		(panel.find_child("DissolveSelected",true,false) as Button).pressed.emit()
		# With the original UI pack 용해 asks through Common_MessageBox_Dissolution first.
		var controller: Variant = world.hud.get("original_main_ui_controller")
		if is_instance_valid(controller) and controller.has_method("dissolve_confirm_is_open") and controller.dissolve_confirm_is_open():
			evidence["original_dissolve_confirm"] = controller.get("_dissolve_popup").last_result
			controller.get("_dissolve_popup")._confirm()
		var line: String = str((panel.find_child("BlessRefineStatus",true,false) as Label).text)
		evidence["panel_status"] = line
		dissolved = {"ok":physical_of(world,weapon).is_empty(),"amount":int(world.inventory.get(powder_name,0))-before_powder}
	check(dissolved.get("ok",false) and int(dissolved.amount)==expected, "dissolving +0 and +5 grade-3 weapons yields the table amounts " + str(dissolved))
	check(physical_of(world,weapon).is_empty() and int(world.inventory.get(powder_name,0))==before_powder+expected, "the weapons are gone and 축복의 가루 is in the bag")
	evidence["dissolve"] = {"weapon":weapon,"amount":int(dissolved.get("amount",0)),"powder_before":before_powder,"powder_after":int(world.inventory.get(powder_name,0))}
	# 질서의 연금: a failure, then a success.
	var targets: Array = physical_of(world,target_id)
	var gold0: int = int(world.gold)
	var powder0: int = int(SERVICE.powder_owned(world).total)
	check(SERVICE.refine_quote(world,str(targets[0]),"between").get("code")=="amount_between", "an amount between min and max is refused in the world")
	var middle_amount: int = (int(entry.input.MinAmount)+int(entry.input.MaxAmount))/2
	var middle: Dictionary = SERVICE.refine_quote(world,str(targets[0]),"amount:%d" % middle_amount)
	var expected_middle: int = int(entry.input.MinProbability)+int(floor(float(int(entry.input.MaxProbability)-int(entry.input.MinProbability))*float(middle_amount-int(entry.input.MinAmount))/float(int(entry.input.MaxAmount)-int(entry.input.MinAmount))))
	check(middle.get("ok",false) and int(middle.registration.amount)==middle_amount and int(middle.registration.probability)==expected_middle, "a middle amount quotes the straight-line probability (TWILIGHT 근사) "+str(middle.get("registration",middle)))
	evidence["middle_quote"] = {"amount":middle_amount,"probability":int(middle.get("registration",{}).get("probability",-1)),"percent":str(middle.get("percent",""))}
	world.rng.seed = seed_for(int(entry.input.MinProbability),false)
	var failed: Dictionary = SERVICE.refine(world,str(targets[0]),"min")
	check(failed.get("ok",false) and failed.success==false, "a roll above the probability fails " + str(failed))
	check(world.item_instances.has(str(targets[0])) and int(world.gold)==gold0-int(entry.cost) and int(SERVICE.powder_owned(world).total)==powder0-int(entry.input.MinAmount), "a failure returns the target and spends the powder and Adena")
	world.rng.seed = seed_for(int(entry.input.MaxProbability),true)
	var won: Dictionary = SERVICE.refine(world,str(targets[0]),"max")
	var output_id: int = int(entry.outputs[0].ItemClassID)
	var outputs: Array = physical_of(world,output_id)
	check(won.get("ok",false) and won.success==true and int(won.output_item_class_id)==output_id, "a roll below the probability succeeds " + str(won))
	check(not world.item_instances.has(str(targets[0])) and outputs.size()==1 and int(world.item_instances[outputs[0]].level)==int(entry.outputs[0].Enchant), "the target becomes the RefineOutput item at its enchant")
	check(int(world.gold)==gold0-2*int(entry.cost) and int(SERVICE.powder_owned(world).total)==powder0-int(entry.input.MinAmount)-int(entry.input.MaxAmount), "success spends the max amount and Adena")
	check(SERVICE.refine(world,str(targets[1]),"min").get("code")=="powder", "without powder the next refine is refused and nothing changes")
	evidence["refine"] = {"target":target_id,"gold_before":gold0,"gold_after":int(world.gold),"powder_before":powder0,"powder_after":int(SERVICE.powder_owned(world).total),"fail_roll":int(failed.get("roll",-1)),"success_roll":int(won.get("roll",-1)),"output":output_id}
	# Save and reload.
	var bag: Dictionary = world.inventory.duplicate(true); var physical: Dictionary = world.item_instances.duplicate(true); var gold: int = int(world.gold)
	check(world._save_game(true)==OK, "the state saves")
	world.inventory = {}; world.item_instances = {}; world.gold = 0
	world._load_game(true)
	var bag_diff: Dictionary = {}
	for key: Variant in bag: if world.inventory.get(key)!=bag[key]: bag_diff[key] = [bag[key],world.inventory.get(key)]
	for key: Variant in world.inventory: if not bag.has(key): bag_diff[key] = [null,world.inventory[key]]
	var lost: Array = []
	for uid: Variant in physical: if not world.item_instances.has(uid): lost.append(uid)
	evidence["reload"] = {"bag_diff":bag_diff,"lost_physical":lost,"physical_before":physical.size(),"physical_after":world.item_instances.size(),"gold":[gold,int(world.gold)]}
	check(bag_diff.is_empty() and lost.is_empty() and int(world.gold)==gold, "inventory, physical items and Adena reload unchanged")
	check(int(world.inventory.get(powder_name,0))==before_powder+expected and physical_of(world,output_id).size()==1 and int(SERVICE.powder_owned(world).total)==0, "축복의 가루 and the refined item survive the reload")
	check(world.patch523_owner_state_problem.is_empty(), "no owner problem after reload")
	# 상급 용해 (TWILIGHT 근사): one 상급 용해제 per item -> 상급 축복의 가루.
	var advanced_weapon: int = soluble_weapon(3)
	var advanced_enchant: int = maxi(2,RULES.item_safe_enchant(advanced_weapon,1))+1
	check(grant(world,[{"item_class_id":advanced_weapon,"amount":1,"bless_raw":1,"enchant":advanced_enchant},{"item_class_id":118682,"amount":2,"bless_raw":1,"enchant":0}]), "a grade-3 weapon above its safe enchant and 2 상급 용해제 granted")
	var expected_advanced: int = int(RULES.advanced_dissolve_yield(advanced_weapon,0,24,advanced_enchant).get("amount",-1))
	var advanced_quote: Dictionary = SERVICE.dissolve_advanced_quote(world,physical_of(world,advanced_weapon),118682)
	check(advanced_quote.get("ok",false) and int(advanced_quote.total)==expected_advanced and expected_advanced>int(RULES.advanced_dissolve_yield(advanced_weapon,0,24).get("amount",0)), "the advanced quote passes the item's +%d enchant (× Multiplier) %s" % [advanced_enchant,str(advanced_quote.get("total",advanced_quote.get("reason","")))])
	var advanced_before: int = int(SERVICE.stacks_of(world,RULES.ADVANCED_BLESS_POWDER_ITEM).total)
	var advanced_targets: Array = physical_of(world,advanced_weapon)
	var original_stack: Dictionary=SERVICE.stacks_of(world,118682).stacks[0]
	var source_uid: String=str(original_stack.uid)
	var initial: String=FileAccess.get_sha256(world.save_path())
	world.hud.inventory_item_activated.emit(str(original_stack.owned.record.name)+"@@@"+source_uid)
	var solvent_panel: Node=world.hud.find_child("BlessRefine523Panel",true,false)
	check(solvent_panel!=null and solvent_panel.get("_entry_solvent_uid")==source_uid,"actual inventory signal opens the choice panel pinned to the selected stack")
	check(FileAccess.get_sha256(world.save_path())==initial and int(SERVICE.stacks_of(world,118682).total)==2,"opening the chooser does not save or consume")
	check(SERVICE.dissolve_advanced_quote(world,advanced_targets,118682,advanced_targets[0]).get("code")=="solvent_selection_changed","bad or stale selected UID never takes another wallet")
	world.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary)->Error:return ERR_CANT_CREATE
	check(not SERVICE.dissolve_advanced(world,advanced_targets,118682,source_uid).get("ok",false) and FileAccess.get_sha256(world.save_path())==initial and int(SERVICE.stacks_of(world,118682).total)==2,"failed durable save keeps the chosen solvent and target")
	world.equipment_collections.test_save_writer=Callable()
	var advanced: Dictionary = SERVICE.dissolve_advanced(world,advanced_targets,118682,source_uid)
	evidence["advanced_runtime"] = {"result":advanced.get("detail",advanced.get("reason","")),"expected":expected_advanced,"powder":[advanced_before,int(SERVICE.stacks_of(world,RULES.ADVANCED_BLESS_POWDER_ITEM).total)],"solvent_left":int(SERVICE.stacks_of(world,118682).total)}
	check(advanced.get("ok",false) and expected_advanced>0 and int(SERVICE.stacks_of(world,RULES.ADVANCED_BLESS_POWDER_ITEM).total)==advanced_before+expected_advanced and int(SERVICE.stacks_of(world,118682).total)==1 and physical_of(world,advanced_weapon).is_empty(), "상급 용해: weapon gone, 상급 축복의 가루 +table amount, 용해제 2 -> 1 "+str(evidence.advanced_runtime))
	world.inventory.erase(str(world.source_item_definition(118682).get("native_record",{}).get("name","")))
	world._load_game(true)
	check(int(SERVICE.stacks_of(world,118682).total)==1 and int(SERVICE.stacks_of(world,RULES.ADVANCED_BLESS_POWDER_ITEM).total)==advanced_before+expected_advanced, "상급 용해 result survives reload")
	world.queue_free()
	await process_frame

func scoped_solvent(source_path: String) -> void:
	var world: TwilightWorld=load("res://Main.tscn").instantiate()
	root.add_child(world);world.set_process(false);world.save_timer=-100000
	check(QA.enter_game(world),"actual Main enters gameplay before the exact original input is selected")
	world.field_population.set_process(false);world.player.set_physics_process(false);world.player.auto_enabled=false
	if world.skill_awakening.definitions_not_installed():world.skill_awakening.problem=""
	OS.set_environment("TWILIGHT_PATCH523_CONTENT",source_path)
	SOURCE.reset()
	var source_ok: bool=SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA
	check(source_ok,"the source archive is verified")
	if source_ok:
		for charge_id: int in [122744,123254,123572,123662,124342,125971,132933,157071]:
			var native: Dictionary=DROPS.definition_id(str(charge_id)).get("native_record",{})
			var spec: Dictionary=EFFECTS.ain(native)
			var declared: int=500 if charge_id==124342 else 10 if charge_id==123254 else 100
			check(int(spec.get("points",0))==declared and int(spec.get("cap",0))==99999 and int(spec.get("consume_rate_group",0))==12,"older pure charge matches voiced point count and exact rate #"+str(charge_id))
		for solvent: int in [117534,118682,149423,192664]:
			var def: Dictionary=preload("res://scripts/loot/patch523_monster_drops.gd").definition_id(str(solvent))
			check(int(SERVICE.solvent_use_profile(def).get("item_class_id",0))==solvent,"exact advanced solvent role #"+str(solvent))
		var target: int=soluble_weapon(3)
		for id: int in [target,118682,117544]:
			var current: Dictionary=DROPS.definition_id(str(id)).get("native_record",{})
			if not current.is_empty():world.catalog_db["아이템"].append(current)
		world._index_catalog_item_sources()
		check(target>0 and grant(world,[{"item_class_id":target,"amount":1,"bless_raw":1,"enchant":0},{"item_class_id":118682,"amount":2,"bless_raw":1,"enchant":0}]),"actual selected equipment and solvent quantities granted")
		var stacks: Array=SERVICE.stacks_of(world,118682).stacks
		var targets: Array=physical_of(world,target)
		if not stacks.is_empty() and not targets.is_empty():
			var uid: String=str(stacks[0].uid)
			var previous: String=FileAccess.get_sha256(world.save_path())
			world.hud.inventory_item_activated.emit(str(stacks[0].owned.record.name)+"@@@"+uid)
			var view: Node=world.hud.find_child("BlessRefine523Panel",true,false)
			check(view!=null and view.get("_entry_solvent_uid")==uid,"Main bag opens the exact physical chooser")
			check(FileAccess.get_sha256(world.save_path())==previous,"opening does not save or consume")
			check(SERVICE.dissolve_advanced_quote(world,targets,118682,targets[0]).get("code")=="solvent_selection_changed","incorrect UID does not fall back")
			world.equipment_collections.test_save_writer=func(_path:String,_data:Dictionary)->Error:return ERR_CANT_CREATE
			check(not SERVICE.dissolve_advanced(world,targets,118682,uid).get("ok",false) and FileAccess.get_sha256(world.save_path())==previous and world.item_instances.has(targets[0]),"failed write preserves target and solvent")
			world.equipment_collections.test_save_writer=Callable()
			var result: Dictionary=SERVICE.dissolve_advanced(world,targets,118682,uid)
			check(result.get("ok",false) and not world.item_instances.has(targets[0]) and int(SERVICE.stacks_of(world,118682).total)==1 and FileAccess.get_sha256(world.save_path())!=previous,"one chosen physical solvent and the quoted equipment commit together")
		else:check(false,"selected stock and target are present")
	world.queue_free()
	await process_frame

func run() -> void:
	rules()
	var scoped: String=OS.get_environment("TWILIGHT_TEST_SOLVENT_SOURCE")
	if not scoped.is_empty():await scoped_solvent(scoped)
	elif not SOURCE.not_installed():
		table()
		await runtime()
	print("BLESS_REFINE523_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not scoped.is_empty() or not SOURCE.not_installed(), "original dissolve/refine table and runtime")))
	quit(0 if failures.is_empty() else 1)

# Definitions and holdings are distinct denominators. Count each live,
# non-test equipment class once, independently of how many slots it can fit.
func _census(world: Node) -> void:
	var matches := {}
	for item: Dictionary in SOURCE.rows("RefineItem"):
		matches.get_or_add(int(item.ItemClassID),[]).append(int(item.Enchant))
	var groups := {}
	var seen := {}
	for record: Dictionary in world.catalog_db["아이템"]:
		if not record.get("source_m_native_item",false) or not DROPS.equipment(record):continue
		var id := int(record.get("source_item_class_id",0))
		if id < 1 or seen.has(id):continue
		seen[id]=true
		var raw := RULES.item_row(id)
		if raw.get("TestItem") != false:continue
		var grade := int(raw.GradeID)
		var kind: String=world._enhancement_kind_for_record(record)
		if kind.is_empty():kind="other"
		var counter: Array=groups.get_or_add(grade,{}).get_or_add(kind,[0,0,0,0,0,0])
		counter[0]+=1
		if matches.has(id):counter[1]+=1
		var options := preload("res://scripts/refine523/order_equipment.gd")._sources(grade)
		if 0 in matches.get(id,[]):counter[2]+=1
		elif options.is_empty():counter[5]+=1
		elif preload("res://scripts/refine523/order_equipment.gd")._pick(options,id,int(raw.CategoryID),0).is_empty():counter[4]+=1
		else:counter[3]+=1
	check(not groups.is_empty(),"live equipment census")
	for grade: int in groups:
		for counts: Array in groups[grade].values():
			check(counts[0]==counts[2]+counts[3]+counts[4]+counts[5],"exact, expanded, below rank, no grade partition")
		print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"order.grade_category","grade":grade,"counts":groups[grade]}))
