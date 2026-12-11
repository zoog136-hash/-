extends SceneTree
## Phone report 2026-12-11 (스킬 각성 창, 자이언트 각성): with a 각성서 in the
## bag the 각성서 list was empty, no candidate skill was listed under "다음
## 스킬 중 한 개가 랜덤하게 각성 됩니다." and 각 성 showed "정확한 소지 개체
## 선택 필요 · 잠금·정체·수량을 보존합니다".
##   godot --headless --path <repo> -s res://tests/skill_awakening_book_list_main_test.gd -- --source523-pack=<root>
## Actual Main. Without the pack (CI core): the skill awakening owner lists no
## book, spends nothing and its refusals reach the screen as player wording
## (PRESENCE.partial: the pack part is reported as not run).
## With the original 523 pack: a 변신 / 마법인형 card with an original book and
## candidates (자이언트 first when it is in the catalog), the book granted
## through the game's own catalog grant (world._grant_playtest_catalog_variant
## "m523:item:<ItemClass>"), the window opened, then 각 성 with its
## confirmation. Named lines for another session to read:
##   SKILL_AWAKEN_CANDIDATES  original pool rows (SpellClassID, Prob, name)
##   SKILL_AWAKEN_BOOKS       the granted book's bag forms and the listed rows
##   SKILL_AWAKEN_WINDOW      the window's shown book list / candidate rows
##   SKILL_AWAKEN_RESULT      the chosen book, result skill, adena / book debit
##   SKILL_AWAKEN_RELOAD      the same state after save and reload
## A UI pack without UI/Change/Change_Upgrade_Skill_List_Text.csb (ui51) shows
## no candidate rows: that part is reported partial (PRESENCE.partial), the
## book list, 각 성, debit and reload are still asserted.
## Everything written under user:// is put back at the end.
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const Cards=preload("res://scripts/card_draw_fusion.gd")
const UseRefusal=preload("res://scripts/ui/use_refusal_text.gd")
const AwakenWindow=preload("res://scripts/ui/original_ui/source_main_card_awakening_window.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var user_files: Dictionary={}
var w: Node
var pack_ran: bool=false
var candidate_member_absent: bool=false

func _initialize() -> void:run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SKILL_AWAKEN_BOOK_LIST_MAIN_FAIL ",label)
	return ok

func frames(count: int=3) -> void:
	for i: int in count:await process_frame

func snapshot_user(path: String) -> void:
	var dir:=DirAccess.open(path)
	if dir==null:return
	for file: String in dir.get_files():user_files[path.path_join(file)]=FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories():snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir:=DirAccess.open(path)
	if dir==null:return
	for sub: String in dir.get_directories():restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String=path.path_join(file)
		if not user_files.has(full):DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir()!=path:continue
		var current: PackedByteArray=FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current!=user_files[full]:
			var out:=FileAccess.open(full,FileAccess.WRITE)
			if out!=null:out.store_buffer(user_files[full]);out.close()

func touch(at: Vector2, pressed: bool) -> void:
	var event:=InputEventScreenTouch.new()
	event.index=0;event.position=at;event.pressed=pressed
	root.push_input(event,true)

func tap(control: Control) -> bool:
	if not ck(is_instance_valid(control) and control.is_visible_in_tree(),"the touch target is on screen"):return false
	var at: Vector2=control.get_global_transform_with_canvas()*(control.size*0.5)
	touch(at,true);await process_frame
	touch(at,false);await frames(5)
	return true

func button_for(node: Node, method: String) -> Control:
	var source: Variant=node.get_meta("source_button") if node.has_meta("source_button") else null
	if is_instance_valid(source):
		var callback: Callable=source.get("_activation") if source.get("_activation") is Callable else Callable()
		var area: Variant=source.get("_input_area")
		if callback.is_valid() and str(callback.get_method())==method and area is Control and (area as Control).is_visible_in_tree():return area
	for child: Node in node.get_children():
		var found: Control=button_for(child,method)
		if found!=null:return found
	return null

## The book's count in the bag: every key a held form uses.
func book_count(item_class_id: int) -> int:
	var total: int=0
	for row: Dictionary in w.skill_awakening.held_books():
		if int(row.item_class_id)==item_class_id:total+=int(row.quantity)
	return total

func run() -> void:
	snapshot_user("user://")
	root.size=Vector2i(1280,720)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w);current_scene=w;w.save_timer=-100000
	if ck(QA.enter_game(w,"기사"),"actual Main entry"):
		w.set_process(false);w.field_population.set_process(false);w.player.set_physics_process(false)
		w._clear_monsters()
		await frames(10)
		pack_free()
		if PRESENCE.definitions():await pack_part()
	if is_instance_valid(w):w.source_save_blocked=true;w.queue_free()
	await frames(4)
	restore_user("user://")
	var result: Dictionary=PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"skill awakening book list, candidates and 각 성 on actual Main with the original 523 pack")
	if pack_ran and candidate_member_absent:
		result=PRESENCE.partial(result,false,"the candidate skill rows","a main UI pack with UI/Change/Change_Upgrade_Skill_List_Text.csb")
	print("SKILL_AWAKEN_BOOK_LIST_MAIN_RESULT ",JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)

## Every build: the owner is safe and its refusals are player wording.
func pack_free() -> void:
	var runtime: Object=w.skill_awakening
	ck(runtime!=null and runtime.has_method("held_books"),"actual Main has the skill awakening owner with its book list")
	if runtime==null:return
	var rows: Array=runtime.held_books()
	if not PRESENCE.definitions():ck(rows.is_empty(),"without the original definitions no book is listed")
	var refused: Dictionary=runtime.request_operation("source:m523:1:1",{})
	evidence["refusal_without_window"]=refused
	ck(not refused.get("ok",true),"a request without the open window spends nothing")
	var shown: String=AwakenWindow.refusal_text(str(refused.get("error","")))
	ck(not UseRefusal.developer(shown),"its refusal reaches the screen as player wording: "+shown)

func pick() -> Dictionary:
	var found: Dictionary={}
	for category: String in ["변신","마법인형"]:
		for record: Variant in w.catalog_db.get(category,[]):
			if not record is Dictionary:continue
			var id: String=Cards.card_id(record)
			if id.is_empty():continue
			var view: Dictionary=w.skill_awakening.view(id)
			if not view.get("ok",false) or (view.get("book_requirement",{}) as Dictionary).is_empty() or (view.get("candidates",[]) as Array).is_empty():continue
			var entry: Dictionary={"category":category,"identity":id,"name":str(record.get("name",""))}
			if str(record.get("name","")).contains("자이언트"):return entry
			if found.is_empty():found=entry
	return found

func pack_part() -> void:
	var controller: Variant=w.hud.get("original_main_ui_controller")
	if not ck(is_instance_valid(controller) and controller.has_method("feature_window_available") and controller.feature_window_available("card_awakening"),"the original 스킬 각성 window is installed (UI pack)"):return
	pack_ran=true
	w.card_draw_fusion.grant_full_collection_for_playtest(1)
	var target: Dictionary=pick()
	if not ck(not target.is_empty(),"a card with an original book and candidates"):return
	var identity: String=str(target.identity)
	var runtime: Object=w.skill_awakening
	var view: Dictionary=runtime.view(identity)
	var requirement: Dictionary=view.book_requirement
	var book: Dictionary=runtime.core.book_for(identity)
	var item_id: int=int(requirement.item_class_id)
	var pool: Array=[]
	for row: Dictionary in book.get("pool_rows",[]):
		pool.append({"ID":int(row.get("ID",0)),"GroupID":int(row.get("GroupID",0)),"BuffCardDeckID":int(row.get("BuffCardDeckID",0)),"SpellClassID":int(row.SpellClassID),"Prob":int(row.Prob),"name":str(runtime.core.data.spells.get(str(int(row.SpellClassID)),{}).get("name",""))})
	print("SKILL_AWAKEN_CANDIDATES ",JSON.stringify({"card":target,"grade":str(view.card.get("grade","")),"BuffCard":int(view.card.source_card.ID),"BuffCardDeckID":int(view.card.source_card.BuffCardDeckID),"GradeID":int(view.card.source_card.GradeID),
		"book_item_class_id":item_id,"book_name":str(book.get("name","")),"Bonus":int(book.bonus_row.ID),"ItemBonus":int(book.item_bonus_row.get("ID",0)),"group":int(book.group_row.ID),"fee":int(requirement.fee),"pool_rows":pool}))
	ck(pool.size()==(view.candidates as Array).size(),"every original pool row is a candidate (%d)" % pool.size())
	# The book through the game's own catalog grant (the phone's grant tool).
	var before_books: int=book_count(item_id)
	var source_id: String="m523:item:%d" % item_id
	var catalog: Dictionary=w._catalog_item_from_source_id(source_id)
	w._grant_playtest_catalog_variant(source_id,1)
	await frames(3)
	var rows: Array=runtime.held_books()
	var forms: Array=[]
	for uid: Variant in w.item_instances:
		var entry: Variant=w.item_instances[uid]
		if entry is Dictionary and entry.get("record") is Dictionary and int(entry.record.get("source_item_class_id",0))==item_id:
			forms.append({"uid":str(uid),"name":str(entry.get("name","")),"receipt":entry.has(STACK.RECEIPT),"remaining":int(STACK.proof(w,str(uid)).get("remaining",0)) if entry.has(STACK.RECEIPT) else -1})
	print("SKILL_AWAKEN_BOOKS ",JSON.stringify({"granted":source_id,"catalog_name":str(catalog.get("name","")),"catalog_native":catalog.get("source_m_native_item",false),"inventory":w.inventory.get(str(catalog.get("name","")),0),"bag_forms":forms,"listed":rows,"before":before_books,"after":book_count(item_id)}))
	if not ck(book_count(item_id)==before_books+1,"the granted book is listed (%d -> %d)" % [before_books,book_count(item_id)]):return
	w.gold=int(requirement.fee)+1000000
	ck(w._save_game(true)==OK,"baseline save")
	w.hud.open_card_skill_awakening(str(target.category),identity)
	await frames(6)
	var page: RefCounted=controller.feature_window("card_awakening")
	if not ck(page!=null and page.is_open() and str(page.identity)==identity,"the original 스킬 각성 window opens on the card"):return
	var filled: Dictionary=page.last_result.get("filled",{})
	print("SKILL_AWAKEN_WINDOW ",JSON.stringify({"filled":filled,"book_key":page.book_key,"chosen":page.chosen_book()}))
	ck(int(filled.get("books_listed",0))>=1 and bool(filled.get("books_mounted",false)) and int(filled.get("book_pictures",0))>=1,"the 각성서 list shows the held book with its original icon")
	ck(not str(filled.get("book_key","")).is_empty() and int(page.chosen_book().get("item_class_id",0))==item_id,"the card's book is chosen for 각 성")
	# The candidate row member reaches the device with the next main UI pack
	# build (ui51 has none): its absence is a reported partial, not a pass.
	candidate_member_absent=bool(filled.get("candidate_rows_missing",true))
	evidence["candidate_row_member_absent"]=candidate_member_absent
	if candidate_member_absent:print("SKILL_AWAKEN_CANDIDATE_ROWS SKIPPED-PART: the UI pack has no UI/Change/Change_Upgrade_Skill_List_Text.csb (rebuild the main UI pack)")
	else:ck(int(filled.get("candidate_rows",0))==pool.size(),"every original candidate is listed (%d of %d)" % [int(filled.get("candidate_rows",0)),pool.size()])
	# 각 성 -> confirmation -> awakened.
	var gold_before: int=int(w.gold)
	var books_before: int=book_count(item_id)
	var chosen: Dictionary=page.chosen_book()
	var go: Control=button_for(page._scene,"_review")
	if not await tap(go):return
	var box: Node=w.hud.get_node_or_null("Root/TwilightConfirmation")
	if not ck(is_instance_valid(box),"각 성 asks for confirmation"):return
	if box.has_method("_show_page") and box.get("_pages") is Array:
		while int(box._page)+1<(box._pages as Array).size():await tap(box.confirm_button)
	await tap(box.confirm_button)
	await frames(10)
	var entry: Dictionary=runtime.view(identity).get("entry",{})
	var spell: int=int(entry.get("spell_id",0))
	var message: String=str(w.hud.message_label.text) if w.hud.get("message_label")!=null else ""
	var result: Dictionary={"chosen_book":chosen,"spell_id":spell,"spell_name":str(runtime.core.data.spells.get(str(spell),{}).get("name","")),"level":int(entry.get("level",0)),"experience":str(entry.get("experience","")),
		"gold_before":gold_before,"gold_after":int(w.gold),"fee":int(requirement.fee),"books_before":books_before,"books_after":book_count(item_id),"message":message,"revision":int(runtime.progress.get("revision",0))}
	print("SKILL_AWAKEN_RESULT ",JSON.stringify(result))
	ck(spell>0 and pool.any(func(row: Dictionary) -> bool:return int(row.SpellClassID)==spell) and int(entry.get("level",0))==1,"the skill is awakened to one original candidate (Lv.1)")
	ck(int(w.gold)==gold_before-int(requirement.fee),"the fee is paid (%d)" % int(requirement.fee))
	ck(book_count(item_id)==books_before-1,"one book is spent")
	ck(not UseRefusal.developer(message),"no developer wording on the screen: "+message)
	# Save and reload keep it.
	ck(w._save_game(true)==OK,"save after awakening")
	w._load_game(true)
	await frames(3)
	var reloaded: Dictionary=w.skill_awakening.view(identity).get("entry",{})
	print("SKILL_AWAKEN_RELOAD ",JSON.stringify({"entry":reloaded,"gold":int(w.gold),"books":book_count(item_id)}))
	ck(int(reloaded.get("spell_id",0))==spell and int(reloaded.get("level",0))==1,"the awakened skill survives reload")
	ck(int(w.gold)==gold_before-int(requirement.fee) and book_count(item_id)==books_before-1,"the adena and book debit survive reload")
