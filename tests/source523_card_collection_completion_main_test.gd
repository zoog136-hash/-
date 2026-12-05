extends "res://tests/source_inventory_controls_main_test.gd"

const CATEGORY := "변신"
const TICKET := "최상급 변신 뽑기권"

func result_marker() -> String: return "WHOLE_CARD_COLLECTION_NOTICE_MAIN_RESULT"

func exact(_archive: String) -> void:
	var cards = w.card_draw_fusion
	var collections = w.card_collections
	if not ck(collections.problem.is_empty() and collections.core.definitions.size()>100,"Main uses original collection definitions"):return
	controller=h.original_main_ui_controller
	if not ck(controller.feature_window_available("card_gacha_result"),"the original BM_Gacha is available"):return
	var by_draw: Dictionary={}
	for row: Dictionary in collections.core.definitions:
		if not collections.core.availability.get(str(row.id),[]).is_empty():continue
		if row.requirements.size()<2 or row.requirements.any(func(member: Dictionary)->bool:return bool(member.get("awakened",false))):continue
		for member: Dictionary in row.requirements:
			if member.category==CATEGORY and not cards.owned[CATEGORY].has(str(member.id)):
				by_draw[str(member.id)]=row
	var target: Dictionary={}
	var drawn: String=""
	for seed: int in range(256):
		cards.rng.seed=seed
		var checkpoint: Dictionary=cards.draw_checkpoint(CATEGORY)
		var observed: Dictionary=cards.draw_cards(CATEGORY,1)
		cards.restore_draw_checkpoint(CATEGORY,checkpoint)
		if not observed.get("ok",false):continue
		drawn=str(observed.results[0].id)
		if by_draw.has(drawn):
			target=by_draw[drawn]
			break
	if not ck(not target.is_empty(),"the original table contains a collection with a reproducible last card"):return
	for member: Dictionary in target.requirements:
		if str(member.id)!=drawn or str(member.category)!=CATEGORY:
			cards.owned[str(member.category)][str(member.id)]=true
	var identity: String=str(target.id)
	collections.restore_from_owned()
	if not ck(not collections._completed.has(identity),"the collection still lacks the last card"):return
	w.inventory[TICKET]=1
	w._update_hud()
	if not ck(w._save_game(true)==OK,"save the isolated owned cards and unused ticket"):return
	var before: String=hash_file()
	h.inventory_item_activated.emit(TICKET)
	await frames()
	if not ck(int(w.inventory.get(TICKET,0))==0 and cards.owned[CATEGORY].has(drawn) and hash_file()!=before,"the inventory action saves the original card result and ticket debit"):return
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
	ck(collections._completed.has(identity) and cards.owned[CATEGORY].has(drawn) and int(w.inventory.get(TICKET,0))==0,"reload preserves completed collection, awarded card and debit")
	ck(not h.collection_row_unseen("card",identity) and not is_instance_valid(controller._collection_notice),"reload does not replay the announcement")
