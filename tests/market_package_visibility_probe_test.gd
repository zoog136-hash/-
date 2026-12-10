extends SceneTree
## Probe (pack-only, prints data; never fails on what it finds): on actual Main
## with the original 523 pack, every original market offer that MarketDisplay
## lists and that is a package/bundle, and whether the 상점 window shows it.
##
## "Package" is read from the original rows, with each reason reported:
##   multi_product  more than one MarketPurchaseProduct + MarketBonusForPurchase row
##   box            a granted ItemClass is an original box (LuckyBag / SelectReward /
##                  draw pack: source523_cash_packages.is_package)
##   name           the offer's DescData name contains "패키지"
##   category       a MarketDisplay row files it under a category named "패키지"
##
## shown / hide_reason use the runtime's own steps, in the order the game runs
## them when the 상점 window opens (renewal_shop -> source523_shop_panel ->
## source_main_shop_window.open):
##   1. source523_shop_panel._build_entries() (mode 상품, listed only): the real
##      panel is configured and its entries are read back. Inside it:
##      not_displayed  no MarketDisplay row (cannot happen here: rows come from it)
##      retired_offer  catalog.market_offer_retired(id): a payment, product or
##                     bonus names a retired/removed ItemClass (or a currency whose
##                     sources all are); the whole bundle is dropped
##      cash_store_unlisted  CashMarket.hidden(id, payment): store-paid (Unit 37)
##                     offer without a TWILIGHT 다이아 price in source523_cash_market.json
##   2. source_main_shop_window.served_entries() -> source_shop.served_here(id):
##      server_set     its ServerLimitSet does not name the offline server profile
##   3. source_main_shop_window.tabs_of(): only DisplayOnBmShopCategory categories
##      no_bm_category the offer is filed only under non-BM-shop categories
## Sale period (DateTimes) and OnSale are NOT listing filters; they are reported
## (in_period = source_shop._window(), device clock + calendar offset) because
## quote() refuses outside the period. quote_reason is source_shop.quote(id, 1).
##
## Without the original pack it prints MARKET_PACKAGE_PROBE_SKIPPED and exits 0.
## Runs unchanged on main and on e0494a27 (only APIs present at both).
##   TWILIGHT_SOURCE_MAP_PACK=<pack> XDG_DATA_HOME=<fresh dir> godot --headless \
##     --path <staged repo> -s res://tests/market_package_visibility_probe_test.gd
const Catalog = preload("res://scripts/shop/source523_shop_catalog.gd")
const CashMarket = preload("res://scripts/shop/source523_cash_market.gd")
const CashPackages = preload("res://scripts/shop/source523_cash_packages.gd")
const PANEL = preload("res://scripts/ui/source523_shop_panel.gd")
const SHOP = preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const REMOVED = preload("res://scripts/loot/removed_items523.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const MARKET := "MarketPurchase_Korean"

func _init() -> void: call_deferred("_run")

func _run() -> void:
	var catalog: RefCounted = Catalog.session()
	if not catalog.available():
		print("MARKET_PACKAGE_PROBE_SKIPPED: original 523 shop model unavailable (no pack); nothing probed")
		quit(0)
		return
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world.set_process(false)
	var entered: bool = QA.enter_game(world)
	if is_instance_valid(world.get("player")): world.player.set_physics_process(false)
	var hud: Node = world.get("hud")
	var runtime: Object = world.get("source_shop")
	print("MARKET_PACKAGE_PROBE_CONTEXT ", JSON.stringify({"entered_game":entered, "hud":is_instance_valid(hud), "runtime":runtime != null,
		"device_unix":int(Time.get_unix_time_from_system()), "calendar_offset_minutes":runtime.get("calendar_offset_minutes") if runtime != null else null,
		"server_context":runtime.effective_server_context() if runtime != null else {}, "cash_market_entries":CashMarket.data().get("entries", {}).size()}))
	# Step 1: the real panel, as renewal_shop opens it for the native market.
	var panel: Control = PANEL.new()
	root.add_child(panel)
	panel.configure(catalog, hud, true)
	var panel_ids: Dictionary = {}
	for entry: Variant in panel.entries:
		if entry is Dictionary and str(entry.get("source_table", "")) == MARKET: panel_ids[int(entry.id)] = true
	# Step 2 and 3: the window's own filters.
	var window: RefCounted = SHOP.new()
	window._hud = weakref(hud)
	var served: Array = window.served_entries(panel.entries)
	var served_ids: Dictionary = {}
	for entry: Variant in served:
		if entry is Dictionary and str(entry.get("source_table", "")) == MARKET: served_ids[int(entry.id)] = true
	var tabs: Array = SHOP.tabs_of(served)
	var tab_of: Dictionary = {}
	for tab: Dictionary in tabs:
		for id: Variant in tab.products:
			if not tab_of.has(int(id)): tab_of[int(id)] = str(tab.name)
	var tab_names: Array = tabs.map(func(tab: Dictionary) -> String: return "%s(%d)" % [str(tab.name), (tab.products as Array).size()])
	print("MARKET_PACKAGE_PROBE_TABS ", JSON.stringify(tab_names))
	# Categories.
	var categories: Dictionary = {}
	for row: Dictionary in DEF.rows("MarketDisplayCategoryType"):
		categories[int(row.get("ID", 0))] = {"name":SHOP._label(int(row.get("DescID", 0)), str(row.get("Name", ""))), "bm":row.get("DisplayOnBmShopCategory") == true}
	var displays: Dictionary = {}
	for row: Dictionary in catalog.rows("MarketDisplay"):
		var id: int = int(row.get("PurchaseID", 0))
		if not displays.has(id): displays[id] = []
		displays[id].append(int(row.get("DisplayCategoryTypeID", 0)))
	var ids: Array = displays.keys()
	ids.sort()
	var total: int = 0
	var shown_count: int = 0
	var by_reason: Dictionary = {}
	var all_by_reason: Dictionary = {}
	var by_category: Dictionary = {}
	for id: int in ids:
		var offer: Dictionary = catalog.market_offer(id)
		if offer.is_empty():
			all_by_reason["no_purchase_row"] = int(all_by_reason.get("no_purchase_row", 0)) + 1
			continue
		var name: String = str(offer.get("name", ""))
		var payment: Dictionary = offer.get("payment", {})
		var links: Array = offer.products + offer.bonuses
		var components: Array = []
		var flags: Array = []
		var box: bool = false
		for link: Dictionary in links:
			var definition: Dictionary = link.product.get("definition", {})
			var unit: int = int(definition.get("UnitID", 0))
			var class_id: int = int(definition.get("ClassID", 0))
			var component: Dictionary = {"unit":unit, "id":class_id, "amount":int(definition.get("Amount", 0)), "bonus":offer.bonuses.has(link)}
			if unit == 4:
				component["retired"] = RETIRED.item(class_id)
				component["removed_523"] = REMOVED.item(class_id)
				component["previously_excluded"] = RETIRED.previously_excluded(class_id)
				component["box"] = CashPackages.is_package(class_id)
				if component.box: box = true
				var item: Dictionary = catalog.record("ItemClass", class_id)
				component["item_name"] = str(item.get("Name", ""))
				component["label"] = catalog.label(int(item.get("DescID", 0)))
			if runtime != null and unit in [4, 201, 34] and not CashMarket.strip(id, definition):
				var grant: Dictionary = runtime._resolve(runtime._token(unit, class_id, 1), true, world.inventory, int(world.gold))
				component["registered"] = grant.get("ok", false)
				if not grant.get("ok", false): component["grant_problem"] = str(grant.get("reason", ""))
			components.append(component)
		if links.size() > 1: flags.append("multi_product")
		if box: flags.append("box")
		if name.contains("패키지"): flags.append("name")
		var category_names: Array = []
		var bm: bool = false
		for category_id: int in displays[id]:
			var category: Dictionary = categories.get(category_id, {"name":"#%d" % category_id, "bm":false})
			if not category_names.has(category.name): category_names.append(category.name)
			if category.bm: bm = true
			if str(category.name).contains("패키지") and not flags.has("category"): flags.append("category")
		# Hide reason, in the runtime's order (the first one that applies).
		var retired_offer: bool = catalog.market_offer_retired(id)
		var cash_hidden: bool = CashMarket.hidden(id, catalog.record("MarketPayment_Korean", int(offer.purchase.get("MarketPaymentID", 0))))
		var reason: String = ""
		if not panel_ids.has(id):
			reason = "retired_offer" if retired_offer else ("cash_store_unlisted" if cash_hidden else "panel_other")
		elif not served_ids.has(id):
			reason = "server_set" if runtime != null and not runtime.served_here(id) else "served_other"
		elif not tab_of.has(id):
			reason = "no_bm_category" if not bm else "tab_other"
		var shown: bool = reason.is_empty()
		all_by_reason[reason if not shown else "shown"] = int(all_by_reason.get(reason if not shown else "shown", 0)) + 1
		if flags.is_empty(): continue
		total += 1
		if shown: shown_count += 1
		else: by_reason[reason] = int(by_reason.get(reason, 0)) + 1
		for category_name: Variant in category_names:
			var key: String = str(category_name)
			if not by_category.has(key): by_category[key] = {"total":0, "shown":0}
			by_category[key].total += 1
			if shown: by_category[key].shown += 1
		var from: Dictionary = offer.get("effective_from", {})
		var to: Dictionary = offer.get("effective_to", {})
		var in_period: Variant = null
		if runtime != null: in_period = runtime._window(from, to).get("ok", false)
		var server_sets: Array = []
		for row: Dictionary in offer.server_limits: server_sets.append(int(row.ServerLimitSetID))
		var registered: bool = true
		for component: Dictionary in components:
			if component.has("registered") and not component.registered: registered = false
		var quote_reason: String = ""
		if runtime != null:
			var quote: Dictionary = runtime.quote(id, 1)
			quote_reason = "ok" if quote.get("ok", false) else str(quote.get("reason", ""))
		print("MARKET_PACKAGE_ROW ", JSON.stringify({"id":id, "tab":tab_of.get(id, ""), "category":category_names, "bm_category":bm,
			"name":name, "package_by":flags, "on_sale":offer.purchase.get("OnSale"),
			"sale_start":_date(from), "sale_end":_date(to), "in_period":in_period, "server_set":server_sets,
			"payment":{"unit":int(payment.get("UnitID", 0)), "id":int(payment.get("ClassID", 0)), "amount":int(payment.get("Amount", 0)), "type":int(payment.get("MarketPaymentTypeID", 0))},
			"cash_listed":CashMarket.listed(id), "retired_offer":retired_offer,
			"components":components.map(func(c: Dictionary) -> int: return int(c.id)), "component_detail":components,
			"components_registered":registered, "shown":shown, "hide_reason":reason, "quote_reason":quote_reason}))
	print("MARKET_PACKAGE_SUMMARY ", JSON.stringify({"total":total, "shown":shown_count, "hidden":total - shown_count,
		"hidden_by_reason":by_reason, "by_category":by_category, "all_displayed_offers_by_reason":all_by_reason,
		"panel_market_entries":panel_ids.size(), "served_entries":served_ids.size(), "tabs":tabs.size()}))
	panel.queue_free()
	world.queue_free()
	await process_frame
	quit(0)

static func _date(row: Dictionary) -> String:
	if row.is_empty(): return ""
	return "%04d-%02d-%02d %02d:%02d" % [int(row.get("Year", 0)), int(row.get("Month", 0)), int(row.get("Day", 0)), int(row.get("Hour", 0)), int(row.get("Minute", 0))]
