extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 문양 강화 확률 popup (Symbol_Popup_Probability) over the
## 문양 window: the +1 rule, then the ranges 확률 변경 draws +2 and +3 from at
## the shown stage. A stage without a +2 or +3 row shows its authored
## "+2 / +3 강화가 없습니다." half.
## - The scene is not in the main UI pack: its record is read by exact span and
##   hash from the installed complete UI manifest, its pictures and font from the
##   main UI pack. Without them the window keeps its message.
## - The ranges are the rows growth_runtime.gd rolls with (SymbolEnchantProbability,
##   steps of 0.1%). Nothing is quoted, rolled, spent or saved.
## - The sentences are the client's own UITextData rows. 미확인 (the client code
##   is not in the data): which of them it puts on which label.
const Records=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const Texts=preload("res://scripts/ui/original_ui/source_main_compose_probability_window.gd")
const ROOT="UI/Symbol/Symbol_Popup_Probability.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={ROOT:[175812171,70584,"ea5131663291be59f4a51b1f80e54e2b401517d7a0b50d249db2350f1020d8a0"]}
## [original table, ID, the same sentence when the tables are absent]
const TEXT_STEP: Array=["UITextData_Korean",54283,"+{0} 강화 확률"]
const TEXT_RANGE: Array=["UITextData_Korean",54243,"+{0} 강화 확률 변경 범위 : {1}% ~ {2}%"]
const TEXT_EVEN: Array=["UITextData_Korean",54233,"구간 내 확률은 0.1% 단위로 범위 내 수치가 등장하며, 확률은 1/{0}로 동일합니다."]
## The +1 rule by what the stage also has: +2 and +3, only +2, neither.
const TEXT_REST_BOTH: Array=["UITextData_Korean",54253,"100% 확률에서 변경된 +2 강화 확률과 +3 강화 확률을 차감한 수치입니다."]
const TEXT_REST_TWO: Array=["UITextData_Korean",54263,"100% 확률에서 변경된 +2 강화 확률을 차감한 수치입니다."]
const TEXT_REST_NONE: Array=["UITextData_Korean",54273,"100% 입니다."]
const Z_INDEX: int=160
## {2: [min, max], 3: [min, max]} in 1/10000 of a percent, only what exists.
var ranges: Dictionary={}

func required_members() -> Array[String]:
	return [ROOT]

func _root_member() -> String:
	return ROOT

func configure(pack: RefCounted, hud_node: Node) -> Dictionary:
	var installed: RefCounted=Records.selected(pack,SPANS,{})
	return super.configure(installed,hud_node) if installed!=null else _fail("source_symbol_probability_not_in_pack")

## `rows`: SymbolEnchantProbability of one stage (symbol_source523.probability_rows).
static func stage_ranges(rows: Array) -> Dictionary:
	var found: Dictionary={}
	for row: Dictionary in rows:
		var step: int=int(row.DeltaEnchant)
		if step in [2,3] and int(row.MaxProbability)>0:found[step]=[int(row.MinProbability),int(row.MaxProbability)]
	return found

func open(parent: Node, stage_rows: Array) -> Dictionary:
	close()
	ranges=stage_ranges(stage_rows)
	return open_window(parent)

func _spec() -> Dictionary:
	var rest: Array=TEXT_REST_NONE
	if ranges.has(3):rest=TEXT_REST_BOTH
	elif ranges.has(2):rest=TEXT_REST_TWO
	var spec: Dictionary={"Btn_Close":{"activate":Callable(self,"_close_requested")},
		# The client's popup glints: two ProjectNodes without a file.
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		"Nd_Step_1/Label_Probability":{"role":"source_text","text":Texts.original_text(TEXT_STEP,"1")},
		"Nd_Step_1/Label_Info":{"role":"source_text","text":Texts.original_text(rest)}}
	for step: int in [2,3]:
		var part: String="Nd_Step_%d/" % step
		var known: bool=ranges.has(step)
		spec[part+"Nd_StepInfo"]={"visible":known}
		spec[part+"Nd_Complete"]={"visible":not known}
		if not known:continue
		var low: int=ranges[step][0]
		var high: int=ranges[step][1]
		spec[part+"Nd_StepInfo/Label_Probability"]={"role":"source_text","text":Texts.original_text(TEXT_RANGE,str(step)) \
			.replace("{1}",Texts.chance_value(low/10000.0)).replace("{2}",Texts.chance_value(high/10000.0))}
		spec[part+"Nd_StepInfo/Label_Info"]={"role":"source_text","text":Texts.original_text(TEXT_EVEN,str((high-low)/1000+1))}
	return spec

func _fill(root: Node2D, _out_keys: Dictionary) -> Dictionary:
	# Every press outside the popup's own controls ends here.
	var guard:=Control.new()
	guard.name="SymbolProbabilityGuard"
	guard.position=Vector2(-4000.0,-4000.0)
	guard.size=Vector2(8000.0,8000.0)
	guard.mouse_filter=Control.MOUSE_FILTER_STOP
	root.add_child(guard)
	root.move_child(guard,0)
	return {"ok":true,"ranges":ranges}

func _stage() -> Dictionary:
	var result: Dictionary=super._stage()
	# The kit puts every window at 150.
	if result.get("ok",false) and is_open():_scene.z_index=Z_INDEX
	return result

## The X and the back key: only this popup closes.
func _close_requested() -> Dictionary:
	close()
	return {"ok":true,"closed":true}
