extends SceneTree
## Actual Main, the original 던전 window: 월드 던전 and 마스터 던전 show the
## original entrance picture on every card and one card for each dungeon name,
## 마스터 던전 opens its own original page, a card paid in another currency shows
## that currency, 특수 던전 has no six same-named 듀펠게넌 cards, and the 시간
## 충전석 list sells no retired one. Without the original pack only the rows run.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DUNGEON = preload("res://scripts/dungeons/competition_dungeon523.gd")
const LIST = preload("res://scripts/dungeons/special_dungeon_list523.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DUNGEON_CARD_LIST_FAIL: ", label)
	return ok

func _initialize() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for _i: int in count: await process_frame

func run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); current_scene = world
	world.save_timer = -1000000.0
	check(QA.enter_game(world), "actual Main map entry")
	await QA.wait_for_aden_source(self, world)
	await frames(10)
	rows()
	var controller: Node = world.hud.original_main_ui_controller
	var window: RefCounted = null
	if is_instance_valid(controller):
		world.level = 95; world.gold = 50000000
		world.hud.open_source_dungeons()
		await frames(10)
		window = controller.dungeon_window()
	var original: bool = window != null and window.is_open()
	if original: await cards(world, window)
	world.queue_free(); await frames(2)
	print("DUNGEON_CARD_LIST_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures}, original, "the cards of the original 던전 window", "the original 523 UI pack")))
	quit(0 if failures.is_empty() else 1)

func rows() -> void:
	for category: int in [DUNGEON.WORLD, DUNGEON.MASTER]:
		var names: Array = DUNGEON.entries(category).map(func(row: Dictionary) -> String: return str(row.name))
		check(names.all(func(name: String) -> bool: return names.count(name) == 1), "one card for each dungeon name: %s" % [names])

func cards(world: Node, window: RefCounted) -> void:
	window._set_tab("special"); await frames(6)
	var names: Array = window.rows.map(func(entry: Dictionary) -> String: return window.special_name(entry))
	check(names.size() == 10 and names.all(func(name: String) -> bool: return names.count(name) == 1), "특수 던전 has no repeated card: %s" % [names])
	check(window.rows.all(func(entry: Dictionary) -> bool: return int(entry.row.get("SpecialDungeonTypeID", 0)) != LIST.ELF_DEFENSE_TYPE), "요정 숲 방어전 is entered from its own window")
	for tab: String in ["world", "master"]:
		window._set_tab(tab); await frames(6)
		check(window._master_page() == (tab == "master"), "마스터 던전 has its own original page: " + tab)
		var here: Array = lobby_ids(world)
		var reads: Dictionary = {}
		var indices: Array[int] = []
		for i: int in window.rows.size(): indices.append(i)
		window._prepare_competition_cards(indices, reads, world, here)
		var content := Node2D.new()
		root.add_child(content)
		for i: int in indices:
			var entry: Dictionary = window.rows[i]
			var built: Dictionary = window._build_competition_card(i, reads, content, Vector2(1000, 600), world, here)
			if not check(built.get("ok", false), "card #%d is built" % int(entry.id)): continue
			window._competition_picture(built.scene, i)
			check(built.scene.get_meta("competition523_art_loaded", false), "card #%d %s shows its original entrance picture" % [int(entry.id), entry.name])
			var shown: Array = texts(built.scene)
			check(shown.has(str(entry.name)) and not shown.any(func(text: String) -> bool: return text.contains("#")), "card #%d shows the plain name: %s" % [int(entry.id), shown])
			if int(entry.tariff.get("CurrencyID", 0)) != 1:
				var coin: Dictionary = window._currency_picture(int(entry.view.get("CurrencyAssetId", 0)))
				check(not coin.is_empty() and sprites(built.scene).has(coin.texture), "card #%d shows its own currency" % int(entry.id))
		content.queue_free(); await frames(2)
	window._set_tab("special"); await frames(6)
	window._open_time(0); await frames(6)
	var chargers: Array = window._recharger_rows(world)
	check(not chargers.is_empty(), "the 시간 충전석 list has its rows")
	for row: Dictionary in chargers:
		check(int(row.owned) > 0 or not (RETIRED.item(row.item_id) or RETIRED.display_name(row.name) or str(row.name).contains("사용불가")), "no retired 충전석 is sold: %s" % row.name)

func lobby_ids(world: Node) -> Array:
	return DUNGEON.lobby(int(world.orim_current_land().get("land_id", -1))).get("ids", [])

func texts(node: Node) -> Array:
	return ([node] + node.find_children("*", "", true, false)).filter(func(part: Node) -> bool: return part.has_meta("source_text")).map(func(part: Node) -> String: return str(part.get_meta("source_text").original_options.text))

func sprites(node: Node) -> Array:
	return node.find_children("*", "Sprite2D", true, false).map(func(sprite: Node) -> Texture2D: return sprite.texture)
