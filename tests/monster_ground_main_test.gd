extends SceneTree
## Run on the installed field, once with cooked actors and once without.
## Bounds are a registration proxy, not a measurement of a particular foot.
const QA = preload("res://tests/qa_class_selection.gd")
const CLOCK = preload("res://scripts/animation/source_presentation_policy.gd")

func _initialize() -> void: call_deferred("run")

func run() -> void:
	preload("res://scripts/resources/sp2_background_loader.gd").enabled = false
	preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
	preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	root.size = Vector2i(1280, 720)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for i in 30: await process_frame
	if not QA.enter_game(world): quit(1); return
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	for i in 120: await process_frame
	world.rng.seed = 1783
	seed(1783)
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand"]
	world.content523_enter_land(4, [33265,32412,33269,32416], waive)
	for i in 350:
		world.hp = world.max_hp
		await process_frame
	var seen := {}
	var checked := 0
	var cooked := 0
	var failures := []
	for slot: Dictionary in world.field_population.slots:
		var actor: Variant = slot.get("monster")
		if not is_instance_valid(actor) or actor.dead or not actor.visible: continue
		var id := int(actor.loot_source_identity.get("source_npc_id",-1))
		var view: Variant = actor.source_m_view
		if seen.has(id) or not is_instance_valid(view) or not is_instance_valid(view.get("_preview")): continue
		seen[id] = true
		var p: Variant = view._preview
		if p._cooked != null: cooked += 1
		var here: Vector2 = actor.global_position
		if not p.cancel_walk_root_motion or view.global_position != here: failures.append([id,"binding"])
		for role: String in ["idle","walk","attack","idle"]:
			if not p._playback_tracks.has(role) or view._absent_roles.has(role): continue
			for direction in [1,3,5,7]:
				var frames: Array = p._playback_tracks[role].directions[direction]
				if frames.is_empty(): continue
				var tm := 0.0
				var positions: Array[Vector2] = []
				if not p.advance_reference_source(0.0,role,direction): continue
				for frame: Dictionary in frames:
					p._clock = tm
					if not p.advance_reference_source(0.0,role,direction): break
					var rect: Rect2 = view.displayed_body_bounds()
					positions.append(Vector2(rect.get_center().x,rect.end.y)-here)
					if role != "walk" and p.position != Vector2.ZERO: failures.append([id,role,direction,"stale"])
					tm += CLOCK.duration(frame)
				if role != "walk" or positions.size() < 3: continue
				var drift: Vector2 = positions.back()-positions.front()
				var raw: Vector2 = drift-p.position
				print("GROUND_TRACK ",id," ",p._cooked!=null," ",direction," ",raw," -> ",drift)
				if raw.length() >= 20.0:
					checked += 1
					if drift.length() >= raw.length(): failures.append([id,role,direction,"travel"])
		if here != actor.global_position: failures.append([id,"moved"])
		if seen.size() >= 5: break
	if "--expect-cooked" in OS.get_cmdline_user_args() and cooked == 0: failures.append("missing cooked coverage")
	print("GROUND_DONE ",seen.keys()," tracks=",checked," failures=",failures)
	world.queue_free()
	await process_frame
	quit(0 if checked > 0 and failures.is_empty() else 1)
