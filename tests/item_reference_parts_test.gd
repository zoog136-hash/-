extends SceneTree
## The drop prewarm reads an item's large references in parts
## (patch523_monster_drops.warm_item_step, item_reference_parts523.gd): the
## entry must be byte for byte the one read at once (warm_item), wherever the
## steps are cut and whatever else is read in between, and nothing may be left
## over for another item. Rows of its own, no original data; with
## --source523-pack every dropped item of the original tables is compared too.
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const BUFFS = preload("res://scripts/resources/current523_buff_data.gd")
const ITEMS = preload("res://scripts/resources/current523_item_data.gd")
const POOLS = preload("res://scripts/resources/current523_market_gotcha_data.gd")
const FIXTURE := "user://item-reference-parts-fixture.zip"
const TICKET := 1; const BOOK := 2; const CARD := 3; const TWICE := 4; const PLAIN := 5; const LOOP := 6; const BROKEN := 7
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ITEM_REFERENCE_PARTS_FAIL: " + label)

func _initialize() -> void: _run.call_deferred()

func _tables() -> Dictionary:
	var units: Array = [{"ID":1,"Name":"MarketPurchaseUnit"},{"ID":2,"Name":"SpellClassID"},{"ID":3,"Name":"BuffClassID"},{"ID":4,"Name":"BuffCardID"},{"ID":5,"Name":"ItemClassID"},{"ID":6,"Name":"GotChaClassID"},{"ID":7,"Name":"StatusEffectID"},{"ID":8,"Name":"Percent"},{"ID":9,"Name":"Unheard"}]
	var types: Array = [{"ID":1,"Name":"MarketPurchaseID","UnitID":1},{"ID":2,"Name":"Spell","UnitID":2},{"ID":3,"Name":"Buff","UnitID":3},{"ID":4,"Name":"Card","UnitID":4},{"ID":5,"Name":"Damage","UnitID":8},{"ID":6,"Name":"InvokeOption","UnitID":8},{"ID":7,"Name":"StatusEffectID","UnitID":7},{"ID":8,"Name":"Orphan","UnitID":77}]
	var bonuses: Array = []
	var add_bonus := func(id: int, type: int, value: Variant, target: int = 0) -> void:
		bonuses.append({"ID":id,"BonusTypeID":type,"Value":value,"BonusApplicationTypeID":1,"BonusApplicationTargetID":target})
	add_bonus.call(1, 1, 50); add_bonus.call(2, 2, 60); add_bonus.call(3, 3, 70); add_bonus.call(4, 4, 80); add_bonus.call(5, 5, 9)
	add_bonus.call(6, 2, 61); add_bonus.call(7, 3, 71); add_bonus.call(8, 3, 999); add_bonus.call(9, 1, 51); add_bonus.call(10, 8, 3); add_bonus.call(11, 2, 62); add_bonus.call(12, 5, 0); add_bonus.call(13, 1, 777)
	for index: int in 30: add_bonus.call(100 + index, [5, 6, 7, 8][index % 4], index + 1, 400 + index % 3)
	var item_bonuses: Array = []
	var give := func(item: int, ids: Array) -> void:
		for id: int in ids: item_bonuses.append({"ID":item_bonuses.size() + 1,"ItemClassID":item,"BonusID":id})
	give.call(TICKET, [5, 1, 12]); give.call(BOOK, [2, 5]); give.call(CARD, [4]); give.call(TWICE, [3, 7, 3, 2]); give.call(PLAIN, [5]); give.call(LOOP, [11, 6]); give.call(BROKEN, [8, 9, 10, 13, 12345])
	var items: Array = []
	for id: int in range(1, 41):
		items.append({"ID":id,"Name":"시험 %d" % id,"CategoryID":1,"GradeID":1,"DescID":id,"ServiceRegionCode":"" if id != CARD else "KR","TestItem":id == 33})
	var buff_bonuses: Array = []
	for index: int in 30: buff_bonuses.append({"ID":index + 1,"BuffClassID":70 if index % 5 else 71,"BonusID":100 + index,"CharacterLevel":index,"MinSpellLevel":0})
	buff_bonuses.append({"ID":99,"BuffClassID":71,"BonusID":5000,"CharacterLevel":1,"MinSpellLevel":0})
	var pool: Array = []
	var draw := func(id: int, unit: int, target: int, card: int = 0) -> void:
		pool.append({"ID":pool.size() + 1,"GotChaClassID":id,"UnitID":unit,"ClassID":target,"BuffCardID":card,"Amount":1,"Probability":10 + target})
	for index: int in 12: draw.call(90, 4, 80 + index % 4, 80 + index % 4)
	for index: int in range(20, 36): draw.call(90, 5, index)
	draw.call(90, 6, 91); draw.call(90, 6, 90); draw.call(90, 6, 92); draw.call(91, 5, 21); draw.call(91, 6, 90)
	draw.call(92, 9, 1); draw.call(92, 4, 80, 81); draw.call(93, 5, 4000); draw.call(93, 5, 22)
	var products: Array = [{"ID":1,"UnitID":6,"ClassID":90,"Amount":1},{"ID":2,"UnitID":5,"ClassID":20,"Amount":3},{"ID":3,"UnitID":6,"ClassID":93,"Amount":1},{"ID":4,"UnitID":6,"ClassID":94,"Amount":1}]
	return {"Unit":units,"UIUnit":[{"ID":1,"UnitID":8,"Denominator":100}],"BonusType":types,"BonusApplicationType":[{"ID":1,"Name":"None"}],"Bonus":bonuses,"ItemBonus":item_bonuses,"ItemClass":items,
		"ItemCategory":[{"ID":1,"Name":"Box"}],"Grade":[{"ID":1,"Name":"Normal"}],"ItemEquipSlot":[{"ID":1,"ItemClassID":900,"EquipSlotID":1}],"ItemClassLimit":[{"ID":1,"ItemClassID":900,"ClassID":1}],"QuestFreePass":[{"ID":1,"ItemClassID":900}],
		"BuffClass":[{"ID":70,"BuffGroupID":1,"IsGood":true},{"ID":71,"BuffGroupID":44,"TestBuff":false}],"BuffGroup":[{"ID":1,"Name":"g"}],"BuffBonus":buff_bonuses,"InvokeOption":[{"ID":400,"InvokeOptionTypeID":1},{"ID":401,"InvokeOptionTypeID":2}],"InvokeOptionType":[{"ID":1,"Name":"t"}],
		"StatusEffectAttr":[{"ID":1,"StatusEffectID":3},{"ID":2,"StatusEffectID":3}],"BuffCard":[{"ID":80,"BuffCardDeckID":1,"SpellClassID":60,"StartDateTimeID":1,"EndDateTimeID":0,"ServerLimitSetID":0},{"ID":81,"BuffCardDeckID":1,"SpellClassID":0},{"ID":82,"BuffCardDeckID":1},{"ID":83,"BuffCardDeckID":1}],"BuffCardDeck":[{"ID":1,"Name":"d"}],
		"SpellClass":[{"ID":60,"Name":"s","TestSpell":false},{"ID":61,"Name":"t","TestSpell":true},{"ID":62,"Name":"u","TestSpell":false}],"SpellBonus":[{"ID":1,"SpellClassID":60,"BonusID":3,"MinSpellLevel":1},{"ID":2,"SpellClassID":60,"BonusID":5,"MinSpellLevel":1},{"ID":3,"SpellClassID":61,"BonusID":7,"MinSpellLevel":1},{"ID":4,"SpellClassID":62,"BonusID":11,"MinSpellLevel":1},{"ID":5,"SpellClassID":62,"BonusID":1,"MinSpellLevel":1}],"SpellLearnLimit":[{"ID":1,"SpellClassID":60,"ClassID":1,"LimitBuffCardID":0}],"Class":[{"ID":1,"Name":"c"}],
		"MarketPurchase_Korean":[{"ID":50,"MarketPaymentID":1,"EffectiveFromId":0,"EffectiveToId":0},{"ID":51,"MarketPaymentID":1,"EffectiveFromId":0,"EffectiveToId":5}],"MarketPayment_Korean":[{"ID":1,"UnitID":5,"ClassID":21,"Amount":1}],"MarketPurchaseProduct":[{"ID":1,"MarketPurchaseID":50,"MarketProductID":1},{"ID":2,"MarketPurchaseID":51,"MarketProductID":3},{"ID":3,"MarketPurchaseID":51,"MarketProductID":4}],
		"MarketBonusForPurchase":[{"ID":1,"MarketPurchaseID":50,"MarketProductID":2},{"ID":2,"MarketPurchaseID":51,"MarketProductID":1}],"MarketProduct":products,"MarketProductAdditional":[{"ID":1,"MarketProductID":2,"UnitID":6,"ClassID":91,"Amount":1}],"GotChaEntityView":pool,
		"MarketPurchaseRestriction":[{"ID":1,"MarketPurchaseId":900}],"MarketPurchaseServerLimitGroup":[{"ID":1,"MarketPurchaseID":900,"ServerLimitSetID":0}],"NpcItemDropView":[{"ID":1,"NpcClassID":1,"ItemClassID":1}]}

func _open_fixture() -> void:
	ROWS.reset()
	var zip := ZIPPacker.new()
	check(zip.open(FIXTURE) == OK, "the fixture archive is written")
	var index: Array = []
	var tables: Dictionary = _tables()
	for table: String in tables:
		index.append({"path":"content/%s.json" % table,"version":523,"row_count":(tables[table] as Array).size()})
	zip.start_file("index.json")
	zip.write_file(JSON.stringify(index).to_utf8_buffer())
	zip.close_file()
	zip.close()
	OS.set_environment("TWILIGHT_PATCH523_CONTENT", FIXTURE)
	ROWS._archive = ZIPReader.new()
	check(ROWS._archive.open(FIXTURE) == OK, "the fixture archive opens")
	ROWS._archive_path = FIXTURE
	ROWS._verified_sha = "item_reference_parts_fixture"
	ROWS._verified_bytes = 0
	# Numbers as the original's JSON gives them.
	for table: String in tables: ROWS._tables[table] = ROWS._pack(JSON.parse_string(JSON.stringify(tables[table])))

func _forget(id: int) -> void:
	DROPS.forget_definition(str(id))
	DROPS._warm_graph_ids.clear()

func _at_once(id: int) -> PackedByteArray:
	_forget(id)
	DROPS.warm_item(id)
	return _entry(id)

## BROKEN names a bonus that does not exist: its "problem" is the reader's last
## one, whichever read before it left that (not a value of this item).
func _entry(id: int) -> PackedByteArray:
	var entry: Array = DROPS._definition_lru.get(str(id), [])
	return var_to_bytes(_without_problem(entry) if id == BROKEN else entry)

func _without_problem(value: Variant) -> Variant:
	if value is Dictionary:
		var rest: Dictionary = {}
		for key: Variant in value: rest[key] = "" if key in ["problem", "source_problem"] else _without_problem(value[key])
		return rest
	return value.map(_without_problem) if value is Array else value

func _nothing_left(label: String) -> void:
	check(DROPS._warming.is_empty() and BUFFS._ahead.is_empty() and BUFFS._pending.is_empty() and POOLS._ahead.is_empty() and POOLS._pending.is_empty() and ITEMS._ahead.is_empty(), label + ": nothing is left over")

## Steps of the least size; `between` runs before the step it names.
func _in_steps(id: int, at: int = -1, between: Callable = Callable()) -> int:
	_forget(id)
	var steps: int = 0
	while steps < 20000:
		if steps == at: between.call()
		steps += 1
		if DROPS.warm_item_step(id, 0): return steps
	check(false, "item %d: the steps end" % id)
	return steps

func _run() -> void:
	var original: bool = not ROWS.verified_key().is_empty()
	if original: _original()
	_open_fixture()
	var expected: Dictionary = {}
	for id: int in range(TICKET, BROKEN + 1):
		expected[id] = _at_once(id)
		check(not (DROPS._definition_lru.get(str(id), []) as Array).is_empty(), "item %d is read" % id)
	var ticket: Dictionary = DROPS._definition_lru[str(TICKET)][0].typed_references[0].market_gotcha
	check(ticket.pools.size() == 3 and ticket.pools["90"].entries.size() == 31, "the ticket reaches three pools: %s" % [ticket.pools.keys()])
	check(DROPS._definition_lru[str(BOOK)][0].typed_references[0].spell.typed_references[0].buff.bonuses.size() == 24, "the book reaches the bonuses of its buff")
	var reasons: Dictionary = {}
	for id: int in expected: reasons[id] = DROPS._definition_lru[str(id)][2].admission.get("reason", "")
	check(reasons[PLAIN] == "" and reasons[CARD] != "" and reasons[BROKEN] == "missing_source_reference", "admissions differ: %s" % [reasons])
	var counts: Dictionary = {}
	for id: int in expected:
		counts[id] = _in_steps(id)
		check(_entry(id) == expected[id], "item %d in %d steps equals the read at once" % [id, counts[id]])
		_nothing_left("item %d" % id)
	check(counts[TICKET] > 100 and counts[BOOK] > 50 and counts[LOOP] < 1000, "large items take many steps, a spell that names itself ends: %s" % [counts])
	# Whatever is read between two steps, both are what they are at once.
	for id: int in [TICKET, BOOK, TWICE, BROKEN]:
		for at: int in counts[id]:
			if at > 20 and at % 53: continue
			for other: int in ([id, TWICE] if id == TICKET else [id, TICKET]):
				var seen: Array = []
				_in_steps(id, at, func() -> void: seen.append(_read_between(other)))
				check(seen[0] == expected[other], "item %d read before step %d of item %d" % [other, at, id])
				check(_entry(id) == expected[id], "item %d, with item %d read before step %d" % [id, other, at])
				if DROPS._warming.is_empty() and BUFFS._ahead.is_empty() and POOLS._ahead.is_empty(): continue
				_nothing_left("item %d with item %d before step %d" % [id, other, at])
	# A prewarm that was given up leaves the next item its own.
	_forget(TICKET)
	for step: int in 40: DROPS.warm_item_step(TICKET, 0)
	_in_steps(BOOK)
	check(_entry(BOOK) == expected[BOOK], "an item after a dropped prewarm")
	_nothing_left("after a dropped prewarm")
	# ... and is itself taken up again from the start.
	DROPS.forget_definition(str(TICKET))
	while not DROPS.warm_item_step(TICKET, 0): pass
	check(_entry(TICKET) == expected[TICKET], "a dropped prewarm taken up again")
	_nothing_left("taken up again")
	# Another archive in the middle: nothing read from the old one is used.
	_forget(TICKET)
	for step: int in 60: DROPS.warm_item_step(TICKET, 0)
	ROWS._verified_sha = "item_reference_parts_other"
	DROPS._warm_graph_ids.clear()
	while not DROPS.warm_item_step(TICKET, 0): pass
	var after: Dictionary = DROPS._definition_lru[str(TICKET)][0]
	check(_only_source(after, ROWS.identity()), "an archive change starts the item again")
	_nothing_left("after an archive change")
	ROWS.reset()
	OS.unset_environment("TWILIGHT_PATCH523_CONTENT")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FIXTURE))
	print("ITEM_REFERENCE_PARTS_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "steps":counts, "original":original}))
	quit(0 if failures.is_empty() else 1)

## Read as a kill does, without the walk of its entry; then forgotten.
func _read_between(id: int) -> PackedByteArray:
	DROPS.forget_definition(str(id))
	DROPS.warm_item(id)
	var bytes: PackedByteArray = _entry(id)
	DROPS.forget_definition(str(id))
	return bytes

func _only_source(value: Variant, identity: Dictionary) -> bool:
	if value is Dictionary:
		if value.has("source_sha256"): return value == identity
		for child: Variant in value.values():
			if not _only_source(child, identity): return false
	elif value is Array:
		for child: Variant in value:
			if not _only_source(child, identity): return false
	return true

func _original() -> void:
	var ids: Dictionary = {}
	for row: Dictionary in ROWS.rows("NpcItemDropView"): ids[int(row.ItemClassID)] = true
	var different: Array = []
	for id: int in ids:
		var once: PackedByteArray = _at_once(id)
		_forget(id)
		while not DROPS.warm_item_step(id, 2000): pass
		if _entry(id) != once: different.append(id)
	check(ids.size() > 2000 and different.is_empty(), "every dropped original item: %d different of %d %s" % [different.size(), ids.size(), different.slice(0, 5)])
