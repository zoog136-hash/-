extends "res://tests/reference_sp2_load_memo_test.gd"
## Every boss body resolves to a drawn picture (2026-12-06 "안보이는 보스가
## 또있어").
##
## Synthetic part (always runs; reference_sp2_load_memo_test fixture under
## user://, never the private bank): a body whose bank declares only some of
## the core NPC actions is still drawn through the runtime selection
## (current523_source_bank_selection.core_roles_for), the runtime preview and
## the NPC view:
##   - no damaged/attack/death action: idle and walk are drawn, the movement
##     pose stands for attack, and a dead body without a death action is
##     hidden instead of failing the view;
##   - no idle action: the walk's first frame is the standing pose;
##   - no walk action: the body stands in its idle, also while moving (any
##     spawned NPC; 데우스 21326 in the installed-pack part); the cook filter
##     still requires the walk for a body no boss uses.
##
## Installed-pack part (runs only where the pinned 523 bank is configured,
## e.g. a development PC or Twm runner with the private pack): every boss
## NpcClass of the original tables (audit_installed_bosses: field bosses plus
## the admitted boss name cards, world bosses, boss-priority and boss-labelled
## NPCs) is resolved through cook_selection() -> cooked actor lookup ->
## original bank under the Android rules, and its first idle and walk poses
## must draw a non-empty layer. Bosses whose body is not in the installed
## cooked pack are listed (they use the original bank).
## Without the private pack this part reports skipped; it is not a delivery
## or visual-equivalence claim.
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
const VIEW = preload("res://scripts/monsters/current523_source_bank_view.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const SOURCE = preload("res://scripts/resources/current523_source_bank.gd")
const SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const GPU_TEXTURE = preload("res://scripts/resources/gpu_actor_texture.gd")
const PREPARED = preload("res://scripts/resources/reference_sp2_prepared_bank.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const LOADER = preload("res://scripts/resources/sp2_background_loader.gd")
const EFFECT_SELECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const POPULATION = preload("res://scripts/maps/current523_source_population.gd")

func _rewrite_actions(data: Dictionary, keep: Array) -> Dictionary:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data.path))
	var actions: Dictionary = manifest.actors["sprite:" + str(ACTOR)]
	for action: String in actions.keys():
		if not int(action) in keep: actions.erase(action)
	var path: String = data.path.get_base_dir().path_join("manifest-%s.json" % "-".join(PackedStringArray(keep.map(func(v: int) -> String: return str(v)))))
	return {"path":path, "sha":write_json(path, manifest)}

func _selection(data: Dictionary, roles: Array) -> Dictionary:
	return {"ok":true,"consumer":"npc","sprite_id":ACTOR,"manifest_path":data.path,"manifest_sha256":data.sha,
		"role_actions":roles[0],"loop_policy":roles[1],"core_role_status":roles[2],"host_policy":"boss_body_visual_test"}

func _fresh() -> void:
	ASSETS.reset_for_tests()
	BANK.forget_verified_members()
	STORE.reset_for_tests()
	PREPARED.clear()

## The NPC view's own configure order: selected roles, then the initial idle
## pose (direction 5). Returns the configured preview or null.
func _configured(selected: Dictionary, label: String) -> Node2D:
	var preview: Node2D = PREVIEW.new()
	preview.cached_frames = true
	root.add_child(preview)
	if not preview._configure_selected_roles(selected.duplicate(true), "idle"):
		check(false, label + ": roles configure: " + str(preview.reference_bank_status.get("error", "")))
		preview.free()
		return null
	check(preview.advance_reference_source(0.0, "idle", posmod(2 + 3, 8)), label + ": initial idle pose applied")
	check(preview.has_drawable_pose(), label + ": initial idle pose draws a non-empty layer")
	return preview

## A configured NPC view around `preview` (configure_admitted's assignments).
func _view(preview: Node2D, selected: Dictionary) -> Node2D:
	var view: Node2D = VIEW.new()
	root.add_child(view)
	preview.get_parent().remove_child(preview)
	view._preview = preview
	view.add_child(preview)
	view._tracks = preview._playback_tracks
	view._idle_from_walk = SELECTION.idle_from_walk(selected)
	view._absent_roles = VIEW.absent_roles(selected)
	view.selection_status = selected.duplicate(true)
	view._role = "idle"
	return view

func run() -> void:
	scratch = "user://boss_body_visual_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var previous_copy: bool = COMPOSITOR.screen_copy_available
	var previous_gpu: bool = GPU_TEXTURE.enabled
	COMPOSITOR.screen_copy_available = false
	GPU_TEXTURE.enabled = false
	STORE.root_override = scratch.path_join("no_cooked_pack")
	var data: Dictionary = fixture(scratch.path_join("bank"))
	# 1. Idle and walk only (no damaged, attack or death action).
	_fresh()
	var roles: Array = SELECTION.core_roles_for(ACTOR, data.path, data.sha)
	check(roles[0] == {"idle":3, "walk":0} and roles[1] == {"idle":true, "walk":true}, "idle/walk body keeps the actions it declares: " + str(roles))
	check(str(roles[2]).contains("source_attack_action_absent") and str(roles[2]).contains("source_death_action_absent"), "the dropped actions are named in the status: " + str(roles[2]))
	var selected: Dictionary = _selection(data, roles)
	var preview: Node2D = _configured(selected, "idle/walk body")
	if preview != null:
		var view: Node2D = _view(preview, selected)
		view.advance(0.1, "chase", 2, 1, true, false)
		check(view.visible and preview._role == "walk", "attacking without an attack action shows the walk: " + str(preview._role))
		check(preview.has_drawable_pose(), "the walk pose draws")
		view.advance(0.1, "idle", 2, 1, false, false)
		check(view.visible and preview._role == "idle" and preview.has_drawable_pose(), "back to the idle pose")
		view.advance(0.1, "idle", 2, 1, false, true)
		check(not view.visible, "a dead body without a death action is hidden, not left failing")
		view.free()
	# 2. No idle action: the walk's first frame is the standing pose.
	_fresh()
	var walk_only: Dictionary = _rewrite_actions(data, [0])
	roles = SELECTION.core_roles_for(ACTOR, walk_only.path, walk_only.sha)
	check(roles[0] == {"idle":0, "walk":0} and str(roles[2]).contains(SELECTION.IDLE_FROM_WALK_STATUS), "a body without idle stands in its walk: " + str(roles))
	selected = _selection(walk_only, roles)
	check(SELECTION.idle_from_walk(selected), "the selection marks the idle as the walk's first frame")
	preview = _configured(selected, "walk-only body")
	if preview != null:
		var view: Node2D = _view(preview, selected)
		var first: int = int(preview.last_source_frame)
		for _step: int in range(6): view.advance(0.25, "idle", 2, 1, false, false)
		check(view.visible and preview._role == "idle" and float(preview._clock) == 0.0 and int(preview.last_source_frame) == first, "standing holds the walk's first frame")
		check(preview.has_drawable_pose(), "the standing walk frame draws")
		view.advance(0.25, "chase", 2, 1, false, false)
		check(view.visible and preview._role == "walk" and preview.has_drawable_pose(), "moving plays the walk")
		view.free()
	# 3. No walk action (coordinator decision 2026-12-06 "every monster
	# visible"): the runtime draws the body standing in its idle, also while
	# it moves; the cook filter admits it the same way (cooked idle pose,
	# 2026-12-09: the phone game pack has no original fallback).
	_fresh()
	var idle_only: Dictionary = _rewrite_actions(data, [3])
	roles = SELECTION.core_roles_for(ACTOR, idle_only.path, idle_only.sha)
	check(roles[0] == {"idle":3, "walk":3} and str(roles[2]).contains(SELECTION.WALK_FROM_IDLE_STATUS), "a body without walk stands in its idle: " + str(roles))
	check(not SELECTION.cook_core_actions(ACTOR, idle_only.path, idle_only.sha).has(0), "the cook filter admits a walkless non-boss body with its idle pose")
	selected = _selection(idle_only, roles)
	preview = _configured(selected, "idle-only body")
	if preview != null:
		var view: Node2D = _view(preview, selected)
		view.advance(0.25, "chase", 2, 1, false, false)
		check(view.visible and preview._role == "walk" and preview.has_drawable_pose(), "moving shows the idle pose")
		view.advance(0.25, "idle", 2, 1, false, false)
		check(view.visible and preview._role == "idle" and preview.has_drawable_pose(), "standing shows the idle pose")
		view.free()
	# 4. Unknown sprite / manifest: the full set, the bank decides.
	check(SELECTION.core_roles_for(77, data.path, data.sha)[0] == SELECTION.CORE_ACTIONS, "an unregistered sprite keeps the full role set")
	check(SELECTION.core_roles_for(ACTOR, data.path, "b".repeat(64))[0] == SELECTION.CORE_ACTIONS, "a manifest of another SHA keeps the full role set")
	# 5. Decoder structure caps admit the largest pinned boss members
	# (발라카스 16327-152: 144,291 blocks, 2,602,838 commands, 146,900
	# references, 23,096,394 samples in 29,475,038 body bytes) and stay bound
	# by the body cap.
	var DECODER_CAPS = preload("res://scripts/resources/current523_sp2_decoder.gd")
	check(DECODER_CAPS.MAX_BLOCKS >= 144291 and DECODER_CAPS.MAX_COMMANDS >= 2602838 and DECODER_CAPS.MAX_REFERENCES >= 146900 and DECODER_CAPS.MAX_SAMPLES >= 23096394 and DECODER_CAPS.MAX_BODY_BYTES >= 29475038, "SP2 caps admit the largest boss member")
	check(DECODER_CAPS.MAX_SAMPLES <= DECODER_CAPS.MAX_BODY_BYTES and DECODER_CAPS.MAX_COMMANDS * 2 <= DECODER_CAPS.MAX_BODY_BYTES and DECODER_CAPS.MAX_BLOCKS * 3 <= DECODER_CAPS.MAX_BODY_BYTES, "SP2 caps stay within the body cap")
	# 5b. A body declared in one stored direction only (봉인석 19446: group 0)
	# is drawn in that direction whatever the host facing; others unchanged.
	var one: Array = []
	var every: Array = []
	for direction: int in range(8):
		var body: Dictionary = {"kind":"body", "member":"Sprite/1-0.sp2"}
		if direction != 0: body["client_null"] = "direction_absent"
		one.append([{"layers":[{"kind":"shadow", "client_null":"direction_absent"}, body]}])
		every.append([{"layers":[{"kind":"body", "member":"Sprite/1-0.sp2"}]}])
	check(VIEW.single_body_direction({"idle":{"directions":one}}) == 0, "a group-0-only body is drawn in stored direction 0")
	check(VIEW.single_body_direction({"idle":{"directions":every}}) == -1, "an 8-direction body keeps the facing mapping")
	check(VIEW.single_body_direction({"idle":{}}) == -1, "tracks without frame layers keep the facing mapping")
	var fixed_view: Node2D = VIEW.new()
	fixed_view._fixed_direction = 0
	check(fixed_view.stored_direction(2) == 0 and fixed_view.stored_direction(6) == 0, "a single-direction view ignores the facing")
	fixed_view._fixed_direction = -1
	check(fixed_view.stored_direction(2) == 5 and fixed_view.stored_direction(6) == 1, "other views keep facing + 3")
	fixed_view.free()
	# 6. Installed private pack: every field boss of the original tables.
	STORE.root_override = ""
	STORE.reset_for_tests()
	var audit: Dictionary = audit_installed_bosses()
	COMPOSITOR.screen_copy_available = previous_copy
	GPU_TEXTURE.enabled = previous_gpu
	print("BOSS_BODY_VISUAL_AUDIT " + JSON.stringify(audit))
	print("BOSS_BODY_VISUAL_RESULT " + JSON.stringify({"checks": checks, "failures": failures, "synthetic_only": audit.get("skipped", true), "installed_bosses": int(audit.get("bosses", 0))}))
	quit(0 if failures.is_empty() else 1)

## Why an NpcClass row is a boss: the field-boss label the current523 spawns
## use, the original boss name card (UIBossNpcClass, the HUD boss bar), a
## world boss raid row, the original boss target priority
## (HighPrioritySelectable) or a bracketed name label carrying 보스.
func _boss_reasons(row: Dictionary, ui_boss: Dictionary, world_boss: Dictionary) -> Array:
	var reasons: Array = []
	if SPAWNS._boss(row, {}): reasons.append("field_boss_label")
	if ui_boss.has(int(row.ID)): reasons.append("UIBossNpcClass")
	if world_boss.has(int(row.ID)): reasons.append("WorldBossRaidView")
	if row.get("HighPrioritySelectable") == true: reasons.append("HighPrioritySelectable")
	if SELECTION.BOSS_LABEL.search(str(row.get("Name", ""))) != null: reasons.append("boss_name_label")
	return reasons

func _ids(table: String, field: String, admitted_only: bool = false) -> Dictionary:
	var out: Dictionary = {}
	if DEF.table_metadata(table).is_empty(): return out
	for row: Dictionary in DEF.rows(table):
		if admitted_only and (int(row.get("IsSpawn", 0)) != 1 or not SELECTION._admitted_server_set(row.get("ServerLimitSetID", 0))): continue
		out[int(row.get(field, -1))] = true
	return out

const ANDROID_ATTEMPTS_MAX: int = 600

## Configures `selected` the way an in-play spawn does on Android: no worker
## preparation (sp2_background_loader off), one cold bank role and two member
## verifications per attempt (current523_source_population), attempts
## repeated while the bank answers ROLE_DEFERRED. Returns [preview or null,
## problem, attempts].
func _android_configure(selected: Dictionary) -> Array:
	var attempts: int = 0
	var slowest: int = 0
	while attempts < ANDROID_ATTEMPTS_MAX:
		attempts += 1
		var started: int = Time.get_ticks_usec()
		var preview: Node2D = PREVIEW.new()
		preview.cached_frames = true
		root.add_child(preview)
		BANK.role_build_budget = POPULATION.ROLE_BUILDS_PER_SPAWN
		BANK.member_verify_budget = POPULATION.MEMBER_VERIFIES_PER_SPAWN
		BANK.background_loading = false
		var configured: bool = preview._configure_selected_roles(selected.duplicate(true), "idle")
		BANK.role_build_budget = -1
		BANK.member_verify_budget = -1
		slowest = maxi(slowest, Time.get_ticks_usec() - started)
		if configured: return [preview, "", attempts, slowest]
		var error: String = str(preview.reference_bank_status.get("error", ""))
		preview.free()
		if error != BANK.ROLE_DEFERRED: return [null, "configure: " + error, attempts, slowest]
	return [null, "configure: still deferred after %d spawn attempts" % attempts, attempts, slowest]

## True when some frame of `role` draws within two seconds of playback.
func _draws_within(preview: Node2D, role: String, stored: int) -> bool:
	if not preview.advance_reference_source(0.0, role, stored): return false
	for _step: int in range(40):
		if preview.has_drawable_pose(): return true
		if not preview.advance_reference_source(0.05, role, stored): return false
	return preview.has_drawable_pose()

## True when every body layer of every idle frame is a client null (the
## original declares no picture for this idle at all).
func _original_idle_empty(tracks: Dictionary) -> bool:
	var track: Variant = tracks.get("idle")
	if not track is Dictionary or not (track as Dictionary).get("directions") is Array: return false
	for frames: Variant in track.directions:
		if not frames is Array: return false
		for frame: Variant in frames:
			if not frame is Dictionary or not (frame as Dictionary).get("layers") is Array: return false
			for layer: Variant in frame.layers:
				if layer is Dictionary and not layer.has("client_null"): return false
	return true

## Every boss NpcClass of the installed original tables through the Android
## runtime path (2026-12-06 "보스도 여전히 안보이고": the field-boss-only audit
## missed 교만의 왕자 데우스). Bosses: field bosses (as before), and the
## NpcClass rows of the admitted spawn rows (NpcSpawnPackNpcClassView IsSpawn
## 1, a server set of KR world 1, the cook tool's domain) with a boss name card
## (UIBossNpcClass), a world boss raid row, the boss target priority or a
## boss name label. Each body: cook_selection() -> cooked actor lookup (used
## exactly like on the phone when the cooked pack is installed) -> original
## bank with Android's flags (no worker preparation, no screen copy, no raw
## effects in play) and the in-play spawn budgets, retried while deferred as
## the population does. The first idle pose and the first walk pose must draw.
## A non-field boss whose sprite has no actor in the pinned bank (no original
## SP2 in the pack) is listed as no_original_art, never invented.
func audit_installed_bosses() -> Dictionary:
	var tables: Dictionary = SOURCE.source_tables({})
	if not tables.get("ok", false): return {"skipped":true, "reason":"private 523 bank not installed: " + str(tables.get("reason", ""))}
	var context: Dictionary = {"current523_source_bank":tables.options}
	var report: Dictionary = {"skipped":false, "bosses":0, "field_bosses":0, "sprites":0, "cooked_pack":STORE.available(),
		"android_rules":{"sp2_background_loader":false, "screen_copy":false, "raw_effects_in_play":false, "role_builds_per_attempt":POPULATION.ROLE_BUILDS_PER_SPAWN, "member_verifies_per_attempt":POPULATION.MEMBER_VERIFIES_PER_SPAWN},
		"paths":{"cooked":0, "bank":0}, "single_direction":[], "walk_from_idle":[], "slowest_attempts":[], "lead_in_empty":[], "original_frames_empty":[], "not_in_cooked_pack":[], "invisible":[], "adapted":[], "no_original_art":[], "max_attempts":0}
	var admitted: Dictionary = _ids("NpcSpawnPackNpcClassView", "NpcClassID", true)
	var ui_boss: Dictionary = _ids("UIBossNpcClass", "NpcClassID")
	var world_boss: Dictionary = _ids("WorldBossRaidView", "NpcClassID")
	report["admitted_npc_classes"] = admitted.size()
	# Optional wider scope (development audit, coordinator 2026-12-06 "every
	# monster visible"): --boss-audit-scope=spawned audits every NpcClass of
	# the admitted spawn rows; --boss-audit-shard=k/n audits every n-th body.
	var scope_spawned: bool = "--boss-audit-scope=spawned" in OS.get_cmdline_user_args()
	var shard: Array = [0, 1]
	var only: Dictionary = {}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--boss-audit-sprites="):
			for value: String in arg.trim_prefix("--boss-audit-sprites=").split(","): only[int(value)] = true
		if arg.begins_with("--boss-audit-shard="):
			var parts: PackedStringArray = arg.trim_prefix("--boss-audit-shard=").split("/")
			if parts.size() == 2 and int(parts[1]) > 0: shard = [int(parts[0]), int(parts[1])]
	report["scope"] = "spawned" if scope_spawned else "bosses"
	report["shard"] = shard
	var by_sprite: Dictionary = {}
	var field_sprites: Dictionary = {}
	for row: Dictionary in SOURCE.table_rows("NpcClass"):
		if row.get("TestNPC") != false or not BANK.integer(row.get("Sprite"), 1): continue
		var field: bool = SPAWNS._boss(row, {})
		if not field and not admitted.has(int(row.ID)): continue
		var reasons: Array = _boss_reasons(row, ui_boss, world_boss)
		if reasons.is_empty() and not scope_spawned: continue
		report.bosses += 1
		if field: report.field_bosses += 1
		var sprite: int = int(row.Sprite)
		if field: field_sprites[sprite] = true
		if not by_sprite.has(sprite): by_sprite[sprite] = []
		by_sprite[sprite].append("%d %s" % [int(row.ID), str(row.get("Name", ""))])
	report.sprites = by_sprite.size()
	var sprites: Array = by_sprite.keys()
	sprites.sort()
	if int(shard[1]) > 1:
		var mine: Array = []
		for index: int in sprites.size():
			if index % int(shard[1]) == int(shard[0]): mine.append(sprites[index])
		sprites = mine
	if not only.is_empty(): sprites = sprites.filter(func(value: int) -> bool: return only.has(value))
	report["audited_sprites"] = sprites.size()
	var previous: Array = [LOADER.enabled, EFFECT_SELECT.raw_effects_in_play]
	LOADER.enabled = false
	EFFECT_SELECT.raw_effects_in_play = false
	for sprite: int in sprites:
		var selected: Dictionary = SELECTION.cook_selection(sprite, context)
		var problem: String = ""
		if not selected.get("ok", false):
			problem = "selection: " + str(selected.get("reason", ""))
		elif not field_sprites.has(sprite) and SELECTION._declared_actions(int(selected.sprite_id), str(selected.manifest_path), str(selected.manifest_sha256)) == null:
			report.no_original_art.append({"sprite":sprite, "npcs":by_sprite[sprite]})
			continue
		else:
			if str(selected.get("core_role_status", "")) != "core_actions_declared" or int(selected.sprite_id) != sprite:
				report.adapted.append({"sprite":sprite, "body":int(selected.sprite_id), "core_role_status":selected.get("core_role_status", ""), "roles":selected.role_actions})
			# 2026-12-06 pack audit: the three bodies that were not drawn.
			match sprite:
				2337: check(str(selected.core_role_status) == SELECTION.WEAPON_FAMILY_STATUS % 4 and selected.role_actions.get("walk") == 24, "흑기사 2337 uses its declared spear family: " + str(selected.role_actions))
				19339: check(int(selected.sprite_id) == 20936 or BANK.declared_action(str(selected.manifest_path), str(selected.manifest_sha256), 19339, 3) == 1, "이계의 발록(변신전) 19339 is drawn with its reviewed body: " + str(selected.sprite_id))
				# "보스도 여전히 안보이고": 데우스 declares no walk and stands in its idle.
				21326: check(str(selected.core_role_status).contains(SELECTION.WALK_FROM_IDLE_STATUS) and selected.role_actions.get("walk") == 3 and selected.role_actions.get("idle") == 3 and selected.role_actions.get("attack") == 1, "교만의 왕자 데우스 21326 stands in its idle pose: " + str(selected.role_actions))
			var cooked: bool = STORE.available() and not STORE.lookup(selected).is_empty()
			if STORE.available() and not cooked: report.not_in_cooked_pack.append({"sprite":sprite, "npcs":by_sprite[sprite]})
			if str(selected.get("core_role_status", "")).contains(SELECTION.WALK_FROM_IDLE_STATUS): report.walk_from_idle.append(sprite)
			var configured: Array = _android_configure(selected)
			report.max_attempts = maxi(int(report.max_attempts), int(configured[2]))
			report.slowest_attempts.append([int(configured[3]), sprite, int(configured[2])])
			var preview: Node2D = configured[0]
			if preview == null:
				problem = str(configured[1])
			else:
				# The NPC view's stored direction for its initial facing 2.
				var stored: int = VIEW.single_body_direction(preview._playback_tracks)
				if stored >= 0: report.single_direction.append({"sprite":sprite, "stored_direction":stored})
				else: stored = posmod(2 + 3, 8)
				var lead_in: bool = false
				if scope_spawned and preview.advance_reference_source(0.0, "idle", stored) and not preview.has_drawable_pose():
					# Spawned scope only: an original idle that opens on empty
					# frames (lead-in) is drawn once its picture frames come;
					# an idle whose every body frame is empty in the original
					# has nothing to draw and is listed, never invented.
					if _original_idle_empty(preview._playback_tracks):
						report.original_frames_empty.append({"sprite":sprite, "npcs":by_sprite[sprite]})
						preview.free()
						ASSETS.reset_for_tests()
						PREPARED.clear()
						continue
					lead_in = _draws_within(preview, "idle", stored)
					if lead_in: report.lead_in_empty.append(sprite)
				if not lead_in and not preview.advance_reference_source(0.0, "idle", stored):
					problem = "first frame: " + str(preview.reference_bank_status.get("error", ""))
				elif not lead_in and not preview.has_drawable_pose():
					problem = "empty or transparent first idle pose (%s)" % ("cooked" if preview.cooked_actor() else "bank")
				elif lead_in and not _draws_within(preview, "walk", stored):
					problem = "no drawn walk frame"
				elif not lead_in and not preview.advance_reference_source(0.1, "walk", stored):
					problem = "walk frame: " + str(preview.reference_bank_status.get("error", ""))
				elif not lead_in and not preview.has_drawable_pose():
					problem = "empty or transparent walk pose"
				else:
					report.paths["cooked" if cooked else "bank"] += 1
				preview.free()
		if not problem.is_empty():
			report.invisible.append({"sprite":sprite, "npcs":by_sprite[sprite], "problem":problem, "core_role_status":selected.get("core_role_status", "")})
			check(false, "boss body sprite %d (%s) is not drawn: %s" % [sprite, ", ".join(PackedStringArray(by_sprite[sprite])), problem])
		# Bounded memory over hundreds of bodies (each audited body is complete).
		ASSETS.reset_for_tests()
		PREPARED.clear()
	LOADER.enabled = previous[0]
	EFFECT_SELECT.raw_effects_in_play = previous[1]
	# Desktop main-thread time of the slowest single budgeted spawn attempt
	# per body (one role build, two member verifications): the per-frame cost
	# bound of the raw-bank path; ten slowest kept.
	report.slowest_attempts.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	if only.is_empty(): report.slowest_attempts.resize(mini(10, report.slowest_attempts.size()))
	if not admitted.is_empty() and not scope_spawned: check(int(report.bosses) > int(report.field_bosses), "the audit covers bosses beyond the field-boss label: " + str(report.bosses))
	return report
