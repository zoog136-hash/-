extends SceneTree
## Phone 2026-12-08: 제작 → 즐겨찾기 → "변신/마법인형/성물 각성서 조각" showed
## "기술서 (쇼크 스턴) 0/1" with the ⇄ button although an accepted substitute
## was held. With the original 523 pack, through actual Main and the real
## recipe patch523:38064 (slot 1: 기술서 (쇼크 스턴) #244 or 121 substitutes):
## 1. a held substitute (정령의 수정 (페어리) #5611) fills the slot by itself;
## 2. the reported state: a manual choice of the unheld base book (a stale ⇄
##    pick) no longer pins the slot at 0/1 - the held substitute is shown;
## 3. the craft consumes exactly that substitute and makes the fragment;
## 4. a held base book is still preferred, and #247748 (the other, non-craftable
##    기술서 (쇼크 스턴) row) is not accepted (the original row lists #244 only).
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY=preload("res://scripts/loot/patch523_item_inventory.gd")
const ORIGIN={"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
const RECIPE: String="patch523:38064"
const BASE_ROW: int=70354
const FAIRY_ROW: int=70414
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CRAFT_FRAGMENT_AUTOFILL_FAIL ",label)
	return ok

func finish(skipped: bool=false) -> void:
	print("CRAFT_FRAGMENT_AUTOFILL_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

func give(w: Node, id: int, amount: int) -> bool:
	var staged: Dictionary=INVENTORY.stage(w,[{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}],ORIGIN)
	if not ck(staged.get("ok",false),"grant #%d %s" % [id,str(staged.get("error",""))]):return false
	if not ck(w._save_game(true,staged.overrides)==OK,"grant save #%d" % id):return false
	w.inventory=staged.overrides.inventory; w.item_instances=staged.overrides.item_instances
	w._refresh_inventory_hud(true)
	return true

func count(w: Node, id: int) -> int:
	return int(w.inventory.get(str(w._catalog_item_from_source_id("m523:item:%d" % id).get("name","")),0))

func _run() -> void:
	if SOURCE.not_installed():
		print("CRAFT_FRAGMENT_AUTOFILL SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer=-100000
	if not ck(QA.enter_game(w),"actual Main entry"):
		finish();return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.auto_enabled=false
	var recipe: Dictionary=w.crafting.recipes.get(RECIPE,{})
	ck(str(recipe.get("result",{}).get("item","")).begins_with("변신/마법인형/성물 각성서 조각"),"the real recipe")
	var rows: Array=[]
	for slot: Dictionary in recipe.get("material_slots",[]):
		for material: Dictionary in slot.candidates:rows.append(int(material.row_id))
	ck(rows.size()==122 and rows[0]==BASE_ROW and rows.has(FAIRY_ROW),"slot 1: base #244 first, 121 substitutes incl. #5611 (%d)" % rows.size())
	w.inventory={}; w.item_instances={}; w.patch523_material_choices.clear()
	ck(w._save_game(true)==OK,"clean bag")
	if not give(w,247748,1):
		finish();return
	var other_book: Dictionary=w._craft_quote(RECIPE,1)
	ck(not other_book.get("ok",false) and other_book.get("material_choices",{})=={"1":BASE_ROW},"#247748 is not an accepted material (0/1 on #244)")
	if not give(w,5611,1):
		finish();return
	var auto: Dictionary=w._craft_quote(RECIPE,1)
	ck(auto.get("ok",false) and auto.get("material_choices",{})=={"1":FAIRY_ROW},"a held substitute fills the slot: "+str(auto.get("material_choices"))+" "+str(auto.get("reason","")))
	# The reported state: ⇄ (or an earlier visit) left the unheld base book chosen.
	w.patch523_material_choices[RECIPE]={"1":BASE_ROW}
	var pinned: Dictionary=w._craft_quote(RECIPE,1)
	evidence["stale_choice_quote"]=[pinned.get("ok"),pinned.get("material_choices"),pinned.get("reason","")]
	ck(pinned.get("ok",false) and pinned.get("material_choices",{})=={"1":FAIRY_ROW},"a stale base choice yields to the held substitute: "+str(pinned.get("material_choices"))+" "+str(pinned.get("reason","")))
	var fragment: int=int(recipe.result.source_id) if str(recipe.result.get("source_id","")).is_valid_int() else 98454
	var before_fragment: int=count(w,fragment)
	w._patch523_craft_requested(RECIPE,1)
	evidence["after_craft"]={"fairy":count(w,5611),"other_book":count(w,247748),"fragment":count(w,fragment)}
	ck(count(w,5611)==0 and count(w,247748)==1,"the craft used the shown substitute only: "+str(evidence.after_craft))
	ck(count(w,fragment)==before_fragment+1,"the fragment was made: "+str(evidence.after_craft))
	# A held base book is still preferred.
	w.patch523_material_choices.clear()
	give(w,244,1); give(w,5611,1)
	var base: Dictionary=w._craft_quote(RECIPE,1)
	ck(base.get("ok",false) and base.get("material_choices",{})=={"1":BASE_ROW},"a held base book is preferred: "+str(base.get("material_choices")))
	w.queue_free()
	await process_frame
	finish()
