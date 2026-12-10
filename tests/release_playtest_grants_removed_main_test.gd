extends SceneTree
## User 2026-12-10 "검수 도구 다 빼. 세이브가 돌아오면 다 할 수 있다": a release
## (phone) build grants nothing. The phone APK is a release export with the
## twilight_playtest feature, so playtest() is true there; every grant path
## (catalog test grants, 아데나 1억, gacha tickets, the card-pack debug draw,
## the boot-time full card collection, 수호성 다이아 +N) must be gated by
## developer_ui() instead, and a new character starts with 0 adena.
## Source part: no script may gate anything on playtest() except the listed
## non-granting uses. Runtime part: the actual Main in the release preview.
const QA := preload("res://tests/qa_class_selection.gd")
const FLAGS := preload("res://scripts/boot/build_flags.gd")
## file -> the only lines that may still call playtest() (none of them grants).
const PLAYTEST_ALLOWED := {
	"res://scripts/boot/build_flags.gd": ["static func playtest() -> bool:"],
	"res://scripts/ui/renewal_hud.gd": ["return preload(\"res://scripts/boot/build_flags.gd\").playtest()"],
	# The save namespace: a phone keeps loading its existing save file.
	"res://scripts/characters/save_profile.gd": ["full_cards_active", "current_base_path", "allows_roster"],
	# The growth lab needs an explicit --growth-lab launch argument.
	"res://scripts/growth/growth_runtime.gd": ["var development: bool"],
}
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RELEASE_PLAYTEST_GRANTS_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func scripts_under(path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files():
		if file.ends_with(".gd"): out.append(path.path_join(file))
	for sub: String in dir.get_directories(): scripts_under(path.path_join(sub), out)

func source_rules() -> void:
	var files: Array[String] = []
	scripts_under("res://scripts", files)
	var offenders: Array[String] = []
	for path: String in files:
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for index: int in lines.size():
			var line: String = lines[index]
			if not (line.contains("build_flags.gd\").playtest()") or line.contains("FLAGS.playtest()") or line.contains("static func playtest()")): continue
			var allowed: bool = false
			for marker: String in PLAYTEST_ALLOWED.get(path, []):
				# A save_profile line is allowed inside its named function.
				if line.contains(marker) or (path.ends_with("save_profile.gd") and _inside(lines, index, marker)): allowed = true
			if not allowed: offenders.append("%s:%d" % [path, index + 1])
	check(offenders.is_empty(), "no grant or game-state path is gated by playtest(): " + str(offenders))
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	for fn: String in ["_grant_playtest_catalog_item", "_grant_playtest_catalog_variant", "_grant_playtest_aden", "_on_card_pack_draw_requested"]:
		var at: int = world.find("func " + fn + "(")
		check(at >= 0 and world.substr(at, 260).contains("developer_ui()"), fn + " is a developer-build tool")
	check(not world.contains("_full_cards_playtest_active():\n\t\tvar playtest_totals") and world.contains("_full_cards_playtest_active() and preload(\"res://scripts/boot/build_flags.gd\").developer_ui()"), "the boot-time full card grant is developer-build only")
	var hud: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	var grant_tools: int = hud.find("func catalog_grant_tools_visible()")
	check(grant_tools >= 0 and hud.substr(grant_tools, 120).contains("return developer_tools_visible()"), "catalog grant tools follow the developer gate")
	var growth: String = FileAccess.get_file_as_string("res://scripts/growth/growth_runtime.gd")
	var gems: int = growth.find("\"guardian_debug_gems\":")
	check(gems >= 0 and growth.substr(gems, 200).contains("developer_ui()"), "수호성 다이아 grant is developer-build only")

func _inside(lines: PackedStringArray, index: int, fn: String) -> bool:
	for back: int in range(index, -1, -1):
		if lines[back].begins_with("static func ") or lines[back].begins_with("func "): return lines[back].contains(fn)
	return false

func run() -> void:
	source_rules()
	# Release (phone) screens inside this debug run.
	FLAGS.release_screens_preview = true
	check(not FLAGS.developer_ui(), "release preview has no developer UI")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "기사"), "actual Main new character")
	for i: int in 6: await process_frame
	check(int(world.gold) == 0, "a new character starts with 0 adena: " + str(world.gold))
	var hud: Node = world.hud
	check(not hud.catalog_grant_tools_visible(), "no catalog grant tools in the release build")
	var bag: Dictionary = world.inventory.duplicate(true)
	var gold: int = int(world.gold)
	world._grant_playtest_aden()
	world._grant_playtest_catalog_item("체력 회복제 (각인)", 10)
	world._grant_playtest_catalog_variant("m523:item:233", 10)
	check(int(world.gold) == gold and world.inventory == bag, "grant requests change nothing in the release build")
	if hud.has_method("open_catalog"):
		hud.open_catalog("아이템")
		for i: int in 3: await process_frame
		check(not (is_instance_valid(hud.catalog_test_toggle) and hud.catalog_test_toggle.visible), "the item catalog shows no test-grant toggle")
		check(not (is_instance_valid(hud.playtest_grant_button) and hud.playtest_grant_button.is_visible_in_tree()), "the item catalog shows no grant button")
	world.queue_free()
	for i: int in 2: await process_frame
	FLAGS.release_screens_preview = false
	print("RELEASE_PLAYTEST_GRANTS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
