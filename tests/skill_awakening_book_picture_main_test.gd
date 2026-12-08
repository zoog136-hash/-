extends SceneTree
## 2026-12-08 (UI alignment session): the original 스킬 각성 window's 각성서
## slot showed no picture (book_picture=false). The book passed to the image
## owner was the awakening definition, which has no item identity
## (source523_item_identity_required). With the original 523 pack, actual
## Main opens the window for an owned 변신 card whose book is defined and the
## slot shows the book's own original icon (its exact ItemClass).
## Without the pack: SKIPPED.
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const Cards=preload("res://scripts/card_draw_fusion.gd")
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SKILL_AWAKENING_BOOK_PICTURE_FAIL ",label)
	return ok

func finish(skipped: bool=false) -> void:
	print("SKILL_AWAKENING_BOOK_PICTURE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

func _run() -> void:
	if SOURCE.not_installed():
		print("SKILL_AWAKENING_BOOK_PICTURE SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer=-100000
	if not ck(QA.enter_game(w),"actual Main entry"):
		finish();return
	for i: int in 20:await process_frame
	var identity: String=""
	for record: Variant in w.catalog_db.get("변신",[]):
		if not record is Dictionary:continue
		var id: String=Cards.card_id(record)
		if id.is_empty():continue
		var view: Dictionary=w.skill_awakening.view(id)
		if view.get("ok",false) and not (view.get("book",{}) as Dictionary).is_empty():
			identity=id
			break
	if not ck(not identity.is_empty(),"an owned 변신 card with an awakening book"):
		finish();return
	w.hud.open_card_skill_awakening("변신",identity)
	for i: int in 5:await process_frame
	var page: RefCounted=w.hud.original_main_ui_controller.feature_window("card_awakening")
	var filled: Dictionary=page.last_result.get("filled",{}) if page!=null else {}
	evidence["filled"]=filled
	ck(page!=null and page.is_open(),"the original 스킬 각성 window is open")
	ck(not str(filled.get("book","")).is_empty(),"the window names the book: "+str(filled.get("book","")))
	ck(bool(filled.get("book_picture",false)),"the 각성서 slot shows the book's original icon")
	w.queue_free()
	await process_frame
	finish()
