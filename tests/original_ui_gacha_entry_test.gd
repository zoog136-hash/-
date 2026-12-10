extends SceneTree
## The original 제작 window's 이벤트 tab is the original ItemCraftMainCategory
## 31 "Event" recipe list (ItemCraftView.MainCategoryID 31, 139 rows in 523),
## like 한정 (41) and 서버한정 (51). It does not open 비법서 제작: that window
## (UI/ComposeScene.csb) opens from the bag (ScrollGachaCraft use), and the
## HUD keeps the book owner's input and refuses a missing original scene.
const PRODUCTION=preload("res://scripts/ui/original_ui/source_main_production_window.gd")
const CraftTabs=preload("res://scripts/crafting/craft_tabs523.gd")
var checks: int=0
var failures: Array[String]=[]

class FakeReader extends RefCounted:
	func related(table: String, field: String, id: int) -> Array:
		if table!="ItemCraftView" or field!="ItemCraftID":return []
		return [{"MainCategoryID":{5:31,6:41,7:51}.get(id,1)}]

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	check(PRODUCTION.SOURCE_TABS.get("event")=="Btn_Event" and CraftTabs.EVENT==31,"the 이벤트 tab is the original Event main category (31)")
	var registry: Dictionary={"a":{"source_craft_id":5},"b":{"source_craft_id":6},"c":{"source_craft_id":7},"d":{"source_craft_id":8}}
	check(CraftTabs.by_main_category(registry,CraftTabs.EVENT,FakeReader.new())==["a"],"the 이벤트 tab lists only MainCategoryID 31 recipes")
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_production_window.gd")
	check(not source.contains("open_gacha_craft523") and not source.contains("Nd_TabMenu/Btn_Event_Off/Label"),"the 이벤트 tab keeps its original label and does not route to 비법서 제작")
	var renewal: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(renewal.contains("source_gacha_craft_window_unavailable") and renewal.contains("screen.show_gacha_books(book_id,book_uid)"),"the HUD preserves the offline book owner's input and refuses a missing selected scene")
	print("ORIGINAL_UI_GACHA_ENTRY_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
