extends SceneTree
## source523_cash_packages reads a registered item's native record from the
## baked native item template instead of describing the original item again.
## On the actual Main with the installed 523 pack: for every item the shop box
## install reaches, native_equipment() and native_record() return the same
## record through the template as through the described definition, and a
## whole install binds the same shop rows (names and records) both ways.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const CP = preload("res://scripts/shop/source523_cash_packages.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("CASH_TEMPLATE_BASE_FAIL ", label)

func _initialize() -> void: call_deferred("run")

func _reach(item_id: int, seen: Dictionary, depth: int) -> void:
	if depth > CP.MAX_DEPTH or seen.has(item_id): return
	seen[item_id] = true
	var spec: Dictionary = CP.definition(item_id)
	if spec.get("kind") == "gotcha": return
	for entry: Dictionary in spec.get("entries", []) + spec.get("removed_entries", []): _reach(int(entry.item_class_id), seen, depth + 1)

func run() -> void:
	var world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	QA.enter_game(world)
	for frame: int in range(10): await process_frame
	var shop: Variant = world.get("source_shop")
	var catalog: Variant = shop.get("catalog") if shop != null else null
	var ready: bool = catalog != null and CP.available() and CP.NATIVE_FIELDS._store != null
	if ready:
		var seen: Dictionary = {}
		for key: String in CP.CashMarket.data().entries:
			for item_id: int in CP._install_products(catalog, int(key), false): _reach(item_id, seen, 0)
		for purchase_id: int in CP.displayed_purchases(catalog):
			for item_id: int in CP._install_products(catalog, purchase_id, true): _reach(item_id, seen, 0)
		var fast = CP._install_lookup(world, catalog, true)
		var subset = preload("res://scripts/shop/source523_shop_catalog.gd").new()
		subset._shared["ItemClass"] = PackedInt32Array([0])
		var fallback = CP._install_lookup(world, subset, true)
		check(fast is CP.OfferLookup and fallback != null and not (fallback is CP.OfferLookup), "complete and selected table dispatch")
		var mismatch: int = 0
		for item_id: int in seen:
			var full: Array = [CP.label(item_id), CP._grade(item_id), CP._weight(item_id)]
			for path in [fast, fallback]:
				if [CP.label(item_id,path), CP._grade(item_id,path), CP._weight(item_id,path)] != full: mismatch += 1
		check(mismatch == 0, "all reached item names, grades and weights match full rows")
		check(fast is CP.OfferLookup and fast.projected > 500 and fast.repeated >= 2 * fast.projected, "real columns and repeated IDs used")
		if fast != null: fast.close()
		if fallback != null: fallback.close()
		var equipment: int = 0
		var natives: int = 0
		var differing: Array = []
		for item_id: int in seen:
			CP.use_templates = false
			var old_equipment: Dictionary = CP.native_equipment(world, item_id)
			var old_native: Dictionary = CP.native_record(world, item_id)
			CP.use_templates = true
			var new_equipment: Dictionary = CP.native_equipment(world, item_id)
			var new_native: Dictionary = CP.native_record(world, item_id)
			if not old_equipment.is_empty(): equipment += 1
			if not old_native.is_empty(): natives += 1
			if old_equipment != new_equipment or old_native != new_native or old_equipment.keys() != new_equipment.keys() or old_native.keys() != new_native.keys(): differing.append(item_id)
		check(seen.size() > 500 and equipment > 300, "the install reaches the shop box items (%d items, %d equipment, %d native)" % [seen.size(), equipment, natives])
		check(differing.is_empty(), "template and described definition give the same records " + str(differing.slice(0, 10)))
		CP.use_templates = false
		var described: Dictionary = CP.install(world, catalog)
		CP.use_templates = true
		var templated: Dictionary = CP.install(world, catalog)
		check(described.size() >= 80 and described.keys() == templated.keys(), "same shop bindings both ways (%d)" % described.size())
		var rows_differ: Array = []
		for key: String in described:
			if described[key] != templated.get(key): rows_differ.append(key)
		check(rows_differ.is_empty(), "every binding's name and record are identical " + str(rows_differ.slice(0, 10)))
	print("CASH_TEMPLATE_BASE_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures}, ready, "shop box install on actual Main with the installed 523 pack")))
	quit(0 if failures.is_empty() else 1)
