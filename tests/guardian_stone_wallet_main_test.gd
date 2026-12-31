extends "res://tests/craft_collection_register_main_test.gd"
## 사용자 보고 2026-12-31 "수호석이랑 수호성슬롯개방석은 뭐야 안써져": both are the
## original #147672. The craft window made it as a second stack named after its
## description, which the guardian window never counted. Actual Main: a craft by
## touch pays the 수호석 wallet, an old save's stacks (made by a craft, plain, and
## in the warehouse) join it one for one and once, every notice says 수호석, and
## 활성화 in the original guardian window spends the joined stones.
const WRITER=preload("res://scripts/skills/save_file_writer.gd")
const IDENTITY=preload("res://scripts/ui/source523_item_identity.gd")
const BOX_ROWS=preload("res://scripts/ui/original_ui/source_main_box_probability_window.gd")
const STONE: int=147672
const WALLET: String="수호석"
const OLD_KEY: String="수호성 슬롯 개방 재료 · 원본#147672"
const POWER: int=290232
const RECIPE: String="patch523:215891"
const SLOT: String="source523_2022"

func result_marker() -> String:return "GUARDIAN_STONE_WALLET_MAIN_RESULT"
func pack_part() -> String:return "수호석 crafts, old stacks and 활성화 on actual Main"

func exact(_archive: String) -> void:
	controller=h.original_main_ui_controller
	await _craft_pays_wallet()
	await _old_stacks_join()
	await _spend()

func _held() -> int:return int(w.inventory.get(WALLET,0))
func _loose() -> bool:return w.inventory.has(OLD_KEY) or w.warehouse.stacks.has(OLD_KEY) or _uid_of(STONE)!=""

func _craft_pays_wallet() -> void:
	if not ck(grant(POWER,30,"마력의 기운"),"the material is held"):return
	for made: int in [1,2]:
		h._close_workspace();await CALM.wait(self)
		h._navigate("crafting");await frames()
		controller._production_window.select_recipe(RECIPE);await frames()
		if not await tap(_pressing("_craft_requested"),"the original 제작 button"):return
		for _page: int in 3:
			var accept: Control=_pressing("_accept")
			if accept!=null and not await tap(accept,"the craft confirmation"):return
		await frames()
		ck(_held()==made and not _loose() and str(w.patch523_owner_state_problem).is_empty(),"craft %d pays the 수호석 wallet: %d" % [made,_held()])
		h.show_message("제작 완료 · %s ×1" % str(w.crafting_log[-1].output))
		ck(str(h.message_label.text)=="제작 완료 · 수호석 ×1","the craft notice says 수호석: "+str(h.message_label.text))
	h._close_workspace();await CALM.wait(self)
	ck(_uid_of(POWER)=="","30 materials are paid")

func _old_stacks_join() -> void:
	# What the craft window of 523.2478 left: a stack with its receipt.
	var record: Dictionary=w._catalog_item_from_source_id("m523:item:%d" % STONE)
	var issued: Dictionary=STACK._stage_proven_grant(record,3,w.item_instances,false)
	if not ck(issued.get("ok",false) and str(record.name)==OLD_KEY,"an old receipted stack: "+str(issued.get("error",""))):return
	w.item_instances=issued.item_instances
	w.inventory[OLD_KEY]=3
	if not ck(w._save_game(true)==OK,"the old bag saves"):return
	var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	saved.inventory[OLD_KEY]=5
	saved.warehouse.stacks[OLD_KEY]=4
	if not ck(WRITER.write(w.save_path(),saved)==OK,"two plain ones and four in the warehouse are added"):return
	for pass_label: String in ["loaded","loaded again"]:
		w._load_game(true);await frames()
		ck(not w.source_save_blocked and _held()==2+5+4 and not _loose() and str(w.patch523_owner_state_problem).is_empty(),pass_label+": every old stone is 수호석 once: %d" % _held())
		ck(w._save_game(true)==OK,pass_label+": saves")
	ck(IDENTITY.original_name(STONE)==WALLET and IDENTITY.plain_text(OLD_KEY)==WALLET and BOX_ROWS._item_name(STONE,record)==WALLET,"the item reads 수호석 everywhere")

## 메뉴 → 수호성 → slot → 활성화 → a card, by the window's own actions.
func _spend() -> void:
	h._close_workspace();await CALM.wait(self)
	h.open_growth("guardians");await frames()
	var tree: RefCounted=controller.feature_window("guardians")
	if not ck(tree!=null and tree.is_open(),"the original guardian window opens"):return
	var before: int=_held()
	tree._slot_pressed(SLOT);await frames()
	if not await tap(_pressing("_info_ok"),"활성화"):return
	await create_timer(1.0).timeout
	var find: RefCounted=controller.feature_window("guardian_find")
	if not ck(find!=null and find.is_open(),"수호성 찾기 opens"):return
	find._pick(0);await frames()
	var review: Control=h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(is_instance_valid(review),"the card asks first"):return
	for _page: int in review._pages.size():
		if not await tap(review.confirm_button,"the card's confirmation"):return
	await frames()
	ck(_held()==before-int(w.growth.node(SLOT).cost),"the card spends 수호석: %d -> %d" % [before,_held()])
	h._close_workspace()
