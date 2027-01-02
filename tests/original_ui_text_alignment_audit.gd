extends SceneTree
## Text alignment audit for the original 523 UI (user 2026-12-08: names and
## labels sit slightly low, columns do not line up). Actual Main with the
## original pack (-- --source523-pack=<dir> --window=<name> [--shot=<dir>]).
## Every visible original Text (sprite_scene OriginalText and button titles)
## in the opened window is placed three ways, in screen pixels (1280x720):
##   cocos : Cocos2d-x 3.x ui::Text rules (auto-size isCustomSize=0 Text is
##           sized to its text and placed by its anchor; FontAtlas whole-pixel
##           advances, ascender and metrics.height line pitch) using the
##           original font's own tables (source_font_metrics.gd)
##   old   : the previous renderer (Godot draw_string: fractional advances,
##           ascent+descent line pitch, stored editor size for every Text)
##   now   : source_text.gd line_placements() as drawn
## and the first line's left/right/baseline differences are reported.
## Without the pack the test reports SKIPPED. user:// is put back.
const QA = preload("res://tests/qa_class_selection.gd")
const METRICS = preload("res://scripts/ui/original_ui/source_font_metrics.gd")
var user_files: Dictionary = {}
var w: Node
var hud: Node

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

func labels(node: Node, out: Array) -> void:
	if node is Node2D and node.has_method("line_placements") and node.get("original_font") != null and (node as Node2D).is_visible_in_tree():
		out.append(node)
	for child: Node in node.get_children(): labels(child, out)

func outline_of(o: Dictionary) -> int:
	return int(o.get("outlineSize", 0)) if bool(o.get("outlineEnabled", false)) else 0

## Cocos2d-x 3.x reference (independent of source_text.gd's code path).
func cocos_lines(l: Node2D) -> Array:
	var f: FontFile = l.original_font
	var o: Dictionary = l.original_options
	var fs: int = int(o.fontSize)
	var ol: int = outline_of(o)
	var lh: float = METRICS.line_height(f, fs) + 2.0 * ol
	var asc: float = METRICS.ascent(f, fs)
	var sp: float = float(o.get("_line_spacing", 0.0))
	var size: Vector2 = l.original_size
	var lines: PackedStringArray = l.source_lines
	var n: int = lines.size()
	var text_h: float = n * lh + maxf(0.0, n - 1) * sp
	var auto: bool = str(o.get("_type", "")) == "TextOptions" and not bool(o.get("isCustomSize", true)) and not bool(o.widgetOptions.get("ignoreSize", false))
	var out: Array = []
	var widths: Array = []
	var widest: float = 0.0
	for line: String in lines:
		var lw: float = METRICS.width(f, line, fs)
		widths.append(lw); widest = maxf(widest, lw)
	var left: float; var top: float; var box_w: float
	if auto:
		var ax: float = float(o.widgetOptions.anchorPoint[0]); var ay: float = float(o.widgetOptions.anchorPoint[1])
		box_w = widest + 2.0 * ol
		# content anchored at the widget anchor point (local: ax*W, -ay*H)
		left = ax * size.x - ax * box_w
		top = -ay * size.y - (1.0 - ay) * text_h
	else:
		box_w = size.x; left = 0.0; top = -size.y
		var used: float = text_h
		if str(o.get("_type", "")) == "TextOptions" and size.y > 0.0 and used > size.y: used = floorf(size.y / lh) * lh
		if int(o.vAlignment) == 1: top += (size.y - used) / 2.0
		elif int(o.vAlignment) == 2: top += size.y - used
	for i: int in n:
		var x: float = left + ol
		if int(o.hAlignment) == 1: x += (box_w - 2.0 * ol - widths[i]) / 2.0
		elif int(o.hAlignment) == 2: x += box_w - 2.0 * ol - widths[i]
		out.append({"x": x, "y": top + ol + asc + i * (lh + sp), "width": widths[i]})
	return out

## The previous source_text.gd placement (Godot metrics, stored size).
func old_lines(l: Node2D) -> Array:
	var f: FontFile = l.original_font
	var o: Dictionary = l.original_options
	var fs: int = int(o.fontSize)
	var lh: float = f.get_height(fs)
	var sp: float = float(o.get("_line_spacing", 0.0))
	var size: Vector2 = l.original_size
	var lines: PackedStringArray = l.source_lines
	var height: float = lh * lines.size() + sp * maxf(0.0, lines.size() - 1)
	var y: float = -size.y + f.get_ascent(fs)
	var constrained: bool = str(o.get("_type", "")) == "TextOptions" and not bool(o.widgetOptions.get("ignoreSize", false)) and size.y > 0.0
	if constrained and height > size.y: height = floorf(size.y / lh) * lh
	if int(o.vAlignment) == 1: y += (size.y - height) / 2.0
	elif int(o.vAlignment) == 2: y += size.y - height
	var out: Array = []
	for line: String in lines:
		var lw: float = f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x: float = 0.0
		if int(o.hAlignment) == 1: x = (size.x - lw) / 2.0
		elif int(o.hAlignment) == 2: x = size.x - lw
		out.append({"x": x, "y": y, "width": lw})
		y += lh + sp
	return out

func measure(name: String) -> Dictionary:
	var found: Array = []
	labels(root, found)
	var rows: Array = []
	var stats := {"labels": 0, "lines": 0, "old_max_dx": 0.0, "old_max_dright": 0.0, "old_max_dy": 0.0, "old_over_1px": 0, "now_max_dx": 0.0, "now_max_dright": 0.0, "now_max_dy": 0.0, "now_over_1px": 0}
	for l: Node2D in found:
		var t: Transform2D = l.get_global_transform_with_canvas()
		var ref: Array = cocos_lines(l)
		var old: Array = old_lines(l)
		var now: Array = l.line_placements()
		stats.labels += 1
		for i: int in mini(ref.size(), mini(old.size(), now.size())):
			if str(l.source_lines[i]).strip_edges().is_empty(): continue
			stats.lines += 1
			var r0: Vector2 = t * Vector2(ref[i].x, ref[i].y)
			var r1: Vector2 = t * Vector2(ref[i].x + ref[i].width, ref[i].y)
			var entry := {}
			for kind: String in ["old", "now"]:
				var p: Dictionary = (old if kind == "old" else now)[i]
				var pw: float = float(p.width) if float(p.width) >= 0.0 else METRICS.width(l.original_font, str(l.source_lines[i]), int(l.original_options.fontSize))
				var a: Vector2 = t * Vector2(p.x, p.y)
				var b: Vector2 = t * Vector2(p.x + pw, p.y)
				var dx: float = a.x - r0.x; var dr: float = b.x - r1.x; var dy: float = a.y - r0.y
				stats[kind + "_max_dx"] = maxf(stats[kind + "_max_dx"], absf(dx))
				stats[kind + "_max_dright"] = maxf(stats[kind + "_max_dright"], absf(dr))
				stats[kind + "_max_dy"] = maxf(stats[kind + "_max_dy"], absf(dy))
				if absf(dx) > 1.0 or absf(dr) > 1.0 or absf(dy) > 1.0: stats[kind + "_over_1px"] += 1
				entry[kind] = [snappedf(dx, 0.01), snappedf(dr, 0.01), snappedf(dy, 0.01)]
			var o: Dictionary = l.original_options
			entry["text"] = str(l.source_lines[i]).left(24)
			entry["node"] = str(l.get_parent().get_parent().name) if l.get_parent() != null and l.get_parent().get_parent() != null else ""
			entry["type"] = str(o.get("_type", ""))
			entry["custom"] = bool(o.get("isCustomSize", true))
			entry["anchor"] = o.widgetOptions.get("anchorPoint", []) if o.has("widgetOptions") else []
			entry["h"] = int(o.get("hAlignment", 0)); entry["v"] = int(o.get("vAlignment", 0))
			entry["screen"] = [snappedf(r0.x, 0.1), snappedf(r0.y, 0.1)]
			rows.append(entry)
	return {"window": name, "stats": stats, "rows": rows}

func open_window(name: String) -> bool:
	match name:
		"hud": return true
		"inventory": hud.toggle_inventory()
		"character": hud.open_character()
		"stat": hud.open_stat_distribution()
		"status": hud.open_detailed_status()
		"shop": hud.open_shop()
		"exchange": hud.open_frozen_exchange()
		"crafting": hud.open_crafting()
		"collection": hud.open_equipment_collections()
		"itembook": hud.open_item_book()
		"monsterbook": hud.open_monsterbook523()
		"cards": hud.open_catalog("변신")
		"quests": hud.open_quests()
		"skills": hud.open_skills()
		"settings": hud.open_settings_info()
		"schedule": hud.open_schedule()
		"clan": hud.open_clan523()
		"buff": hud.open_buff_info()
		"titles": hud.open_titles523()
		"mastery": hud.open_weapon_mastery()
		"growth": hud.open_growth("emblems")
		"guardians": hud.open_growth("guardians")
		_: return false
	return true

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(1280, 720)
	var name: String = arg("window", "hud")
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene = w
	w.save_timer = -100000
	var result := {}
	var skipped: bool = true
	if QA.enter_game(w, "기사"):
		hud = w.hud
		w.field_population.set_process(false); w.player.set_physics_process(false)
		w._clear_monsters(); w._clear_drops()
		w.level = 85
		await frames(10)
		var controller: Variant = hud.get("original_main_ui_controller")
		if is_instance_valid(controller) and name == "hudperf":
			# The HUD sets its texts every frame; an unchanged value must take
			# source_text's same-text path (no relayout, no redraw).
			skipped = false
			w.field_population.set_process(true); w.player.set_physics_process(true)
			var found: Array = []
			labels(root, found)
			var draws := {"n": 0}
			var snapshots := {}
			for l: Node2D in found:
				l.draw.connect(func() -> void: draws.n += 1)
				snapshots[l.get_instance_id()] = l.original_options
			var frames_run: int = int(arg("frames", "600"))
			var started: int = Time.get_ticks_usec()
			var relayouts: int = 0
			for i: int in frames_run:
				if i == frames_run / 2: w.hp = maxi(1, int(w.hp) - 50)
				await process_frame
				for l: Node2D in found:
					if not is_instance_valid(l): continue
					# configure() commits a new options snapshot; the same-text
					# path keeps the committed one.
					if not is_same(snapshots[l.get_instance_id()], l.original_options):
						relayouts += 1
						snapshots[l.get_instance_id()] = l.original_options
			var rows := {"visible_hud_texts": found.size(), "relayouts": relayouts, "redraws": draws.n,
				"relayouts_per_frame": snappedf(float(relayouts) / frames_run, 0.001), "redraws_per_frame": snappedf(float(draws.n) / frames_run, 0.001)}
			result = {"window": name, "frames": frames_run, "wall_ms": (Time.get_ticks_usec() - started) / 1000, "text": rows}
		elif is_instance_valid(controller):
			skipped = false
			if open_window(name):
				await frames(20)
				while controller.production_window() != null and controller.production_window().filling(): await process_frame
				await RenderingServer.frame_post_draw
				result = measure(name)
				var shot: String = arg("shot")
				if not shot.is_empty():
					DirAccess.make_dir_recursive_absolute(shot)
					preload("res://scripts/ui/screen_capture.gd").save_screen(root, shot.path_join(name + ".png"))
			else:
				result = {"window": name, "error": "unknown window"}
	if is_instance_valid(w): w.queue_free()
	await frames(4)
	restore_user("user://")
	if skipped:
		print("TEXT_ALIGNMENT_AUDIT_RESULT ", JSON.stringify({"result": "SKIPPED"}))
		quit(0); return
	var out: String = arg("json")
	if not out.is_empty():
		var file := FileAccess.open(out, FileAccess.WRITE)
		if file != null: file.store_string(JSON.stringify(result, " ")); file.close()
	print("TEXT_ALIGNMENT_AUDIT_RESULT ", JSON.stringify({"window": name, "stats": result.get("stats", {}), "text": result.get("text", {}), "error": result.get("error", "")}))
	quit(0)
