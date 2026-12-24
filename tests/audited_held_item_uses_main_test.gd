extends "res://tests/eva_auto_potion523_main_test.gd"

const WISDOM := 245748
const SLOTS = preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
const IMAGES = preload("res://scripts/ui/source523_image_assets.gd")
const BOOK = preload("res://scripts/loot/patch523_skill_book.gd")
const USE = preload("res://scripts/loot/patch523_item_use.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const GRAVITY = preload("res://scripts/skills/elven_gravity523.gd")
const SKILL_IMAGES = preload("res://scripts/ui/source523_skill_buff_images.gd")
const GRAVITY_LEGACY_BOOK := 131031
const STARTER_BOOKS := [260, 267, 269, 281]
# 5831 (글로잉 오라 1단계) teaches its own original spell since the clan
# merchant books (clan_book_spells523.gd, decision 2026-12-10 option (b)).
const CLAN_AURA_BOOK := 5831
const CLAN_AURA_SKILL := "m523:spell:377"
# 131171 (컨트롤 오라) was held here until its spell was bound on 2026-12-23
# (1943913a); every book of the list is learned now.
const EXECUTION_HOLDS: Array[int] = []
const BOOK_IDS := [
	259, 260, 263, 267, 269, 279, 281, 342, 364, 372, 948, 953, 957, 2512, 5591, 5621, 5651, 5661,
	5671, 5681, 5691, 5701, 5711, 5721, 5731, 5741, 5791, 5821, 5831, 5851, 5861, 5871,
	31413, 31423, 31433, 31443, 31733, 75354, 75364, 75374, 75394, 98434, 99174, 110754, 110794, 113812,
	116072, 116082, 116092, 116102, 116112, 116122, 117631, 119123, 123242, 123422, 123432, 124292, 124302,
	125623, 128453, 131031, 131171, 131251, 131301, 138071, 138091, 138111, 138131, 138151, 138211, 138271,
	138411, 152192, 152742, 157701, 157711, 157721, 157731, 157741, 157751, 157761, 157781, 157791, 157811, 159531,
]
var book_outcomes: Dictionary = {}
var checked_book_failure: bool = false


func run() -> void:
	var args := OS.get_cmdline_user_args()
	check(EVA.ITEMS.get(WISDOM, {}).get("potion") == EVA.GREATER_POTION and WISDOM not in EVA.GROWTH_ITEMS, \
		"Wisdom is an additional held source item for the existing permission")
	check(EVA.registration_target(WISDOM, {}) == 0, "Wisdom always requires ready source proof")
	check(GRAVITY.record({}).is_empty(), "a passive is unavailable without its original profile")
	if "--runtime" in args and check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") \
			and not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "fresh isolated Main save"):
		root.size = Vector2i(2048, 919)
		if "--books-only" not in args: await _exercise_wisdom()
		if "--wisdom-only" not in args: await _exercise_books()
		if is_instance_valid(world):
			world.queue_free()
			await process_frame
	ACCOUNT.session.clear()
	print("AUDITED_HELD_USES_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "book_outcomes":book_outcomes}, "--runtime" in args, "Wisdom and skill books on actual Main with original definitions and item images", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)


## Every save carries the wall-clock second of the jade grail
## (unconfirmed523 latest_at), so two saves of one state differ once a second
## has passed. Hold that clock: the file hashes compare the state alone.
func start_main(name_value: String = "") -> bool:
	if not await super.start_main(name_value): return false
	world.unconfirmed523.test_now = int(Time.get_unix_time_from_system())
	return true


func bag_use(reference: String) -> bool:
	hud.pointer_transfer.reset_tap_history()
	hud.original_main_ui_controller.close_item_tooltip()
	return await super.bag_use(reference)


func _icon(reference: String, id: int) -> bool:
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	var hit: Dictionary = view._hits.get(reference, {})
	var slot: Node2D = hit.get("native_slot_scene")
	if not is_instance_valid(slot): return false
	var icon: Node2D = slot.source_nodes.get(SLOTS.ICON)
	if not is_instance_valid(icon) or not icon.is_visible_in_tree(): return false
	var raw: Dictionary = SOURCE.row("ItemClass", id)
	var supplied: Dictionary = IMAGES.describe_item_class(id)
	var sprite: Sprite2D = icon.get_meta("source_sprite")
	var bound: Dictionary = icon.get_meta("source523_original_asset", {})
	var source: Dictionary = supplied.get("provenance", {})
	var admitted: Dictionary = bound.get("provenance", {})
	var sha: String = str(source.get("member", {}).get("sha256", ""))
	return sprite.texture is Texture2D and sprite.texture == hit.get("texture") and bound.get("original_bytes_unchanged", false) \
		and source.get("icon_id") == raw.IconID and admitted.get("icon_id") == raw.IconID and admitted.get("path") == source.get("path") \
		and sha.length() == 64 and admitted.get("member", {}).get("sha256") == sha


func _exercise_wisdom() -> void:
	if not check(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA and IMAGES.selection_status().get("ready",false), \
			"verified installed original definitions and images"): return
	if not await start_main(): return
	world._clear_drops()
	world._clear_monsters()
	world.inventory = {}
	world.item_instances = {}
	world.equipped_items = world._empty_equipment_slots()
	world.quickslots = []
	world._normalize_quickslots()
	world.level = 90
	world.hp = 1
	var grants: Array = []
	for id: int in [WISDOM, EVA.VOW, EVA.ADVANCED_POTION, EVA.GREATER_POTION, 4241]:
		grants.append({"item_class_id":id, "amount":2, "bless_raw":1, "enchant":0})
	if not check(INV.commit(world, grants, {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), \
			"disposable fixture issues exact physical stock"): return
	var wisdom: String = ref_for(WISDOM)
	var vow: String = ref_for(EVA.VOW)
	var greater: String = ref_for(EVA.GREATER_POTION)
	if not check(not wisdom.is_empty() and not vow.is_empty() and not greater.is_empty(), "three physical references"): return
	var source: Dictionary = world.source_item_definition(WISDOM)
	var original: Dictionary = source.original_item
	var profile: Dictionary = STACK.profile(source.native_record)
	var before: String = FileAccess.get_sha256(world.save_path())
	hud.refresh_inventory(world.inventory)
	await bag_use(wisdom)
	check(_icon(wisdom, WISDOM), "the live bag binds original ItemClass IconID 85238")
	check(original.LevelLimitMin == 91 and original.IconID == 85238 and EVA.registration_target(WISDOM, source) == EVA.GREATER_POTION \
		and profile.get("kind") == "eva_auto_potion_unlock", "verified same original permanent BuffClass and greater potion target as Vow")
	var altered: Dictionary = source.duplicate(true)
	altered.original_item.LevelLimitMin = 90
	check(EVA.registration_target(WISDOM, altered) == 0, "altering the original eligibility fails the source proof")
	check(hud.message_label.text.contains("레벨 조건") and quantity(wisdom) == 2 \
		and FileAccess.get_sha256(world.save_path()) == before, "level 90 preserves exact stock and file")
	if not await _legacy_wisdom(wisdom): return
	world.level = 91
	var other_potions: Array[bool] = [_potion_auto(EVA.ADVANCED_POTION), _potion_auto(4241)]
	var slot: int = hud.quickslot_index(5)
	hud.quickslot_assignment_requested.emit(slot, "item", greater)
	await pull_down(5)
	check(not world.quickslots[slot].auto, "greater potion AUTO starts locked")
	if not check(world._save_game(true) == OK, "stock and quickslot written before injected failure"): return
	before = FileAccess.get_sha256(world.save_path())
	var rng: int = world.rng.state
	world.equipment_collections.test_save_writer = reject_write
	await bag_use(wisdom)
	world.equipment_collections.test_save_writer = Callable()
	check(staged_write.get(EVA.SAVE_KEY) == EVA.GREATER_BIT and quantity(wisdom) == 2 and world.eva_auto_potion_unlocks == 0 \
		and FileAccess.get_sha256(world.save_path()) == before and world.rng.state == rng, "save rejection keeps input, permission, RNG and file")
	await bag_use(wisdom)
	check(quantity(wisdom) == 1 and quantity(vow) == 2 and world.hp == 1 and world.rng.state == rng \
		and disk().get(EVA.SAVE_KEY) == EVA.GREATER_BIT, "one unit buys only the greater potion permission and does not heal")
	before = FileAccess.get_sha256(world.save_path())
	await bag_use(vow)
	# The screen shows the original 523 sentence for the owner's "이미 ..."
	# reason since #1103 (2026-11-30, use_refusal_text.gd).
	check(quantity(vow) == 2 and hud.message_label.text == REFUSAL.item(DUPLICATE_REASON) \
		and FileAccess.get_sha256(world.save_path()) == before, "the Vow's same buff cannot charge again")
	await bag_use(wisdom)
	check(quantity(wisdom) == 1 and hud.message_label.text == REFUSAL.item(DUPLICATE_REASON) \
		and FileAccess.get_sha256(world.save_path()) == before, "duplicate Wisdom preserves the unit and durable state")
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	check(world.eva_auto_potion_unlocks == EVA.GREATER_BIT and quantity(wisdom) == 1 and quantity(vow) == 2, \
		"permission and both original stacks survive reconnect")
	await pull_down(5)
	check(world.quickslots[slot].auto, "actual quickslot gesture now permits exact greater potion")
	check(not other_potions[0] and other_potions == [_potion_auto(EVA.ADVANCED_POTION), _potion_auto(4241)], \
		"advanced and unrelated HP potion permissions retain their own policy")
	verify_existing_hp_rule(greater)


func _potion_auto(id: int) -> bool:
	var reference: String = ref_for(id)
	return not reference.is_empty() and world._quickslot_auto_allowed({"kind":"item", \
		"id":reference.get_slice("@@@", 0), "instance_id":reference.get_slice("@@@", 1)})


func _legacy_wisdom(reference: String) -> bool:
	var saved: Dictionary = disk()
	var old: Dictionary = saved.duplicate(true)
	old.item_instances.erase(reference.get_slice("@@@", 1))
	old.level = 91
	if not check(WRITER.write(world.save_path(), old) == OK, "prepare old exact ID-bearing stock"): return false
	world._load_game(true)
	var name: String = reference.get_slice("@@@", 0)
	if await bag_use(name):
		check(quantity(name) == 1 and ref_for(WISDOM).is_empty() and disk().get(EVA.SAVE_KEY) == EVA.GREATER_BIT, \
			"old ID-bearing stock uses the same atomic permission without issuing a new physical item")
	if not check(WRITER.write(world.save_path(), saved) == OK, "restore the disposable physical fixture"): return false
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	return check(quantity(reference) == 2 and world.eva_auto_potion_unlocks == 0, "physical test stock restored distinctly")


func _touch_book(reference: String, id: int) -> bool:
	if not hud.original_inventory_is_open():
		hud.toggle_inventory()
		await process_frame
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	var control: Control
	hud.original_inventory_scroll_by(4096.0)
	for attempt: int in range(36):
		control = view._hits.get(reference, {}).get("control")
		if is_instance_valid(control) and hud.original_inventory_hit_at(center(control)).get("reference") == reference: break
		control = null
		hud.original_inventory_scroll_by(-164.0)
		await process_frame
	if not check(is_instance_valid(control), "actual bag hit #%d" % id): return false
	check(_icon(reference, id), "the actual bag displays the original icon #%d" % id)
	hud.original_main_ui_controller.close_item_tooltip()
	hud.pointer_transfer.reset_tap_history()
	hud.lineage_inventory_ui.disarm_item_action()
	var point := center(control)
	touch(point, true)
	touch(point, false)
	check(hud.lineage_inventory_ui.item_action_label(reference) == "사용", "touch arms the physical book #%d" % id)
	touch(point, true)
	touch(point, false)
	await process_frame
	return true


func _book_job(spec: Dictionary, skill: Dictionary, item: Dictionary) -> String:
	var class_ids: Dictionary = world.original_skills.catalog.source523.bindings.get("class_ids", {})
	var item_classes: Array = FIELDS.field(item, "source_class_names", [])
	for job: String in ["기사", "마법사", "요정", "군주", "다크엘프", "총사", "투사", "암흑기사", "신성검사", "광전사", "사신", "뇌신", "마검사"]:
		if not item_classes.is_empty() and job not in item_classes: continue
		if not skill.is_empty() and job not in skill.get("classes", [skill.get("class")]): continue
		for row: Dictionary in spec.get("source_learn_limits", []):
			if row.ClassID == class_ids.get(job, -1) and not row.IsTutorialSpell and row.LimitBuffCardID == 0 \
					and row.CharacterPolymorphGradeID == 0 and row.CharacterMinLevel <= 100: return job
	return ""


func _exercise_books() -> void:
	if not is_instance_valid(world) and not await start_main(): return
	var catalog: Object = world.original_skills.catalog
	var host: Object = catalog.source523
	if not check(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA and IMAGES.selection_status().get("ready", false) \
			and host.source_mode == "original_bound_profiles", "verified original definitions, image assets and learning profiles"): return
	world.level = 100
	world.con_stat = 1000
	world.hp = world._effective_max_hp()
	world._clear_drops()
	world._clear_monsters()
	for id: int in BOOK_IDS:
		await _exercise_book(id)
	check(book_outcomes.size() == BOOK_IDS.size() and checked_book_failure, "the complete 86-row group and actual writer rejection were exercised")
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	for id: int in BOOK_IDS:
		var result: Dictionary = book_outcomes.get(id, {})
		if result.get("outcome") == "learned":
			check(quantity(result.reference) == 0 and int(world.original_skills.catalog.learned.get(result.skill, 0)) == 1, \
				"reconnect retains debited stock and exact skill #%d" % id)
		elif result.get("outcome") == "already_learned":
			# The book was spent on a duplicate skill card (2026-11-30).
			check(quantity(result.reference) == 0 and int(result.card_copies) > 0 and world.skill_cards523.copies(int(result.card)) == int(result.card_copies) \
				and int(world.original_skills.catalog.learned.get(result.skill, 0)) > 0, "reconnect retains the debited book, its skill card and the skill #%d" % id)
		elif result.has("reference"):
			check(quantity(result.reference) == 1, "reconnect retains refused stock #%d" % id)


func _exercise_book(id: int) -> void:
	var definition: Dictionary = world.source_item_definition(id)
	var record: Dictionary = definition.get("native_record", {})
	var spec: Dictionary = STACK.profile(record).get("spec", {})
	var raw: Dictionary = definition.get("original_item", {})
	var twin: int = int(spec.get("twilight_legacy_book_of", 0))
	if not check(raw.get("ID") == id and twin > 0 and SOURCE.row("ItemClass", twin).get("Name") == raw.Name, \
			"exact original legacy book and existing compatibility link #%d" % id): return
	var catalog: Object = world.original_skills.catalog
	var identity: Dictionary = BOOK.resolve(catalog.source523, spec)
	var key: String = str(identity.get("local_skill_id", ""))
	var skill: Dictionary = {} if key.is_empty() else catalog.record_for(key)
	var job: String = _book_job(spec, skill, record)
	if not check(not job.is_empty(), "ordinary source class for #%d" % id): return
	world.job_class = job
	var conversion: RefCounted = world.spell_group_conversion
	if spec.get("source_spell_group_mastery_required", false) and conversion.members.has(int(spec.spell_class_id)):
		var group: int = int(conversion.members[int(spec.spell_class_id)].SpellGroupID)
		var school: String = str(conversion.ELEMENTS.get(conversion.groups.get(group, {}).get("Name", ""), ""))
		if job == "요정" and not school.is_empty(): catalog.schools[job] = school
	# Set only documented prerequisites in the disposable character fixture.
	var relation: Dictionary = catalog.relations.get(key, {})
	for required: String in relation.get("requires_skill", []):
		catalog.learned[required] = maxi(int(catalog.learned.get(required, 0)), int(relation.get("requires_skill_level", {}).get(required, 1)))
	var learned_before: int = int(catalog.learned.get(key, 0))
	if not check(INV.commit(world, [{"item_class_id":id, "amount":1, "bless_raw":1, "enchant":0}], \
			{"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), "exact physical skill book #%d" % id): return
	var reference: String = ref_for(id)
	if not check(not reference.is_empty() and quantity(reference) == 1, "one physical unit #%d" % id): return
	world._update_hud()
	hud.refresh_inventory(world.inventory)
	await process_frame
	var before: String = FileAccess.get_sha256(world.save_path())
	var rng: int = world.rng.state
	var capacity: int = world._carrying_capacity() if id == GRAVITY_LEGACY_BOOK else 0
	if id == GRAVITY_LEGACY_BOOK:
		world.level = 29
		await _touch_book(reference, id)
		check(quantity(reference) == 1 and hud.message_label.text.contains("레벨") and FileAccess.get_sha256(world.save_path()) == before, \
			"original elf ability requires level 30; refusal preserves the entire book")
		world.level = 100
		check(not catalog.buy_book(GRAVITY.SKILL) and not catalog.learn(GRAVITY.SKILL) and quantity(reference) == 1 \
			and int(catalog.learned.get(GRAVITY.SKILL, 0)) == 0 and FileAccess.get_sha256(world.save_path()) == before, \
			"the learn/purchase buttons cannot bypass a proved original book")
	var before_receipts: int = world.consumable_service.export_state().get("source_skill_book_receipts", []).size()
	var cards_before: int = world.skill_cards523.copies(int(spec.get("card_id", 0)))
	if not checked_book_failure and not skill.is_empty() and not skill.get("runtime_blocked", false) and learned_before == 0 \
			and USE.eligibility(world, record).is_empty() and BOOK.source_limit_problem(world, spec).is_empty() and catalog.reason(skill, true).is_empty():
		staged_write.clear()
		world.equipment_collections.test_save_writer = reject_write
		var reached: bool = await _touch_book(reference, id)
		world.equipment_collections.test_save_writer = Callable()
		checked_book_failure = check(reached and not staged_write.is_empty() and quantity(reference) == 1 \
			and int(catalog.learned.get(key, 0)) == 0 and world.rng.state == rng and FileAccess.get_sha256(world.save_path()) == before, \
			"failed book save preserves the stock, RNG, previous learned state and file #%d" % id)
		world._load_game(true)
		world.field_population.set_process(false)
		world.player.set_physics_process(false)
		await process_frame
	if not await _touch_book(reference, id): return
	var result: Dictionary = {"reference":reference, "skill":key, "spell":spec.spell_class_id, "twin":twin,
		"job":job, "name":raw.Name, "message":hud.message_label.text}
	var receipts: Array = world.consumable_service.export_state().get("source_skill_book_receipts", [])
	var card_id: int = int(spec.get("card_id", 0))
	if quantity(reference) == 0 and learned_before > 0:
		# 2026-11-30: the book of a skill already learned registers one more
		# copy of its skill card (원본 BuffCardDrawer, a duplicate card).
		result["outcome"] = "already_learned"
		result["card"] = card_id
		result["card_copies"] = world.skill_cards523.copies(card_id)
		check(int(catalog.learned.get(key, 0)) == learned_before and receipts.size() == before_receipts and world.skill_cards523.copies(card_id) == cards_before + 1 \
			and world.rng.state == rng and int(disk().get("skill_card523", {}).get("owned", {}).get(str(card_id), 0)) == cards_before + 1, \
			"a learned skill's book is one duplicate skill card, saved with its debit #%d" % id)
	elif quantity(reference) == 0:
		result["outcome"] = "learned"
		var last: Dictionary = receipts.back() if not receipts.is_empty() else {}
		var stored: Dictionary = disk()
		check(not key.is_empty() and learned_before == 0 and int(catalog.learned.get(key, 0)) == 1 and catalog.owned(skill) \
			and int(stored.get("original_skill_state", {}).get("learned", {}).get(key, 0)) == 1 \
			and not stored.get("inventory", {}).has(reference.get_slice("@@@", 0)) and world.rng.state == rng, \
			"actual bag learns and saves the exact spell and one debit #%d" % id)
		check(receipts.size() == before_receipts + 1 and last.get("item_class_id") == id and last.get("spell_class_id") == spec.spell_class_id \
			and last.get("input", {}).get("physical_id") == reference.get_slice("@@@", 1), "exact physical book and SpellClass saved together #%d" % id)
		if id == GRAVITY_LEGACY_BOOK:
			var icon: Dictionary = SKILL_IMAGES.describe_skill(skill)
			check(world._carrying_capacity() == capacity + 480 and icon.get("texture") is Texture2D \
				and icon.get("provenance", {}).get("icon_id") == 40781, "learned original Gravity applies +480 capacity and binds its original skill icon")
			check(int(last.get("skill_source_evidence", {}).get("held_source_passive_spell_id", 0)) == GRAVITY.SPELL, \
				"the original supplemental spell identity is written with the receipt")
	else:
		if key.is_empty(): result["outcome"] = "missing_spell_binding"
		elif skill.get("runtime_blocked", false): result["outcome"] = "held_spell_execution"
		elif learned_before > 0: result["outcome"] = "already_learned"
		else: result["outcome"] = "unresolved"
		check(quantity(reference) == 1 and int(catalog.learned.get(key, 0)) == learned_before and receipts.size() == before_receipts \
			and world.rng.state == rng and FileAccess.get_sha256(world.save_path()) == before, "refusal preserves full durable state #%d" % id)
	var expected: String = "learned"
	if id in STARTER_BOOKS: expected = "already_learned"
	elif id in EXECUTION_HOLDS: expected = "missing_spell_binding"
	if id == CLAN_AURA_BOOK: check(key == CLAN_AURA_SKILL, "the clan aura book teaches its own original spell: " + key)
	check(result.outcome == expected, "expected bag treatment #%d: %s" % [id, result.get("message", "")])
	book_outcomes[id] = result
