extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The two original 523 popups of the 오림 card choice, one at a time:
## - 시너지 스킬 조합 (Common_Synergy_OrimSkill, the slot group's magnifier):
##   one Common_List_Synergy_Orim row per OrimsTrailSynergySpellCombination,
##   its result skill and the four required ones by DisplayPriority. A row whose
##   requirements are all owned shows its lit background.
## - 스킬 등장 확률 (Common_Probability_OrimSkill, Btn_Probability): every skill
##   the next card draw can show, five per row, with its share of one card.
## The scenes are not in the main UI pack: their records are read by exact span
## and hash from the installed complete UI manifest, as in
## source_main_compose_probability_window.gd (never the .csb files).
## Shares: orim523_run.offer takes each card with randi_range over the same
## candidates, so one card is each of them with 100 / size percent. Nothing is
## drawn, spent or saved here.
const Records=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const Slots=preload("res://scripts/ui/original_ui/source_orim_skill_slots.gd")
const ORIM_CARDS=preload("res://scripts/orim523/orim523_cards.gd")
const RUN=preload("res://scripts/orim523/orim523_run.gd")
const SYNERGY="UI/CommonUi/Common_Synergy_OrimSkill.csb"
const SYNERGY_ROW="UI/CommonUi/Common_List_Synergy_Orim.csb"
const CHANCE="UI/CommonUi/Common_Probability_OrimSkill.csb"
const CHANCE_ROW="UI/CommonUi/Common_List_Probability_OrimSkill.csb"
const SKILL="UI/Main/Hud_Orim_SkillSlot.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={
	SYNERGY:[32613571,44874,"32cf4ef2e38e46b6c9dcc5e9e98d89175eb29f8e35704741cb254e76aff3a409"],
	SYNERGY_ROW:[30752794,16705,"3796e833affc7d408bbdbe802b2759d8b9ac77d50894172274637450f7913e7d"],
	CHANCE:[31556606,31862,"e8bc7484760b6b3b2ede3db0e1f22cd7ecf36c19d5d70ae7af7068d12743b9e9"],
	CHANCE_ROW:[30702098,24056,"d69f58ab2b60cbd1f2730524f0b9418efc13e1d1f3f62279c8aad89edaf8d96c"],
	SKILL:[30726188,21799,"00da0af787328f6e5c1705a72b0eb3569ff10df3c31d34192c6d8ac80ccc75b2"],
	Slots.SLOT:[1575409,55557,"b8165087204c178c4f6f6b599b445f4510b0f228a2ac3fdba8ba8151af2c7ae0"],
}
## UIStaticTextData_Korean COMMON_SYNERGY_ORIMSKILL\ND_SYNERGY_ORIM\LABEL_DSC:
## the CSB holds an older sentence (a constant: TextDesc has no index).
const SYNERGY_NOTE: String="스킬 조합 요건을 만족하면 시너지 스킬이 활성화됩니다."
const COLUMNS: int=5
## Own words: the original scene has one list and no caption.
const CAPTIONS: Dictionary={false:"레벨이 오를 때 나오는 카드",true:"새로고침으로 나오는 카드"}
## Over the card choice (140), as the other popups over their windows.
const Z_INDEX: int=160
var member: String=SYNERGY
var rows: Array=[]
## The owned-skill slots behind, hidden while a popup is open: both scenes
## write their note over them (TWILIGHT 근사, as the card fusion's gauges).
var _covered: WeakRef

func required_members() -> Array[String]:
	return [SYNERGY,SYNERGY_ROW,CHANCE,CHANCE_ROW,SKILL,Slots.SLOT]

func _root_member() -> String:
	return member

func configure(pack: RefCounted, hud_node: Node) -> Dictionary:
	var found: Dictionary=super.configure(pack,hud_node)
	if found.get("ok",false):return found
	var installed: RefCounted=Records.selected(pack,SPANS,{Slots.SLOT:[15012]})
	return super.configure(installed,hud_node) if installed!=null else _fail("source_orim_skill_popup_not_in_pack")

func cover(node: CanvasItem) -> void:
	_covered=weakref(node)
	node.hide()

func close() -> void:
	var node: Variant=_covered.get_ref() if _covered!=null else null
	if is_instance_valid(node):node.show()
	_covered=null
	super.close()

func open_synergy(parent: Node, model: Dictionary, orim: Dictionary) -> Dictionary:
	return _open(parent,SYNERGY,synergy_rows(model,orim))

func open_chances(parent: Node, model: Dictionary, orim: Dictionary) -> Dictionary:
	return _open(parent,CHANCE,chance_lines(model,orim))

## Both draws, each under its own caption: a level-up's cards and those of a
## 새로고침 (no synergy; hidden skills only there).
static func chance_lines(model: Dictionary, orim: Dictionary) -> Array:
	var lines: Array=[]
	for refreshed: bool in [false,true]:
		var found: Array=chance_cells(model,orim,refreshed)
		if found.is_empty():continue
		lines.append([{"caption":CAPTIONS[refreshed]}])
		for at: int in range(0,found.size(),COLUMNS):lines.append(found.slice(at,at+COLUMNS))
	return lines

func _open(parent: Node, shown: String, found: Array) -> Dictionary:
	if found.is_empty():return _fail("source_orim_skill_popup_rows_empty")
	close()
	member=shown
	rows=found
	var opened: Dictionary=open_window(parent)
	if opened.get("ok",false) and shown==SYNERGY:_scene.play("Popup_On")
	return opened

## [{ready, result, needs}] per combination; result and needs are {type, level, owned, view}.
static func synergy_rows(model: Dictionary, orim: Dictionary) -> Array:
	var found: Array=[]
	for synergy: Dictionary in model.get("synergies",[]):
		var needs: Array=[]
		var ready: bool=true
		for need: Dictionary in synergy.requires:
			var entry: Dictionary=_skill(model,orim,int(need.group))
			entry["owned"]=bool(entry.owned) and int(entry.level)>=int(need.min_level)
			ready=ready and bool(entry.owned)
			needs.append(entry)
		found.append({"ready":ready,"result":_skill(model,orim,int(synergy.result)),"needs":needs})
	return found

## One skill as owned, or as its first level.
static func _skill(model: Dictionary, orim: Dictionary, gid: int) -> Dictionary:
	var held: Variant=orim.get("spells",{}).get(str(gid))
	var level: int=int(held) if held!=null else 0
	return {"type":str(model.groups.get(gid,{}).get("type","")),"level":level,"owned":held!=null,"view":ORIM_CARDS.view(model,gid,level)}

## [{group, type, level, hidden, percent, view}]: the draw's own candidates at
## the level a card would give.
static func chance_cells(model: Dictionary, orim: Dictionary, refreshed: bool=false) -> Array:
	var found: Array=RUN.card_chances(model,orim,refreshed)
	for cell: Dictionary in found:cell["view"]=ORIM_CARDS.view(model,int(cell.group),int(cell.level))
	return found

## Label_Probability is authored as "0.00000%"; the scene's own notice says the
## numbers are rounded down (TWILIGHT 근사: at the last digit it shows).
static func share_text(percent: float) -> String:
	return "%.5f%%" % (floorf(percent*100000.0+0.0001)/100000.0)

func _spec() -> Dictionary:
	if member==SYNERGY:
		return {"Btn_Close":{"activate":Callable(self,"_close_requested")},"Label_Dsc":{"role":"source_text","text":SYNERGY_NOTE}}
	return {"Btn_Confirm":{"activate":Callable(self,"_close_requested")},
		# The client's popup glints: two ProjectNodes without a file.
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true}}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	# Every press outside the popup's own controls ends here.
	var guard:=Control.new()
	guard.name="OrimSkillPopupGuard"
	guard.position=Vector2(-4000.0,-4000.0)
	guard.size=Vector2(8000.0,8000.0)
	guard.mouse_filter=Control.MOUSE_FILTER_STOP
	root.add_child(guard)
	root.move_child(guard,0)
	var row_member: String=SYNERGY_ROW if member==SYNERGY else CHANCE_ROW
	return _virtual_list(root,out,"ListView_Skill" if member==SYNERGY else "ListView",rows,_row_geometry(row_member).size,_synergy_row if member==SYNERGY else _chance_row)

func _synergy_row(row: Dictionary, key: String) -> Dictionary:
	var out: Dictionary={}
	var result: Dictionary=row.result
	var spec: Dictionary=_slot(result,"SynergySkill",bool(result.owned))
	spec["Panel_Skill/Nd_Bg"]={"visible":not row.ready}
	spec["Panel_Skill/Nd_Bg_On"]={"visible":row.ready}
	var built: Dictionary=_scene_of(SYNERGY_ROW,spec,out,key)
	if not built.get("ok",false):return built
	Slots.show_picture(built.scene,out,"SynergySkill/Panel/"+Slots.PICTURE,int(result.view.get("spell",0)))
	var list: Dictionary=_list(built.scene,out,"ListView_Group")
	if not list.get("ok",false):
		built.scene.free()
		return list
	var geometry: Dictionary=_row_geometry(SKILL)
	var extent: Vector2=geometry.size
	var step: float=extent.x+float(_node_options(out,"ListView_Group").get("itemMargin",0))
	for index: int in (row.needs as Array).size():
		var need: Dictionary=row.needs[index]
		var slot_out: Dictionary={}
		var slot: Dictionary=_scene_of(SKILL,_slot(need,"",bool(need.owned)),slot_out,key)
		if not slot.get("ok",false):
			built.scene.free()
			return slot
		Slots.show_picture(slot.scene,slot_out,Slots.PICTURE,int(need.view.get("spell",0)))
		_place(list.content,slot.scene,geometry,Vector2(step*float(index),(float(list.size.y)-extent.y)*0.5))
	built["origin"]=_row_geometry(SYNERGY_ROW).origin
	return built

func _chance_row(cells: Array, key: String) -> Dictionary:
	var spec: Dictionary={}
	var caption: String=str(cells[0].get("caption",""))
	for index: int in COLUMNS:
		var panel: String="Panel_OrimSkill/Panel_%d" % (index+1)
		# The authored label ends at its panel's right edge, so a caption stands in
		# the middle panel.
		if not caption.is_empty() and index==COLUMNS/2:
			spec[panel+"/Inventory_Slot"]={"exclude":true}
			spec[panel+"/Label_Probability"]={"role":"source_text","text":caption}
			continue
		if not caption.is_empty() or index>=cells.size():
			spec[panel]={"exclude":true}
			continue
		spec.merge(_slot(cells[index],panel+"/Inventory_Slot",true))
		spec[panel+"/Label_Probability"]={"role":"source_text","text":share_text(float(cells[index].percent))}
	var out: Dictionary={}
	var built: Dictionary=_scene_of(CHANCE_ROW,spec,out,key)
	if not built.get("ok",false):return built
	for index: int in cells.size() if caption.is_empty() else 0:
		Slots.show_picture(built.scene,out,"Panel_%d/Inventory_Slot/Panel/%s" % [index+1,Slots.PICTURE],int(cells[index].view.get("spell",0)))
	built["origin"]=_row_geometry(CHANCE_ROW).origin
	return built

## A skill's slot. A skill not owned has no level and the darkened frame.
static func _slot(skill: Dictionary, at: String, held: bool) -> Dictionary:
	return Slots.slot_spec(at,str(skill.type),int(skill.level),held and bool(skill.view.get("max",false)),held,not held)

## Common_Slot mounts only its background and picture.
func _bind_indexed(source: String, key: String, chain: Array, rules: Dictionary, out: Dictionary, list_key: String) -> Dictionary:
	if source!=Slots.SLOT:return super._bind_indexed(source,key,chain,rules,out,list_key)
	var tree: Dictionary=_read_stage_tree(source)
	var scope: Array[int]=[]
	var bindings: Dictionary={}
	for offset: int in Slots.SLOT_NODES:_walk(Scene._node_at_offset(tree,offset),source,key,chain,rules,scope,bindings,[15012],out,list_key)
	return {"scope":scope,"bindings":bindings}

func _stage() -> Dictionary:
	var result: Dictionary=super._stage()
	# The kit puts every window at 150.
	if result.get("ok",false) and is_open():_scene.z_index=Z_INDEX
	return result

func input_scene() -> Node2D:
	return _scene if is_open() else null

func _share_stage_records() -> bool:
	return true

## The close button and the back key: only this popup closes.
func _close_requested() -> Dictionary:
	close()
	return {"ok":true,"closed":true}
