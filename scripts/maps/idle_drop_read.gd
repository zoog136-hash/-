extends RefCounted
## Single-flight staging for FieldPopulation. Jobs own no source rows until
## they reach the head. Map teardown or a real kill drops the staging refs.
const Drops = preload("res://scripts/loot/patch523_monster_drops.gd")
const Added = preload("res://scripts/loot/added_drops523.gd")
const LocalCards = preload("res://scripts/loot/local_server_card_drops523.gd")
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

static func item(job: Dictionary, item_id: int, budget_usec: int) -> bool:
	var started := Hitch.now()
	var id := str(item_id)
	if _ready(id, job.identity.source_input_identity):
		# Same archive check and LRU touch as a normal warm, no bonus read.
		Drops.warm_item(item_id)
		Hitch.count("drop.idle_reused")
	else:
		# Which part of the step ran (523.1884: one step was 1.7 s): the
		# first call reads the item's gacha craft graph IDs and, with none,
		# describes the item at once; later calls build the graph in slices.
		var first: bool = not Drops._warm_graph_ids.has(item_id)
		var done := Drops.warm_item_step(item_id, budget_usec)
		Hitch.detail("drop.idle_describe", started)
		Hitch.detail(("drop.idle_describe_item" if done else "drop.idle_describe_graph_ids") if first else ("drop.idle_describe_graph_end" if done else "drop.idle_describe_graph"), started)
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
	# As the kill's own read does: it reuses this answer.
	LocalCards.admit(identity)
	var groups := Added.extend(preload("res://scripts/loot/reward_row_drops523.gd").candidates_for_roll(identity, catalog, true), identity, catalog)
	Drops.diagnostics = previous
	Hitch.detail("drop.idle_bind", started)
	return groups
