extends SceneTree
## Tables that stay for the run keep only what something reads after start. Each
## answer is that of the full table: the shipped JSON, a configure() without the
## trim, or the input builder's own rows. Synthetic rows cover the same paths
## without the original 523 pack; with it the real catalog is compared as well.
##   godot --headless --path <repo> -s res://tests/unread_fields_dropped_test.gd
const PRESENCE = preload("res://tests/pack_presence.gd")
const VISUALS = preload("res://scripts/animation/visual_manifest.gd")
const RETIRED = preload("res://scripts/resources/retired_assets.gd")
const GUARDIAN = preload("res://scripts/growth/guardian_source.gd")
const SYMBOL = preload("res://scripts/growth/symbol_source523.gd")
const RULES = preload("res://scripts/cards/native_collection_rules.gd")
const PROJECTION = preload("res://scripts/cards/current523_collection_projection.gd")
const PRESENTATION = preload("res://scripts/ui/source_collection_presentation.gd")
const OPTIONS = preload("res://scripts/cards/option_awakening_service.gd")
const ADAPTER = preload("res://scripts/cards/native_option_awakening.gd")
const STATUS = preload("res://scripts/cards/native_awakening_status.gd")
const ECONOMY = preload("res://scripts/cards/native_option_economy.gd")
const SKILLS = preload("res://scripts/cards/skill_awakening_service.gd")
const SKILL_INPUT = preload("res://scripts/cards/current523_skill_awakening_input.gd")
const EQUIPMENT = preload("res://scripts/collections/equipment_collection_service.gd")
const REQUIREMENTS = preload("res://scripts/combinations/requirements.gd")
const NATIVE = preload("res://scripts/lineagem_base508.gd")
const CARDS = preload("res://scripts/card_draw_fusion.gd")
const UNREAD_ROW: Array[String] = ["source_grade", "source_deck", "server_note"]
const UNREAD_REQUIREMENT: Array[String] = ["catalog_name", "source_card_availability"]
const UNREAD_DEFINITION: Array[String] = ["source_server_limits", "source_input_identity", "source_available", "mapping"]
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("UNREAD_FIELDS_DROPPED_FAIL: ", label)
	return ok

static func json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	manifest()
	guardian()
	symbol()
	equipment()
	requirements()
	collections_synthetic()
	options_synthetic()
	skills_synthetic()
	var real: bool = PRESENCE.definitions()
	if real:
		var catalog: Dictionary = NATIVE.cards().catalog
		collections_real(catalog)
		options_real(catalog)
		skills_real(catalog)
	print("UNREAD_FIELDS_DROPPED_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures}, real, "the original card catalog")))
	quit(0 if failures.is_empty() else 1)

## ------------------------------------------------------------ visual manifest

func manifest() -> void:
	var full: Dictionary = json(VISUALS.PATH)
	VISUALS.reset()
	var wrong: Array = []
	for name_value: String in full.monsters:
		var binding: Dictionary = VISUALS.monster_binding({"name":name_value})
		if binding.is_empty() != full.monsters[name_value].is_empty() or str(binding.get("path", "")) != str(full.monsters[name_value].get("path", "")): wrong.append(name_value)
	check(wrong.is_empty() and full.monsters.size() > 100, "every monster name has its entry and path: %s" % str(wrong))
	check(VISUALS.monster_binding({"name":"없는 몬스터"}).is_empty(), "an unknown monster has none")
	# What a reader could get from an entry: a path that may be shown.
	for section: String in ["catalog", "items"]:
		var lost: Array = []
		for key: String in full[section]:
			for field: String in ["atlas", "path", "ground_path"]:
				var path: String = str(full[section][key].get(field, ""))
				if not path.is_empty() and not RETIRED.retired(path) and not (VISUALS._data[section] as Dictionary).has(key): lost.append(key)
		check(lost.is_empty() and full[section].size() > 400, "no entry of %s with a picture is dropped: %s" % [section, str(lost.slice(0, 5))])
	check(VISUALS.catalog_frames(str(full.catalog.keys()[0])) == null, "a retired atlas gives no frames")
	var live: Dictionary = VISUALS._live({"schema":1,
		"catalog":{"a":{"atlas":"res://assets/catalog_motion/a.webp"}, "b":{"atlas":"res://assets/boot/twilight_icon_b.png", "cell":[1, 2]}},
		"monsters":{"m":{"path":"res://assets/m.png", "family_id":"f"}, "n":{}},
		"items":{"1":{"path":"res://assets/i.png"}, "2":{"path":"res://assets/i.png", "ground_path":"res://assets/boot/twilight_icon_g.png"}, "3":{"path":"res://other/i.png"}},
		"item_names":{"하나":"1", "둘":"2"}})
	check(live == {"catalog":{"b":{"atlas":"res://assets/boot/twilight_icon_b.png", "cell":[1, 2]}}, "monsters":{"m":{"path":"res://assets/m.png"}},
		"items":{"2":{"path":"res://assets/i.png", "ground_path":"res://assets/boot/twilight_icon_g.png"}}, "item_names":{"둘":"2"}}, "an entry with a kept picture stays whole: %s" % str(live))
	VISUALS.reset()

## ------------------------------------------------------------------- guardian

func guardian() -> void:
	var full: Dictionary = json(GUARDIAN.DATA)
	var source: RefCounted = GUARDIAN.new()
	for key: String in full:
		if key in ["source_rows", "table_provenance"]: check(not source.data.has(key), "%s is not kept" % key)
		elif key != "source_tables": check(source.data[key] == full[key], "%s is the file's" % key)
	check(source._selected_rows.is_empty() and source.data.source_tables.keys() == ["SkillTreeConstant"], "one source table stays")
	check(not full.source_tables.has("LandGroupAttribute") and not full.source_tables.has("TrialTowerBanCondition"), "the file has no region ban table either")
	for row: Dictionary in full.source_tables.SkillTreeConstant:
		var first: Dictionary = full.source_tables.SkillTreeConstant.filter(func(other: Dictionary) -> bool: return other.Name == row.Name)[0]
		check(source.constant(row.Name) == float(first.Value), "constant %s" % row.Name)
	check(source.constant("없음") == 0.0, "an unknown constant is 0")
	var ids: Array = full.source_tables.SpellClass.map(func(row: Dictionary) -> int: return int(row.ID))
	for id: int in ids + [-1, 0, 999999999]: check(source.spell_name(id) == _spell_name(full, id), "spell name %d: %s" % [id, source.spell_name(id)])
	var levels: int = 0
	for group: Dictionary in full.guardians:
		for node: Dictionary in group.nodes:
			for level: int in range(0, int(node.max_level) + 2):
				var rewards: Array = node.rewards.filter(func(reward: Dictionary) -> bool: return int(reward.row.Level) == level)
				var upgrades: Array = node.upgrades.filter(func(row: Dictionary) -> bool: return int(row.Level) == level)
				levels += 1
				if source.rewards(node.id, level) != rewards: check(false, "rewards %s/%d" % [node.id, level])
				if source.upgrade(node.id, level) != (upgrades[0] if not upgrades.is_empty() else {}): check(false, "upgrade %s/%d" % [node.id, level])
	check(levels > 172, "rewards and upgrades of %d levels" % levels)

## The former search through the two source tables.
static func _spell_name(full: Dictionary, id: int) -> String:
	for row: Dictionary in full.source_tables.SpellClass:
		if int(row.ID) != id: continue
		for text: Dictionary in full.source_tables.DescData_Korean:
			if int(text.ID) == int(row.DescID): return str(text.Description)
	return "수호성"

## --------------------------------------------------------------------- symbol

func symbol() -> void:
	var full: Dictionary = json(SYMBOL.PATH)
	var source: RefCounted = SYMBOL.new()
	for key: String in full:
		if key in SYMBOL.UNREAD: check(not source.data.has(key), "%s is not kept" % key)
		elif key != "item_bonuses": check(source.data[key] == full[key], "%s is the file's" % key)
	var pairs: Callable = func(row: Dictionary) -> Array: return [row.row.ItemClassID, row.type.Name]
	check(source.data.item_bonuses.map(pairs) == full.item_bonuses.map(pairs), "item and option name of every item bonus, in order")
	var usable: int = 0
	for row: Dictionary in full.recharge:
		var id: int = int(row.ItemClassID)
		var record: Dictionary = source.item_record(id)
		var item: Dictionary = full["items"].get(str(id), {})
		var allowed: bool = not row.TestItem and not item.is_empty() and not item.TestItem
		for detail: Dictionary in full.item_bonuses:
			if int(detail.row.ItemClassID) == id and detail.type.Name not in ["IntangibleItemClassID", "IntangibleItemAmount"]: allowed = false
		var answer: Dictionary = source.recharge({"name":record.get("name"), "record":record})
		if allowed: usable += 1
		check(answer == ({"item_id":id, "amount":int(row.amount), "name":str(record.name)} if allowed else {}), "recharge of %d: %s" % [id, str(answer)])
	check(usable > 0 and usable < full.recharge.size(), "usable and refused waters: %d of %d" % [usable, full.recharge.size()])

## ------------------------------------------------------ equipment collections

func equipment() -> void:
	var service: RefCounted = EQUIPMENT.new()
	var rows: Array = []
	for index: int in 3:
		rows.append({"id":str(9 - index), "name":"묶음 %d" % index, "data_ready":true, "review_reasons":[],
			"requirements":[{"slot_id":"a", "name":"검 %d" % index, "quantity":1, "enchant":index}], "effects":[{"key":"max_hp", "unit":"flat", "value":index + 1, "raw":"HP"}]})
	check(service.configure({"collections":rows}, [{"source_id":"1", "name":"검 0", "kind":"equipment"}], ["max_hp:flat"]), "configured: " + service.last_error)
	check(service.rows_view() == service.definitions() and service.rows_view() == rows, "the kept rows are the definitions, in order")
	check(is_same(service.rows_view()[1], service._by_id["8"]) and not is_same(service.definitions()[1], service._by_id["8"]), "one set of rows is kept and a copy handed out")

## ------------------------------------------------------ combination item names

func requirements() -> void:
	var items: Array = []
	for index: int in 40: items.append({"name":"검 %d" % (index % 25), "sourceId":"" if index % 7 == 0 else str(index), "source":"inven"})
	var combinations: Array = []
	for index: int in 12:
		combinations.append({"source":{"ServerLimitSetID":0}, "slots":[{"index":0, "candidates":[{"kind":24, "class_id":900 + index, "min_enchant":0, "name":"검 %d" % (index * 3), "target":{}}]}]})
	var policy: Dictionary = {"distinct_equipment_per_slot":true, "legacy_exact_catalog_bridge":true}
	var some: RefCounted = REQUIREMENTS.new()
	some.configure({"combinations":combinations}, {"아이템":items}, policy)
	var all: RefCounted = REQUIREMENTS.new()
	all.configure({}, {"아이템":items}, policy)
	check(some.legacy_catalog.size() < all.legacy_catalog.size() and all.legacy_catalog.size() == 25, "only asked names are kept: %d of %d" % [some.legacy_catalog.size(), all.legacy_catalog.size()])
	var bridged: int = 0
	for index: int in 40:
		for record: Variant in [{}, {"sourceId":str(index), "source":"inven"}, {"sourceId":"x", "source":"inven"}]:
			var name_value: String = "검 %d" % (index % 25)
			var bag: Dictionary = {"1":{"name":name_value, "level":index % 4, "record":record}}
			for combo: Dictionary in combinations:
				var first: Dictionary = some.evaluate(combo, {}, {name_value:1}, bag, {})
				if first.ok: bridged += 1
				if first != all.evaluate(combo, {}, {name_value:1}, bag, {}): check(false, "%s with %s" % [name_value, str(record)])
	check(bridged > 0, "old items by exact name: %d answers" % bridged)

## ------------------------------------------------------------ card collections

static func _effect(id: int, type_name: String, value: int, key: String) -> Dictionary:
	return {"key":key, "unit":"flat", "value":value, "label":"%s +%d" % [key, value], "native_supported":true, "runtime_policy":"", "source_original":{
		"link":{"ID":id, "BonusID":id}, "bonus":{"ID":id, "Value":value, "BonusApplicationTypeID":0, "BonusApplicationTargetID":0, "BonusTypeID":1},
		"bonus_type":{"ID":1, "Name":type_name}, "application_type":{"ID":0}, "unit":{"ID":1, "Name":"Value"}, "ui_unit":{"Denominator":1}, "application_target":{"resolved":true, "target_row":{}}, "nested_intervals":[]}}

static func _collection_data() -> Array:
	var catalog: Dictionary = {}
	var decks: Dictionary = {"변신":1, "마법인형":2, "성물":98}
	for category: String in decks:
		catalog[category] = []
		for index: int in range(1, 7):
			catalog[category].append({"source":"lineagem_patch523", "sourceId":"m523:%d:%d" % [decks[category], index], "source_card_id":index, "source_deck_id":decks[category], "name":"%s %d" % [category, index], "grade":"영웅"})
	var collections: Array = []
	for index: int in 18:
		var category: String = decks.keys()[index % 3]
		var members: Array = []
		for step: int in 3:
			var record: Dictionary = catalog[category][(index + step) % 6]
			members.append({"category":category, "id":"source:" + record.sourceId, "name":record.name, "catalog_name":record.name, "grade":record.grade, "awakened":index == 7 and step == 1,
				"source_original":{"ID":index * 10 + step, "BuffCardCollectionID":index, "BuffCardID":record.source_card_id, "ServerLimitSetID":512 if index % 5 == 0 and step == 0 else 0, "IsAwaken":index == 7 and step == 1, "DummyData":false},
				"source_card_availability":{"ServerLimitSetID":0, "StartDateTimeID":0, "EndDateTimeID":0}})
		collections.append({"id":"base508:collection:%d" % index, "name":"묶음 %d" % index, "category":category, "grade":"영웅", "source_grade":{"ID":4, "Name":"Hero"}, "requirements":members,
			"effects":[_effect(index, "HPPlus", index + 1, "max_hp")], "raw_effects":"HP", "server_note":"", "source":{"snapshot":"patch523", "url":"u%d" % index, "table_sha256":"00"},
			"source_original":{"ID":index, "ServerLimitSetID":522 if index % 4 == 0 else 0, "GradeID":4, "Name":"n"}, "source_deck":{"ID":decks[category]}})
	return [{"schema_version":1, "source_snapshot":"patch523", "collections":collections,
		"source_server_limits":[{"ID":1, "ServerLimitSetID":512, "ServiceRegionCode":"KR", "WorldNo":1}, {"ID":2, "ServerLimitSetID":522, "ServiceRegionCode":"TW", "WorldNo":1}]}, catalog]

## A full row without what the trimmed one leaves out.
static func _expected_row(full: Dictionary) -> Dictionary:
	var row: Dictionary = full.duplicate(true)
	for field: String in UNREAD_ROW: row.erase(field)
	row.source.erase("table_sha256")
	for field: String in row.source_original.keys():
		if field not in ["ID", "ServerLimitSetID"]: row.source_original.erase(field)
	for requirement: Dictionary in row.requirements:
		for field: String in UNREAD_REQUIREMENT: requirement.erase(field)
		for field: String in requirement.source_original.keys():
			if field not in ["BuffCardID", "ServerLimitSetID"]: requirement.source_original.erase(field)
	for effect: Dictionary in row.effects: effect.source_original.erase("link")
	return row

func _compare_collections(data: Dictionary, catalog: Dictionary, label: String) -> void:
	var before: int = hash(data)
	var slim: RefCounted = RULES.new()
	var full: RefCounted = RULES.new()
	check(RULES.slim_rows and slim.configure(data, catalog), label + ": trimmed rows configure: " + slim.error)
	RULES.slim_rows = false
	check(full.configure(data, catalog), label + ": full rows configure: " + full.error)
	RULES.slim_rows = true
	check(hash(data) == before, label + ": the input stays whole")
	check(slim.availability == full.availability and slim.definitions.size() == full.definitions.size() and not slim.definitions.is_empty(), label + ": the same rows and problems")
	var wrong: Array = []
	for index: int in full.definitions.size():
		var expected: Dictionary = _expected_row(full.definitions[index])
		if var_to_bytes(expected) != var_to_bytes(slim.definitions[index]): wrong.append(full.definitions[index].id)
		for at: int in full.definitions[index].effects.size():
			var old: Dictionary = full.definitions[index].effects[at]
			var new: Dictionary = slim.definitions[index].effects[at]
			if PRESENTATION.effect_identity(old) != PRESENTATION.effect_identity(new) or PRESENTATION.interval_description(old) != PRESENTATION.interval_description(new) \
				or RULES.interval_supported(old) != RULES.interval_supported(new) or RULES.local_damp_supported(old) != RULES.local_damp_supported(new) \
				or RULES.interval_effects(old, 40, 100) != RULES.interval_effects(new, 40, 100): wrong.append(old.label)
	check(wrong.is_empty(), label + ": every other field, in its order, and every shown text: " + str(wrong.slice(0, 5)))
	var bindings: Dictionary = {}
	var earned: Dictionary = {}
	for category: String in CARDS.CATEGORIES:
		earned[category] = {}
		for record: Dictionary in catalog[category]:
			var identity: String = CARDS.card_id(record)
			earned[category][identity] = true
			if slim.native_option_bindings.has(identity): bindings[identity] = {"group_id":slim.native_option_bindings[identity].group_id, "card_id":slim.native_option_bindings[identity].card_id, "eligible":true}
	check(slim.native_option_bindings == full.native_option_bindings, label + ": the same awakening slots")
	var rng := RandomNumberGenerator.new()
	rng.seed = 523
	var completed: int = 0
	for turn: int in 6:
		var owned: Dictionary = {}
		for category: String in CARDS.CATEGORIES:
			owned[category] = {}
			for identity: String in earned[category]:
				if turn == 0 or turn < 5 and rng.randf() < 0.8: owned[category][identity] = true
		for context: Dictionary in [{}, {"source_snapshot":"patch523", "ServiceRegionCode":"KR", "WorldNo":1}, {"source_snapshot":"patch523", "ServiceRegionCode":"TW", "WorldNo":1}]:
			var state: Dictionary = {"owned":owned, "source_server_context":context, "source_option_awakening":{"source_snapshot":"base508", "kind":"BuffCardOptionAwakenGroup.SlotIndex1", "earned":earned if turn % 2 == 0 else {}, "bindings":bindings}}
			var new: Dictionary = slim.derive(state)
			var old: Dictionary = full.derive(state)
			completed += new.completed.size()
			if new.totals != old.totals or new.completed != old.completed: check(false, label + ": totals of turn %d" % turn)
			for index: int in old.rows.size():
				var a: Dictionary = old.rows[index]
				var b: Dictionary = new.rows[index]
				if [a.met_count, a.conditions_met, a.problems, a.available, a.completed, a.get("server_evaluations"), a.requirements.map(func(row: Dictionary) -> Array: return [row.met, row.get("awakening_source")])] \
					!= [b.met_count, b.conditions_met, b.problems, b.available, b.completed, b.get("server_evaluations"), b.requirements.map(func(row: Dictionary) -> Array: return [row.met, row.get("awakening_source")])]: check(false, label + ": %s in turn %d" % [a.id, turn])
	check(completed > 0, label + ": %d completed collections" % completed)

func collections_synthetic() -> void:
	var built: Array = _collection_data()
	_compare_collections(built[0], built[1], "synthetic collections")

func collections_real(catalog: Dictionary) -> void:
	var data: Dictionary = PROJECTION.new().build(catalog)
	if check(not data.is_empty(), "the original collections are read"): _compare_collections(data, catalog, "original collections")

## ---------------------------------------------------------- option awakening

func options_synthetic() -> void:
	var source: Dictionary = {"id":"a", "stats":{"hpFlat":1}, "mapping":"m", "source_available":true, "source_input_identity":{"a":1}, "source_server_limits":[{"ID":1}],
		"native_source":{"card":{"ID":1}, "source_input_identity":{"a":1}, "effects":[], "limits":[1, 0]}}
	var before: int = hash(source)
	check(OPTIONS._kept(source) == {"id":"a", "stats":{"hpFlat":1}, "native_source":{"card":{"ID":1}, "effects":[], "limits":[1, 0]}} and hash(source) == before, "a definition without what only its builder reads")
	check(OPTIONS._kept({"id":"b"}) == {"id":"b"}, "a local definition stays as it is")
	var data: Dictionary = json("res://data/cards/option_awakening_cards.json")
	var settings: Dictionary = json("res://data/cards/option_awakening_policy.json")
	data.cards = []
	data.native_mode = true
	data.native_server_limits = [{"ID":1, "ServerLimitSetID":990772, "ServiceRegionCode":"KR", "WorldNo":1}]
	data.patch523_server_limits = []
	var catalog: Dictionary = {}
	for category: String in OPTIONS.CATEGORIES:
		var rate: float = float(data.provenance.sources[category].success_probabilities.filter(func(row: Dictionary) -> bool: return row.rarity == "전설")[0].probability_percent)
		catalog[category] = []
		for number: int in [1, 2]:
			var card: Dictionary = {"ID":number, "BuffCardDeckID":{"변신":1, "마법인형":2, "성물":98}[category], "GradeID":5, "StartDateTimeID":0, "EndDateTimeID":0}
			var row: Dictionary = {"category":category, "id":"source:m523:9:%d" % number, "expected_name":"시험%d" % number, "grade":"전설", "stats":{}, "mapping":"m", "source_available":true,
				"bonus_options":[], "applied_options":[], "pending_options":[], "source_server_limits":data.native_server_limits.duplicate(true),
				"native_source":{"available":true, "card":card, "group":{"ID":number, "SlotIndex":1, "AwakenProbability":int(round(rate * 100.0)) * 100}, "effects":[], "limits":[990772, 0], "slot_snapshot":"patch523", "secondary_groups":[]}}
			data.cards.append(row)
			var original: Dictionary = card.duplicate()
			if number == 2: original.GradeID = 6
			catalog[category].append({"name":row.expected_name, "grade":"전설", "sourceId":"m523:9:%d" % number, "source_original_card":original})
	_compare_options(data, settings, catalog, "synthetic options")

func _compare_options(data: Dictionary, settings: Dictionary, catalog: Dictionary, label: String) -> void:
	var before: int = hash(data.cards)
	var core: RefCounted = OPTIONS.new()
	if not check(core.configure(data, settings, catalog), label + ": configured: " + core.problem): return
	check(hash(data.cards) == before, label + ": the input stays whole")
	core.source_server_context = {"source_snapshot":"patch523", "ServiceRegionCode":"KR", "WorldNo":1}
	var wrong: Array = []
	var shared: int = 0
	var count: int = 0
	for full: Dictionary in data.cards:
		if not core.definitions[full.category].has(full.id): continue
		count += 1
		var expected: Dictionary = full.duplicate(true)
		for field: String in UNREAD_DEFINITION: expected.erase(field)
		expected.native_source.erase("source_input_identity")
		var given: Dictionary = core.definition(full.category, full.id)
		if var_to_bytes(given) != var_to_bytes(expected) or STATUS.binding(given) != STATUS.binding(full) or ECONOMY.rule(given) != ECONOMY.rule(full): wrong.append(full.id)
		var original: Variant = core.catalog[full.category][full.id].get("source_original_card")
		var same: bool = is_same(core.definitions[full.category][full.id].native_source.card, original)
		if same: shared += 1
		if same != (original == full.native_source.card): wrong.append("shared " + full.id)
	check(wrong.is_empty() and count == data.cards.size() - core.unavailable.size(), label + ": every definition but the unread fields, in order: " + str(wrong.slice(0, 5)))
	check(shared > 0, label + ": %d of %d cards are the catalog's own rows" % [shared, count])

func options_real(catalog: Dictionary) -> void:
	_compare_options(ADAPTER.adapt(json("res://data/cards/option_awakening_cards.json"), catalog), json("res://data/cards/option_awakening_policy.json"), catalog, "original options")

## ------------------------------------------------------------ skill awakening

func skills_synthetic() -> void:
	var core: RefCounted = SKILLS.new()
	check(not core.data.has("cards") and not core.data.has("tables") and not core.data.has("source_server_limits") and core.data.books is Array and core.data.spells is Dictionary, "books and spells stay")
	var archive: Dictionary = {"source_sha256":"00"}
	core.cards = {"source:m523:1:1":{"source_card":{"ID":1, "GradeID":4}, "source_definition_archive":archive.duplicate()}, "source:m523:1:2":{"source_card":{"ID":2, "GradeID":4}}, "source:m523:1:3":{"source_card":{"ID":3, "GradeID":4}}}
	var before: PackedByteArray = var_to_bytes(core.cards)
	var catalog: Dictionary = {"변신":[{"sourceId":"m523:1:1", "source_original_card":{"ID":1, "GradeID":4}, "source_definition_archive":archive}, {"sourceId":"m523:1:2", "source_original_card":{"ID":2, "GradeID":5}},
		{"sourceId":"m523:1:3", "source_original_card":{"GradeID":4, "ID":3}}, {"sourceId":"m523:1:4"}]}
	core.share_source_cards(catalog)
	check(var_to_bytes(core.cards) == before, "shared rows read the same")
	check(is_same(core.cards["source:m523:1:1"].source_card, catalog["변신"][0].source_original_card) and is_same(core.cards["source:m523:1:1"].source_definition_archive, archive), "an equal row is the record's own")
	check(not is_same(core.cards["source:m523:1:2"].source_card, catalog["변신"][1].source_original_card) and core.cards["source:m523:1:3"].source_card.keys() == ["ID", "GradeID"], "another row or another order is not")

func skills_real(catalog: Dictionary) -> void:
	var full: Dictionary = SKILL_INPUT.build(catalog)
	var core: RefCounted = SKILLS.new()
	check(var_to_bytes(core.cards) == var_to_bytes(full.cards) and core.cards.size() > 600, "the builder's cards: %d" % core.cards.size())
	core.share_source_cards(catalog)
	check(var_to_bytes(core.cards) == var_to_bytes(full.cards), "and the same after sharing")
	var shared: int = core.cards.keys().filter(func(id: String) -> bool:
		return catalog[core.cards[id].category].any(func(record: Dictionary) -> bool: return is_same(record.source_original_card, core.cards[id].source_card))).size()
	check(shared == core.cards.size(), "%d of %d cards are the catalog's own rows" % [shared, core.cards.size()])
	check(core.data.books == full.books and core.data.spells == full.spells and core.data.unknown_rules == full.unknown_rules, "books and spells")
	var wrong: Array = []
	var levels: int = 0
	for id: String in full.cards:
		var raw: Dictionary = full.cards[id].source_card
		for level: int in [1, 7, 20]:
			var profile: Dictionary = core.profile(id, level)
			if profile.is_empty(): continue
			levels += 1
			if not full.tables.BuffCardSkillAwakenStatPerLevel.has(profile.hp_row) or not full.tables.BuffCardSkillAwakenSkillInvokeProb.has(profile.invoke) or not full.tables.BuffCardSkillAwakenExp.has(profile.experience_row) \
				or int(profile.hp_row.MagicDollAwakenStatID) != int(raw.MagicDollAwakenStatID) or int(profile.experience_row.Level) != level or int(profile.invoke.GradeID) != int(raw.GradeID): wrong.append(id)
	check(wrong.is_empty() and levels > 300, "%d level profiles are the tables' rows: %s" % [levels, str(wrong.slice(0, 5))])
