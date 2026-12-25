extends SceneTree
## Phone reports 523.1854-1868: every card draw ticket hitched 1.2-2.0 s,
## card.ticket_reveal_setup 0.3-1.0 s of it (ui.window_root 0.2-0.8,
## ui.window_configure x12): the original 카드 뽑기 result window
## (BMShop/BM_Gacha) is built anew for every draw. Actual Main with the
## original UI pack: the same eleven 성물 cards are revealed ten times through
## the HUD's own path (present_card_reveal -> card_gacha_result), each reveal
## opened in full (모두 확인) and closed by its full-screen taps. Recorded per
## reveal: the synchronous reveal call, the longest and mean frame of the
## 20 frames from the frame holding the reveal, and the window's filled
## result, which must be the same on every reveal (set, page count, backs,
## pictures). The built window's picture state (every canvas item's path,
## transform, visibility, colour, z, texture size/region and text) is
## fingerprinted right after the reveal (the synchronous build, before any
## clip advances; the reel shuffle seeded) and, for the record only, after
## 모두 확인 (clips advance by frame time); the same cards give the same
## built fingerprint on every reveal, and the cached scene
## projections are byte-identical before and after the ten reveals.
## Without the original files: SKIPPED.
const FRESH = preload("res://tests/support/fresh_start.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const DRAWS: int = 10
const SCENE = preload("res://scripts/ui/original_ui/sprite_scene.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CARD_GACHA_REOPEN_FAIL ", label)
	return ok

var aside: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func frames(count: int, from_usec: int = -1) -> Array:
	var times: Array = []
	var last: int = Time.get_ticks_usec() if from_usec < 0 else from_usec
	for i: int in count:
		await process_frame
		var now: int = Time.get_ticks_usec()
		times.append(now - last)
		last = now
	return times

## Picture state of a built scene, as text lines (no instance identities).
static func fingerprint(node: Node, path: String, lines: PackedStringArray) -> void:
	var line: String = path + ":" + node.get_class()
	if node is CanvasItem:
		var item: CanvasItem = node
		line += " v%s m%s sm%s" % [str(item.visible), str(item.modulate), str(item.self_modulate)]
	if node is Node2D:
		var n2: Node2D = node
		line += " t%s z%d" % [str(n2.transform), n2.z_index]
	if node is Sprite2D:
		var sprite: Sprite2D = node
		line += " tex%s r%s/%s f%d c%s" % [str(sprite.texture.get_size()) if sprite.texture != null else "-", str(sprite.region_enabled), str(sprite.region_rect), sprite.frame, str(sprite.centered)]
	if node is Control:
		line += " ctl%s/%s" % [str((node as Control).position), str((node as Control).size)]
	var text: Variant = node.get("text")
	if text is String: line += " text=" + str(text)
	lines.append(line)
	for child: Node in node.get_children():
		fingerprint(child, path + "/" + str(child.name).get_slice("@", 0), lines)

static func print_of(window: RefCounted) -> Array:
	var lines := PackedStringArray()
	if window != null and window.is_open(): fingerprint(window._scene, "root", lines)
	return [lines.size(), "\n".join(lines).sha256_text()]

static func cache_digest() -> String:
	var keys: Array = SCENE._scoped_trees.keys()
	keys.sort()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	for key: Variant in keys:
		hash.update(str(key).to_utf8_buffer())
		hash.update(var_to_bytes(SCENE._scoped_trees[key][1]))
	return hash.finish().hex_encode()

func _finish(report: Dictionary, skipped: bool = false) -> void:
	report["checks"] = checks
	report["failures"] = failures
	report["skipped"] = skipped
	FRESH.restore(aside)
	print("CARD_GACHA_REOPEN_RESULT ", JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

## Comparable shape of a filled result (no node identities).
static func shape(filled: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: String in ["set", "pages", "shown", "bonus", "pictures", "backs", "dealing"]:
		out[key] = filled.get(key)
	return out

func _run() -> void:
	# A new character, not whatever save an earlier check of the lane left.
	aside = FRESH.set_aside()
	check(not aside.has("error"), "the profile's earlier save is set aside: %s" % str(aside.get("error", "")))
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world._clear_monsters()
	await frames(30)
	var start: String = FRESH.start_problem(world)
	check(start.is_empty(), "the check starts with a new living character in the start village: %s" % start)
	var hud: Node = world.hud
	var controller: Node = hud.get("original_main_ui_controller")
	if DEF.not_installed() or not is_instance_valid(controller) or not controller.feature_window_available("card_gacha_result"):
		print("CARD_GACHA_REOPEN SKIPPED: needs the original 523 pack and UI pack")
		world.queue_free()
		_finish({}, true)
		return
	var rows: Array = []
	for record: Dictionary in world.catalog_db.get("성물", []):
		rows.append({"id":preload("res://scripts/card_draw_fusion.gd").card_id(record), "name":str(record.get("name", "")), "grade":str(record.get("grade", ""))})
		if rows.size() >= 11: break
	if not check(rows.size() == 11, "eleven original 성물 cards"):
		_finish({})
		return
	var draws: Array = []
	var first_shape: Dictionary = {}
	var first_prints: Array = []
	var cache_after_first: String = ""
	for draw: int in DRAWS:
		await process_frame
		var frame_start: int = Time.get_ticks_usec()
		var started: int = Time.get_ticks_usec()
		seed(1868)
		hud.present_card_reveal("성물", {"ok":true, "category":"성물", "results":rows.duplicate(true), "count":rows.size(), "message":"상점 뽑기"}, false)
		var reveal_usec: int = Time.get_ticks_usec() - started
		var details: Dictionary = {}
		for name: String in ["ui.window_root", "ui.window_bind", "ui.window_configure", "ui.window_fill", "ui.scene_record_read", "ui.page_verified_decode", "ui.texture_new", "ui.window_attach"]:
			var row: Array = HITCH._details.get(name, [0, 0, 0])
			details[name] = [int(row[0]) / 1000, int(row[1])]
		var window: RefCounted = controller.feature_window("card_gacha_result")
		var built_print: Array = print_of(window)
		var times: Array = await frames(20, frame_start)
		var opened: bool = window != null and window.is_open()
		check(opened, "draw %d: the original card draw window is open" % draw)
		var filled: Dictionary = window.last_result.get("filled", {}) if window != null else {}
		var current: Dictionary = shape(filled)
		if draw == 0: first_shape = current
		check(current == first_shape and current.get("set") == "Nd_CardSet" and int(current.get("backs", 0)) == 10, "draw %d: the same face-down first page: %s" % [draw, str(current)])
		var open_print: Array = []
		if opened:
			window.open_all()
			await frames(10)
			open_print = print_of(window)
			# A tap on the background leaves no card unseen: each page is turned first.
			check(window._next().get("waiting_for_faces", false) and window.is_open(), "draw %d: a tap before the cards are turned closes nothing" % draw)
			for page: int in window.pages():
				if page > 0: window.open_all()
				var turning: int = Time.get_ticks_msec()
				while not window._pending_faces.is_empty() and Time.get_ticks_msec() - turning < 20000: await process_frame
				check(window._pending_faces.is_empty(), "draw %d: every card of page %d turns by itself" % [draw, page])
				window._next()
				await frames(10)
		check(window == null or not window.is_open(), "draw %d: the window closes" % draw)
		if draw == 0:
			first_prints = [built_print, open_print]
			cache_after_first = cache_digest()
		check(built_print == first_prints[0], "draw %d: the built window has the same picture state as the first reveal: %s" % [draw, str(built_print)])
		check(not hud.is_card_reveal_busy(), "draw %d: the reveal is released" % draw)
		var longest: int = 0
		var total: int = 0
		for t: int in times:
			longest = maxi(longest, int(t))
			total += int(t)
		draws.append({"print": [built_print, open_print], "reveal_ms": reveal_usec / 1000, "max_frame_ms": longest / 1000, "mean_frame_ms": snappedf(float(total) / times.size() / 1000.0, 0.1), "details": details})
	var reveal: Array = []
	var maxima: Array = []
	for row: Dictionary in draws:
		reveal.append(row.reveal_ms)
		maxima.append(row.max_frame_ms)
	check(cache_digest() == cache_after_first and not cache_after_first.is_empty(), "the cached scene projections are unchanged by ten reveals")
	world.queue_free()
	await frames(4)
	_finish({"cache_digest": cache_after_first, "reveal_ms": reveal, "max_frame_ms": maxima, "draws": draws})
