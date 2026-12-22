extends SceneTree
## The paid shop's cards show the picture of the currency each product is paid
## with. Before: every card kept the authored editor sample, a gold coin
## (MainImg/Main_Icon_Money.png), beside "다이아 120" as well.
## Original link: MarketPayment (Unit, Class) -> Currency.AssetID ->
## AssetView.FilePath -> Image/UIImage/Payment_Icn_*.png.
## Needs --source523-pack. On actual Main at 2000x897, in the original shop
## window: every category tab and every listed product. The drawn texture is
## compared pixel by pixel with the original PNG decoded here from the image
## pack (alpha multiplied, as the client uploads it), and the node keeps its authored position, scale and anchor.
##   TWILIGHT_SHOP_ICON_SHOT=<dir> writes one picture per tab (needs a display).
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SHOP = preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
## Btn_Buy/Icon of UI/Shop/Shop_List_Slot.csb.
const ICON: int = 11964
## Currency.ID -> the original file, read from the pinned 523 tables by hand.
const EXPECTED: Dictionary = {
	1:"Payment_Icn_Adena.png", 4:"Payment_Icn_Gem.png", 21:"Payment_Icn_Claudia.png",
	31:"Payment_Icn_Mileage.png", 41:"Payment_Icn_Card.png", 2364:"BM_2401_BMMarket_Coin_Currency.png"}
## Offers paid with a CurrencyUnitClass source instead of a Currency:
## IntangibleItemClass (34) 마일리지 1, 다이아 2; ItemClass (4) #6171.
const SOURCES: Dictionary = {"34:1":31, "34:2":4, "4:6171":41}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_CURRENCY_ICON_FAIL: ", label)
	return ok

func frames(count: int = 3) -> void:
	for i: int in count: await process_frame

func run() -> void:
	var images: String = OS.get_environment("TWILIGHT_SOURCE523_IMAGES")
	var ready: bool = PRESENCE.definitions() and not images.is_empty() and not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty()
	if ready: await original(images)
	print("SHOP_CURRENCY_ICON_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, ready, "original shop window, tables and images on actual Main")))
	quit(0 if failures.is_empty() else 1)

func reference(images: String, file: String) -> Image:
	var path: String = images.path_join("originals/Image/UIImage").path_join(file)
	var picture := Image.new()
	if not FileAccess.file_exists(path) or picture.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK: return null
	picture.convert(Image.FORMAT_RGBA8)
	return picture

## The client uploads a PNG with its colours multiplied by its alpha; one step
## of rounding is allowed.
func same_pixels(drawn: Image, png: Image) -> bool:
	if drawn.get_size() != png.get_size(): return false
	for y: int in png.get_height():
		for x: int in png.get_width():
			var want: Color = png.get_pixel(x, y)
			var got: Color = drawn.get_pixel(x, y)
			if got.a8 != want.a8: return false
			for channel: int in 3:
				@warning_ignore("integer_division")
				if absi([got.r8, got.g8, got.b8][channel] - [want.r8, want.g8, want.b8][channel] * want.a8 / 255) > 1: return false
	return true

func original(images: String) -> void:
	root.size = Vector2i(2000, 897)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	world.save_timer = -100000
	if not check(QA.enter_game(world), "normal Main entry"): return
	world.player.set_physics_process(false)
	await frames(4)
	var references: Dictionary = {}
	for currency: int in EXPECTED:
		references[currency] = reference(images, EXPECTED[currency])
		check(references[currency] != null, "the original picture is installed: " + EXPECTED[currency])
		var asset_id: int = int(DEF.row("Currency", currency).get("AssetID", 0))
		check(DEF.rows("AssetView").any(func(row: Dictionary) -> bool: return int(row.AssetId) == asset_id and str(row.FilePath) == EXPECTED[currency]), "Currency %d names %s" % [currency, EXPECTED[currency]])
	world.hud.open_shop()
	await frames(4)
	var view: RefCounted = world.hud.original_main_ui_controller._shop_window
	if not check(view != null and view.is_open(), "the original shop window opens"): return
	var catalog: Object = view._panel.get_ref().catalog
	var seen: Dictionary = {}
	var cards: int = 0
	for index: int in view.tabs.size():
		view.select_tab(index)
		await frames()
		for at: int in view.products.size():
			@warning_ignore("integer_division")
			view._scroll = clampf(-SHOP.COLUMN_WIDTH * float(at / 2), view._scroll_min, 0.0)
			view._content.position.x = view._scroll
			view._sync_cards()
			var id: int = int(view.products[at].id)
			if not check(view._cards.has(at), "card built: %d" % id): continue
			cards += 1
			var price: Dictionary = catalog.payment_quote(id, 1)
			if not price.get("ok", false): continue
			var unit: int = int(price.unit_id)
			var currency: int = int(price.class_id) if unit == 201 else int(SOURCES.get("%d:%d" % [unit, int(price.class_id)], 0))
			seen[currency] = int(seen.get(currency, 0)) + 1
			if check(EXPECTED.has(currency), "offer %d is paid with a listed currency (%d:%d)" % [id, unit, int(price.class_id)]):
				same_picture(view._cards[at], references[currency], "offer %d paid with %s" % [id, EXPECTED[currency]])
		view._scroll = 0.0
		view._content.position.x = 0.0
		view._sync_cards()
		await shot(str(view.tabs[index].name))
	evidence["cards"] = cards
	evidence["currencies"] = seen
	for currency: int in [1, 4, 31]: check(seen.has(currency), "the shop sells for currency %d" % currency)
	view.close()
	world.queue_free()
	await frames()

func same_picture(scene: Node, expected: Image, label: String) -> void:
	var node: Variant = scene.source_nodes.get(ICON)
	if not check(node is Node2D and node.is_visible_in_tree(), label + ": the icon is shown"): return
	var texture: Texture2D = (node.get_meta("source_sprite") as Sprite2D).texture
	if not check(texture != null and expected != null, label + ": has pixels"): return
	var drawn: Image = texture.get_image()
	if drawn.is_compressed(): drawn.decompress()
	drawn.convert(Image.FORMAT_RGBA8)
	check(same_pixels(drawn, expected), label + ": the original pixels")
	check((node as Node2D).position.is_equal_approx(Vector2(97, -20)) and (node as Node2D).scale.is_equal_approx(Vector2(0.9, 0.9)) and node.get_meta("source_anchor") == [0.5, 0.5], label + ": the authored place and scale")

func shot(name: String) -> void:
	var folder: String = OS.get_environment("TWILIGHT_SHOP_ICON_SHOT")
	if folder.is_empty() or DisplayServer.get_name() == "headless": return
	await frames(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name.validate_filename() + ".png"))
