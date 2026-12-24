extends "res://tests/source_inventory_controls_main_test.gd"

const CATEGORY := "변신"
const PACK_CLASS := 132823

func result_marker() -> String: return "WHOLE_CARD_COLLECTION_NOTICE_MAIN_RESULT"
func pack_part_ran(source: String) -> bool: return installed_exact or not source.is_empty()
func pack_part() -> String: return "a drawn card completing an original collection on actual Main"

func exact(_archive: String) -> void:
	var cards = w.card_draw_fusion
	var collections = w.card_collections
	if not ck(collections.problem.is_empty() and collections.core.definitions.size()>100,"Main uses original collection definitions"):return
	controller=h.original_main_ui_controller
	if not ck(controller.feature_window_available("card_gacha_result"),"the original BM_Gacha is available"):return
	# The original 최상급 변신 뽑기팩 (the TWILIGHT-only ticket this test used was
	# retired on 2026-12-10), issued as the physical item it is.
	if not ck(SUPPLY.commit(w,[{"item_class_id":PACK_CLASS,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"isolated_fixture"}),"supply one original draw pack"):return
	var ticket: String=""
	var physical: String=""
	for id: String in w.item_instances:
		if int(w.item_instances[id].get("record",{}).get("source_item_class_id",0))==PACK_CLASS:
			physical=id
			ticket=str(w.item_instances[id].name)
	var by_draw: Dictionary={}
	for row: Dictionary in collections.core.definitions:
		if not collections.core.availability.get(str(row.id),[]).is_empty():continue
		if row.requirements.size()<2 or row.requirements.any(func(member: Dictionary)->bool:return bool(member.get("awakened",false))):continue
		for member: Dictionary in row.requirements:
			if member.category==CATEGORY and not cards.owned[CATEGORY].has(str(member.id)):
				by_draw[str(member.id)]=row
	var tickets=w.source_shop.inventory_tickets
	var prepared: Dictionary=tickets.quote(ticket,{},true,physical)
	if not ck(prepared.get("ok",false) and prepared.get("category")==CATEGORY,"the pack quotes its original pool: %s" % prepared.get("reason","")):return
	var target: Dictionary={}
	var drawn: String=""
	for seed: int in range(256):
		var stream:=RandomNumberGenerator.new()
		tickets.random.seed=seed
		stream.state=tickets.random.state
		var scratch=tickets.CardEngine.new()
		scratch.configure(w.catalog_db)
		scratch.import_state(cards.export_state())
		for result: Dictionary in tickets.draw(prepared,stream,scratch).get("results",[]):
			if by_draw.has(str(result.id)):
				drawn=str(result.id)
				target=by_draw[drawn]
		if not target.is_empty():break
	if not ck(not target.is_empty(),"the original table contains a collection with a reproducible last card"):return
	for member: Dictionary in target.requirements:
		if str(member.id)!=drawn or str(member.category)!=CATEGORY:
			cards.owned[str(member.category)][str(member.id)]=true
	var identity: String=str(target.id)
	collections.restore_from_owned()
	if not ck(not collections._completed.has(identity),"the collection still lacks the last card"):return
	w._update_hud()
	if not ck(w._save_game(true)==OK,"save the isolated owned cards and unused ticket"):return
	var before: String=hash_file()
	h.inventory_item_activated.emit(ticket+"@@@"+physical)
	await frames()
	if not ck(int(w.inventory.get(ticket,0))==0 and cards.owned[CATEGORY].has(drawn) and hash_file()!=before,"the inventory action saves the original card result and ticket debit"):return
	if not ck(h.is_card_reveal_busy() and h.original_main_ui_status.get("card_gacha_result_window",{}).get("handled",false),"the actual original draw presentation opens"):return
	ck(h.collection_row_unseen("card",identity) and not is_instance_valid(controller._collection_notice),"new collection row waits behind the reveal")
	var window: RefCounted=controller.feature_window("card_gacha_result")
	if not await tap(popup_button(window,"Nd_ButtonSet/Btn_Open"),"the authored draw all button"):return
	if not ck(window.page_open(),"the authored result has been revealed"):return
	if not await tap(popup_button(window,"Nd_TopMenu/Btn_Close"),"the authored result close button"):return
	await frames()
	ck(not h.is_card_reveal_busy() and is_instance_valid(controller._collection_notice),"closing the native result shows the original collection announcement")
	ck(h.collection_row_unseen("card",identity),"the new completed row remains unread")
	w._load_game(true)
	await frames()
	ck(collections._completed.has(identity) and cards.owned[CATEGORY].has(drawn) and int(w.inventory.get(ticket,0))==0,"reload preserves completed collection, awarded card and debit")
	ck(not h.collection_row_unseen("card",identity) and not is_instance_valid(controller._collection_notice),"reload does not replay the announcement")
