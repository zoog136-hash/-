extends "res://tests/audited_held_item_uses_main_test.gd"

const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const SCROLL = preload("res://scripts/cards/native_primary_card_scroll.gd")
const SECONDARY = preload("res://scripts/cards/native_secondary_summon_scroll.gd")
const CARDS = preload("res://scripts/card_draw_fusion.gd")
const CHANGE = preload("res://scripts/ui/original_ui/source_main_change_window.gd")
const EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const DOLL_SLOT = preload("res://scripts/cards/native_doll_subslot.gd")
const OFFERS := {421:1946, 844:1950, 245768:38428}
var outcomes: Dictionary = {}

func run() -> void:
	var expired: Dictionary = {"변신": {SCROLL.EXPIRES: 10}, "마법인형": {"name": "previous"},
		"성물": {SCROLL.EXPIRES: 12}}
	check(SCROLL.expired_categories(expired,10)==["변신"],"the exact expiry boundary leaves old saves and the other deck active")
	expired["성물"][SCROLL.EXPIRES]="bad"
	check(SCROLL.expired_categories(expired,10)==["변신","성물"],"a malformed timer cannot make a paid selection permanent")
	check(SCROLL.spec(SECONDARY.DOLL).is_empty() and SCROLL.spec(SECONDARY.RELIC).is_empty()
		and SECONDARY.spec(421).is_empty() and SECONDARY.spec(844).is_empty() and SECONDARY.spec(245768).is_empty(),
		"primary and infinite secondary scroll IDs cannot cross owners")
	var args := OS.get_cmdline_user_args()
	if "--owned-conditions" in args:
		root.size=Vector2i(2048,919)
		if check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") and not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH)
				and SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA,"isolated Main with authenticated 523 definitions") and await start_main():
			await _owned_conditions()
		if is_instance_valid(world):
			world.queue_free()
			await process_frame
	if "--runtime" in args:
		var previous: bool = "--pre-upgrade" in args
		if "--owned-conditions" in args: _new_account()
		if check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") and FileAccess.file_exists(ACCOUNT.DEFAULT_PATH)==previous,
				"isolated fresh or old-purchase test account") \
				and check(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA and IMAGES.selection_status().get("ready",false),
				"verified original 523 definitions and item images"):
			root.size=Vector2i(2048,919)
			if await start_main():
				await _runtime(previous)
			if is_instance_valid(world):
				world.queue_free()
				await process_frame
	ACCOUNT.session.clear()
	print("NATIVE_PRIMARY_CARD_SCROLL_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"outcomes":outcomes}, "--runtime" in args and "--owned-conditions" in args, "primary card scroll owned conditions and runtime on actual Main", "-- --owned-conditions --runtime")))
	quit(0 if failures.is_empty() else 1)

## Both scenarios in one run: the second starts as a new account, as in its
## own run. Removes only the disposable profile that the first one wrote.
func _new_account() -> void:
	ACCOUNT.session.clear()
	ACCOUNT.forget_durable()
	if not check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") and FileAccess.file_exists(ACCOUNT.DEFAULT_PATH),
			"the first scenario wrote its disposable account"):return
	var save: String=ACCOUNT.DEFAULT_PATH.get_file()
	for file: String in DirAccess.get_files_at("user://"):
		if file.begins_with(save):DirAccess.remove_absolute("user://".path_join(file))

func _owned_conditions() -> void:
	var chosen: Dictionary={}
	for category: String in ["변신","마법인형"]:
		# The restricted fixture is an event card, outside the seven UI52
		# grade prefabs. Check ownership vs material eligibility independently
		# of the visible list, then use a normal card for the actual Apply tap.
		var restricted: Dictionary={}
		for row: Dictionary in world.catalog_db[category]:
			if row.get("source_snapshot")!="patch523":continue
			if restricted.is_empty() and not world.option_awakening.core.native_material_available(row):
				restricted=row
			if not chosen.has(category) and CHANGE.GRADE_MEMBERS.has(row.get("grade","")):
				chosen[category]=row
			if not restricted.is_empty() and chosen.has(category):break
		if not check(not restricted.is_empty(),"original condition blocks a candidate for material use in "+category):return
		var restricted_id: String=CARDS.card_id(restricted)
		var owned: Dictionary=world.card_draw_fusion.owned[category]
		if not check(not owned.has(restricted_id) and not world._select_catalog_card(category,restricted),"unowned restricted card remains blocked"):return
		owned[restricted_id]=true
		check(world._patch523_card_available(category,restricted) and not world.option_awakening.core.native_material_available(restricted),
				"ownership admits a restricted primary without granting material eligibility")
		owned.erase(restricted_id)
		if not check(chosen.has(category),"a listed grade exists in "+category):return
		var record: Dictionary=chosen[category]
		var id: String=CARDS.card_id(record)
		check(not world._select_catalog_card(category,record),"unowned card keeps its ownership guard")
		world.card_draw_fusion.owned[category][id]=true
		world._update_hud()
		hud.open_catalog(category)
		if not check(hud.original_main_ui_controller.change_window_is_open(),"original owned card list in "+category):return
		var window: RefCounted=hud.original_main_ui_controller._change_window
		# The general list includes gray cards and can initially preview a
		# different card. Find this exact owned identity in its grade.
		if not check(window._is_owned(id) and window._select_grade(str(record.grade)).get("ok",false),
				"the original list can filter to the owned card's grade"):return
		await process_frame
		var card: Node2D
		for scene: Node2D in window._card_scenes.values():
			var meta: Dictionary=scene.get_meta("source_change_card",{})
			if meta.get("id")==id and meta.get("owned",false):
				card=scene
				break
		if not check(is_instance_valid(card),"owned card %s mounted in %s (%d cards, %d mounted, first %s)" % [
				id,record.grade,window._cards.size(),window._card_scenes.size(),window._selected]):return
		if window._selected!=id:
			var offset: int=CHANGE.CARD_NODES[CHANGE.GRADE_MEMBERS[record.grade]].check
			var area: Control=card.source_nodes[offset].get_meta("source_checkbox")._input_area
			touch(center(area),true)
			touch(center(area),false)
			await process_frame
		if not check(window._selected==id,"the owned card is selected before Apply"):return
		if not await _press_button(CHANGE.APPLY):return
		check(CARDS.card_id(world.equipped_catalog[category])==id and not world._verified_catalog_record(category,record).is_empty(),"actual Apply activates the owned card in "+category)
		hud._close_workspace()
		await process_frame
	check(chosen.has_all(["변신","마법인형"]) and not world.equipped_catalog["변신"].is_empty() and not world.equipped_catalog["마법인형"].is_empty(),"both owned primary cards remain active together")
	if not check(INV.commit(world,[{"item_class_id":421,"amount":2,"bless_raw":1,"enchant":0},
			{"item_class_id":844,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"issue both exact scrolls"):return
	await _check_territory(ref_for(421))
	hud._close_workspace()
	var reference: String=ref_for(844)
	hud.quickslot_assignment_requested.emit(hud.quickslot_index(5),"item",reference)
	if not await _open_scroll(reference,"마법인형",true):return
	if not await _press_button(CHANGE.APPLY):return
	check(quantity(reference)==1 and world.equipped_catalog["마법인형"].has(SCROLL.EXPIRES),"the original quickslot pays one unit and applies the timed doll")
	world._load_game(true)
	for category: String in chosen:
		check(CARDS.card_id(world.equipped_catalog[category])==CARDS.card_id(chosen[category]),"the chosen card remains after save and reload in "+category)
	_owned_secondary()

func _owned_secondary() -> void:
	var dated: Dictionary={}
	var primary: Dictionary={}
	var other: Dictionary={}
	for record: Dictionary in world.catalog_db["마법인형"]:
		var row: Dictionary=DOLL_SLOT.subslot_row(CARDS.card_id(record))
		if row.is_empty() or not row.effects.any(func(effect: Dictionary)->bool:return effect.type.Name=="DeleteTime"):continue
		for peer: Dictionary in world.catalog_db["마법인형"]:
			if peer.get("source_card_id")==record.get("source_card_id") or peer.get("source_grade_id")!=record.get("source_grade_id"):continue
			primary=peer;dated=record;break
		if not dated.is_empty():break
	if not check(not dated.is_empty(),"a dated original secondary doll has a distinct same-grade primary"):return
	for peer: Dictionary in world.catalog_db["마법인형"]:
		if int(peer.get("source_grade_id",-1))>0 and peer.get("source_grade_id")!=dated.get("source_grade_id"):other=peer;break
	if not check(not other.is_empty(),"a primary doll of another grade"):return
	var extra: String=CARDS.card_id(dated)
	var main: String=CARDS.card_id(primary)
	world.card_draw_fusion.owned["마법인형"][main]=true
	check(world._select_catalog_card("마법인형",primary),"the primary admits the different exact same-grade card")
	world.level=95
	world.active_skill_buffs["qa_original_eva"]={"source_snapshot":"base508","source_buff_class_id":91531}
	check(not world.option_awakening.select_subslot(extra).get("ok",false),"unowned secondary remains unavailable after unlock")
	world.card_draw_fusion.owned["마법인형"][extra]=true
	# The original help of the extra summon slot refuses the worn doll's grade
	# (native_doll_subslot.gd eligibility()); another grade is summoned.
	var refused: Dictionary=world.option_awakening.select_subslot(extra)
	check(not refused.get("ok",false) and refused.get("error","")=="같은 등급의 마법인형이 이미 메인 슬롯에 등록 또는 소환되어 있습니다.","an extra doll of the worn doll's grade is refused with the original text: "+JSON.stringify(refused))
	world._on_secondary_doll_requested(extra)
	check(not world.option_awakening.subslot_view().active and str(world.option_awakening.subslot_view().identity).is_empty(),"the Main summon owner leaves the extra slot empty beside a same-grade doll")
	main=CARDS.card_id(other)
	world.card_draw_fusion.owned["마법인형"][main]=true
	check(world._select_catalog_card("마법인형",other) and CARDS.card_id(world.equipped_catalog["마법인형"])==main,"the primary changes to a doll of another grade")
	world._on_secondary_doll_requested(extra)
	check(world.option_awakening.subslot_view().active and world.option_awakening.subslot_view().identity==extra,
		"the Main summon owner activates the owned formerly dated doll beside a doll of another grade")
	check(not world.option_awakening.select_subslot(main).get("ok",false),"one physical card identity cannot occupy both doll slots")
	world.level=94
	check(not world.option_awakening.subslot_view().active,"the extra-slot unlock remains a separate character progression rule")

func _runtime(previous: bool) -> void:
	world._clear_drops()
	world._clear_monsters()
	if not check(hud.requires_original_inventory_ui(), "Main uses the native bag"):return
	if not previous:
		world.gold=2000000000
		world.level=90
		if not await _buy_all():return
	for id: int in OFFERS:
		var name: String = _stock_name(id)
		# Current merchant grants have physical stock. Keep the old name-only
		# save as a distinct fixture rather than accepting either owner.
		var physical: String = ref_for(id)
		var reference: String = name if previous else physical
		if not check(quantity(name)==2 and quantity(reference)==2 and physical.is_empty()==previous
				and STACK.plain_balance_remaining(world,name)==(2 if previous else 0),
				"two original shop units under their exact saved key #%d" % id):return
		if not await _visible_item(reference, id):return
		hud.toggle_inventory()
		await process_frame
	if not previous:
		await _check_territory(ref_for(421))
	for id: int in OFFERS:
		var rule: Dictionary = SCROLL.spec(id)
		if not check(rule.get("seconds")==1800 and rule.get("deck")==SCROLL.ITEMS[id][1],
				"pinned direct card and duration rows #%d" % id):continue
		var category: String = rule.category
		if not _own_card(category):return
		var reference: String = _stock_name(id) if previous else ref_for(id)
		await _exercise(id, reference, id==844 and not previous)
	check(outcomes.size()==OFFERS.size(),"all three manual scrolls complete through Main")
	if outcomes.size()!=OFFERS.size():return
	await _check_reconnect_and_expiry(previous)


func _stock_name(id: int) -> String:
	return str(world.source_item_definition(id).get("native_record",{}).get("name",""))


func _buy_all() -> bool:
	var rule: Dictionary=world.source_shop.npc_definitions.rule_for(13)
	var spawn_id: int=int(rule.spawn_id)
	var class_id: int=int(rule.earth_object_id)
	var npc_id: String="m523npc:%d" % spawn_id
	var npc: Dictionary=TOWN.record(world,npc_id)
	if npc.is_empty():
		if not check(SOURCE.row("EarthObjectSpawn",spawn_id).get("EarthObjectClassID")==class_id
				and TOWN.actions_for_class(class_id).has("shop"), "fixture uses the real NPC spawn and merchant"):return false
		if world.field_map==null:
			world.field_map=PlayableField.new()
			world.field_map.data={"npc_spawn":[]}
		var position: Vector2=world.player.global_position
		npc={"id":npc_id,"name":"세린","source523_earth_object_class_id":class_id,
			"source523_actions":TOWN.actions_for_class(class_id),"position":[position.x,position.y]}
		world.field_map.data["npc_spawn"].append(npc)
	else:
		world.player.global_position=Vector2(npc.position[0],npc.position[1])
	for id: int in OFFERS:
		var name_value: String=_stock_name(id)
		var offer: int=OFFERS[id]
		var quote: Dictionary=world.source_shop.quote_merchant(offer,2)
		if not check(quote.get("ok",false) and quote.get("name")==name_value and int(quote.get("source_reference",{}).get("goods",{}).get("MerchantsID",0))==13,
				"original merchant quote #%d: %s / %s / %s" % [id,quote.get("name",""),name_value,quote.get("reason","")]):return false
		var gold: int = world.gold
		world._open_town_npc_function(npc)
		var store: RefCounted=hud.original_main_ui_controller._store_window
		if not check(store!=null and store.is_open(),"original merchant opens"):return false
		var index: int=store.goods().find_custom(func(row: Dictionary)->bool:return int(row.id)==offer)
		if not check(index>=0 and store._buy_requested(index).get("calculator",false),"original merchant item calculator #%d" % id):return false
		store.calculator.press_digit(2)
		store.calculator.select()
		await preload("res://tests/shop_purchase523_test.gd").confirm_cart(self,store)
		var bought: bool=check(store.last_purchase.get("ok",false) and quantity(name_value)==2
			and gold-world.gold==int(quote.payment.amount), "purchased exact original item #%d" % id)
		store.close()
		await process_frame
		if not bought:return false
	return true


func _own_card(category: String) -> bool:
	var owned: Dictionary=world.card_draw_fusion.owned[category]
	for raw: Dictionary in world.catalog_db[category]:
		var id: String = CARDS.card_id(raw)
		var record: Dictionary=world.BASE508.canonical(raw)
		if record.get("source_snapshot")!="patch523" or record.get("source_original_card",{}).get("BuffCardDeckID")!=SCROLL.spec(_category_id(category)).get("deck"):continue
		# Seed only card ownership in the disposable fixture. The native
		# selection still checks its original restrictions and effects.
		var previously_owned: bool = owned.get(id,false)
		owned[id]=true
		if world._patch523_card_available(category, record):
			world._update_hud()
			return true
		if not previously_owned:owned.erase(id)
	return check(false,"an eligible original card in " + category)


func _category_id(category: String) -> int:
	for id: int in SCROLL.ITEMS:
		if SCROLL.ITEMS[id][0]==category:return id
	return 0


func _visible_item(reference: String, id: int) -> bool:
	if not hud.original_inventory_is_open():hud.toggle_inventory()
	await process_frame
	if not check(hud.original_inventory_is_open(),"the native inventory is open"):return false
	var view: RefCounted=hud.original_main_ui_controller._inventory_view
	hud.original_inventory_scroll_by(4096.0)
	for attempt: int in range(18):
		var control: Control=view._hits.get(reference,{}).get("control")
		if is_instance_valid(control) and view.hit_at(center(control)).get("reference")==reference:
			return check(_icon(reference,id),"this row displays the original ItemClass icon #%d" % id)
		hud.original_inventory_scroll_by(-164.0)
		await process_frame
	return check(false,"no visible inventory row for #%d" % id)


func _open_scroll(reference: String, category: String, via_quickslot: bool) -> bool:
	if via_quickslot:
		var control: Control=hud.original_quickslot_control(5)
		if not check(is_instance_valid(control),"native quickslot touch target"):return false
		touch(center(control),true)
		touch(center(control),false)
		await process_frame
	elif not await bag_use(reference):return false
	var window: RefCounted=hud.original_main_ui_controller._change_window
	return check(window!=null and window.is_open() and window.category()==category and window.last_result.get("member")==window.ROOT
		and not window._selected.is_empty() and window._scroll_mode,"native card selection opened: " + hud.message_label.text)


func _press_button(element: int, detail: bool = true) -> bool:
	var window: RefCounted=hud.original_main_ui_controller._change_window
	var scene: Node2D = window._detail if detail else window._scene
	var node: Node2D = scene.source_nodes.get(element)
	if not check(is_instance_valid(node) and node.has_meta("source_button"),"the original button is bound"):return false
	var button: Node = node.get_meta("source_button")
	var area: Control = button.get("_input_area")
	var point: Vector2 = center(area)
	touch(point,true)
	touch(point,false)
	await process_frame
	return true


# The lock gesture requests its own save. Headless Main commits it inline,
# whereas rendered Main queues it (world processing is paused in this test).
# Keep the pre-gesture digest for deferred saves. Verify the immediate commit
# before using its digest to check that APPLY cannot publish another write.
func _lock_snapshot(reference: String, locked: bool, previous: String) -> String:
	world._set_item_locked(reference, locked)
	if world.deferred_save_enabled: return previous
	var snapshot: String = FileAccess.get_sha256(world.save_path())
	var saved: Dictionary = disk()
	var prefs: Dictionary = saved.get("ui_preferences", {})
	var locks: Dictionary = prefs.get("item_locks", {})
	check(not snapshot.is_empty() and snapshot != previous and prefs.has("item_locks")
		and locks.get(reference, false) == locked and locks.has(reference) == locked,
		"the lock gesture itself persisted the exact physical reference")
	return snapshot


func _exercise(id: int, reference: String, quickslot: bool) -> void:
	var category: String=SCROLL.ITEMS[id][0]
	var name: String = _stock_name(id)
	var initial: int=quantity(reference)
	var uid: String=reference.get_slice("@@@",1) if reference.contains("@@@") else ""
	var previous_card: Dictionary=world.equipped_catalog[category].duplicate(true)
	var previous_ledger: Dictionary=world.option_awakening.export_state()
	var before_rng: int=world.rng.state
	var before_vitals := Vector2i(world.hp,world.mp)
	var before_gold: int=world.gold
	var plain_before: int=STACK.plain_balance_remaining(world,name)
	if not await _visible_item(reference,id):return
	if quickslot:
		hud.toggle_inventory()
		var slot: int=hud.quickslot_index(5)
		hud.quickslot_assignment_requested.emit(slot,"item",reference)
		check(world.quickslots[slot].get("id")==name and world.quickslots[slot].get("instance_id","")==uid,
				"the scroll registers on the normal quickslot with its exact identity")
	var unchanged: String=FileAccess.get_sha256(world.save_path())
	if not await _open_scroll(reference, category, false):return
	var window: RefCounted=hud.original_main_ui_controller._change_window
	var chosen: String=window._selected
	if not await _press_button(CHANGE.CLOSE, false):return
	check(not window.is_open() and not window._apply_selected().get("ok",false) and quantity(reference)==initial
		and world.equipped_catalog[category]==previous_card and FileAccess.get_sha256(world.save_path())==unchanged,
		"close and stale click preserve stock, card and save")
	if not await _open_scroll(reference, category, quickslot):return
	if not uid.is_empty():
		unchanged = _lock_snapshot(reference, true, unchanged)
		if not await _press_button(CHANGE.APPLY):return
		check(window.is_open() and hud.message_label.text.contains("잠금") and quantity(reference)==initial
			and FileAccess.get_sha256(world.save_path())==unchanged,"a physical stack locked after opening cannot be consumed")
		unchanged = _lock_snapshot(reference, false, unchanged)
	staged_write.clear()
	world.equipment_collections.test_save_writer=reject_write
	var pressed: bool=await _press_button(CHANGE.APPLY)
	world.equipment_collections.test_save_writer=Callable()
	if not pressed:return
	check(window.is_open() and hud.message_label.text.contains("저장 실패")
		and staged_write.get("equipped_catalog",{}).get(category,{}).has(SCROLL.EXPIRES)
		and staged_write.get("inventory",{}).get(name)==int(world.inventory[name])-1
		and quantity(reference)==initial and world.equipped_catalog[category]==previous_card
		and Vector2i(world.hp,world.mp)==before_vitals and world.gold==before_gold
		and world.rng.state==before_rng and FileAccess.get_sha256(world.save_path())==unchanged,
		"write failure stages one debit with the timer but publishes neither")
	var before_utc: int=int(Time.get_unix_time_from_system())
	if not await _press_button(CHANGE.APPLY):return
	var applied: Dictionary=world.equipped_catalog[category]
	var until: int=int(applied.get(SCROLL.EXPIRES,0))
	var active: Dictionary=world.card_deck_bonus.active_card(category)
	var committed: String=FileAccess.get_sha256(world.save_path())
	if not check(not window.is_open() and quantity(reference)==initial-1 and CARDS.card_id(applied)==chosen
		and active.get("identity")==chosen and active.get("deck_id")==SCROLL.ITEMS[id][1]
		and until>=before_utc+1800 and until<=int(Time.get_unix_time_from_system())+1800
		and int(disk().get("equipped_catalog",{}).get(category,{}).get(SCROLL.EXPIRES,0))==until,
		"one payment activates the chosen exact deck and durable 30-minute timer #%d" % id):return
	check(not window._apply_selected().get("ok",false) and FileAccess.get_sha256(world.save_path())==committed
		and world.option_awakening.export_state()==previous_ledger and world.rng.state==before_rng and world.gold==before_gold,
		"stale success confirmation cannot debit twice or touch the secondary owner/RNG")
	if not uid.is_empty():
		var proof: Dictionary=STACK.proof(world,uid)
		check(proof.get("used")==1 and STACK.plain_balance_remaining(world,name)==plain_before,
			"selected physical unit records one use and older plain stock is preserved")
	else:
		check(STACK.plain_balance_remaining(world,name)==plain_before-1 and ref_for(id).is_empty(),
			"plain stock is debited without fabricating a receipt")
	outcomes[id]={"before":initial,"after":quantity(reference),"deck":active.deck_id,"seconds":1800,"via_quickslot":quickslot,"physical":not uid.is_empty()}


func _check_territory(reference: String) -> void:
	var spec: Dictionary=SCROLL.spec(421)
	if not check(not spec.is_empty(),"original transform scroll rules available"):return
	var regions: Variant=EFFECTS.forbidden_areas(spec)
	if not check(regions is Array and regions.size()==14,"original transform denial set resolves 14 map rectangles"):return
	var area: Dictionary=regions[0]
	var rect: Rect2i=area.rect
	var map:=OriginalPlayableField.new()
	map.definition={"source_land_id":area.land}
	map.coordinates.configure([rect.position.x,rect.position.y],[rect.size.x,rect.size.y])
	var field: PlayableField=world.field_map
	var position: Vector2=world.player.global_position
	var before: String=FileAccess.get_sha256(world.save_path())
	world.field_map=map
	world.player.global_position=map.coordinates.to_world(Vector2(rect.position))
	check(world._regional_return_land()==int(area.land),"runtime uses the original restricted land")
	await bag_use(reference)
	world.field_map=field
	world.player.global_position=position
	var window: RefCounted=hud.original_main_ui_controller._change_window
	check(window!=null and window.is_open() and quantity(reference)==2 and FileAccess.get_sha256(world.save_path())==before,
		"actual bag opens the transform chooser in the previously forbidden region without spending on open")
	if window!=null:window.close()


func _check_reconnect_and_expiry(previous: bool) -> void:
	var equipped: Dictionary=world.equipped_catalog.duplicate(true)
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	for id: int in OFFERS:
		var category: String=SCROLL.ITEMS[id][0]
		var ref: String=_stock_name(id) if previous else ref_for(id)
		check(quantity(ref)==1 and world.equipped_catalog[category].get(SCROLL.EXPIRES)==equipped[category].get(SCROLL.EXPIRES)
			and world.card_deck_bonus.active_card(category).get("identity")==CARDS.card_id(equipped[category]),
			"reconnect restores exact paid stock, timer and active deck #%d" % id)
	world.equipped_catalog["마법인형"][SCROLL.EXPIRES]=int(Time.get_unix_time_from_system())-1
	var relic_position := Vector2(137, -211)
	world.relic_motion.visual_position=relic_position
	world._expire_primary_card_scrolls()
	check(world.equipped_catalog["마법인형"].is_empty() and world.card_deck_bonus.active_card("마법인형").is_empty()
		and not world.card_deck_bonus.active_card("성물").is_empty() and world.relic_motion.visual_position==relic_position
		and quantity(_stock_name(844))==1,"live expiry drops only its deck without restarting the other visual or charging another scroll")
	world.equipped_catalog["변신"][SCROLL.EXPIRES]=int(Time.get_unix_time_from_system())-1
	check(world._save_game(true)==OK,"test simulates a transform expiring during a closed session")
	world._load_game(true)
	check(world.equipped_catalog["변신"].is_empty() and world.card_deck_bonus.active_card("변신").is_empty()
		and not world.card_deck_bonus.active_card("성물").is_empty() and quantity(_stock_name(421))==1,
		"accepted load clears a timed-out deck before visuals and effects are restored")
