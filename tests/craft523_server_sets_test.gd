extends SceneTree
## Original 523 crafts with a ServerLimitSetID (ItemCraftView): admitted when
## the set's ServerLimit rows name the offline game profile (KR world 1), the
## same rule items, NPC spawns and the shop use (current523_server_profile),
## and checked again against the game's server profile on every craft.
## Synthetic checks always run; with the original definition ZIP every such
## recipe is executed in the real rules model and one is crafted in Main.
const CONDITIONS = preload("res://scripts/crafting/patch523_craft_conditions.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("CRAFT523_SERVER_SETS_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func condition(set_id: Variant) -> Dictionary:
	return {"schema":"patch523-craft-conditions-v1","min_level":0,"max_level":0,"source_level_fields":{"IsBelowLevelLimit":false,"LevelLimitValue":0},"server_limit_set_id":set_id}

func synthetic() -> void:
	check(CONDITIONS.valid(condition(772)), "a server set condition is valid")
	check(not CONDITIONS.valid(condition(0)) and not CONDITIONS.valid(condition(-3)) and not CONDITIONS.valid(condition("772")), "set 0 / negative / text is not a server condition")
	var recipe: Dictionary = {"id":"patch523:1","craft_conditions":condition(772)}
	check(not CONDITIONS.stage(recipe,1,{"level":1}).ok, "without a server profile the craft is refused")
	check(not CONDITIONS.stage(recipe,1,{"level":1,"server_profile":{"ServiceRegionCode":"KR"}}).ok, "a profile without WorldNo is refused")
	check(CONDITIONS.stage({"id":"patch523:2"},1,{}).ok, "a craft without conditions is unchanged")

func prepared(book: Object, recipe: Dictionary) -> Dictionary:
	var selected: Dictionary = {}
	for slot: Dictionary in recipe.get("material_slots",[]):
		selected[str(int(slot.slot_index))] = int(slot.candidates[0].row_id)
	var resolved: Dictionary = book.material_selection(recipe.id,selected).recipe
	var inventory: Dictionary = {}; var instances: Dictionary = {}; var next: int = 30001
	for material: Dictionary in resolved.materials:
		if material.get("wallet",false): continue
		var key: String = book.ownership_key(material)
		inventory[key] = int(inventory.get(key,0))+int(material.quantity)
		if not material.physical: continue
		for i: int in range(int(material.quantity)):
			var record: Dictionary = book.record(str(material.source_id))
			record["bless_state"] = "blessed" if int(material.bless_code)==2 else "normal"
			if record.get("source_m_native_item",false): record["source_bless_raw"] = int(material.bless_code)
			instances[str(next)] = {"name":material.item,"record":record,"sourceId":record.sourceId,"level":int(material.level),"element":"","element_level":0,"bless_state":record.bless_state,"source_bless_code":int(material.bless_code)}
			next += 1
	return {"inventory":inventory,"instances":instances,"next":next,"choices":selected,"gold":book.recipe_cost(resolved,1)}

func actual_main() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	for frame: int in 10: await process_frame
	var book: Object = world.patch523_equipment
	if "--audit-ticket-links" in OS.get_cmdline_user_args():_audit_links(world,book)
	var items: Dictionary = world._patch523_craft_item_index()
	var server_ids: Array = []
	for id: String in book.recipes:
		if book.recipes[id].get("craft_conditions",{}).has("server_limit_set_id"): server_ids.append(id)
	evidence["recipes"] = book.recipes.size(); evidence["server_recipes"] = server_ids.size()
	check(server_ids.size() >= 200, "original server-set crafts admitted (%d of %d)" % [server_ids.size(),book.recipes.size()])
	var home: Dictionary = {"ServiceRegionCode":"KR","WorldNo":1}
	var other: Dictionary = {"ServiceRegionCode":"ZZ","WorldNo":1} # a region no set names
	var executed: int = 0; var refused_elsewhere: int = 0; var failed: Array = []
	for id: String in server_ids:
		var recipe: Dictionary = book.recipes[id]
		var rows: Array = SOURCE.related("ServerLimit","ServerLimitSetID",int(recipe.craft_conditions.server_limit_set_id))
		var named: bool = false
		for row: Dictionary in rows:
			if str(row.ServiceRegionCode)=="KR" and int(row.WorldNo)==1: named = true
		# TWILIGHT 근사 2026-11-16: a set without any ServerLimit row is KR 1.
		if rows.is_empty() and int(recipe.craft_conditions.get("twilight_approx",{}).get("server_set_without_rows",-1)) == int(recipe.craft_conditions.server_limit_set_id): named = true
		if not named: failed.append(id+":set_not_kr1"); continue
		var state: Dictionary = prepared(book,recipe)
		var roll: int = 0 if recipe.has("outcomes") else -1
		var level: int = maxi(100,int(recipe.craft_conditions.min_level))
		var context: Dictionary = {"level":level,"usage":{},"now":int(Time.get_unix_time_from_system()),"server_profile":home}
		var done: Dictionary = book.execute(id,1,state.inventory,state.gold,items,state.instances,{},1000000000,2000000000,state.next,{},state.choices,roll,context)
		if done.get("ok",false): executed += 1
		elif not str(done.get("reason","")).contains("기간"): failed.append(id+":"+str(done.get("reason","")))
		context.server_profile = other
		var elsewhere: Dictionary = book.execute(id,1,state.inventory,state.gold,items,state.instances,{},1000000000,2000000000,state.next,{},state.choices,roll,context)
		if not elsewhere.get("ok",false) and str(elsewhere.get("reason","")).contains("서버"): refused_elsewhere += 1
	evidence["executed"] = executed; evidence["refused_elsewhere"] = refused_elsewhere; evidence["failed"] = failed.slice(0,20)
	check(failed.is_empty(), "every admitted server-set craft executes for KR 1 (or is outside its original period): %s" % str(failed.slice(0,5)))
	check(refused_elsewhere == server_ids.size(), "every one is refused for a server its set does not name (%d/%d)" % [refused_elsewhere,server_ids.size()])
	# One real craft through the game's own path, saved and reloaded.
	var crafted: String = ""
	for id: String in server_ids:
		var recipe: Dictionary = book.recipes[id]
		if recipe.has("outcomes") or recipe.craft_conditions.has("active_window") or recipe.craft_conditions.has("quota") or int(recipe.craft_conditions.min_level) > 0: continue
		var state: Dictionary = prepared(book,recipe)
		var physical: bool = false
		for material: Dictionary in book.material_selection(id,state.choices).recipe.materials:
			if material.get("physical",false): physical = true
		if physical or recipe.result.get("physical",false): continue
		world.inventory = state.inventory.duplicate(true); world.item_instances = {}; world.gold = int(state.gold)
		var before: int = world.crafting_log.size()
		world._patch523_craft_requested(id,1)
		if world.crafting_log.size() == before + 1:
			crafted = id
			var name: String = str(recipe.result.get("inventory_key",recipe.result.item))
			evidence["crafted"] = {"id":id,"result":name,"count":int(world.inventory.get(name,0))}
			check(int(world.inventory.get(name,0)) >= int(recipe.result.quantity), "crafted %s through the game's craft path" % id)
			var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
			check(saved is Dictionary and int((saved as Dictionary).get("inventory",{}).get(name,0)) == int(world.inventory.get(name,0)), "the craft result is saved")
			var expected: int = int(world.inventory.get(name,0))
			world.inventory.erase(name)
			world._load_game(true)
			check(int(world.inventory.get(name,0)) == expected, "reload keeps the crafted result")
			break
	check(not crafted.is_empty(), "one non-physical server-set craft was performed in Main")
	world.queue_free()
	await process_frame

func run() -> void:
	synthetic()
	if not SOURCE.not_installed(): await actual_main()
	print("CRAFT523_SERVER_SETS_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "server-set crafts on actual Main")))
	quit(0 if failures.is_empty() else 1)

# Private-pack audit. Only emit identifiers, flags and counts. Never dump a
# source record, a label table, an asset or a save to the CI log.
func _audit_links(world: Node, book: Object) -> void:
	var tickets: Dictionary = {}
	var grades: Dictionary = {}
	var equip: Dictionary = {}
	for row: Dictionary in SOURCE.rows("ItemEquipSlot"):
		equip[int(row.ItemClassID)] = true
	for i in range(SOURCE.row_count("ItemClass")):
		var row := SOURCE.row_at("ItemClass", i)
		var id := int(row.get("ID",-1))
		if equip.has(id):
			grades[id] = int(row.get("GradeID",-1))
		var label := str(row.get("Name",""))
		for field: String in ["IdentifiedDescID","DescID"]:
			label += " " + str(SOURCE.row("DescData_Korean",int(row.get(field,0))).get("Description",""))
		if not label.contains("세계수") or not (label.contains("티켓") or label.contains("제작권")):continue
		tickets[id] = {"engraved":label.contains("각인"),"event":label.contains("이벤트"),"card":label.contains("카드"),"test":row.get("TestItem"),"held":not world._catalog_item_from_source_id("m523:item:%d"%id).is_empty()}
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"craft.ticket_ids","items":tickets}))
	var links: Dictionary = {}
	for row: Dictionary in SOURCE.rows_matching("ItemCraftInput","ItemClassID",tickets):
		var craft := int(row.ItemCraftID)
		links[craft] = int(row.ItemClassID)
	# Main offloads the admission ledger after publishing the recipe index.
	# Read just that record, not the item catalog or the entire rules graph.
	var admissions: Dictionary=book.data.get("recipe_admission",{})
	if book._cold!=null and book._cold_parts.has("recipe_admission"):
		admissions=book._cold.read("recipe_admission")
	for craft: int in links:
		var key := "patch523:%d"%craft
		var info := {"scope":"craft.ticket_recipe","ticket":links[craft],"craft":craft,"live":book.recipes.has(key),"inputs":[],"outputs":[],"sets":[]}
		var admission: Dictionary=admissions.get(str(craft),{})
		info.reason=admission.get("reason","")
		info.item=admission.get("first_blocking_item_class_id")
		info.records=[]
		info.restriction_count=SOURCE.related("ItemCraftRestriction","ItemCraftID",craft).size()
		for row: Dictionary in SOURCE.related("ItemCraftInput","ItemCraftID",craft):
			info.inputs.append([row.ItemClassID,row.Amount,row.get("ItemBlessCodeID")])
		for row: Dictionary in SOURCE.related("ItemCraftOutputView","ItemCraftID",craft):
			info.outputs.append([row.ItemClassID,row.Amount,row.Probability])
			for entry: int in [int(row.ItemClassID),int(links[craft])]:
				var source_id: String="m523:item:%d"%entry
				var item: Dictionary=SOURCE.row("ItemClass",entry)
				info.records.append([entry,not world._catalog_item_from_source_id(source_id).is_empty(),not book.record(source_id).is_empty(),item.get("CategoryID"),item.get("GradeID"),item.get("ServiceRegionCode"),item.get("TestItem")])
				var limits: Array=[]
				for link: Dictionary in SOURCE.related("ItemClassLimit","ItemClassID",entry):
					limits.append(int(link.get("ClassID",-1)))
				info["classes_"+str(entry)]=limits
		for row: Dictionary in SOURCE.related("ItemCraftView","ItemCraftID",craft):
			var set_id := int(row.get("ServerLimitSetID",0))
			var kr1 := set_id == 0
			for region: Dictionary in SOURCE.related("ServerLimit","ServerLimitSetID",set_id):
				if region.get("ServiceRegionCode")=="KR" and region.get("WorldNo")==1:kr1=true
			info.sets.append([set_id,kr1,row.get("NoRepeat"),row.get("LevelLimitValue"),row.get("CraftTimeTypeID"),row.get("EffectiveFrom"),row.get("EffectiveTo")])
		print("SHOP_LIST_BENCH ",JSON.stringify(info))
	var target: Dictionary = {}
	var outputs: Dictionary = {}
	var groups: Dictionary = {}
	var types: Dictionary = {}
	for row: Dictionary in SOURCE.rows("RefineOutput"):
		outputs[int(row.RefineItemGroupID)] = [int(row.ItemClassID),int(row.Enchant)]
	for row: Dictionary in SOURCE.rows("RefineItem"):
		var id := int(row.ItemClassID)
		var group := int(row.RefineItemGroupID)
		target.get_or_add(id,[]).append(int(row.Enchant))
		var result: Array = outputs.get(group,[-1,-1])
		var relation := "%d/%d/%s/%d" % [int(grades.get(id,-1)),int(grades.get(result[0],-1)),str(id==result[0]),int(result[1])-int(row.Enchant)]
		types[relation] = int(types.get(relation,0))+1
		if not groups.has(relation):groups[relation]=[id,int(row.Enchant),group,result[0],result[1]]
	var census: Dictionary = {}
	for id: int in grades:
		var totals: Array = census.get_or_add(grades[id],[0,0,0,0,0])
		totals[0]+=1
		if target.has(id):totals[1]+=1
		var row: Dictionary = world._catalog_item_from_source_id("m523:item:%d"%id)
		if row.is_empty():continue
		totals[2]+=1
		if target.has(id):totals[3]+=1
		if 0 in target.get(id,[]):totals[4]+=1
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"order.grade","counts":census,"mapped":types}))
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"order.examples","groups":groups}))
	check(not grades.is_empty() and not target.is_empty(),"original grade and refine tables present")
