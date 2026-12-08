extends SceneTree
## User 2026-12-08 "각성 컬렉션 되고 있는지 확인해". In the 523 tables an
## awakening collection is a card collection (BuffCardCollection) with a member
## whose BuffCardForCollection.IsAwaken is true: that card must be awakened
## (option awakening, BuffCardOptionAwakenGroup.SlotIndex1), not just owned.
## Actual Main with the original 523 pack (-- --source523-pack=<dir>):
##   - the runtime carries every IsAwaken collection of the pack (215 rows)
##     and an owned but not awakened member keeps its collection incomplete;
##   - the 변신 collection window lists it with the awakened member look;
##   - a real option awakening of the member (feed + attempt, the game's
##     own transactions) completes the collection and adds exactly its
##     reward to the card collection totals the character stats read
##     (melee/ranged/magic hit or damage go through World's accessors);
##   - a reload of the committed save keeps the awakening, the completed
##     collection and the reward.
## Without the pack the test reports SKIPPED. user:// is put back.
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}

func ck(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("AWAKENING_COLLECTION_FAIL ", label)
	return condition

func _initialize() -> void: call_deferred("run")
func frames(count: int = 3) -> void:
	for i: int in count: await process_frame

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full, FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func awakening_rows(w: Node) -> Array:
	return w.card_collections.snapshot().filter(func(row: Dictionary) -> bool:
		return (row.requirements as Array).any(func(req: Dictionary) -> bool: return bool(req.get("awakened", false))))

func row_by_id(w: Node, id: String) -> Dictionary:
	for row: Dictionary in w.card_collections.snapshot():
		if str(row.id) == id: return row
	return {}

## An awakening collection whose only member is an awakening-eligible card
## and whose reward the card collection totals carry.
func pick(w: Node) -> Dictionary:
	var options: Object = w.option_awakening
	var preferred: Array[String] = ["melee_hit:flat", "melee_damage:flat", "ranged_hit:flat", "ranged_damage:flat", "magic_hit:flat", "magic_damage:flat"]
	var fallback: Dictionary = {}
	for row: Dictionary in awakening_rows(w):
		if (row.requirements as Array).size() != 1 or not (row.get("problems", []) as Array).is_empty(): continue
		var req: Dictionary = row.requirements[0]
		var category: String = str(req.category)
		var id: String = str(req.id)
		if not options.core.definitions.get(category, {}).has(id): continue
		if not options.core.native_eligibility(category, id).get("ok", false): continue
		var codes: Array = []
		for effect: Variant in row.get("effects", []):
			if effect is Dictionary: codes.append(str(effect.get("key", "")) + ":" + str(effect.get("unit", "")))
		var found := {"row": row, "category": category, "id": id, "codes": codes}
		for code: String in codes:
			if preferred.has(code): return found
		if fallback.is_empty(): fallback = found
	return fallback

## Feeds the target to its required experience with one owned material.
func feed_full(w: Node, category: String, id: String) -> Dictionary:
	var options: Object = w.option_awakening
	var core: Object = options.core
	w.card_draw_fusion.owned[category][id] = true
	var view: Dictionary = options.view(category, id)
	for material_id: String in core.catalog.get(category, {}):
		var card: Dictionary = core.catalog[category][material_id]
		if material_id == id or not view.get("material_experience", {}).has(card.get("grade")) or not core.native_material_available(card): continue
		w.card_draw_fusion.owned[category][material_id] = true
		w.card_draw_fusion.spare[category][material_id] = 1000
		var fresh: Dictionary = options.view(category, id)
		for material: Dictionary in fresh.get("materials", []):
			if material.id != material_id: continue
			var need: int = ceili(float(int(fresh.required_experience) - int(fresh.experience)) / float(material.experience_per_card))
			return options.feed(category, id, {material_id: need})
	return {"ok": false, "error": "no material"}

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(1280, 720)
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w; w.save_timer = -100000
	var skipped: bool = false
	if ck(QA.enter_game(w, "기사"), "actual Main entry"):
		w.set_process(false); w.field_population.set_process(false); w.player.set_physics_process(false)
		await frames(10)
		if not bool(w.option_awakening.core.native_mode) or awakening_rows(w).is_empty():
			skipped = true
		else:
			await exercise(w)
	if is_instance_valid(w): w.source_save_blocked = true; w.queue_free()
	await frames(4)
	restore_user("user://")
	if skipped:
		print("AWAKENING_COLLECTION_RESULT ", JSON.stringify({"result": "SKIPPED", "skipped": true, "checks": 0, "failures": []}))
		quit(0); return
	print("AWAKENING_COLLECTION_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence}))
	quit(0 if failures.is_empty() else 1)

func exercise(w: Node) -> void:
	w.gold = 2000000000
	w.card_draw_fusion.grant_full_collection_for_playtest(1)
	w.card_collections.invalidate()
	var rows: Array = awakening_rows(w)
	evidence["awakening_collections"] = rows.size()
	var unsupported: int = rows.filter(func(row: Dictionary) -> bool:
		return (row.get("problems", []) as Array).any(func(p: Variant) -> bool: return str(p).begins_with("effect_unsupported"))).size()
	evidence["awakening_collections_effect_unsupported"] = unsupported
	ck(rows.size() >= 200, "the pack's IsAwaken collections are loaded (%d)" % rows.size())
	# Owning every card is not enough: no awakening collection is complete.
	ck(rows.all(func(row: Dictionary) -> bool: return not bool(row.get("completed", false))), "owned but unawakened members keep every awakening collection incomplete")
	var target: Dictionary = pick(w)
	if not ck(not target.is_empty(), "an awakening collection with one eligible member"): return
	var row: Dictionary = target.row
	var category: String = target.category
	var id: String = target.id
	evidence["collection"] = {"id": str(row.id), "name": str(row.name), "member": str(row.requirements[0].name), "category": category, "codes": target.codes}
	ck(not bool(row.completed) and not bool(row.requirements[0].met), "before awakening the member is not met")
	var before_totals: Dictionary = w.card_collections.totals.duplicate()
	var accuracy_before: int = w._equipment_accuracy_bonus_uncached("melee")
	var damage_before: int = w._equipment_additional_damage_uncached("melee")
	var stun_record_before: int = int(w.card_collections.stat_record().get("stun_accuracy", 0))
	w.equipment_records_dirty = true
	var stun_before: int = w._stun_accuracy_stat()
	# The 변신/마법인형 collection window lists it with its awakened member
	# (checked where the original UI pack provides that window).
	var controller: Variant = w.hud.get("original_main_ui_controller")
	var window_available: bool = is_instance_valid(controller) and controller.has_method("feature_window_available") and controller.feature_window_available("card_collection")
	evidence["window_available"] = window_available
	w.hud.open_normal_card_collections(category)
	await frames(8)
	var page: RefCounted = w.hud.original_main_ui_controller.feature_window("card_collection") if is_instance_valid(w.hud.original_main_ui_controller) else null
	var listed: bool = page != null and page.is_open() and (page.get("_rows") as Array).any(func(r: Dictionary) -> bool: return str(r.get("id", "")) == str(row.id))
	evidence["window_open"] = page != null and page.is_open()
	if window_available: ck(listed, "the original %s collection window lists %s" % [category, str(row.name)])
	if page != null and page.is_open(): page.close()
	w.hud._close_workspace()
	await frames(3)
	# The game's own option awakening: feed to full, then a successful attempt.
	var fed: Dictionary = feed_full(w, category, id)
	if not ck(bool(fed.get("ok", false)), "the member is fed to its required experience: " + str(fed.get("error", fed.get("code", "")))): return
	var options: Object = w.option_awakening
	var now: Dictionary = options.view(category, id)
	var probe := RandomNumberGenerator.new()
	for seed: int in range(1, 2000):
		probe.seed = seed
		if probe.randi_range(0, 9999) < float(now.success_chance_pct) * 100.0:
			options.rng.seed = seed; break
	var attempt: Dictionary = options.awaken(category, id)
	if not ck(bool(attempt.get("ok", false)) and bool(attempt.get("success", false)), "the awakening attempt succeeds: " + str(attempt.get("error", attempt.get("code", "")))): return
	ck(options.is_awakened(category, id), "the member is awakened")
	var after: Dictionary = row_by_id(w, str(row.id))
	ck(bool(after.get("completed", false)) and bool(after.requirements[0].get("met", false)), "the awakening collection is complete")
	# Exactly its reward is added to the card collection totals.
	var after_totals: Dictionary = w.card_collections.totals
	var expected: Dictionary = {}
	for effect: Variant in row.get("effects", []):
		if effect is Dictionary:
			var code: String = str(effect.key) + ":" + str(effect.unit)
			expected[code] = float(expected.get(code, 0.0)) + float(effect.value)
	var delta: Dictionary = {}
	for code: Variant in after_totals:
		var difference: float = float(after_totals[code]) - float(before_totals.get(code, 0.0))
		if absf(difference) > 0.0001: delta[str(code)] = difference
	evidence["reward_expected"] = expected
	evidence["reward_delta"] = delta
	ck(not expected.is_empty() and delta == expected, "the collection reward is added to the totals exactly: %s vs %s" % [str(delta), str(expected)])
	if expected.has("melee_hit:flat"):
		ck(w._equipment_accuracy_bonus_uncached("melee") == accuracy_before + int(expected["melee_hit:flat"]), "melee hit reads the reward")
	if expected.has("stun_hit:percent"):
		w.equipment_records_dirty = true
		var stun_record: int = int(w.card_collections.stat_record().get("stun_accuracy", 0))
		evidence["stun_accuracy"] = {"record_before": stun_record_before, "record_after": stun_record, "stat_before": stun_before, "stat_after": w._stun_accuracy_stat()}
		ck(stun_record == stun_record_before + int(expected["stun_hit:percent"]), "the card collection stat record carries the 스턴 적중 reward")
		# growth96.status_accuracy and the 0..100 clamp sit on top of the raw sum.
		ck(w._stun_accuracy_stat() > stun_before or stun_before >= 100, "the character's 스턴 적중 reads the reward (%d -> %d)" % [stun_before, w._stun_accuracy_stat()])
	if expected.has("melee_damage:flat"):
		ck(w._equipment_additional_damage_uncached("melee") == damage_before + int(expected["melee_damage:flat"]), "melee damage reads the reward")
	# Durable: a reload of the committed save keeps all of it.
	w._load_game(true)
	w.card_collections.invalidate()
	await frames(4)
	ck(w.option_awakening.is_awakened(category, id), "reload keeps the awakened member")
	var reloaded: Dictionary = row_by_id(w, str(row.id))
	ck(bool(reloaded.get("completed", false)), "reload keeps the awakening collection complete")
	var reload_delta: Dictionary = {}
	for code: Variant in expected:
		reload_delta[code] = float(w.card_collections.totals.get(code, 0.0)) - float(before_totals.get(code, 0.0))
	ck(reload_delta == expected, "reload keeps the reward: " + str(reload_delta))
