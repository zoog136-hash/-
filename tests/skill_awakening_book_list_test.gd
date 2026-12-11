extends SceneTree
## Phone report 2026-12-11 (스킬 각성 창): with a 각성서 in the bag the
## window's 각성서 list and the candidate skill list under "다음 스킬 중 한
## 개가 랜덤하게 각성 됩니다." were empty, and 각 성 showed the owner's internal
## "정확한 소지 개체 선택 필요 · 잠금·정체·수량을 보존합니다".
## Synthetic, no original files (the pack part is
## skill_awakening_book_list_main_test):
##  1. Book list: skill_awakening_books.held lists every bag form of the
##     original book ItemClass IDs: a receipted original stack (the catalog
##     grant / drop form the paid transaction did not read: before, nothing
##     listed it), a typed supply stack under its "<name> · 원본#<id>" key, a
##     plain name balance (adopted before it is spent) and another grade's
##     book; other items are not listed. choose() keeps the touched row of
##     the required book, skips a locked one and falls back to the first;
##     route() sends a receipted stack to its own ledger debit.
##  2. The paid transaction accepts a receipted stack's debit: its use ledger
##     (consumable_state) is a book supply key (before: "각성서 공급 범위 오류").
##  3. Candidates: one Change_Upgrade_Skill_List_Text row per original
##     candidate with its name; the row member is named in the window code
##     so the main UI pack builder (code_members) packs it.
##  4. Release wording: the reported internal reason and the transaction's
##     refusals reach the screen as player sentences (no developer words); a
##     missing book reads "%param%(이)(가) 부족합니다." with the book's name.
const Books=preload("res://scripts/cards/skill_awakening_books.gd")
const Runtime=preload("res://scripts/cards/skill_awakening_runtime.gd")
const AwakenWindow=preload("res://scripts/ui/original_ui/source_main_card_awakening_window.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const SUPPLY=preload("res://scripts/cards/native_awakening_supply.gd")
const UseRefusal=preload("res://scripts/ui/use_refusal_text.gd")
const IDENTITY=preload("res://scripts/ui/source523_item_identity.gd")
const RARE: int=75184
const HERO: int=75194
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

class FakeWorld extends Node:
	var inventory: Dictionary={}
	var item_instances: Dictionary={}
	var catalog: Dictionary={}
	var locked: Dictionary={}
	func _item_locked(item_name: String, uid: String="") -> bool:return locked.has(uid if not uid.is_empty() else item_name)
	func _catalog_item_from_source_id(id: String) -> Dictionary:return catalog.get(id,{})

func _initialize() -> void:run.call_deferred()

static func definitions_installed() -> bool:
	return not preload("res://scripts/resources/current523_definition_rows.gd").not_installed()

func ck(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SKILL_AWAKENING_BOOK_LIST_FAIL ",label)
	return ok

## The native stack proof fixture: the receipted stack "n1" has 3 left.
func prove(_world: Object, uid: String) -> Dictionary:
	return {"remaining":3,"receipt":{"issued_physical_id":uid}} if uid=="n1" else {}

func run() -> void:
	var w:=FakeWorld.new()
	root.add_child(w)
	w.catalog["m523:item:%d" % RARE]={"name":"희귀 각성서","source_item_class_id":RARE,"source_m_native_item":true}
	w.item_instances={
		"n1":{"name":"희귀 각성서","record":{"source_item_class_id":RARE},STACK.RECEIPT:{"issued_physical_id":"n1"}},
		"s1":{"name":"희귀 각성서 · 원본#%d" % RARE,"record":{"source_item_class_id":RARE},SUPPLY.QUANTITY:2},
		"h1":{"name":"영웅 각성서","record":{"source_item_class_id":HERO},STACK.RECEIPT:{"issued_physical_id":"h1"}},
		"x1":{"name":"장검","record":{"source_item_class_id":1}},
	}
	# 3 in the receipted stack + 2 plain (a pre-receipt name balance).
	w.inventory={"희귀 각성서":5,"희귀 각성서 · 원본#%d" % RARE:2,"영웅 각성서":1,"장검":1}
	var rows: Array[Dictionary]=Books.held(w,[RARE,HERO],Callable(self,"prove"))
	evidence["rows"]=rows
	var forms: Dictionary={}
	for row: Dictionary in rows:forms[str(row.key)]=[str(row.form),int(row.quantity),int(row.item_class_id)]
	ck(forms.get("n1")==["native_stack",3,RARE],"the receipted original stack is listed with its proven count: %s" % str(forms))
	ck(forms.get("s1")==["supply",2,RARE],"the typed supply stack under its '<name> · 원본#<id>' key is listed")
	ck(forms.get("plain:희귀 각성서")==["plain_balance",2,RARE],"the plain name balance beside the stack is listed (2 of 5)")
	ck(not forms.has("h1"),"a stack the proof does not accept is not listed")
	ck(not forms.has("x1") and rows.all(func(row: Dictionary) -> bool:return int(row.item_class_id) in [RARE,HERO]),"items that are not original 각성서 are not listed")
	ck(Books.label("희귀 각성서 · 원본#%d" % RARE)=="희귀 각성서","the book's player name drops the '· 원본#<id>' key tag")
	# Selection: the touched row, never a locked one, else the first.
	ck(str(Books.choose(rows,RARE,"s1").get("key",""))=="s1","a touched row of the required book is the one spent")
	ck(str(Books.choose(rows,RARE,"").get("key",""))=="n1","without a touch the first listed row is spent")
	ck(Books.choose(rows,HERO,"n1").is_empty(),"another grade's book is never spent for this card")
	w.locked["n1"]=true
	var relisted: Array[Dictionary]=Books.held(w,[RARE],Callable(self,"prove"))
	ck(str(Books.choose(relisted,RARE,"n1").get("key",""))=="s1","a locked stack is skipped")
	ck(Books.route({"form":"native_stack"})=="native_stack" and Books.route({"form":"plain_balance"})=="adopt_plain_balance" and Books.route({"form":"supply"})=="selected_physical" and Books.route({"form":"physical"})=="selected_physical","each bag form has its own debit route")
	# The before state: a world without any receipted-stack owner listing.
	var empty:=FakeWorld.new()
	root.add_child(empty)
	ck(Books.held(empty,[RARE]).is_empty() and Books.choose([],RARE,"").is_empty(),"an empty bag lists no book and chooses none")
	# 2. The transaction accepts the receipted stack's use ledger.
	var runtime=Runtime.new()
	var native_debit: Dictionary={"ok":true,"overrides":{"inventory":{},"item_instances":{},"consumable_state":{STACK.USES:{}}},"consumed":[{"physical_id":"n1","item_class_id":RARE,"quantity":1,"origin":"current_original_native_quantity"}]}
	var requirement: Dictionary={"item_class_id":RARE}
	ck(runtime._book_debit_error(native_debit,requirement)=="","a receipted stack's debit (with its use ledger) is a valid book supply")
	var stray: Dictionary=native_debit.duplicate(true);stray.overrides["gold"]=1
	ck(runtime._book_debit_error(stray,requirement)!="","any other override key is still refused")
	var two: Dictionary=native_debit.duplicate(true);two.consumed[0].quantity=2
	ck(runtime._book_debit_error(two,requirement)!="","two books for one awakening are still refused")
	# With or without the installed definitions: the owner lists only original
	# books (none without the definitions) and never throws.
	runtime.world=w
	var listed_books: Array=runtime.held_books()
	var ids: Array=runtime.book_ids()
	ck(listed_books.all(func(row: Dictionary) -> bool:return int(row.item_class_id) in ids) and (definitions_installed() or listed_books.is_empty()),"held_books lists only original 각성서 (none without the definitions)")
	# A bag with no book: refused before any debit, whatever is installed.
	runtime.world=empty
	var refused: Dictionary=runtime._prepare_book_debit({"name":"희귀 각성서","item_row":{"ID":RARE}},{"item_class_id":RARE,"source_definition_archive":{}},"")
	evidence["no_book_refusal"]=refused
	ck(not refused.get("ok",true) and str(refused.get("code",""))=="insufficient_book" and not refused.has("overrides"),"no listed book refuses before any debit")
	# The plain supply balance debit never runs without the exact definition.
	var plain: Dictionary=preload("res://scripts/cards/current523_owned_card_material.gd").prepare_plain_supply_balance(w,{"ID":RARE},{},"희귀 각성서 · 원본#%d" % RARE)
	ck(not plain.get("ok",true) and not plain.has("overrides"),"a name balance is not spent without the exact original definition")
	# 3. Candidate rows.
	var candidates: Array=[{"spell_id":101,"name":"파이어 볼트","selection_weight":40000},{"spell_id":102,"name":"아이스 스파이크","selection_weight":60000},{"spell_id":103,"name":""}]
	var listed: Array=AwakenWindow.candidate_rows(candidates)
	evidence["candidate_rows"]=listed
	ck(listed.size()==2 and listed.all(func(row: Dictionary) -> bool:return row.member==AwakenWindow.CANDIDATE_ROW),"one original row per named candidate")
	ck(listed.size()==2 and listed[0].spec["Panel_Skill/Label_Skill"].text=="파이어 볼트" and listed[1].spec["Panel_Skill/Label_Skill"].text=="아이스 스파이크","each row's Label_Skill is the candidate's original name")
	var code: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_card_awakening_window.gd")
	ck(code.contains("\"UI/Change/Change_Upgrade_Skill_List_Text.csb\"") and code.contains("\"UI/FloatingUi/Inventory_Slot_Set.csb\""),"the window names its row members literally (main UI pack code_members)")
	# 4. Release wording.
	var reported: String="정확한 소지 개체 선택 필요 · 잠금·정체·수량을 보존합니다"
	var shown: String=AwakenWindow.refusal_text(reported)
	evidence["reported_shown"]=shown
	ck(not shown.is_empty() and not UseRefusal.developer(shown) and shown!=reported,"the reported internal reason reaches the screen as a player sentence: "+shown)
	var missing: String=AwakenWindow.refusal_text(str(refused.get("error","")))
	evidence["missing_shown"]=missing
	ck(missing.begins_with("희귀 각성서") and missing.contains("부족합니다") and not UseRefusal.developer(missing),"a missing book names it with the original shortage sentence: "+missing)
	for reason: String in ["각성서 공급 범위 오류","저장 결과 확인 필요 · 정상 저장 재접속 전 재시도 차단","선택한 각성서·영수증 변경 · 아이템 보존","각성 저장 보호 중","원본 물리 재료 정의·소비 상태 확인 필요","가방의 각성서를 확인하세요","아데나 부족",""]:
		var text: String=AwakenWindow.refusal_text(reason)
		ck(not text.is_empty() and not UseRefusal.developer(text) and not IDENTITY.developer_wording(text),"refusal shown as player wording: '%s' -> '%s'" % [reason,text])
	w.queue_free();empty.queue_free()
	await process_frame
	print("SKILL_AWAKENING_BOOK_LIST_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)
