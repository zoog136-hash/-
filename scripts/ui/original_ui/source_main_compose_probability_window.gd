extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 합성 확률 popup (Common_Compose) over the window that asks:
## the skill card window's 합성 tab and the card fusion window (변신, 마법인형,
## 성물). The scene has two halves authored on the same place of the same
## 385 x 538 panel, so one is shown at a time:
## - Nd_Info (합성 확률): the success sentence, then one title row
##   (Common_List_Compose_Title) and one row per candidate card
##   (Common_List_Compose_Info) with its share of a successful 합성.
## - Nd_TryInfo (합성 시도 보상 확률): per reward lane a title row (its
##   Panel_TryInfo) and one row per candidate card of the fail point reward.
## - The scene and its rows are not in the main UI pack. Their decoded records
##   are read by exact span and hash from the installed complete UI manifest
##   (source_selected_scene_records), their pictures and font from the main UI
##   pack. The game pack on the phones keeps that manifest whole, but not the
##   three .csb files: nothing here may ask for them.
## - It shows what the owner of the draw returns (skill_card523.merge_preview,
##   the pools of card_draw_fusion.fuse, source_fusion_points523.reward). Nothing is
##   quoted, rolled, spent or saved.
## - Shares: skill_card523.merge_execute and card_draw_fusion.fuse roll the
##   success first and then take one candidate with randi_range(0, size - 1), so
##   each has 100 / size percent of a success. The reward has its own weights.
## - The lists mount only the rows in view (a pool can hold hundreds of cards).
## 미확인 (the client code is not in the data): that Btn_Probability opens this
## scene, what switches between its halves, that the title row of Nd_Info names
## the material grade, its brackets, the row order (kept: the feature's own) and
## the grade colours.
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
const INFO="Nd_Info"
const TRY="Nd_TryInfo"
const LIST="Nd_Info/Panel_Detail/ListView"
const TRY_LIST="Nd_TryInfo/Panel_Detail/ListView"
const CHANCE="Nd_Info/Panel_Probability/Label"
const NOTICE="Nd_Notice/Label"
## UIStaticTextData_Korean COMMON_COMPOSE\ND_NOTICE\LABEL. The CSB's own text
## lacks the space in "여섯째 자리"; the table is what the client shows (as in
## source_main_skill_window). A constant: TextDesc has no index to read by.
const NOTICE_TEXT: String="※ 표기된 확률은 소수점 여섯째 자리에서 반올림한 수치이며, 개별 확률의 합은 100%입니다."
## [original table, ID, the same sentence when the tables are absent]
const TEXT_CHANCE: Array=["UITextData_Korean",49984,"합성 성공 확률은 {0}%입니다."]
## Over the window that opened it (150), as the original help popups.
const Z_INDEX: int=160
const Tables=preload("res://scripts/resources/current523_definition_rows.gd")
## Rows mounted beyond each edge of a list's view.
const OVERSCAN: int=1
var chance_text: String=""
## The half on screen: INFO or TRY.
var half: String=INFO
## [{grade_id, grade_name, rows}]: one title row and its card rows each.
var sections: Array=[]
## Nd_Info node -> its title, for a draw that is not a fusion ("row": the
## words after the grade on the title row).
var titles: Dictionary={}
## The card rows of every section, in list order.
var rows: Array=[]
## Nodes of the window behind that are hidden until this popup closes.
var _covered: Array[CanvasItem]=[]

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

## The popup `current` of a window, made and configured on its first use; null
## without the scenes (the window keeps its message).
static func ready_for(current: RefCounted, pack: RefCounted, hud_node: Object) -> RefCounted:
	if current!=null:return current
	var made: RefCounted=new()
	return made if made.configure(pack,hud_node as Node).get("ok",false) else null

## A [table, ID, fallback] sentence from the installed tables, {0} filled.
static func original_text(entry: Array, value: String="") -> String:
	var text: String="" if Tables.not_installed() else str(Tables.row(str(entry[0]),int(entry[1])).get("Description","")).strip_edges()
	return (text if not text.is_empty() else str(entry[2])).replace("{0}",value)

## 35.0 -> "35": the sentences carry their own % sign.
static func chance_value(percent: float) -> String:
	return ("%.4f" % percent).rstrip("0").rstrip(".")

## {card_id, name, grade_id, percent} for each candidate, in the given order.
static func shares(candidates: Array, target_grade_id: int) -> Array:
	var found: Array=[]
	for candidate: Dictionary in candidates:
		found.append({"card_id":int(candidate.get("card_id",0)),"name":str(candidate.get("name","")),"grade_id":target_grade_id,"percent":100.0/float(candidates.size())})
	return found

## Label_Probability is authored as "00.00000%".
static func share_text(percent: float) -> String:
	return "%.5f%%" % percent

## Rows of card_draw_fusion pool entries ({id, record}), equal shares.
static func card_shares(cards: Array) -> Array:
	var found: Array=[]
	for card: Dictionary in cards:found.append(_card_row(card.record,100.0/float(cards.size())))
	return found

## Rows of a weighted draw ({record, chance}), `whole` being all its weights.
static func weighted_shares(draw: Array, whole: int) -> Array:
	var found: Array=[]
	for entry: Dictionary in draw:found.append(_card_row(entry.record,100.0*float(entry.chance)/float(whole)))
	return found

## `source_grade_id` / `grade` are what the grade colour reads (GradeFx).
static func _card_row(record: Dictionary, percent: float) -> Dictionary:
	return {"card_id":int(record.get("source_card_id",0)),"name":str(record.get("name","")),"source_grade_id":record.get("source_grade_id"),"grade":str(record.get("grade","")),"percent":percent}

## `sentence`: the filled UITextData 49984 row. `source_grade` / `source_name`:
## the material grade of the title row (`source_grade` 0: by its name).
## `found`: shares() or card_shares(). `named`: `titles`.
func open(parent: Node, sentence: String, source_grade: int, source_name: String, found: Array, named: Dictionary={}) -> Dictionary:
	chance_text=sentence
	titles=named
	return _open_half(parent,INFO,[{"grade_id":source_grade,"grade_name":source_name,"rows":found}])

## 합성 시도 보상 확률: `lanes` = [{grade_name, rows}], one per reward.
func open_rewards(parent: Node, lanes: Array) -> Dictionary:
	return _open_half(parent,TRY,lanes)

func _open_half(parent: Node, shown: String, found: Array) -> Dictionary:
	var cards: Array=[]
	for section: Dictionary in found:
		if (section.rows as Array).is_empty():return _fail("source_compose_probability_rows_empty")
		cards.append_array(section.rows)
	if cards.is_empty():return _fail("source_compose_probability_rows_empty")
	close()
	half=shown
	sections=found
	rows=cards
	return open_window(parent)

func _spec() -> Dictionary:
	var spec: Dictionary={"Btn_Cancel":{"activate":Callable(self,"_close_requested")},
		# The client's popup glints: two ProjectNodes without a file.
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		NOTICE:{"role":"source_text","text":NOTICE_TEXT}}
	if half==INFO:
		spec[TRY]={"exclude":true}
		spec[CHANCE]={"role":"source_text","text":chance_text}
		for path: String in titles:
			if path!="row":spec[INFO+"/"+path]={"role":"source_text","text":str(titles[path])}
	else:
		spec[INFO]={"exclude":true}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	# Every press outside the popup's own controls ends here.
	var guard:=Control.new()
	guard.name="ComposeProbabilityGuard"
	guard.position=Vector2(-4000.0,-4000.0)
	guard.size=Vector2(8000.0,8000.0)
	guard.mouse_filter=Control.MOUSE_FILTER_STOP
	root.add_child(guard)
	root.move_child(guard,0)
	var lines: Array=[]
	for section: Dictionary in sections:
		lines.append(section)
		lines.append_array(section.rows)
	var placed: Dictionary=_virtual_list(root,out,LIST if half==INFO else TRY_LIST,lines,_row_geometry(CARD_ROW).size,_build_line)
	return {"ok":true,"rows":rows.size()} if placed.get("ok",false) else placed

## One line of the list: a section's title or a card.
func _build_line(line: Dictionary, key: String) -> Dictionary:
	var member: String=CARD_ROW
	var spec: Dictionary={}
	if line.has("grade_name"):
		member=TITLE_ROW
		# The title row carries both halves' titles as two panels.
		var panel: String="Panel" if half==INFO else "Panel_TryInfo"
		var tint: Dictionary={"grade":str(line.grade_name)}
		if int(line.get("grade_id",0))>0:tint["grade_id"]=int(line.grade_id)
		spec={"Panel_TryInfo" if half==INFO else "Panel":{"exclude":true},
			panel+"/Label_Class":GradeFx.name_spec(tint,"[%s]" % str(line.grade_name))}
		if half==INFO and titles.has("row"):spec["Panel/Label"]={"role":"source_text","text":str(titles.row)}
	else:
		spec={"Panel/Label":GradeFx.name_spec(line,str(line.name)),
			"Panel/Label_Probability":{"role":"source_text","text":share_text(float(line.percent))}}
	var built: Dictionary=_scene_of(member,spec,{},key)
	if built.get("ok",false):built["origin"]=_row_geometry(member).origin
	return built

## The kit's virtual list for rows of two heights (title 45, card 25): the
## lines from `tops` that touch the view, and those under the finger's line.
func _mount_list_rows(key: String, view: Dictionary, at: float) -> Dictionary:
	if not view.has("tops"):
		var edges: Array[float]=[0.0]
		var title: float=(_row_geometry(TITLE_ROW).size as Vector2).y
		for line: Dictionary in view.rows:edges.append(edges[-1]+(title if line.has("grade_name") else float(view.extent.y)))
		view["tops"]=edges
		view.min=minf(0.0,float(view.size.y)-edges[-1])
	var tops: Array[float]=view.tops
	var last: int=tops.size()-1
	var span:=Vector2i(maxi(0,tops.bsearch(-at,false)-1-OVERSCAN),mini(last,tops.bsearch(-at+float(view.size.y))+OVERSCAN))
	if span==view.span and not view.get("prune",false):return {"ok":true}
	var held:=Vector2i(-1,-1)
	if int(view.held_line)>=0:
		# The kit counts the finger's line in card heights.
		var from: float=float(view.held_line)*float(view.pitch)
		held=Vector2i(tops.bsearch(from,false)-1,tops.bsearch(from+float(view.pitch)))
	var mounted: Dictionary=view.mounted
	var trees: Variant=_stage_trees
	if trees==null:_stage_trees=_window_trees()
	for i: int in range(span.x,span.y):
		if mounted.has(i):continue
		var row: Dictionary=view.build.call(view.rows[i],key)
		if not row.get("ok",false):
			_stage_trees=trees
			return row
		_place(view.content,row.scene,{"origin":row.origin},Vector2(0.0,float(view.size.y)-tops[i+1]))
		mounted[i]=row.scene
	_stage_trees=trees
	for i: int in mounted.keys():
		if (i>=span.x and i<span.y) or (i>=held.x and i<held.y):continue
		var previous: Node2D=mounted[i]
		mounted.erase(i)
		previous.hide()
		previous.queue_free()
	view.span=span
	view.prune=false
	return {"ok":true,"mounted":mounted.size()}

func _stage() -> Dictionary:
	var result: Dictionary=super._stage()
	# The kit puts every window at 150.
	if result.get("ok",false) and is_open():_scene.z_index=Z_INDEX
	return result

## Hides `nodes` of the window behind until this popup closes.
func cover(nodes: Array[CanvasItem]) -> void:
	_covered=nodes
	for node: CanvasItem in _covered:node.hide()

func close() -> void:
	for node: Variant in _covered:
		if is_instance_valid(node):node.show()
	_covered=[]
	super.close()

func input_scene() -> Node2D:
	return _scene if is_open() else null

## The binder only reads the authored rows, so every row can share them.
func _share_stage_records() -> bool:
	return true

## 닫 기 and the back key: only this popup closes.
func _close_requested() -> Dictionary:
	close()
	return {"ok":true,"closed":true}
