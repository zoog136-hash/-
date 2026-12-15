extends "res://tests/eva_auto_potion523_main_test.gd"
const ITEM_FIXTURE = preload("res://tests/support/original_item_fixture.gd")
## Every installed item kind: register on a quickslot, tap it, and compare
## with the bag's own use. Records each failure and its reason.
## Representative rows per category (original ItemClass category, TWILIGHT
## type/slot) keep the run bounded; --all audits every catalogue row.
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const Dummy = preload("res://scripts/quests/source_dummy523.gd")
const Retired = preload("res://scripts/loot/retired_enhancement_items523.gd")
const Binding = preload("res://scripts/quickslots/item_binding.gd")
const ENCHANT_WINDOW = preload("res://scripts/ui/original_ui/source_main_enchant_window.gd")
const SLOT := 0
const PER_GROUP := 2
const TARGET_SCROLL := 6401
const TARGET_WEAPON := 702

var audit: Array[Dictionary] = []
var VERBOSE: bool = false
var target_scroll_evidence: Dictionary = {}

func run() -> void:
	var native: bool = SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA
	check_stale_binding()
	if check(not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "isolated save"):
		root.size = Vector2i(1280, 720)
		if await start_main():
			await audit_all(native)
			await verify_bound_unit_spent()
			await verify_target_scroll(native)
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("QUICKSLOT_ALL_ITEMS_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"native":native,"target_scroll":target_scroll_evidence}, native, "quickslot audit over every original definition")))
	quit(0 if failures.is_empty() else 1)

func group_of(row: Dictionary) -> String:
	if row.get("source_m_native_item", false):
		return "N:" + str(FIELDS.field(row, "source_category_name", "?"))
	return "T:%s/%s" % [row.get("type", ""), row.get("slot", "")]

func audit_all(native: bool) -> void:
	world.level = 90
	world.self_mode_enabled = false
	world.ain_service.auto_recharge = false
	# Headless rendering never paints the arrival ground: a travel item then
	# waits for the full arrival timeout. The use itself is what is audited.
	if world.has_method("_aden_play_controller") and world.current523_aden_source_active():
		var travel: RefCounted = world._aden_play_controller()
		if travel != null and "arrival_timeout_msec" in travel: travel.arrival_timeout_msec = 1500
	world.quickslots = []
	world._normalize_quickslots()
	var every: bool = "--all" in OS.get_cmdline_user_args()
	var only: String = ""
	var per_group: int = PER_GROUP
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
		if arg.begins_with("--per="): per_group = maxi(1, int(arg.trim_prefix("--per=")))
	var picked: Dictionary = {}
	var rows: Array[Dictionary] = []
	for raw: Variant in world.catalog_db.get("아이템", []):
		if not raw is Dictionary: continue
		var row: Dictionary = raw
		if Retired.record(row) or Retired.retired_reference(str(row.get("name", ""))) or not Dummy.reason(row).is_empty(): continue
		if row.get("source_m_native_item", false) and not native: continue
		if not only.is_empty() and not Array(only.split(",")).any(func(part: String) -> bool: return str(row.get("name", "")) == part.trim_prefix("=") if part.begins_with("=") else str(row.get("name", "")).contains(part)): continue
		var group: String = group_of(row)
		var count: int = int(picked.get(group, 0))
		if not every and count >= per_group: continue
		picked[group] = count + 1
		rows.append(row)
	VERBOSE = not only.is_empty() or "--verbose" in OS.get_cmdline_user_args()
	print("QUICKSLOT_AUDIT_CENSUS ", JSON.stringify({"groups":picked.size(),"rows":rows.size()}))
	for row: Dictionary in rows:
		await audit_row(row)
	var by_reason: Dictionary = {}
	for entry: Dictionary in audit:
		if entry.get("problem", "").is_empty(): continue
		var reason: String = str(entry.problem)
		if not by_reason.has(reason): by_reason[reason] = []
		by_reason[reason].append("%s|%s|%s" % [entry.group, entry.name, entry.get("message", "")])
	print("QUICKSLOT_AUDIT_SUMMARY ", JSON.stringify({"audited":audit.size(),"problems":by_reason}))
	for reason: String in by_reason:
		check(false, "%s: %d (%s)" % [reason, by_reason[reason].size(), by_reason[reason][0]])

func grant(row: Dictionary) -> String:
	if row.get("source_m_native_item", false):
		var id: int = int(row.get("source_item_class_id", 0))
		var bless: int = int(row.get("source_bless_raw", 1))
		if not INV.commit(world, [{"item_class_id":id,"amount":2,"bless_raw":bless,"enchant":0}], {"kind":"qa_quickslot_audit"}):
			return ""
		var newest: String = ""
		for uid: String in world.item_instances:
			var held: Dictionary = world.item_instances[uid]
			var record: Dictionary = held.get("record", {})
			if held.get("name") == row.name and record.get("sourceId") == row.get("sourceId") and int(record.get("source_bless_raw", 0)) == bless:
				newest = str(row.name) + "@@@" + uid
		return newest if not newest.is_empty() else str(row.name)
	world.inventory[row.name] = int(world.inventory.get(row.name, 0)) + 2
	world.mark_ownership_changed()
	world.hud.refresh_inventory(world.inventory)
	return str(row.name)

## The original keypad is a Node2D under the source coordinates, not a
## Godot Window or a workspace. Read its own state for action comparison.
func quantity_popup_state() -> Dictionary:
	var controller: Variant = hud.original_main_ui_controller
	if not is_instance_valid(controller) or not controller.has_method("drop_confirm_is_open") or not controller.drop_confirm_is_open(): return {"open":false}
	var popup: RefCounted = controller.drop_confirm_popup()
	return {"open":true,"stage":str(popup.stage),"operation":str(popup.get("_operation")),"count":popup.count(),"maximum":int(popup.get("_maximum"))}

func signature() -> Array:
	var choice: bool = hud.reward_choice_blocks_pointer()
	var modal: bool = is_instance_valid(hud.original_main_ui_controller) and hud.original_main_ui_controller.has_method("modal_owns_pointer") and hud.original_main_ui_controller.modal_owns_pointer()
	return [world.ownership_revision, JSON.stringify(world.equipped_items), world.equipped_ammo, world.hp, world.mp, world.gold,
		hud.workspace.visible, str(hud.active_section), choice, modal, world.MAP_LOADING.busy(world), hud.get_node("Root").get_child_count(), is_instance_valid(hud.card_reveal_stage), popups().size(),
		# Cash selection boxes open the original reward_select window.
		str(world.get_node("Source523CashSelect").get("shown")) if world.has_node("Source523CashSelect") else "",
		JSON.stringify(world.item_buffs) if "item_buffs" in world else "", quantity_popup_state()]

## Choosers built as Godot dialogs (elixir stat, bless target, ...).
func popups() -> Array[Window]:
	var shown: Array[Window] = []
	for node: Node in world.find_children("*", "Window", true, false):
		if (node as Window).visible: shown.append(node)
	return shown

func reset_ui() -> void:
	# Cancel a previous quantity request even when no workspace is open.
	var controller: Variant = hud.original_main_ui_controller
	if is_instance_valid(controller) and controller.has_method("drop_confirm_is_open") and controller.drop_confirm_is_open(): controller.close_drop_confirm()
	for window: Window in popups(): window.queue_free()
	if world.has_node("Source523CashSelect"):
		var select: Node = world.get_node("Source523CashSelect")
		select.name = "Source523CashSelectClosed"
		select.queue_free()
	# A travel item (귀환/순간이동) runs the real map-loading transaction;
	# every use input is refused until it completes, so wait for it.
	var started: int = Time.get_ticks_msec()
	while world.MAP_LOADING.busy(world) and Time.get_ticks_msec() - started < 120000:
		await process_frame
	if world.MAP_LOADING.busy(world):
		check(false, "map loading finishes after a travel item")
	elif VERBOSE and Time.get_ticks_msec() - started > 100:
		print("QUICKSLOT_AUDIT_LOADING_MS ", Time.get_ticks_msec() - started)
	if hud.reward_choice_blocks_pointer():
		var dialog: Node = hud.get_meta("patch523_reward_choice")
		dialog.queue_free()
		hud.remove_meta("patch523_reward_choice")
	for child: Node in hud.get_node("Root").get_children():
		if child.name == "TwilightConfirmation": child.queue_free()
	if is_instance_valid(hud.card_reveal_stage):
		hud.card_reveal_stage.queue_free()
		hud.card_reveal_stage = null
	if hud.workspace.visible or not str(hud.active_section).is_empty(): hud._close_workspace()
	world.item_use_cooldowns.clear()
	world.hp = 1
	world.mp = 1
	await process_frame

func tap() -> Dictionary:
	await reset_ui()
	var before: Array = signature()
	hud.message_time = 0.0
	hud.message_label.text = ""
	world._on_quickslot_pressed(SLOT)
	for i: int in range(3): await process_frame
	var after: Array = signature()
	var message: String = str(hud.message_label.text) if hud.message_time > 0.0 else ""
	if VERBOSE: print("QUICKSLOT_AUDIT_TAP ", JSON.stringify({"before":before,"after":after,"message":message,"entry":world.quickslots[SLOT]}))
	return {"changed":before != after,"message":message,"before":before,"after":after}

func bag_activate(reference: String) -> Dictionary:
	await reset_ui()
	var before: Array = signature()
	hud.message_time = 0.0
	hud.message_label.text = ""
	var bag: Control = hud.lineage_inventory_ui
	bag.selected_item = reference
	bag._activate_selected()
	for i: int in range(3): await process_frame
	var after: Array = signature()
	var message: String = str(hud.message_label.text) if hud.message_time > 0.0 else ""
	if VERBOSE: print("QUICKSLOT_AUDIT_BAG ", JSON.stringify({"before":before,"after":after,"message":message}))
	return {"changed":before != after,"message":message}

func audit_row(row: Dictionary) -> void:
	var entry: Dictionary = {"group":group_of(row),"name":str(row.get("source_display_name", row.name)),"problem":""}
	audit.append(entry)
	var key: String = world._quickslot_catalog_key(row)
	var catalog_error: String = world._quickslot_registration_error("catalog_item", key) if not key.is_empty() else "no catalogue key"
	var reference: String = grant(row)
	if reference.is_empty():
		# The bag itself cannot hold this definition: not a quickslot case.
		entry.skipped = "grant_refused: " + str(hud.message_label.text)
		return
	if int(world.inventory.get(str(row.name), 0)) <= 0:
		entry.skipped = "not a bag item"
		return
	if not catalog_error.is_empty():
		entry.problem = "catalog_registration_refused"
		entry.message = catalog_error
		return
	var item_error: String = world._quickslot_registration_error("item", reference)
	if not item_error.is_empty():
		entry.problem = "bag_registration_refused"
		entry.message = item_error
		return
	world.quickslots[SLOT] = {}
	world._on_quickslot_assignment_requested(SLOT, "item", reference)
	var bound: Dictionary = world.quickslots[SLOT]
	if bound.is_empty() or world._quickslot_item_reference(bound).is_empty() or world._quickslot_item_count(bound) <= 0:
		entry.problem = "bound_slot_has_no_stock"
		return
	var bag_action: String = hud.lineage_inventory_ui.item_action_kind(reference)
	entry.action = bag_action
	var first: Dictionary = await tap()
	entry.message = first.message
	var slot_silent: bool = not first.changed and first.message.is_empty()
	if first.message == "보유 수량 0 · 아이템을 획득하면 사용할 수 있습니다":
		entry.problem = "tap_reports_zero_stock"
		return
	var remaining: int = int(world.inventory.get(str(row.name), 0))
	var slot_count: int = world._quickslot_item_count(world.quickslots[SLOT]) if not world.quickslots[SLOT].is_empty() else -1
	if remaining > 0 and slot_count <= 0:
		entry.problem = "slot_loses_remaining_stock"
		if VERBOSE:
			var held: Dictionary = {}
			for uid: String in world.item_instances:
				if world.item_instances[uid].get("name") == row.name:
					var copy: Dictionary = world.item_instances[uid].duplicate()
					copy.erase("record")
					held[uid] = copy
			print("QUICKSLOT_AUDIT_STOCK ", JSON.stringify({"slot":world.quickslots[SLOT],"held":held,"count":remaining,
				"reference":world._quickslot_item_reference(world.quickslots[SLOT])}))
		return
	if bag_action == "장착":
		# Equip, then the same slot unequips (or repeats the refusal).
		var second: Dictionary = await tap()
		if not second.changed and second.message.is_empty():
			entry.problem = "equip_tap_does_not_toggle"
		elif slot_silent:
			entry.problem = "silent_tap"
		return
	var current: String = world._quickslot_item_reference(world.quickslots[SLOT]) if not world.quickslots[SLOT].is_empty() else ""
	if current.is_empty():
		if slot_silent: entry.problem = "silent_tap"
		return
	var bag: Dictionary = await bag_activate(current)
	var bag_silent: bool = not bag.changed and bag.message.is_empty()
	if slot_silent and bag_silent:
		entry.problem = "silent_tap_and_bag"
	elif slot_silent:
		entry.problem = "silent_tap"
	elif first.message == "이 아이템은 직접 사용할 수 없습니다" and not bag_silent and bag.message != first.message:
		entry.problem = "tap_refused_bag_usable"
		entry.message = "slot=%s bag=%s" % [first.message, bag.message]

## A bound physical unit can disappear (spent, folded into the plain balance
## or merged). The slot keeps showing and using what is still held.
func check_stale_binding() -> void:
	var open := func(_name: String, _id: String) -> bool: return false
	var stock: Dictionary = {"kind":"item","id":"scroll","instance_id":"gone","stock_source":"m523:item:239","stock_bless":1}
	check(Binding.resolve_reference(stock, {"scroll":7}, {}, open) == "scroll", "spent bound stock falls back to the remaining name-only balance")
	var same: Dictionary = {"other":{"name":"scroll","source_native_stack_receipt":{},"source_native_stack_quantity":3,
		"record":{"source_m_native_item":true,"sourceId":"m523:item:239","source_bless_raw":1}}}
	check(Binding.resolve_reference(stock, {"scroll":3}, same, open) == "scroll@@@other", "the same original stock still replaces a spent unit")
	var different: Dictionary = {"blessed":{"name":"scroll","source_native_stack_quantity":3,"record":{"sourceId":"m523:item:239","source_bless_raw":2}}}
	check(Binding.resolve_reference(stock, {"scroll":3}, different, open) == "scroll@@@gone", "a different variant never fills the slot")
	check(Binding.resolve_reference({"kind":"item","id":"gear","instance_id":"gone"}, {"gear":1}, {}, open) == "gear", "a name-only unit of a spent bound item stays usable")
	check(Binding.resolve_reference({"kind":"item","id":"gear","instance_id":"gone"}, {}, {}, open) == "gear@@@gone", "nothing held: the slot shows zero")

func plain_row(test: Callable) -> Dictionary:
	# No original pack (CI): the test fixture's records
	# (tests/support/original_item_fixture.gd).
	ITEM_FIXTURE.install(world, ["potion", "sword", "weapon_scroll"])
	for raw: Variant in world.catalog_db.get("아이템", []):
		if raw is Dictionary and not raw.get("source_m_native_item", false) and test.call(raw): return raw
	return {}

func verify_bound_unit_spent() -> void:
	var row: Dictionary = plain_row(func(r: Dictionary) -> bool: return str(r.get("slot")) == "consumable" and int(r.get("heal", 0)) > 0)
	if not check(not row.is_empty(), "a held healing item definition"): return
	await reset_ui()
	world.inventory[row.name] = 3
	world.mark_ownership_changed()
	world.quickslots[SLOT] = {"kind":"item","id":row.name,"auto":false,"instance_id":"qa-spent-unit"}
	var entry: Dictionary = world.quickslots[SLOT]
	check(world._quickslot_item_count(entry) == 3, "a slot bound to a spent unit counts the remaining stock")
	world.hp = 1
	world._on_quickslot_pressed(SLOT)
	await process_frame
	check(int(world.inventory.get(row.name, 0)) == 2 and world.hp > 1 and world._quickslot_item_count(world.quickslots[SLOT]) == 2,
		"tapping it uses the remaining stock like the bag")

## Enchant scrolls open the same target chooser as the bag's use.
func native_scroll_stock(record: Dictionary) -> Dictionary:
	var total: int = 0
	var reference: String = ""
	var receipts: Dictionary = {}
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name")!=record.get("name"): continue
		var proof: Dictionary = STACK.proof(world,uid)
		if proof.is_empty(): continue
		var owned: Dictionary = proof.get("record",{})
		var receipt: Dictionary = proof.get("receipt",{})
		if owned.get("name")!=record.get("name") or owned.get("source_m_native_item")!=true or owned.get("source_item_class_id")!=TARGET_SCROLL or owned.get("sourceId")!=record.get("sourceId") or owned.get("source_bless_raw")!=1 or receipt.get("item_class_id")!=TARGET_SCROLL or receipt.get("bless_raw")!=1: continue
		var remaining: int = int(proof.get("remaining",0))
		if remaining<=0: continue
		var current: String = str(record.name)+"@@@"+uid
		var locked: bool = world._item_locked(current)
		total += remaining
		receipts[uid] = {"remaining":remaining,"receipt":receipt.duplicate(true),"locked":locked}
		if reference.is_empty() and not locked: reference = current
	return {"quantity":total,"reference":reference,"receipts":receipts}

func target_scroll_fixture(native: bool) -> Dictionary:
	var before_ids: Array = world.item_instances.keys()
	var scroll: Dictionary
	var weapon: Dictionary
	var native_reference: String = ""
	if native:
		scroll = world._catalog_item_from_source_id("m523:item:%d" % TARGET_SCROLL)
		weapon = world._catalog_item_from_source_id("m523:item:%d" % TARGET_WEAPON)
		for pair: Array in [[TARGET_SCROLL,scroll],[TARGET_WEAPON,weapon]]:
			var id: int = int(pair[0])
			var record: Dictionary = pair[1]
			var raw: Dictionary = SOURCE.row("ItemClass",id)
			var definition: Dictionary = DROPS.item_definition(record)
			var exact: bool = record.get("source_m_native_item")==true and record.get("source_item_class_id")==id and record.get("sourceId")=="m523:item:%d" % id and record.get("source_bless_raw")==1 and raw.get("ID")==id and raw.get("TestItem")==false and definition.get("original_item",{})==raw
			target_scroll_evidence[str(id)] = {"name":record.get("name"),"sourceId":record.get("sourceId"),"raw_name":raw.get("Name"),"exact":exact,"equipment":DROPS.equipment(record)}
			if not check(exact, "exact installed original enchant fixture #%d" % id): return {}
		if not check(world._scroll_kind(str(scroll.name))=="source" and DROPS.equipment(weapon), "the fixed original scroll and weapon retain their source roles"): return {}
		var before_scroll: int = int(world.inventory.get(scroll.name,0))
		var before_weapon: int = int(world.inventory.get(weapon.name,0))
		var before_proofs: Dictionary = native_scroll_stock(scroll)
		var supplied: bool = INV.commit(world,[{"item_class_id":TARGET_SCROLL,"amount":2,"bless_raw":1,"enchant":0},{"item_class_id":TARGET_WEAPON,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"qa_quickslot_enchant_pair"})
		target_scroll_evidence["supply"] = {"ok":supplied,"message":str(hud.message_label.text),"scroll_before":before_scroll,"scroll_after":world.inventory.get(scroll.name,0),"weapon_before":before_weapon,"weapon_after":world.inventory.get(weapon.name,0)}
		if not check(supplied and int(world.inventory.get(scroll.name,0))==before_scroll+2 and int(world.inventory.get(weapon.name,0))==before_weapon+1, "source supplier adds exactly two scrolls and one physical target"): return {}
		# commit publishes the HUD, which may fold the new receipt into an old
		# same-ID/Normal stack. Verify the exact proven delta and select the live
		# receipt after that publish, instead of requiring the issued UUID to live.
		var after_proofs: Dictionary = native_scroll_stock(scroll)
		target_scroll_evidence["scroll_receipts"] = {"before":before_proofs,"after":after_proofs}
		native_reference = str(after_proofs.reference)
		if not check(int(after_proofs.quantity)==int(before_proofs.quantity)+2 and not native_reference.is_empty(), "post-publish exact original scroll receipts gain two and retain an unlocked reference"): return {}
	else:
		# These are the explicit records returned by the no-pack fixture owner;
		# an unrelated cash/catalog alias must not become the selected scroll.
		var installed: Dictionary = ITEM_FIXTURE.install(world,["weapon_scroll","sword"])
		scroll = installed.get("weapon_scroll",{})
		weapon = installed.get("sword",{})
		if not check(ITEM_FIXTURE.is_fixture(scroll) and ITEM_FIXTURE.is_fixture(weapon), "explicit no-pack enchant fixture records"): return {}
		world.inventory[scroll.name] = 2
		world.inventory[weapon.name] = int(world.inventory.get(weapon.name,0))+1
		world.mark_ownership_changed()
		world._sync_item_instances()
	var reference: String = native_reference if native else str(scroll.name)
	var target: String = ""
	for uid: String in world.item_instances:
		if uid in before_ids: continue
		var held: Dictionary = world.item_instances[uid]
		if held.get("name")==weapon.name:
			if native and (held.get("record",{}).get("source_item_class_id")!=TARGET_WEAPON or held.get("source_m_reward_proof",{}).get("item_class_id")!=TARGET_WEAPON or int(held.get("level",-1))!=0): continue
			target = str(weapon.name)+"@@@"+uid
	target_scroll_evidence["fixture"] = {"native":native,"scroll":reference,"target":target,"scroll_count":world.inventory.get(scroll.name,0)}
	if not check(not target.is_empty() and (not native or reference.contains("@@@")), "the chosen pair has a live scroll receipt and its newly supplied physical target"): return {}
	var kind: String = world._scroll_kind(str(scroll.name))
	var candidates: Array = world._enhancement_candidates(kind,world._scroll_mode(str(scroll.name)),str(scroll.name))
	target_scroll_evidence["candidate_ids"] = candidates.map(func(row: Dictionary) -> String: return str(row.get("target_id","")))
	if not check(candidates.any(func(row: Dictionary) -> bool: return row.get("target_id")==target), "the fixed original pair is compatible before either input"): return {}
	return {"row":scroll,"reference":reference,"target":target}

func enchant_window_state() -> Dictionary:
	var window: Variant = hud._original_enchant_window()
	if not is_instance_valid(window): return {"open":false}
	return {"open":window.is_open(),"original":window.get_script()==ENCHANT_WINDOW,"scroll":str(window._scroll),"reference":str(window._scroll_row.get("reference","")),"targets":window._candidates.map(func(row: Dictionary) -> String: return str(row.get("target_id","")))}

func enchant_stock(fixture: Dictionary) -> Dictionary:
	var target: Dictionary = world.item_instances.get(str(fixture.target).get_slice("@@@",1),{})
	return {"inventory":world.inventory.duplicate(true),"gold":world.gold,"scroll_remaining":quantity(str(fixture.reference)),"target_present":not target.is_empty(),"target_level":target.get("level"),"target_proof":target.get("source_m_reward_proof",{}).duplicate(true)}

func verify_target_scroll(native: bool) -> void:
	await reset_ui()
	var fixture: Dictionary = target_scroll_fixture(native)
	if fixture.is_empty(): return
	var row: Dictionary = fixture.row
	if not check(not row.is_empty(), "an enchant scroll definition"): return
	var before: Dictionary = enchant_stock(fixture)
	var bag: Dictionary = await bag_activate(str(fixture.reference))
	var bag_section: String = str(hud.active_section)
	var bag_scroll: String = str(hud.get("enhancement_scroll_name"))
	var bag_window: Dictionary = enchant_window_state()
	var after_bag: Dictionary = enchant_stock(fixture)
	world.quickslots[SLOT] = {}
	world._on_quickslot_assignment_requested(SLOT, "item", str(fixture.reference))
	check(not world.quickslots[SLOT].is_empty() and world._quickslot_item_count(world.quickslots[SLOT])>0, "the exact supplied scroll registers on the quickslot")
	var quick: Dictionary = await tap()
	var quick_window: Dictionary = enchant_window_state()
	var after_quick: Dictionary = enchant_stock(fixture)
	target_scroll_evidence["actions"] = {"bag":bag,"tap":quick,"bag_section":bag_section,"bag_scroll":bag_scroll,"quick_section":str(hud.active_section),"quick_scroll":str(hud.get("enhancement_scroll_name")),"bag_window":bag_window,"quick_window":quick_window,"before":before,"after_bag":after_bag,"after_quick":after_quick}
	check(not bag_section.is_empty() and str(hud.active_section) == bag_section and str(hud.get("enhancement_scroll_name")) == bag_scroll
		and bag_scroll==str(row.name) and before==after_bag and before==after_quick, "a quickslot enchant scroll opens the bag's target selection without spending it")
	if native:
		check(bag_window.get("open",false) and bag_window.get("original",false) and quick_window.get("open",false) and quick_window.get("original",false)
			and bag_window.get("reference")==fixture.reference and quick_window.get("reference")==fixture.reference
			and fixture.target in bag_window.get("targets",[]) and fixture.target in quick_window.get("targets",[]), "both inputs open the original chooser for the same supplied scroll and compatible physical target")
	await reset_ui()
