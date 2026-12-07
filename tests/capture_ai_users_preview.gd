extends SceneTree
## Manual visual preview (not a CI gate): top row draws the procedural AI user
## look for every class with clan capes and name colours; bottom row draws the
## original 523 class body each would get (only with an installed or
## --source523-pack= pack). Saves a PNG.
##   godot --path <repo> --script res://tests/capture_ai_users_preview.gd -- <out.png>
const STATE = preload("res://scripts/ai_users/ai_user_state.gd")
const VISUAL = preload("res://scripts/ai_users/ai_user_visual.gd")
const BODY = preload("res://scripts/ai_users/ai_user_source_body.gd")
const MOTION = preload("res://scripts/animation/actor_motion.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://ai_users_preview.png"
	root.size = Vector2i(760, 560); DisplayServer.window_set_size(root.size)
	var stage := Node2D.new()
	root.add_child(stage)
	var bg := ColorRect.new(); bg.color = Color("3d4a34"); bg.size = Vector2(760, 560); stage.add_child(bg)
	var classes: Array = STATE.rules().get("classes", [])
	var clans: Array = STATE.rules().get("clans", [])
	var states: Array[String] = ["lawful","neutral","purple","chaotic","neutral"]
	for i: int in classes.size():
		var cls: Dictionary = classes[i]
		var holder := Node2D.new(); holder.position = Vector2(90 + i * 145, 200); holder.scale = Vector2(1.6, 1.6); stage.add_child(holder)
		var visual: Node2D = VISUAL.new()
		visual.body_color = Color(str(cls.color))
		visual.cape_color = Color(str(clans[i % clans.size()].color)) if i < clans.size() else Color(0,0,0,0)
		visual.weapon = {"ranged":"bow","magic":"staff"}.get(str(cls.attack_type), "dagger" if str(cls.id) == "darkelf" else "sword")
		visual.facing_left = i % 2 == 1
		visual.attack_progress = 0.6 if i == 2 else -1.0
		holder.add_child(visual)
		var label := Label.new()
		label.text = "[%s] %s" % [str(clans[i % clans.size()].name) if i < clans.size() else "", str(cls.name)]
		label.add_theme_color_override("font_color", STATE.name_color(states[i]))
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 3)
		label.position = Vector2(30 + i * 145, 70)
		stage.add_child(label)
		var body_holder := Node2D.new(); body_holder.position = Vector2(90 + i * 145, 480); stage.add_child(body_holder)
		var body: Node2D = BODY.new(); body_holder.add_child(body)
		var ok: bool = body.configure(BODY.context_for(str(cls.name), 1 + i % 2, str(cls.get("weapon","한손검"))), 12.0)
		if ok:
			var motion = MOTION.new(); motion.state = "idle"; motion.facing8 = 2 if i % 2 == 0 else 3
			for f: int in 4: body.advance(0.2, motion, true)
		var tag := Label.new(); tag.text = "원본 523" if ok else "원본 없음: " + str(body.problem).left(18)
		tag.position = Vector2(30 + i * 145, 500); tag.add_theme_color_override("font_color", Color.WHITE); stage.add_child(tag)
		print("AI_USERS_PREVIEW_BODY ", cls.name, " ", ok, " ", body.problem)
	for _i: int in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("AI_USERS_PREVIEW ", out)
	quit(0)
