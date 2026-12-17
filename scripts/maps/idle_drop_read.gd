extends RefCounted
## Single-flight staging for FieldPopulation. Jobs own no source rows until
## they reach the head. Map teardown or a real kill drops the staging refs.
const Drops = preload("res://scripts/loot/patch523_monster_drops.gd")
const Rows = preload("res://scripts/resources/current523_definition_rows.gd")
const Hitch = preload("res://scripts/boot/frame_hitch_log.gd")
const EXTRA_LIMIT: int = Drops.DEFINITION_CACHE_LIMIT

static func append_kind(queue: Array[Dictionary], identity: Dictionary) -> bool:
	var npc := int(identity.source_npc_id)
	for job: Dictionary in queue:
		if int(job.identity.source_npc_id) == npc: return false
	queue.append({"identity":identity, "items":null, "index":0})
	return true

## Don't call _known_entry to probe: a miss there synchronously describes
## the item, including any crafting graph. Only a resident, already checked
## entry from this archive can skip the graph discovery step.
static func _ready(id: String, source: Dictionary) -> bool:
	if source != Drops._current_source_identity or not Drops._definition_ids.has(id): return false
	var cached: Variant = Drops._definition_lru.get(id)
	if cached is Array: return cached[2].has("admission")
	for npc: String in Drops._current_documents:
		var doc: Dictionary = Drops._current_documents[npc]
		if doc._static_item_conditions.get(id,{}).has("admission"): return true
	return false

## World releases its table indexes after boot. Don't reopen all the item
## joins AND the label index in one description. The population scheduler
## checks the budget between units. Only inspect index residency here; all
## reads, validation and publication still belong to Rows and Drops.
const INPUTS := [
	["ItemBonus", "ItemClassID", "ID"],
	["ItemEquipSlot", "ItemClassID", "ID"],
	["ItemClassLimit", "ItemClassID", "ID"],
	["QuestFreePass", "ItemClassID", "ID"],
	["ItemCategory", "ID", "CategoryID"],
	["Grade", "ID", "GradeID"],
	["DescData_Korean", "ID", "IdentifiedDescID"],
]

## Only the first uncached item needs the shared joins. A failed lookup
## advances too: the normal reader must handle absent or malformed rows.
## No pending owner entries, file handles or partial definitions survive
## a map change or a real kill displacing this job.
static func _prime_input(job: Dictionary, item_id: int, started: int) -> bool:
	if item_id <= 0: return false
	var cursor: int = job.get("input_cursor", 0)
	if cursor < INPUTS.size() and Rows.identity() != job.identity.source_input_identity: return false
	while cursor < INPUTS.size():
		var spec: Array = INPUTS[cursor]
		var table: String = spec[0]
		var key: String = spec[1]
		var cold := not Rows._relations.has(table + ":" + key)
		if cold and key == "ID" and not job.has("input_item"):
			job["input_item"] = Rows.row("ItemClass", item_id)
			Hitch.detail("drop.idle_ItemClass", started)
			return true
		cursor += 1
		job["input_cursor"] = cursor
		if not cold: continue
		var id := item_id
		if key == "ID":
			var raw: Dictionary = job.input_item
			id = int(raw.get(spec[2], -1))
			if table == "DescData_Korean" and id <= 0: id = int(raw.get("DescID", -1))
		if id < 0: continue
		Rows.related_indices(table, key, id)
		Hitch.detail("drop.idle_" + table, started)
		return true
	job.erase("input_item")
	# The first item with a bonus may be later in this NPC's list.
	if not Rows._relations.has("Bonus:ID") and int(job.get("bonus_probe", -1)) != item_id:
		job["bonus_probe"] = item_id
		for link: Dictionary in Rows.related("ItemBonus", "ItemClassID", item_id):
			var bonus := int(link.get("BonusID", -1))
			if bonus < 0: continue
			Rows.related_indices("Bonus", "ID", bonus)
			Hitch.detail("drop.idle_Bonus", started)
			return true
	return false

static func item(job: Dictionary, item_id: int, budget_usec: int) -> bool:
	var started := Hitch.now()
	var id := str(item_id)
	if _ready(id, job.identity.source_input_identity):
		# Same archive check and LRU touch as a normal warm, no bonus read.
		Drops.warm_item(item_id)
		Hitch.count("drop.idle_reused")
	else:
		var done := false
		if not _prime_input(job, item_id, started):
			done = Drops.warm_item_step(item_id, maxi(1, budget_usec - (Hitch.now() - started)))
		Hitch.detail("drop.idle_describe", started)
		if not done: return false
	# A sequential read of 65 distinct items through a 64 item LRU misses
	# all 65 again during assembly. Retain references only for this one
	# bounded oversized job, never copies of descriptions or graph data.
	var count: int = job.items.size()
	if count > Drops.DEFINITION_CACHE_LIMIT and count <= Drops.DEFINITION_CACHE_LIMIT + EXTRA_LIMIT:
		var entry: Variant = Drops._definition_lru.get(id)
		if entry is Array and entry[2].has("admission"):
			var staged: Dictionary = job.get_or_add("staged",{})
			staged[id] = entry
	return true

## Supply the exact entries the owner just produced for the synchronous
## document read. No yield, signal, draw, user callback or catalog access
## in this scope. Restore the bounded LRU before host binding. A changed
## archive, incomplete read or forgotten id takes the normal owner path.
static func _staged(job: Dictionary) -> bool:
	var staged: Dictionary = job.get("staged",{})
	if staged.is_empty() or staged.size() != job.items.size(): return false
	if job.identity.source_input_identity != Rows.identity() or Drops._current_source_identity != job.identity.source_input_identity: return false
	for id: String in staged:
		if not Drops._definition_ids.has(id) or staged[id][0].get("source") != job.identity.source_input_identity: return false
	return true

static func assemble(job: Dictionary) -> bool:
	var started := Hitch.now()
	var document: Dictionary
	if _staged(job):
		var resident: Dictionary = Drops._definition_lru
		Drops._definition_lru = job.staged
		document = Drops._current_source_document(job.identity)
		Drops._definition_lru = resident
		Hitch.count("drop.idle_wide")
	else:
		document = Drops._current_source_document(job.identity)
	job.erase("staged")
	Hitch.detail("drop.idle_membership", started)
	if document.is_empty(): return false
	job["document"] = document
	return true

## If the optional host indexes haven't been built in loading, give this
## one-time scan a separate frame. Never publish a partial or stale index.
static func prime_catalog(catalog: Dictionary) -> bool:
	var index: Variant = catalog.get("patch523_by_name")
	if not index is Dictionary: return false
	if is_same(Drops._index_catalog,index) and Drops._index_catalog_size == index.size() and not Drops._indexes.is_empty(): return false
	var started := Hitch.now()
	Drops._catalog_index(index,"host")
	Hitch.detail("drop.idle_index",started)
	return true

static func finish(job: Dictionary, catalog: Dictionary, clock_minutes: int) -> Dictionary:
	var started := Hitch.now()
	# Reuse the owner's exact deadline, source, document, registration and
	# live catalog guards on the first kill too. Never retain a roll here.
	var identity: Dictionary = job.identity.duplicate(false)
	identity["source_clock_offset_minutes"] = clock_minutes
	var previous: Dictionary = Drops.diagnostics
	var groups := Drops.candidates_for_roll(identity, catalog, true)
	Drops.diagnostics = previous
	Hitch.detail("drop.idle_bind", started)
	return groups
