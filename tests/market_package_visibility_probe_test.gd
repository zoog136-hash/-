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
##      sale_window    outside its original sale window (2026-12-10: _window is a
##                     listing filter too; not for the Package tab)
##   3. source_main_shop_window.tabs_of(): only DisplayOnBmShopCategory categories
##      no_bm_category the offer is filed only under non-BM-shop categories
## 2026-12-10 (market_removal_policy523): the sale period is a listing filter
## for every tab but Package; the Package tab (user decision "패키지는 다 판매해.",
## PACKAGE_SELL_ALL_USER_DECISION_20261210) lists and sells all its displayed
## rows with no period, server or OnSale rule. quote_reason is quote(id, 1).
##
## Opening (2026-12-10): every shown Package-tab offer (one representative row
## per product; the other stores' rows of the same product are hidden and
## refused "같은 상품의 다른 스토어 행 · 상품 #N에서 구매하세요") is bought
## and opened on the probe's fresh profile through the game's own paths:
##   fund     the payment wallet named by the runtime's own resolver
##            (runtime._resolve, giving) is credited through the game's grant
##            tool (world._grant_playtest_catalog_item, the HUD's 검수용 지급,
##            ≤1000 per press, saved; Adena: world._grant_playtest_aden); no
##            direct bag edit
##   buy      source_shop.buy(id, 1) (the 상점 window's own call, 보관함
##            delivery) and source_shop.claim(order)
##   open     every granted box (source523_cash_packages.is_package) through
##            world._on_inventory_item_activated (the bag's use); a selection
##            box takes its first original row through its own window owner
##            (Source523CashSelect / patch523_reward_choice claim_entity);
##            nested boxes are opened the same way
## MARKET_PACKAGE_OPEN prints one line per product (bought, box granted, each
## box opened and what it yielded, or the exact refusal).
## MARKET_PACKAGE_CASH_PRICE prints, for each Package-tab store-paid (Unit 37)
## row, what the game charges for it now (CashMarket.payment_quote).
## MARKET_PACKAGE_UNOPENABLE lines name every Package-tab offer that really
## cannot be listed, bought, granted or opened, with its component ids and the
## reason. Not counted there: other-store duplicate rows of a shown product and
## a quote refused only for the fresh profile's empty wallet
## ("구매 재화가 부족합니다"; the open step funds and buys it).
##
## Without the original pack it prints MARKET_PACKAGE_PROBE_SKIPPED and exits 0.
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
const POLICY = preload("res://scripts/shop/market_removal_policy523.gd")
const BOX_REMOVED = preload("res://scripts/shop/cash_box_removed523.gd")
const SHORTAGE: String = "구매 재화가 부족합니다"
## Opens per product (nested boxes included) before the probe stops there.
const MAX_OPENS: int = 48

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
	var package_total: int = 0
	var package_shown: int = 0
	var package_unopenable: int = 0
	var package_shown_ids: Array = []
	## id -> {name, on_sale, components, reasons}
	var package_problems: Dictionary = {}
	var excluded_duplicate: int = 0
	var excluded_shortage: int = 0
	var cash_rows: Dictionary = {"shown_with_price":0, "shown_without_price":0, "hidden_duplicate_store_row":0, "hidden_no_price_entry":0}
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
			if runtime == null or runtime.served_here(id): reason = "served_other"
			elif not runtime._server(catalog.market_server_limit_sets(id)).ok: reason = "server_set"
			else: reason = "sale_window"
		elif not tab_of.has(id):
			reason = "no_bm_category" if not bm else "tab_other"
		var shown: bool = reason.is_empty()
		all_by_reason[reason if not shown else "shown"] = int(all_by_reason.get(reason if not shown else "shown", 0)) + 1
		var package_tab: bool = POLICY.package_offer(id)
		if package_tab: flags.append("package_tab")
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
		if package_tab and int(payment.get("UnitID", 0)) == CashMarket.STORE_UNIT:
			# What a store-paid Package row charges now (no price is invented:
			# the entries come from data/shop/source523_cash_market.json).
			var charge: Dictionary = catalog.payment_quote(id, 1)
			var key: String = ("shown_with_price" if CashMarket.listed(id) else "shown_without_price") if shown else ("hidden_duplicate_store_row" if CashMarket.duplicate_of(id) > 0 else "hidden_no_price_entry")
			cash_rows[key] = int(cash_rows[key]) + 1
			print("MARKET_PACKAGE_CASH_PRICE ", JSON.stringify({"id":id, "name":name, "shown":shown, "cash_listed":CashMarket.listed(id), "duplicate_of":CashMarket.duplicate_of(id),
				"charges":({"unit":int(charge.unit_id), "id":int(charge.class_id), "amount":int(charge.total), "currency":str(catalog.currency(int(charge.class_id)).get("definition", {}).get("Name", "")) if int(charge.unit_id) == 201 else ""} if charge.get("ok", false) else {}),
				"refusal":"" if charge.get("ok", false) else str(charge.get("reason", "")), "quote_reason":quote_reason}))
		if package_tab:
			package_total += 1
			if shown:
				package_shown += 1
				package_shown_ids.append(id)
			var problems: Array = []
			# Another store's row of a shown product: hidden and refused by design.
			if not shown and CashMarket.duplicate_of(id) > 0: excluded_duplicate += 1
			else:
				if not shown: problems.append("not_listed:" + reason)
				if quote_reason == SHORTAGE: excluded_shortage += 1
				elif quote_reason != "ok": problems.append("quote:" + quote_reason)
				for component: Dictionary in components:
					if component.has("registered") and not component.registered: problems.append("grant:%d:%s" % [int(component.id), str(component.get("grant_problem", ""))])
					if int(component.unit) != 4: continue
					if BOX_REMOVED.item(int(component.id)): problems.append("cash_box_removed:%d" % int(component.id))
					if component.get("box", false) and CashPackages.definition(int(component.id)).is_empty(): problems.append("box_without_definition:%d" % int(component.id))
					if CashPackages.emptied_boxes().has(int(component.id)): problems.append("box_emptied_by_removal:%d" % int(component.id))
					if RETIRED.item(int(component.id)): problems.append("retired_base:%d" % int(component.id))
				package_problems[id] = {"id":id, "name":name, "on_sale":offer.purchase.get("OnSale"),
					"components":components.map(func(c: Dictionary) -> int: return int(c.id)), "reasons":problems}
		print("MARKET_PACKAGE_ROW ", JSON.stringify({"id":id, "package_tab":package_tab, "tab":tab_of.get(id, ""), "category":category_names, "bm_category":bm,
			"name":name, "package_by":flags, "on_sale":offer.purchase.get("OnSale"),
			"sale_start":_date(from), "sale_end":_date(to), "in_period":in_period, "server_set":server_sets,
			"payment":{"unit":int(payment.get("UnitID", 0)), "id":int(payment.get("ClassID", 0)), "amount":int(payment.get("Amount", 0)), "type":int(payment.get("MarketPaymentTypeID", 0))},
			"cash_listed":CashMarket.listed(id), "retired_offer":retired_offer,
			"components":components.map(func(c: Dictionary) -> int: return int(c.id)), "component_detail":components,
			"components_registered":registered, "shown":shown, "hide_reason":reason, "quote_reason":quote_reason}))
	# Buy and open every shown Package product on this profile.
	var open_counts: Dictionary = {"products":0, "bought":0, "with_box":0, "boxes_opened":0, "all_opened":0, "refused":0}
	if runtime != null:
		CashPackages.rng.seed = 9
		for id: int in package_shown_ids:
			var report: Dictionary = await _open_product(world, runtime, catalog, id)
			print("MARKET_PACKAGE_OPEN ", JSON.stringify(report))
			open_counts.products += 1
			if report.get("bought", false): open_counts.bought += 1
			if report.get("box_granted", false): open_counts.with_box += 1
			open_counts.boxes_opened += int(report.get("boxes_opened", 0))
			if str(report.get("result", "")) == "ok": open_counts.all_opened += 1
			else:
				open_counts.refused += 1
				if not package_problems.has(id): package_problems[id] = {"id":id, "name":str(report.get("name", "")), "reasons":[]}
				package_problems[id].reasons.append("open:" + str(report.get("refusal", "")))
	var problem_ids: Array = package_problems.keys()
	problem_ids.sort()
	for id: int in problem_ids:
		if (package_problems[id].reasons as Array).is_empty(): continue
		package_unopenable += 1
		print("MARKET_PACKAGE_UNOPENABLE ", JSON.stringify(package_problems[id]))
	print("MARKET_PACKAGE_SUMMARY ", JSON.stringify({"total":total, "shown":shown_count, "hidden":total - shown_count,
		"hidden_by_reason":by_reason, "package_tab":{"rows":POLICY.package_offers().size(), "box_contents_kept":POLICY.package_box_contents().size(), "probed":package_total, "shown":package_shown, "unopenable":package_unopenable,
			"excluded_duplicate_store_rows":excluded_duplicate, "excluded_currency_shortage_only":excluded_shortage, "open":open_counts, "store_paid_rows":cash_rows},
		"by_category":by_category, "all_displayed_offers_by_reason":all_by_reason,
		"panel_market_entries":panel_ids.size(), "served_entries":served_ids.size(), "tabs":tabs.size()}))
	panel.queue_free()
	world.queue_free()
	await process_frame
	quit(0)

## Buys shown Package offer `id` on this profile and opens what it grants.
func _open_product(world: Node, runtime: Object, catalog: RefCounted, id: int) -> Dictionary:
	var report: Dictionary = {"id":id, "name":str(catalog.market_offer(id).get("name", "")), "bought":false, "box_granted":false, "boxes_opened":0, "result":"refused"}
	var price: Dictionary = catalog.payment_quote(id, 1)
	if not price.get("ok", false):
		report.refusal = "payment:" + str(price.get("reason", ""))
		return report
	var token: Dictionary = runtime._token(int(price.unit_id), int(price.class_id), int(price.total))
	report.payment = {"unit":int(price.unit_id), "id":int(price.class_id), "amount":int(price.total), "cash_listed":CashMarket.listed(id)}
	var wallet: Dictionary = _wallet(world, runtime, catalog, token)
	report.payment.wallet = wallet.get("name", "")
	if not wallet.ok:
		report.refusal = "wallet:" + str(wallet.get("reason", ""))
		return report
	var funded: Dictionary = _fund(world, wallet, int(price.total))
	report.funded = funded
	if not funded.ok:
		report.refusal = "fund:" + str(funded.get("reason", ""))
		return report
	var quote: Dictionary = runtime.quote(id, 1)
	if not quote.get("ok", false):
		report.refusal = "quote_after_funding:" + str(quote.get("reason", ""))
		return report
	var inventory_before: Dictionary = world.inventory.duplicate(true)
	var balance_before: int = _balance(world, wallet)
	var bought: Dictionary = runtime.buy(id, 1)
	report.buy_reason = str(bought.get("reason", ""))
	if not bought.get("ok", false):
		report.refusal = "buy:" + str(bought.get("reason", ""))
		return report
	report.bought = true
	report.paid = balance_before - _balance(world, wallet)
	if not bought.get("delivered", false):
		var claimed: Dictionary = runtime.claim(str(bought.get("order_id", "")))
		if not claimed.get("ok", false):
			report.refusal = "claim:" + str(claimed.get("reason", ""))
			return report
	var granted: Dictionary = _gained(inventory_before, world.inventory, [str(wallet.get("name", ""))])
	report.granted = granted
	var queue: Array = []
	for name: String in granted:
		if _box_id(world, name) > 0:
			for i: int in range(int(granted[name])): queue.append(name)
	report.box_granted = not queue.is_empty()
	report.boxes = queue.map(func(name: String) -> Dictionary: return {"name":name, "id":_box_id(world, name)})
	var opens: Array = []
	var failed: Array = []
	while not queue.is_empty() and opens.size() < MAX_OPENS:
		var box: String = str(queue.pop_front())
		var opened: Dictionary = await _open_box(world, box)
		opens.append(opened)
		if not opened.ok:
			failed.append("%s: %s" % [box, str(opened.get("refusal", ""))])
			continue
		for name: String in opened.yielded:
			if _box_id(world, name) > 0:
				for i: int in range(int(opened.yielded[name])): queue.append(name)
	report.opens = opens
	report.boxes_opened = opens.filter(func(row: Dictionary) -> bool: return row.ok).size()
	if not queue.is_empty(): failed.append("stopped after %d opens, %d boxes left" % [MAX_OPENS, queue.size()])
	if not failed.is_empty():
		report.refusal = "; ".join(failed)
		return report
	report.result = "ok"
	return report

## The wallet the payment is held in, as the runtime's own resolver names it
## (the giving side: the same binding a granted currency lands in).
func _wallet(world: Node, runtime: Object, catalog: RefCounted, token: Dictionary) -> Dictionary:
	var giving: Dictionary = runtime._resolve(token, true, world.inventory, int(world.gold))
	if not giving.get("ok", false) and int(token.unit_id) == 201:
		# A currency with more than one ForGive row: its first payable source.
		for source: Dictionary in catalog.currency(int(token.class_id)).get("sources", []):
			var resolved: Dictionary = runtime._resolve(runtime._token(int(source.UnitID), int(source.ClassID), int(token.amount)), true, world.inventory, int(world.gold))
			if resolved.get("ok", false):
				giving = resolved
				break
	if not giving.get("ok", false): return {"ok":false, "reason":str(giving.get("reason", ""))}
	var binding: Dictionary = giving.binding
	if binding.get("gold", false): return {"ok":true, "gold":true, "name":"아데나"}
	return {"ok":true, "gold":false, "name":str(binding.get("name", ""))}

func _balance(world: Node, wallet: Dictionary) -> int:
	return int(world.gold) if wallet.get("gold", false) else int(world.inventory.get(str(wallet.name), 0))

## Credits the wallet through the game's grant tool (saved each press).
func _fund(world: Node, wallet: Dictionary, amount: int) -> Dictionary:
	var start: int = _balance(world, wallet)
	if start >= amount: return {"ok":true, "presses":0, "balance":start}
	if wallet.gold:
		world._grant_playtest_aden()
		var gold: int = _balance(world, wallet)
		return {"ok":gold >= amount, "via":"_grant_playtest_aden", "balance":gold, "reason":"" if gold >= amount else "테스트 아데나 지급 후 %d < %d" % [gold, amount]}
	var presses: int = 0
	while _balance(world, wallet) < amount and presses < 4000:
		var before: int = _balance(world, wallet)
		world._grant_playtest_catalog_item(str(wallet.name), amount - before)
		presses += 1
		if _balance(world, wallet) <= before:
			return {"ok":false, "via":"_grant_playtest_catalog_item", "presses":presses, "balance":before, "reason":"grant tool gave nothing: " + str(world.hud.message_label.text)}
	var balance: int = _balance(world, wallet)
	return {"ok":balance >= amount, "via":"_grant_playtest_catalog_item", "presses":presses, "granted":balance - start, "balance":balance, "reason":"" if balance >= amount else "press limit"}

## The original box id behind bag key `name` (0: not a box).
func _box_id(world: Node, name: String) -> int:
	var record: Dictionary = world._find_catalog_item_record(name)
	var id: int = int(record.get("source_item_class_id", 0))
	if id <= 0 and name.contains(" · 원본#"): id = int(name.get_slice(" · 원본#", 1))
	return id if id > 0 and CashPackages.is_package(id) else 0

static func _gained(before: Dictionary, after: Dictionary, skip: Array) -> Dictionary:
	var gained: Dictionary = {}
	for name: Variant in after:
		if skip.has(str(name)): continue
		var delta: int = int(after[name]) - int(before.get(name, 0))
		if delta > 0: gained[str(name)] = delta
	return gained

func _cards(world: Node) -> int:
	var fusion: Variant = world.get("card_draw_fusion")
	if fusion == null: return 0
	var total: int = 0
	for category: String in ["변신", "마법인형", "성물"]:
		var owned: Variant = fusion.owned.get(category, {})
		if owned is Dictionary or owned is Array: total += owned.size()
	# A skill-card draw pack (e.g. 원본#176972) credits the skill card deck
	# (skill_card523 state.owned), not the bag or card_draw_fusion.
	var skills: Variant = world.get("skill_cards523")
	if skills is Object and is_instance_valid(skills):
		var state: Variant = skills.get("state")
		if state is Dictionary:
			var held: Variant = (state as Dictionary).get("owned", {})
			if held is Dictionary or held is Array: total += held.size()
	return total

## One use of box `name` through the bag's use; a selection box takes its
## first original row through its own window owner.
func _open_box(world: Node, name: String) -> Dictionary:
	var hud: Node = world.hud
	var count: int = int(world.inventory.get(name, 0))
	var inventory_before: Dictionary = world.inventory.duplicate(true)
	var cards_before: int = _cards(world)
	var instances_before: int = world.item_instances.size()
	hud.message_label.text = ""
	world._on_inventory_item_activated(name)
	for i: int in range(4): await process_frame
	var via: String = "use"
	if int(world.inventory.get(name, 0)) >= count:
		var select: Node = world.get_node_or_null("Source523CashSelect")
		var choice: Variant = hud.get_meta("patch523_reward_choice") if hud.has_meta("patch523_reward_choice") else null
		if is_instance_valid(select) and not select.original_rows().is_empty():
			via = "select first row"
			select.claim_entity(int(select.original_rows()[0].entity_id))
		elif is_instance_valid(choice):
			if choice.selection_group_count() > 1:
				via = "select first row per group"
				var groups: Dictionary = {}
				for row: Dictionary in choice.pending.get("choices", []):
					if not groups.has(row.get("source_choice_group")):
						groups[row.get("source_choice_group")] = true
						choice.pick_grouped_entity(int(row.source_entity_id))
				choice.claim_grouped_entities()
			elif not choice.original_rows().is_empty():
				via = "select first row"
				choice.claim_entity(int(choice.original_rows()[0].entity_id))
		for i: int in range(4): await process_frame
	var message: String = str(hud.message_label.text)
	# renewal_hud.show_message drops lines while the original 카드 뽑기 window
	# is open (a card box opened before); refusals then come as a system
	# message (source523_cash_packages.refuse). Recorded to read the run.
	var reveal_open: bool = hud.has_method("original_gacha_reveal_open") and hud.original_gacha_reveal_open()
	_close_windows(world)
	var opened: bool = int(world.inventory.get(name, 0)) == count - 1
	var yielded: Dictionary = _gained(inventory_before, world.inventory, [name])
	var result: Dictionary = {"box":name, "id":_box_id(world, name), "ok":opened, "via":via, "yielded":yielded,
		"yield_count":yielded.values().reduce(func(sum: int, value: int) -> int: return sum + value, 0), "cards":_cards(world) - cards_before,
		"new_physical":world.item_instances.size() - instances_before, "card_window_open":reveal_open}
	if not opened:
		result.refusal = message if not message.is_empty() else "the box stayed (no message)"
		if message.contains("무게"): result.weight = {"carried":CashPackages._weight_of(world, world.inventory), "capacity":world._carrying_capacity()}
		result.why = _why_unopened(world, name)
	return result

## Why the bag's use left the box: which owner the record names and what its
## original definition holds after the removal rules (diagnostic only).
func _why_unopened(world: Node, name: String) -> Dictionary:
	var record: Dictionary = world._find_catalog_item_record(name)
	var item_id: int = int(record.get("source_item_class_id", 0))
	if item_id <= 0: item_id = _box_id(world, name)
	var raw: Dictionary = CashPackages.bonus_values(item_id) if item_id > 0 else {}
	var spec: Dictionary = CashPackages.definition(item_id) if item_id > 0 else {}
	var entries: Array = []
	for entry: Dictionary in spec.get("entries", []): entries.append(int(entry.get("item_class_id", 0)))
	var removed: Array = []
	for entry: Dictionary in spec.get("removed_entries", []): removed.append(int(entry.get("item_class_id", 0)))
	return {"record_source":str(record.get("source", "")), "record_found":not record.is_empty(), "item_id":item_id,
		"retired":RETIRED.item(item_id), "removed_list":REMOVED.item(item_id),
		"bonus_keys":raw.keys(), "spec_kind":str(spec.get("kind", "")), "entries":entries, "removed_entries":removed,
		"emptied":CashPackages.emptied_boxes().get(item_id, null)}

func _close_windows(world: Node) -> void:
	var hud: Node = world.hud
	if hud.has_meta("patch523_reward_choice"):
		var choice: Variant = hud.get_meta("patch523_reward_choice")
		if is_instance_valid(choice): choice.queue_free()
		hud.remove_meta("patch523_reward_choice")
	var select: Node = world.get_node_or_null("Source523CashSelect")
	if is_instance_valid(select):
		select.name = "Source523CashSelectClosed"
		select.queue_free()
	# The original 카드 뽑기 result window (BM_Gacha) of a card/skill-card box
	# stays open and refuses the next draw pack; close it as the player would.
	var controller: Variant = hud.get("original_main_ui_controller")
	if controller is Object and is_instance_valid(controller) and controller.has_method("feature_window"):
		var gacha: Variant = controller.feature_window("card_gacha_result")
		if gacha is Object and is_instance_valid(gacha) and gacha.has_method("is_open") and gacha.has_method("close") and gacha.is_open():
			gacha.close()
	for popup: Node in root.find_children("*", "AcceptDialog", true, false):
		if (popup as Window).visible:
			(popup as Window).hide()
			popup.queue_free()

static func _date(row: Dictionary) -> String:
	if row.is_empty(): return ""
	return "%04d-%02d-%02d %02d:%02d" % [int(row.get("Year", 0)), int(row.get("Month", 0)), int(row.get("Day", 0)), int(row.get("Hour", 0)), int(row.get("Minute", 0))]
