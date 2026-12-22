extends SceneTree
## The small-obstacle rule (TWILIGHT_ISOLATED_OBSTACLE_PASS_V2) computed on a
## worker thread, as the 523 renderer's chunk job now does, must give the same
## walk grid byte for byte as V2's main-thread computation, for every chunk of
## each Land and in several load orders. Also reports the main-thread and
## worker-thread costs. Run with --source523-pack=<pack>.
const FIELD = preload("res://scripts/maps/current523_source_field.gd")
const PACK = preload("res://scripts/maps/current523_source_pack.gd")
const LANDS: Array[int] = [4, 0, 807, 1]
var checks: int = 0
var failures: Array[String] = []
var report: Dictionary = {}

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok and failures.size() < 40: failures.append(what)
	if not ok: print("SMALL_OBSTACLE_WORKER_FAIL ", what)

func argument(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

func _initialize() -> void:
	var pack: String = argument("--source523-pack=")
	if pack.is_empty():
		# CI has no private pack: reported as skipped.
		print("SMALL_OBSTACLE_WORKER_RESULT ", JSON.stringify({"result":"SKIPPED","skipped":true,"skip_reason":"needs --source523-pack","checks":0,"failures":[]}))
		quit(0)
		return
	if not pack.is_empty():
		var root: String = pack.path_join("maps")
		var pin: String = FileAccess.get_sha256(root.path_join(PACK.MANIFEST_NAME))
		var catalog = PACK.new()
		check(catalog.load_catalog(root, pin), "catalog loads: " + str(catalog.problem))
		if catalog.catalog_loaded:
			# The edge rule in use, then V2 behind the revert switch.
			for edges: bool in [true, false]:
				FIELD.edge_rule = edges
				for land: int in LANDS: _land(catalog, pin, land)
	var compact: PackedStringArray = []
	for land: String in report:
		var e: Dictionary = report[land]
		compact.append("%s: before main %.1f/%.1fms n%d | after main %.3f/%.3fms worker %.1f/%.1fms n%d | revisit hits %d/%d cache %d/%d %.3fMB" % [land,
			e.before_main_avg_ms, e.before_main_max_ms, e.before_neighbour_reads, e.after_main_avg_ms, e.after_main_max_ms,
			e.worker_avg_ms, e.worker_max_ms, e.worker_neighbour_reads, e.revisit_cache_hits, e.chunks, e.cache_entries, e.cache_limit, e.cache_mb])
	print("SMALL_OBSTACLE_WORKER_LANDS_OK ", " ; ".join(compact))
	print("SMALL_OBSTACLE_WORKER_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"lands":report}))
	quit(0 if failures.is_empty() else 1)

func _open(catalog, pin: String, land: int):
	var field = FIELD.new()
	check(field.configure_verified_catalog(catalog, pin, land), "land %d opens" % land)
	return field

static func _walk(row: Dictionary) -> PackedByteArray:
	return row.get("walk_bits", row.get("walk_attributes", row.sections.attributes)) if not row.is_empty() else PackedByteArray()

func _orders(members: Array) -> Dictionary:
	var reverse: Array = members.duplicate(); reverse.reverse()
	var shuffled: Array = members.duplicate()
	var rng := RandomNumberGenerator.new(); rng.seed = 5230001
	for i: int in range(shuffled.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Variant = shuffled[i]; shuffled[i] = shuffled[j]; shuffled[j] = t
	return {"forward": members, "reverse": reverse, "shuffled": shuffled}

func _run_job(box: Dictionary) -> void:
	box["result"] = FIELD.small_obstacle_job(box.sources, box.sections, box.inputs)

func _land(catalog, pin: String, land: int) -> void:
	var members: Array = []
	var probe = _open(catalog, pin, land)
	members = probe.source_origins.keys()
	members.sort()
	probe.close()
	var orders: Dictionary = _orders(members)
	# Reference: V2 as merged, every chunk computed on the main thread.
	var reference: Dictionary = {}
	FIELD.clear_small_obstacle_cache()
	var ref = _open(catalog, pin, land)
	var reads0: int = ref._raw_reads
	var ref_max: int = 0
	for member: String in members:
		var before: int = int(ref.small_obstacle_metrics.main_usec)
		reference[member] = _walk(ref._source_chunk(ref.source_origins[member]))
		ref_max = maxi(ref_max, int(ref.small_obstacle_metrics.main_usec) - before)
	var entry: Dictionary = {"chunks": members.size(),
		"before_main_avg_ms": float(ref.small_obstacle_metrics.main_usec) / 1000.0 / maxf(1.0, members.size()),
		"before_main_max_ms": ref_max / 1000.0, "before_neighbour_reads": ref._raw_reads - reads0 - members.size()}
	ref.close()
	# Revisit in another session field: served by the bytes-keyed cache.
	var cache_metrics: Dictionary = FIELD.small_obstacle_cache_metrics()
	var revisit = _open(catalog, pin, land)
	var revisit_differ: int = 0
	for member: String in orders.shuffled:
		var row: Dictionary = revisit._source_chunk(revisit.source_origins[member])
		if _walk(row) != reference[member]: revisit_differ += 1
	var hits: int = int(revisit.small_obstacle_metrics.cache_hits)
	check(revisit_differ == 0, "land %d cached grids equal V2 (%d differ)" % [land, revisit_differ])
	check(hits + int(revisit.small_obstacle_metrics.main_computes) == members.size(), "land %d every revisit chunk is a cache hit or a computation" % land)
	check(members.size() > FIELD.SMALL_OBSTACLE_CACHE_LIMIT or hits == members.size(), "land %d every revisit chunk is a cache hit (%d/%d)" % [land, hits, members.size()])
	entry.merge({"revisit_cache_hits": hits, "revisit_main_computes": int(revisit.small_obstacle_metrics.main_computes),
		"cache_entries": int(cache_metrics.entries), "cache_limit": int(cache_metrics.limit), "cache_mb": snappedf(float(cache_metrics.bytes) / 1048576.0, 0.001)})
	revisit.close()
	# Main-thread fallback in other load orders (no cache).
	for order: String in ["reverse", "shuffled"]:
		FIELD.clear_small_obstacle_cache()
		var fallback = _open(catalog, pin, land)
		var differ: int = 0
		for member: String in orders[order]:
			if _walk(fallback._source_chunk(fallback.source_origins[member])) != reference[member]: differ += 1
		check(differ == 0, "land %d main-thread fallback (%s): %d chunks differ" % [land, order, differ])
		fallback.close()
	# Worker path: the job runs on a real worker thread, its result goes through
	# the renderer mailbox, and _source_chunk applies it.
	var worker_usec: int = 0
	var worker_max: int = 0
	var worker_reads: int = 0
	var main_max: int = 0
	var main_total: int = 0
	var payload_bytes: int = 0
	for order: String in orders:
		FIELD.clear_small_obstacle_cache()
		var field = _open(catalog, pin, land)
		var differ: int = 0
		var cells_differ: int = 0
		for member: String in orders[order]:
			var decoded: Dictionary = field._raw.read_member_job(member)
			check(not decoded.has("_problem"), "worker read %s" % member)
			if decoded.has("_problem"): continue
			var box: Dictionary = {"sources": field._raw, "sections": decoded.sections, "inputs": field.small_obstacle_inputs(member)}
			var task: int = WorkerThreadPool.add_task(_run_job.bind(box), false, "small obstacle test job")
			WorkerThreadPool.wait_for_task_completion(task)
			var job: Dictionary = box.result
			if FIELD.edge_rule:
				if job.bits != reference[member]: cells_differ += 1
			elif job.cells != field.small_obstacle_local_cells(field.source_origins[member], decoded.sections.attributes, decoded.sections.floor): cells_differ += 1
			if order == "forward":
				worker_usec += int(job.worker_usec); worker_max = maxi(worker_max, int(job.worker_usec))
				worker_reads += int(job.neighbour_reads); payload_bytes += job.cells.size() * 4 + (job.get("bits", PackedByteArray()) as PackedByteArray).size() + str(job.key).length()
			var candidate: Dictionary = {"member": member, "asset_path": decoded.asset_path, "source_sha256": decoded.source_sha256,
				"sections": {"floor": decoded.sections.floor, "attributes": decoded.sections.attributes}, "small_obstacle_job": job}
			check(field.offer_renderer_collision(member, field.catalog_root, field.catalog_sha256, field.source_asset, candidate), "mailbox accepts %s" % member)
			var before_apply: int = int(field.small_obstacle_metrics.apply_usec)
			var before_main: int = int(field.small_obstacle_metrics.main_usec)
			var row: Dictionary = field._source_chunk(field.source_origins[member])
			var spent: int = int(field.small_obstacle_metrics.apply_usec) - before_apply + int(field.small_obstacle_metrics.main_usec) - before_main
			if order == "forward":
				main_max = maxi(main_max, spent); main_total += spent
			check(not row.has("small_obstacle_job"), "job payload is not kept in the navigation row")
			if _walk(row) != reference[member]: differ += 1
		check(differ == 0, "land %d worker path (%s): %d chunks differ from V2" % [land, order, differ])
		check(cells_differ == 0, "land %d worker cells equal main-thread cells (%s): %d differ" % [land, order, cells_differ])
		check(int(field.small_obstacle_metrics.main_computes) == 0, "land %d worker path (%s) computed nothing on the main thread (%d)" % [land, order, int(field.small_obstacle_metrics.main_computes)])
		check(int(field.small_obstacle_metrics.worker_results) == members.size(), "land %d every chunk used its worker result (%s)" % [land, order])
		field.close()
	# A result whose key no longer names the bytes is ignored (main fallback).
	FIELD.clear_small_obstacle_cache()
	var stale = _open(catalog, pin, land)
	var member0: String = members[0]
	var decoded0: Dictionary = stale._raw.read_member_job(member0)
	var forged: Dictionary = {"rule": FIELD.walk_rule(), "key": "stale", "cells": PackedInt32Array([0, 1, 2]), "bits": FIELD.EDGE.build(decoded0.sections.attributes, decoded0.sections.floor, Callable(), false).bits}
	stale.offer_renderer_collision(member0, stale.catalog_root, stale.catalog_sha256, stale.source_asset,
		{"member": member0, "asset_path": decoded0.asset_path, "source_sha256": decoded0.source_sha256,
		"sections": {"floor": decoded0.sections.floor, "attributes": decoded0.sections.attributes}, "small_obstacle_job": forged})
	check(_walk(stale._source_chunk(stale.source_origins[member0])) == reference[member0] and int(stale.small_obstacle_metrics.main_computes) == 1, "a stale key falls back to the main-thread computation")
	stale.close()
	entry.merge({"after_main_avg_ms": main_total / 1000.0 / maxf(1.0, members.size()), "after_main_max_ms": main_max / 1000.0,
		"worker_avg_ms": worker_usec / 1000.0 / maxf(1.0, members.size()), "worker_max_ms": worker_max / 1000.0,
		"worker_neighbour_reads": worker_reads, "job_payload_bytes": payload_bytes, "orders": orders.keys()})
	report[str(land) + ("" if FIELD.edge_rule else "_cells")] = entry
	print("SMALL_OBSTACLE_WORKER_LAND ", land, " ", JSON.stringify(entry))
