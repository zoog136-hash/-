extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 합성 확률 popup (Common_Compose) of the skill card window's
## 합성 tab, over that window: the success sentence, then one title row
## (Common_List_Compose_Title) and one row per candidate card
## (Common_List_Compose_Info) with its share of a successful 합성.
## - The scene and its rows are not in the main UI pack. Their decoded records
##   are read by exact span and hash from the installed complete UI manifest
##   (source_selected_scene_records), their pictures and font from the main UI
##   pack. The game pack on the phones keeps that manifest whole, but not the
##   three .csb files: nothing here may ask for them.
## - It reads what skill_card523.merge_preview already returns. No quote token
##   is made, nothing is rolled, spent or saved.
## - Shares: skill_card523.merge_execute rolls the success first and then takes
##   pool[randi_range(0, size - 1)], so every candidate (the extra cards of
##   skill_card_extra523 included) has 100 / size percent of a success.
## - Nd_TryInfo (합성 시도 보상) stays out: deck 41 has no try reward
##   (BuffCardRuleMergeView.RewardFailPoint 0).
## 미확인 (the client code is not in the data): that Btn_Probability opens this
## scene, that the title row names the material grade, its brackets, the row
## order (kept: the feature's own, by card ID) and the grade colours.
const Records=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const ROOT="UI/CommonUi/Common_Compose.csb"
const TITLE_ROW="UI/CommonUi/Common_List_Compose_Title.csb"
const CARD_ROW="UI/CommonUi/Common_List_Compose_Info.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={
	ROOT:[30103614,54524,"6da3778179b535d4fc9fa24765d6e129cc9a96b767edcd734dbe469a8a99ed58"],
	TITLE_ROW:[30595525,12605,"c42f6e53080560cb4c51281f4b09e4d88c8097624891a284f34982574cb3baf1"],
	CARD_ROW:[30588443,7037,"f20260c52af3d475154de11173cda8f8655c71b566edc4eb3919dc2dbd08ffc0"],
}
const LIST="Nd_Info/Panel_Detail/ListView"
const CHANCE="Nd_Info/Panel_Probability/Label"
const NOTICE="Nd_Notice/Label"
## UIStaticTextData_Korean COMMON_COMPOSE\ND_NOTICE\LABEL. The CSB's own text
## lacks the space in "여섯째 자리"; the table is what the client shows (as in
## source_main_skill_window). A constant: TextDesc has no index to read by.
const NOTICE_TEXT: String="※ 표기된 확률은 소수점 여섯째 자리에서 반올림한 수치이며, 개별 확률의 합은 100%입니다."
## Over the window that opened it (150), as the original help popups.
const Z_INDEX: int=160
var chance_text: String=""
var grade_id: int=0
var grade_name: String=""
var rows: Array=[]

func required_members() -> Array[String]:
	return [ROOT,TITLE_ROW,CARD_ROW]

func _root_member() -> String:
	return ROOT

## The window's own pack when it carries the scenes, else that pack with the
## three installed records. {ok:false} without either: the caller keeps its message.
func configure(pack: RefCounted, hud_node: Node) -> Dictionary:
	var found: Dictionary=super.configure(pack,hud_node) if pack!=null else {}
	if found.get("ok",false):return found
	var installed: RefCounted=Records.selected(pack,SPANS,{})
	return super.configure(installed,hud_node) if installed!=null else _fail("source_compose_probability_not_in_pack")

## {card_id, name, grade_id, percent} for each candidate, in the given order.
static func shares(candidates: Array, target_grade_id: int) -> Array:
	var found: Array=[]
	for candidate: Dictionary in candidates:
		found.append({"card_id":int(candidate.get("card_id",0)),"name":str(candidate.get("name","")),"grade_id":target_grade_id,"percent":100.0/float(candidates.size())})
	return found

## Label_Probability is authored as "00.00000%".
static func share_text(percent: float) -> String:
	return "%.5f%%" % percent

## `sentence`: the filled UITextData 49984 row. `source_grade` / `source_name`:
## the material grade of the title row. `found`: shares().
func open(parent: Node, sentence: String, source_grade: int, source_name: String, found: Array) -> Dictionary:
	if found.is_empty():return _fail("source_compose_probability_rows_empty")
	chance_text=sentence
	grade_id=source_grade
	grade_name=source_name
	rows=found
	return open_window(parent)

func _spec() -> Dictionary:
	return {"Btn_Cancel":{"activate":Callable(self,"_close_requested")},
		"Nd_TryInfo":{"exclude":true},
		# The client's popup glints: two ProjectNodes without a file.
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		CHANCE:{"role":"source_text","text":chance_text},
		NOTICE:{"role":"source_text","text":NOTICE_TEXT}}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	# Every press outside the popup's own controls ends here.
	var guard:=Control.new()
	guard.name="ComposeProbabilityGuard"
	guard.position=Vector2(-4000.0,-4000.0)
	guard.size=Vector2(8000.0,8000.0)
	guard.mouse_filter=Control.MOUSE_FILTER_STOP
	root.add_child(guard)
	root.move_child(guard,0)
	var lines: Array=[{"member":TITLE_ROW,"spec":{"Panel_TryInfo":{"exclude":true},
		"Panel/Label_Class":GradeFx.name_spec({"grade_id":grade_id},"[%s]" % grade_name)}}]
	for row: Dictionary in rows:
		lines.append({"member":CARD_ROW,"spec":{"Panel/Label":GradeFx.name_spec(row,str(row.name)),
			"Panel/Label_Probability":{"role":"source_text","text":share_text(float(row.percent))}}})
	var placed: Dictionary=_fill_list(root,out,LIST,lines)
	return {"ok":true,"rows":rows.size()} if placed.get("ok",false) else placed

func _stage() -> Dictionary:
	var result: Dictionary=super._stage()
	# The kit puts every window at 150.
	if result.get("ok",false) and is_open():_scene.z_index=Z_INDEX
	return result

func input_scene() -> Node2D:
	return _scene if is_open() else null

## 닫 기 and the back key: only this popup closes.
func _close_requested() -> Dictionary:
	close()
	return {"ok":true,"closed":true}
