extends SceneTree
## Card awakening result screen (Change_Upgrade_Skill_Awaken.csb), actual
## Main with the original 523 pack (-- --source523-pack=<dir> [--shot=<dir>]).
## Captures the waiting prompt (Start -> Fx_Loop) and the settled outcome.
const QA = preload("res://tests/qa_class_selection.gd")
## Optional: --category=변신|인형 --grade=<grade>.
var user_files: Dictionary = {}
func _initialize() -> void: call_deferred("run")
func arg(key: String, fallback: String = "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--" + key + "="): return a.get_slice("=", 1)
	return fallback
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
var card_rect: Rect2i
var colours: Dictionary = {}
func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	# Mean colour of the card's own rectangle (frame + picture) on screen.
	if card_rect.size.x > 0:
		var sum := Vector3.ZERO
		var area: Rect2i = card_rect.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				var c: Color = image.get_pixel(x, y)
				sum += Vector3(c.r, c.g, c.b)
		var n: float = float(maxi(1, area.size.x * area.size.y))
		colours[name] = [snappedf(sum.x / n * 255.0, 0.1), snappedf(sum.y / n * 255.0, 0.1), snappedf(sum.z / n * 255.0, 0.1)]
	var dir: String = arg("shot")
	if dir.is_empty(): return
	DirAccess.make_dir_recursive_absolute(dir)
	image.save_png(dir.path_join(name + ".png"))
func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(1280, 720)
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w
	w.save_timer = -100000
	var info := {}
	if QA.enter_game(w, "기사"):
		var hud: Node = w.hud
		w.field_population.set_process(false); w.player.set_physics_process(false)
		w._clear_monsters(); w._clear_drops()
		await frames(10)
		w.presentation_settings["reduced_motion"] = false
		w.presentation_settings["impact_intensity"] = 1.0
		w.set_process(false)
		var card: Dictionary = {}
		var want_success: bool = arg("outcome", "success") == "success"
		for row: Dictionary in w.catalog_db.get(arg("category", "변신"), []):
			if preload("res://scripts/ui/source_card_presentation.gd").detail(row, true, false).get("texture") is Texture2D and str(row.get("grade","")) == arg("grade", "영웅"):
				card = row; break
		info["card"] = str(card.get("name", ""))
		var outcome: Dictionary = {"ok":true,"success":want_success,"skill_name":"헬파이어 · Lv.1","bonus_lines":["변신 각성 옵션 1"] if want_success else []}
		if arg("mode") == "assets":
			var P = preload("res://scripts/ui/source_card_presentation.gd")
			info["assets"] = str(card.get("source_ui_assets", {}))
			var dir: String = arg("shot")
			DirAccess.make_dir_recursive_absolute(dir)
			for spec: Array in [["display", true, false], ["illustration", true, true], ["hided", false, true]]:
				var got: Dictionary = P.detail(card, spec[1], spec[2])
				info[spec[0]] = {"role": str(got.get("role","")), "status": str(got.get("status","")), "size": str((got.texture as Texture2D).get_size()) if got.get("texture") is Texture2D else ""}
				if got.get("texture") is Texture2D: (got.texture as Texture2D).get_image().save_png(dir.path_join("card_" + spec[0] + ".png"))
			w.queue_free(); await frames(4); restore_user("user://")
			print("AWAKEN_CAPTURE ", JSON.stringify(info)); quit(0); return
		if arg("mode") == "skill":
			w.card_draw_fusion.grant_full_collection_for_playtest(2)
			w.gold = 100000000
			var category: String = arg("category", "변신")
			for row: Dictionary in w.catalog_db.get(category, []):
				if str(row.get("grade","")) != arg("grade", "영웅"): continue
				var identity: String = str(preload("res://scripts/ui/source_card_presentation.gd").CARDS.card_id(row))
				if not w.skill_awakening.view(identity).get("ok", false): continue
				hud.open_card_skill_awakening(category, identity)
				await frames(6)
				var sp: RefCounted = hud.original_main_ui_controller.feature_window("card_awakening")
				if sp != null and sp.is_open():
					info["skill_target"] = identity; info["skill_card"] = str(row.get("name","")); break
			await frames(30); await shot("skill_awakening_window")
			var sp2: RefCounted = hud.original_main_ui_controller.feature_window("card_awakening")
			info["skill_open"] = sp2 != null and sp2.is_open()
			if sp2 != null: info["skill_fill"] = str(sp2.get("last_result"))
			w.queue_free(); await frames(4); restore_user("user://")
			print("AWAKEN_CAPTURE ", JSON.stringify(info)); quit(0); return
		if arg("mode") == "option":
			for id: String in w.option_awakening.core.catalog.get(arg("category", "변신"), {}):
				w._on_option_awakening_open_requested(arg("category", "변신"), id)
				await frames(6)
				if hud.source_option_awakening_is_open():
					info["option_target"] = id; break
			info["option_open"] = hud.source_option_awakening_is_open()
			await frames(30); await shot("option_awakening_window")
			var page: RefCounted = hud.original_main_ui_controller.feature_window("option_awakening")
			if page != null and page.get("_scene") != null:
				var cards := []
				for n: Node in page._scene.find_children("*", "Node2D", true, false):
					if n.has_meta("source_size") and str(n.name) in ["Card", "Panel_Root", "Img_Card", "Panel_Card"]:
						var n2 := n as Node2D
						cards.append({"path": str(page._scene.get_path_to(n)), "global": str(n2.global_position), "scale": str(n2.global_scale), "size": str(n.get_meta("source_size"))})
				info["option_cards"] = cards
			w.queue_free(); await frames(4); restore_user("user://")
			print("AWAKEN_CAPTURE ", JSON.stringify(info)); quit(0); return
		info["opened"] = hud.present_source_awakening_result(card, outcome, w.presentation_settings)
		var page: RefCounted = hud.original_main_ui_controller.feature_window("awakening_result") if is_instance_valid(hud.original_main_ui_controller) else null
		if page != null:
			var framed: Variant = page.call("target_card") if page.has_method("target_card") else page._scene.find_child("AwakeningTargetCard", true, false)
			if framed is Sprite2D:
				var r: Rect2 = (framed as Sprite2D).get_global_transform_with_canvas() * (framed as Sprite2D).get_rect()
				card_rect = Rect2i(r.grow(-4.0))
				info["card_rect"] = str(card_rect)
			await frames(30); await shot("awaken_wait_intro")
			await frames(90); await shot("awaken_wait_loop")
			info["phase_wait"] = str(page.phase())
			var input: Control = page._scene.get_node("AwakeningResultTouch")
			var at: Vector2 = input.get_global_transform_with_canvas() * (input.size * 0.5)
			for pressed: bool in [true, false]:
				var e := InputEventScreenTouch.new(); e.index = 0; e.position = Vector2(640, 360); e.pressed = pressed
				root.push_input(e, true); await process_frame
			await frames(8); await shot("awaken_touch_playing")
			await frames(400); await shot("awaken_after")
			info["card_mean_rgb"] = colours
			info["phase_after"] = str(page.phase())
			var nodes := []
			for n: Node in page._scene.find_children("AwakeningTarget*", "", true, false):
				var s := n as Sprite2D
				nodes.append({"name": str(n.name), "global_pos": str(s.global_position), "scale": str(s.global_scale), "size": str(s.texture.get_size() if s.texture else Vector2.ZERO)})
			info["cards"] = nodes
	w.queue_free(); await frames(4)
	restore_user("user://")
	print("AWAKEN_CAPTURE ", JSON.stringify(info))
	quit(0)
