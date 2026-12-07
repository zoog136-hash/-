extends "res://tests/reference_sp2_load_memo_test.gd"
## Boss bodies prepared before the boss appears (boss_body_prewarm.gd).
## Synthetic SP2 bank only (reference_sp2_load_memo_test fixture), written
## under user://; never the private bank or original-resource evidence.
##  - under loading, no cooked pack: the original bank is built through the
##    runtime preview, so the spawn's own load is a prepared-bank hit;
##  - in play on a device without worker preparation: nothing is built;
##  - in play with the background loader: bounded steps until ready;
##  - cooked pack installed: the cooked index and the first idle pose's pages
##    are loaded and held, no original bank load; in play those pages are
##    prepared on worker threads over bounded steps.
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const COOKER = preload("res://scripts/resources/cooked_actor_cooker.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const GPU_TEXTURE = preload("res://scripts/resources/gpu_actor_texture.gd")
const PREPARED = preload("res://scripts/resources/reference_sp2_prepared_bank.gd")
const LOADER = preload("res://scripts/resources/sp2_background_loader.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const BOSS = preload("res://scripts/monsters/boss_body_prewarm.gd")

func selection(data: Dictionary, sprite: int = ACTOR) -> Dictionary:
	return {"ok":true,"consumer":"npc","sprite_id":sprite,"manifest_path":data.path,"manifest_sha256":data.sha,
		"role_actions":{"idle":3,"walk":0},"loop_policy":{"idle":true,"walk":false},"host_policy":"boss_body_prewarm_test"}

func _counter(name: String) -> int:
	return int(FRAME_HITCH._counters.get(name, 0))

func _fresh() -> void:
	ASSETS.reset_for_tests()
	BANK.forget_verified_members()
	STORE.reset_for_tests()
	BOSS.reset_for_tests()
	PREPARED.clear()

## A spawn-time configure of the same body (the boss view's own call).
func _spawn_configure(selected: Dictionary) -> bool:
	var preview: Node2D = PREVIEW.new()
	preview.cached_frames = true
	var ok: bool = preview._configure_selected_roles(selected.duplicate(true), "idle")
	preview.free()
	return ok

func run() -> void:
	scratch = "user://boss_body_prewarm_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var previous_copy: bool = COMPOSITOR.screen_copy_available
	var previous_gpu: bool = GPU_TEXTURE.enabled
	var previous_loader: bool = LOADER.enabled
	COMPOSITOR.screen_copy_available = false
	GPU_TEXTURE.enabled = false
	var data: Dictionary = fixture(scratch.path_join("bank"))
	STORE.root_override = scratch.path_join("no_cooked_pack")
	# 1. Under loading, original bank: built now, the spawn's load is a hit.
	_fresh()
	STORE.root_override = scratch.path_join("no_cooked_pack")
	check(not STORE.available(), "no cooked pack installed")
	check(BOSS.warm_selected(selection(data), false) == "bank", "loading: the original bank is built: " + str(BOSS.counters))
	var hits: int = _counter("sp2.prepared_hit")
	var misses: int = _counter("sp2.prepared_miss")
	check(_spawn_configure(selection(data)), "the boss spawn configures its body")
	check(_counter("sp2.prepared_hit") == hits + 1 and _counter("sp2.prepared_miss") == misses, "the spawn's bank load is a prepared hit, no rebuild")
	check(BOSS.warm_selected(selection(data), false) == "bank" and int(BOSS.counters.get("known", 0)) == 1, "a second request is answered from memory")
	# 2. In play without worker preparation (Android): nothing is built.
	_fresh()
	STORE.root_override = scratch.path_join("no_cooked_pack")
	LOADER.enabled = false
	misses = _counter("sp2.prepared_miss")
	check(BOSS.warm_selected(selection(data), true) == "left_to_spawn" and _counter("sp2.prepared_miss") == misses, "in play without workers no original step runs on the main thread")
	# 3. In play with the background loader: bounded steps until ready.
	_fresh()
	STORE.root_override = scratch.path_join("no_cooked_pack")
	LOADER.enabled = true
	var state: String = ""
	var steps: int = 0
	while steps < BOSS.MAX_STEPS:
		steps += 1
		state = BOSS.warm_selected(selection(data), true)
		if state != "deferred": break
		LOADER.poll()
		OS.delay_msec(5)
	check(state == "bank", "in play the background steps finish the body: %s after %d steps" % [state, steps])
	check(BANK.role_build_budget == -1 and BANK.member_verify_budget == -1 and BANK.background_loading == false, "step budgets are restored after each step")
	hits = _counter("sp2.prepared_hit")
	check(_spawn_configure(selection(data)) and _counter("sp2.prepared_hit") == hits + 1, "the spawn after background steps is a prepared hit")
	LOADER.enabled = previous_loader
	# 4. Cooked pack: index and first idle pose held, no original bank load.
	_fresh()
	STORE.disabled = true
	var session := COOKER.Session.new()
	var preview: Node2D = PREVIEW.new()
	preview.cached_frames = true
	root.add_child(preview)
	var selected: Dictionary = selection(data)
	check(preview._configure_selected_roles(selected.duplicate(true), "idle"), "runtime preview for the cook")
	var cooked: Dictionary = COOKER.cook_preview(preview, STORE.selection_inputs(selected), true, {"role_actions":selected.role_actions,"loop_policy":selected.loop_policy}, session)
	preview.free()
	STORE.disabled = false
	check(cooked.get("ok", false), "synthetic cook: " + str(cooked.get("error", "")))
	var cooked_dir: String = scratch.path_join("cooked")
	if cooked.get("ok", false):
		var path: String = cooked_dir.path_join(COOKER.FORMAT.FORMAT_TAG).path_join(STORE.file_for(cooked.entry.inputs))
		check(COOKER.write_cooked(path, session, [cooked.entry], -1).get("ok", false), "synthetic cooked actor written")
	_fresh()
	STORE.root_override = cooked_dir
	misses = _counter("sp2.prepared_miss")
	check(BOSS.warm_selected(selection(data), false) == "cooked" and BOSS.held_count() == 1, "loading: the cooked body is held: " + str(BOSS.counters))
	var held: Dictionary = BOSS._held.values()[0]
	check(not (held.textures as Array).is_empty() and int(STORE.stats().counters.get("page_demand_read", 0)) == (held.textures as Array).size(), "loading: the first idle pose's pages are read")
	check(_counter("sp2.prepared_miss") == misses and _counter("sp2.prepared_hit") == hits + 1, "no original bank load for a cooked body")
	_fresh()
	STORE.root_override = cooked_dir
	# In play the first idle pose is prepared on worker threads (one upload a
	# frame): the first step never reads on the main thread, later steps
	# finish within the bounded step count, and no step demand-reads a page.
	var first: String = BOSS.warm_selected(selection(data), true)
	check(first == "deferred" and BOSS.held_count() == 0 and int(STORE.stats().counters.get("page_demand_read", 0)) == 0, "in play the first step only starts worker reads (no page read on the main thread): " + first)
	state = first
	steps = 1
	while state == "deferred" and steps < BOSS.MAX_STEPS:
		await process_frame
		OS.delay_msec(2)
		state = BOSS.warm_selected(selection(data), true)
		steps += 1
	check(state == "cooked" and BOSS.held_count() == 1 and not (BOSS._held.values()[0].textures as Array).is_empty(), "in play the prepared first pose is held within bounded steps: %s after %d" % [state, steps])
	check(int(STORE.stats().counters.get("page_demand_read", 0)) == 0, "in play no page was read on the main thread")
	check(BOSS.warm_selected(selection(data), true) == "cooked", "a prepared body is remembered")
	# 5. The field population asks under loading and queues in play.
	var source: String = FileAccess.get_file_as_string("res://scripts/maps/field_population.gd")
	check(source.contains("if budget_usec < 0:\n\t\t_prewarm_boss_bodies(false)") and source.contains("_prewarm_boss_bodies(true)") and source.contains("BOSS_PREWARM.warm(int(request.sprite), request.context, false)") and source.contains("BOSS_PREWARM.warm(int(request.sprite), request.context, true)"), "population prepares boss bodies at map entry")
	STORE.root_override = ""
	STORE.reset_for_tests()
	BOSS.reset_for_tests()
	COMPOSITOR.screen_copy_available = previous_copy
	GPU_TEXTURE.enabled = previous_gpu
	print("BOSS_BODY_PREWARM_RESULT " + JSON.stringify({"checks": checks, "failures": failures, "synthetic_only": true}))
	quit(0 if failures.is_empty() else 1)
