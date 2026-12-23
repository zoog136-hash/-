extends SceneTree
## Restaging the card result window with every card of the page open rests the
## set on its deal clip's last frame before the faces mount, so the set's
## first-frame transparency no longer cascades into the skill result faces.
## Synthetic player, no private pack.
const GACHA = preload("res://scripts/ui/original_ui/source_main_card_gacha_window.gd")
var checks: int = 0
var failures: Array[String] = []

class FakeSet extends Node2D:
	var source_tree: Dictionary = {"animationList":[{"name":"Fx_Idle","startIndex":0,"endIndex":20},{"name":"Fx_SkillDeal","startIndex":30,"endIndex":95}]}
	var seeks: Array = []
	var stopped: int = 0
	func seek_frame(frame_number: float) -> void: seeks.append(frame_number)
	func stop() -> void: stopped += 1

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("GACHA_RESTAGE_DEALT_FAIL: ", label)

func _initialize() -> void:
	var root := FakeSet.new()
	check(GACHA._settle_deal(root, "Fx_SkillDeal"), "a listed deal clip is settled")
	check(root.seeks == [95.0] and root.stopped == 1, "the set rests on the deal clip's last frame and stops")
	var other := FakeSet.new()
	check(not GACHA._settle_deal(other, "Missing") and other.seeks.is_empty(), "an unlisted clip leaves the set untouched")
	check(not GACHA._settle_deal(null, "Fx_SkillDeal"), "no set, no settle")
	var source: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_card_gacha_window.gd")
	var fill_at: int = source.find("func _fill(")
	var settle_at: int = source.find("page_open() and _settle_deal(root,str(DEAL[node]))", fill_at)
	# The page loop walks page_cells() since the 11-card bonus page (2026-12-07).
	var loop_at: int = source.find("for pair: Array in page_cells():", fill_at)
	check(settle_at > fill_at and settle_at < loop_at, "_fill settles an open page's deal before mounting faces")
	# Two cells of the same member share their clip list (the scene's scoped
	# projection); each category still deals its own card back.
	var clips: Array = [{"name":"Fx_Start_Change","startIndex":0,"endIndex":40},{"name":"Fx_Start_Doll","startIndex":50,"endIndex":90}]
	var change: Dictionary = {"animationList":clips}
	var doll: Dictionary = {"animationList":clips}
	check(GACHA.alias_back(change, "Fx_Start_Change") and GACHA.alias_back(doll, "Fx_Start_Doll"), "both backs are found")
	check(clips.size() == 2, "the shared clip list is left as it was")
	check(change.animationList[-1].get("twilight_alias_of") == "Fx_Start_Change" and doll.animationList[-1].get("twilight_alias_of") == "Fx_Start_Doll" and int(doll.animationList[-1].startIndex) == 50, "each cell deals its own category's back")
	check(GACHA.alias_back(doll, "Fx_Start_Doll") and doll.animationList.size() == 3, "a cell is prepared once")
	check(not GACHA.alias_back({"animationList":clips}, "Missing"), "an unlisted back is refused")
	root.free()
	other.free()
	print("GACHA_RESTAGE_DEALT_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
