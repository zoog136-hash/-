extends "res://tests/skill_material_engraved_main_test.gd"
## 거래소 정령의 수정 bought by a water 요정 (phone report 2026-12-11, build
## 523.1683+: "거래소에서 샀는데 배워지지 않는다"; Elf level 69, 정령 학파 물,
## bag holding "정령의 수정 (스톰 샷) · 원본#343" and
## "정령의 수정 (엘리멘탈 웨폰) · 원본#236341").
## The original rows: ItemClass 343 -> ItemBonus/Bonus BuffCardID 16371 ->
## SpellClass 89 "[정령][바람] 스톰 샷" (SpellGroup 6 Elemental_Wind,
## IsRequireSpellGroupMastery, 요정 SpellLearnLimit level 30); ItemClass
## 236341 -> BuffCard 20391 -> SpellClass 77821 "[정령] 엘리멘탈 웨폰" (SpellGroup 2
## Elemental_Normal, no mastery, 요정 level 80). A level 69 water 요정 is
## refused both by the original rules; the screen said only the generic
## "해당 아이템을 사용할 수 없습니다." for the wind spell. It now shows the
## original refusal (UIErrorTextData 581 / 571, ErrorMessage protocol 210
## codes 27 / 26) with what the rows ask for, and keeps the crystal.
## With the real pack, on the actual Main: each crystal is bought through the
## production 거래소 runtime (trade523_market.buy, the Trade_All purchase),
## compared with the same item from the monster-drop supplier, read with two
## touches on its bag slot (refused, kept, clear reason), kept across a save
## and reload, and learned once the original condition holds (wind school via
## the existing conversion owner, whose screen is retired; level 80).
## Without the pack (CI) the refusal sentences and the wiring are checked.
const MARKET := preload("res://scripts/exchange/trade523_market.gd")
const STACK := preload("res://scripts/loot/current523_native_stack.gd")
const ROWS := preload("res://scripts/resources/current523_definition_rows.gd")
const TEXT := preload("res://scripts/ui/use_refusal_text.gd")
## [ItemClass, BuffCard, SpellClass, SpellGroup, IsRequireSpellGroupMastery, 요정 CharacterMinLevel]
const CRYSTALS: Array = [[343,16371,89,6,true,30],[236341,20391,77821,2,false,80]]
const ELF_CLASS_ID: int = 2
const WATER_GROUP: int = 5
const WIND_GROUP: int = 6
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
		pack_mode = PRESENCE.definitions() and not ROWS.rows("UITradeMarketCategory").is_empty() and not ROWS.row("ItemClass",343).is_empty()
		evidence["pack_mode"] = pack_mode
		if pack_mode: await _pack_route()
	for failure: String in failures: printerr("EXCHANGE_SPIRIT_CRYSTAL_LEARN_FAIL ",failure)
	print("EXCHANGE_SPIRIT_CRYSTAL_LEARN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack_mode":pack_mode,"evidence":evidence}, pack_mode, "거래소 정령의 수정 purchase and bag use as a level 69 water 요정")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _rules() -> void:
	var book_script: Script = BOOK
	var constants: Dictionary = book_script.get_script_constant_map()
	check(constants.get("LEARN_ATTRIBUTE") == ["UIErrorTextData_Korean",581,"현재 속성 상태에서는 배울 수 없습니다."] and constants.get("LEARN_LEVEL") == ["UIErrorTextData_Korean",571,"레벨이 부족하여 사용할 수 없습니다."] and constants.get("LEARN_CLASS",[0,0])[1] == 521,"the original learn refusals (ErrorMessage 210: 27 -> 581, 26 -> 571, 21 -> 521)")
	check(FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd").contains("book.call(\"player_refusal\",world,spec)"),"the bag-use owner shows the book's player refusal")
	# The composed sentences carry no internal wording, so the item-use scope
	# shows them as they are (not the generic 해당 아이템을 사용할 수 없습니다).
	for line: String in ["현재 속성 상태에서는 배울 수 없습니다. (스톰 샷: 바람 계열 정령 마법 · 현재 물 계열)","레벨이 부족하여 사용할 수 없습니다. (엘리멘탈 웨폰: 습득 가능 레벨 80 · 현재 69)"]:
		check(TEXT.scoped(line,"item") == line,"the item-use screen keeps the refusal: "+line)

func _desc(id: int) -> String:
	return str(ROWS.row("DescData_Korean",id).get("Description","")).strip_edges()

## ItemClass -> ItemBonus (IsPossession false) -> Bonus of BonusType
## "BuffCardID" -> BuffCard, read here from the rows themselves.
func _card_of(item_id: int) -> int:
	for link: Dictionary in ROWS.related("ItemBonus","ItemClassID",item_id):
		var bonus: Dictionary = ROWS.row("Bonus",int(link.BonusID))
		if str(ROWS.row("BonusType",int(bonus.get("BonusTypeID",-1))).get("Name","")) == "BuffCardID": return int(bonus.Value)
	return -1

func _pack_route() -> void:
	var catalog = world.original_skills.catalog
	var groups = world.spell_group_conversion
	# --- the original rows ---------------------------------------------------
	var expected: Dictionary = {}
	for crystal: Array in CRYSTALS:
		var item_id: int = int(crystal[0])
		var card: Dictionary = ROWS.row("BuffCard",_card_of(item_id))
		var spell: Dictionary = ROWS.row("SpellClass",int(card.get("SpellClassID",-1)))
		var limits: Array = ROWS.related("SpellLearnLimit","SpellClassID",int(spell.get("ID",-1))).filter(func(r: Dictionary) -> bool: return int(r.ClassID) == ELF_CLASS_ID and r.IsTutorialSpell == false)
		var row_ok: bool = int(card.get("ID",-1)) == int(crystal[1]) and int(spell.get("ID",-1)) == int(crystal[2]) and int(spell.get("SpellGroupID",-1)) == int(crystal[3]) and bool(spell.get("IsRequireSpellGroupMastery",false)) == bool(crystal[4]) and limits.size() == 1 and int(limits[0].CharacterMinLevel) == int(crystal[5])
		evidence["row_%d" % item_id] = {"card":int(card.get("ID",-1)),"spell":int(spell.get("ID",-1)),"spell_name":str(spell.get("Name","")),"group":int(spell.get("SpellGroupID",-1)),"mastery":spell.get("IsRequireSpellGroupMastery"),"elf_min_level":int(limits[0].CharacterMinLevel) if limits.size() == 1 else -1}
		check(row_ok,"ItemClass %d teaches %s by its own rows %s" % [item_id,str(spell.get("Name","")),str(evidence["row_%d" % item_id])])
		expected[item_id] = {"spell":int(crystal[2]),"name":_desc(int(spell.get("DescID",0)))}
	var wind: String = _desc(int(ROWS.row("SpellGroup",WIND_GROUP).get("DescID",0)))
	var water: String = _desc(int(ROWS.row("SpellGroup",WATER_GROUP).get("DescID",0)))
	var attribute: String = str(ROWS.row("UIErrorTextData_Korean",581).get("Description","")).strip_edges()
	var level_text: String = str(ROWS.row("UIErrorTextData_Korean",571).get("Description","")).strip_edges()
	check(wind == "바람" and water == "물" and attribute == "현재 속성 상태에서는 배울 수 없습니다." and level_text == "레벨이 부족하여 사용할 수 없습니다.","original school names and refusal sentences")
	expected[343]["refusal"] = "%s (%s: %s 계열 정령 마법 · 현재 %s 계열)" % [attribute,str(expected[343].name),wind,water]
	expected[236341]["refusal"] = "%s (%s: 습득 가능 레벨 80 · 현재 69)" % [level_text,str(expected[236341].name)]
	# --- the reported character -------------------------------------------------
	world.level = 69
	world._update_hud()
	check(groups.problem.is_empty() and int(groups.current_group()) == WATER_GROUP,"a level 69 요정 of the water school (group %d)" % int(groups.current_group()))
	var market = MARKET.new()
	if not check(market.configure(world).get("ok",false),"the production 거래소 runtime configures"): return
	world.inventory["다이아"] = 100000000
	var names: Dictionary = {}
	for crystal: Array in CRYSTALS:
		var item_id: int = int(crystal[0])
		# The same item from the monster-drop supplier, staged (not committed)
		# on the same bag before the purchase: its receipt is the comparison.
		var staged: Dictionary = world.stage_source_item_grants([{"item_class_id":item_id,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"monster_drop_test"})
		var drop_receipt: Dictionary = {}
		for uid: String in staged.get("overrides",{}).get("item_instances",{}):
			if not world.item_instances.has(uid): drop_receipt = staged.overrides.item_instances[uid].get("source_native_stack_receipt",{})
		var listed: Array = market.listings(item_id)
		if not check(not listed.is_empty(),"ItemClass %d is offered at the 거래소" % item_id): continue
		var bought: Dictionary = market.buy(str(listed[0].key))
		check(bought.get("ok",false),"ItemClass %d bought at the 거래소: %s" % [item_id,str(bought.get("message",bought.get("reason","")))])
		var name: String = ""
		for key: String in world.inventory:
			if key.ends_with(" · 원본#%d" % item_id): name = key
		names[item_id] = name
		check(int(world.inventory.get(name,0)) == 1,"%s is in the bag" % name)
		var exchange_receipt: Dictionary = _receipt(name)
		evidence["receipt_%d" % item_id] = {"exchange":_without_id(exchange_receipt),"drop":_without_id(drop_receipt)}
		check(not drop_receipt.is_empty() and _without_id(drop_receipt) == _without_id(exchange_receipt),"exchange and drop copies carry the same bind/origin flags %s" % str(evidence["receipt_%d" % item_id]))
		var profile: Dictionary = STACK.profile(world._find_catalog_item_record(name))
		check(profile.get("kind") == "skill_book" and int(profile.get("spec",{}).get("spell_class_id",-1)) == int(expected[item_id].spell),"%s resolves to SpellClass %d as a skill book" % [name,int(expected[item_id].spell)])
	if names.size() != CRYSTALS.size(): return
	check(world._save_game(true) == OK,"the reported bag is saved")
	# --- refused with the original reason, the crystal kept -------------------
	for item_id: int in [343,236341]:
		await _refused(item_id,str(names[item_id]),str(expected[item_id].refusal),"after the purchase")
	# The user's existing save: the crystals load and are refused the same way.
	world._load_game(true)
	await frames(4)
	check(not world.source_save_blocked and world.patch523_owner_state_problem.is_empty(),"the save loads")
	for item_id: int in [343,236341]:
		await _refused(item_id,str(names[item_id]),str(expected[item_id].refusal),"after a reload")
	evidence["memory_bytes"] = {"refusal_text_cache":var_to_bytes(TEXT._texts).size()}
	# --- learned once the original condition holds ------------------------------
	world.gold = maxi(int(world.gold),100000000)
	var plan: Dictionary = groups.quote(WIND_GROUP)
	check(str(plan.get("error","")).is_empty() and str(groups.commit(plan)).is_empty() and int(groups.current_group()) == WIND_GROUP,"the existing conversion owner selects the wind school (its screen is retired)")
	await _learned(343,str(names[343]),str(expected[343].name))
	world.level = 80
	world._update_hud()
	await _learned(236341,str(names[236341]),str(expected[236341].name))

func _receipts(name: String) -> Array:
	var out: Array = []
	for uid: String in world.item_instances:
		var value: Dictionary = world.item_instances[uid]
		if value.get("name") == name: out.append(value.get("source_native_stack_receipt",{}))
	return out

func _receipt(name: String) -> Dictionary:
	var found: Array = _receipts(name)
	return found[0] if found.size() == 1 else {}

static func _without_id(receipt: Dictionary) -> Dictionary:
	var copy: Dictionary = receipt.duplicate(true)
	copy.erase("issued_physical_id")
	return copy

func _refused(item_id: int, name: String, want: String, when: String) -> void:
	var catalog = world.original_skills.catalog
	var learned: Dictionary = catalog.learned.duplicate(true)
	# A deferred notice of the HUD (e.g. the UI pack notice after a reload) can
	# replace the line in the same frames: the touches are repeated (the
	# crystal is kept by each refusal) until the line is the refusal, at most 3.
	var touched: bool = false
	var shown: String = ""
	for attempt: int in 3:
		world.hud.message_label.text = ""
		touched = await _two_touches(name)
		shown = str(world.hud.message_label.text)
		if shown == want: break
		await frames(10)
	evidence["refusal_%d_%s" % [item_id,when]] = shown
	check(touched,"%s: two touches on its bag slot (%s)" % [name,when])
	check(shown == want,"%s is refused with the original reason (%s): want %s, shown %s" % [name,when,want,shown])
	check(catalog.learned == learned and int(world.inventory.get(name,0)) == 1 and _receipts(name).size() == 1,"%s is kept and nothing is learned (%s)" % [name,when])

func _learned(item_id: int, name: String, skill_name: String) -> void:
	var catalog = world.original_skills.catalog
	var spec: Dictionary = STACK.profile(world._find_catalog_item_record(name)).get("spec",{})
	var identity: Dictionary = BOOK.resolve(BOOK._adapter(catalog),spec)
	var key: String = str(identity.get("local_skill_id",""))
	check(not key.is_empty() and int(catalog.learned.get(key,0)) == 0,"%s resolves to the unlearned skill %s" % [name,key])
	world.hud.message_label.text = ""
	check(await _two_touches(name),"%s: two touches on its bag slot" % name)
	evidence["learned_%d" % item_id] = {"skill":key,"name":str(catalog.record_for(key).get("name","")),"message":str(world.hud.message_label.text)}
	check(int(catalog.learned.get(key,0)) > 0 and str(catalog.record_for(key).get("name","")) == skill_name and int(world.inventory.get(name,0)) == 0,"%s teaches %s once the original condition holds %s" % [name,skill_name,str(evidence["learned_%d" % item_id])])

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
