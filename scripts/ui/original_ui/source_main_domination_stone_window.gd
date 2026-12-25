extends RefCounted
## The original 523 domination stone window: DominationStoneScene with
## DominationStone_All (frame, 지배석/합성/분해/퀘스트 tabs, title, close, help),
## its Tab_Power (three List_Stone slots, Power_Effect lists), Tab_Fusion
## (FusionBox slots, grade checks, 일괄 등록/초기화/합성 시작) and Tab_Quest
## (tower, floor and quest ListViews with the original row scenes, refresh and
## accept buttons). HelpBox_DominationStone is the help overlay and
## MainMenu_DominationStone the menu tile. Every rule, roll, cost and save
## stays in world.domination_stones (scripts/domination); this file only
## mounts original nodes and routes their buttons.
## The 합성 tab's stone inventory (DominationStone_Inventory) lists the bag
## stones four per Inventory_Slot_Set line (its own SlotSet names
## QuickSlotEdit_SlotSet, absent from the 523 client: the storage/store A안
## lines at that SlotSet's original position) with the 전체 / 오만 / 신념 /
## 지배 tabs (DominationStoneGroup.TowerID -> DominationStoneTower name);
## tapping a stone registers it in (or removes it from) the FusionBox.
## The 지배석 tab opens the same inventory for a tapped stone slot. 합성 확률
## opens the original probability popup of the alchemy screens with each
## possible stone. Not connected (reported): the inventory's sort popup, back
## button and tooltip. UI52 lacks the two original projects of
## Tab_Dismantle: their records come from the complete manifest and the a9
## add-on (_dismantle_pack). Their absence does not disable other tabs.
const Skip=preload("res://scripts/ui/presentation_skip.gd")
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const StageReads=preload("res://scripts/ui/original_ui/source_stage_tree_reads.gd")
const InventoryImages=preload("res://scripts/ui/original_ui/source_main_inventory_images.gd")
const Storage=preload("res://scripts/ui/original_ui/source_main_storage_window.gd")
const SRC=preload("res://scripts/domination/domination_stone_source.gd")
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const Quest=preload("res://scripts/domination/domination_stone_quest.gd")
const Dismantle=preload("res://scripts/domination/domination_stone_dismantle.gd")
const Kit=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const INVENTORY="UI/DominationStone/DominationStone_Inventory.csb"
const POPUP="UI/Alchemy/Alchemy_Popup_Probability.csb"
const POPUP_ROW="UI/Alchemy/Alchemy_List_Probability.csb"
const ROW_SET_TITLE="UI/DominationStone/DominationStone_List_OptionEffect_Text_Title.csb"
const ROW_SET_INFO="UI/DominationStone/DominationStone_List_OptionEffect_Text_Info.csb"
## Records UI52 lacks, all in the complete manifest: [offset, length, SHA-256].
const SPANS={POPUP:[3058519,26031,"121d52d4ff79f57ce6ec45cb649617e170cf3a0f6aded9e894b53b456e099e25"],
	POPUP_ROW:[2948050,24094,"b068337140a1b767d83b8b64ad9f710a2b14f3dedde43e120833ab754b394086"],
	ROW_SET_TITLE:[73344066,5532,"d658e44a8e1bc7d69d5f0618552599f82d3b64ffbe9c605be9d37eaa6c726972"],
	ROW_SET_INFO:[73338657,5338,"324a2bfa427b13e4433413adcb90ec40d765cba62ea0a9f878337ec4beededcc"]}
## The grade colours of Tab_Fusion's own 희귀 / 영웅 / 전설 labels.
const GRADE_COLORS={3:[0,162,255],4:[225,33,33],5:[155,50,255]}
## A stone's grade -> its lit nodes in DominationStone_List_Stone01-03.
const STONE_LIGHTS={3:"Blue",4:"Red",5:"Purple"}
## The lines DominationStone_Inventory's 358 high view shows.
const INVENTORY_LINES: int=5
const TAB_DISMANTLE="UI/DominationStone/DominationStone_Tab_Dismantle.csb"
const DISMANTLE_BOX="UI/DominationStone/DominationStone_DismantleBox.csb"
## The records UI52 lacks: [offset, length, SHA-256] in the complete manifest
## and [length, SHA-256] of the add-on file.
const DISMANTLE_SPANS={DISMANTLE_BOX:[70095648,1274026,"e29f301ebf22f9bb5a29eca0c19893c8d927b7bbd50371fb422610608836b99f"]}
const DISMANTLE_FILES={TAB_DISMANTLE:[137064,"4d603a76ef59254c192ffed06b7aa20572b9d711c2a84a988c2854d665707fb1"]}
## UI52 also left the tab's own ProjectNode out of DominationStone_All. In the
## original it is Tab_Fusion's node (same place and fields) under another
## name, file and offset, authored hidden.
const TAB_FUSION_NODE=16020
const TAB_DISMANTLE_NODE=15692
const P_DISMANTLE="DominationStone_All_Layout/DominationStone_Tab_Dismantle/Nd_Dismantle/"
const DISMANTLE_SLOT="DominationStone_Dismantle_Slot_"
const ROOT="UI/DominationStoneScene.csb"
const ALL="UI/DominationStone/DominationStone_All.csb"
const TAB_POWER="UI/DominationStone/DominationStone_Tab_Power.csb"
const TAB_FUSION="UI/DominationStone/DominationStone_Tab_Fusion.csb"
const TAB_QUEST="UI/DominationStone/DominationStone_Tab_Quest.csb"
const POWER_EFFECT="UI/DominationStone/DominationStone_Power_Effect.csb"
const ROW_BASIC="UI/DominationStone/DominationStone_List_BasicEffect_Text.csb"
const ROW_OPTION="UI/DominationStone/DominationStone_List_OptionEffect_Text.csb"
const ROW_TOWER="UI/DominationStone/DominationStone_Quest_List_Tower.csb"
const ROW_FLOOR="UI/DominationStone/DominationStone_Quest_List_Floor.csb"
const ROW_QUEST="UI/DominationStone/DominationStone_Quest_List_Quest.csb"
const MENU_TILE="UI/CsbFile/MainMenu/MainMenu_DominationStone.csb"
const HELP="UI/CsbFile/Help/HelpBox_DominationStone.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const SLOT_BUTTON=15728
const SLOT_BACKGROUND=15316
const SLOT_ICON=15012
const SLOT_SELECT=9004
const SLOT_LOCK=7304
## Common_Slot keeps its button, frame, item picture and the (authored
## hidden) selection and lock marks and amount.
const SLOT_AMOUNT=6880
const MEMBER_SCOPES={SLOT:[SLOT_BUTTON,SLOT_BACKGROUND,SLOT_ICON,SLOT_SELECT,SLOT_LOCK,SLOT_AMOUNT]}
const SET="UI/FloatingUi/Inventory_Slot_Set.csb"
const SET_SLOTS: Array[String]=["Slot_1","Slot_2","Slot_3","Slot_4"]
## DominationStone_Inventory ScrollView/SlotSet (offset 26168, left out of
## the pack) sits at Cocos (165, 380) in the ScrollView's inner container.
const INVENTORY_FIRST_LINE=Vector2(165.0,-380.0)
## Inventory tabs -> DominationStoneTower name prefix ("" = 전체).
const INVENTORY_TABS={"Btn_All":"","Btn_Oman":"오만","Btn_Faith":"신념","Btn_Control":"지배"}
const REQUIRED: Array[String]=[ROOT,ROW_BASIC,ROW_OPTION,ROW_TOWER,ROW_FLOOR,ROW_QUEST]
const HELP_PAGES: int=6
## Key prefixes of the mounted original tree (names of the original nodes).
const P_ALL="DominationStone_All_Layout/"
const P_POWER="DominationStone_All_Layout/DominationStone_Tab_Power/"
const P_FUSION="DominationStone_All_Layout/DominationStone_Tab_Fusion/Nd_Fusion/"
const P_QUEST="DominationStone_All_Layout/DominationStone_Tab_Quest/Nd_Quest/"
const P_INVENTORY="DominationStone_All_Layout/DominationStone_Tab_Fusion/Nd_Fusion/DominationStone_Inventory/Nd_Inventory/"
const FUSION_SLOT="DominationStone_FusionBox/Nd_Fusion/Nd_Fusion_Slot/DominationStone_Fusion_Slot_0%d"
## Fusion grade checks (labels 희귀 / 영웅 / 전설) by original node name.
const GRADE_CHECKS={"Nd_CheckBox_Unique":3,"Nd_CheckBox_Legend":4,"Nd_CheckBox_Epic":5}
signal closed
var _pack: RefCounted
## The pack given to configure() while _pack holds the wider one.
var _narrow_pack: RefCounted
var _hud: WeakRef
var _world: WeakRef
var _parent: WeakRef
var _scene: Node2D
var _help: Node2D
var _help_page: int=0
var _tab: String="power"
var _materials: Array[String]=[]
var _material_grades: Dictionary={}
var _pending: String=""
var _received: int=0
var _busy: bool=false
var _fusion: Array[String]=[]
## One 합성 question is answered once.
var _merge_ticket: int=0
var _grades: Dictionary={3:true,4:false,5:false}
var _result: Dictionary={}
## The merge's reel turns.
var _rolling: bool=false
var _tower: int=-1
var _floor: int=-1
var _quest_slot: int=1
## The mounted rows of the 퀘스트 tab: [{scene, out, floor_id | slot}].
var _floor_rows: Array=[]
var _quest_rows: Array=[]
var _inventory_tab: String="Btn_All"
var _inventory_stones: Array[Dictionary]=[]
var _inventory_scroller=Storage.Scroller.new()
var last_result: Dictionary={}
## Original buttons shown in their disabled state this stage (suffix -> true).
var _disabled: Dictionary={}
## Node keys of the mounted window (for tests and image updates).
var _last_out: Dictionary={}
## The spec, tab and inventory lines the mounted window was built from.
var _shown: Dictionary={}
var _shown_tab: String=""
var _lines: Array=[]
var _slot_pictures: Array=[]
## The 지배석 tab's stone slot whose inventory is open (-1: none).
var _choosing: int=-1
var _popup: Node2D
## Item classes the roulette of a just finished merge runs past its result.
var _reel: Array=[]

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in REQUIRED:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_domination_window_member_missing","member":member}
	var wider: RefCounted=ExtendedPack.over(pack,SPANS)
	_pack=wider if wider!=null else pack
	_hud=weakref(hud)
	return {"ok":true,"configured":true}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func open(parent: Node, world: Node) -> Dictionary:
	if not is_instance_valid(parent) or not is_instance_valid(world) or world.get("domination_stones")==null:return _fail("source_domination_window_host_unavailable")
	_parent=weakref(parent)
	_world=weakref(world)
	_fusion.clear()
	_result={}
	_choosing=-1
	if _tab=="dismantle" and not _dismantle_pack():_tab="power"
	return _stage()

func refresh() -> Dictionary:
	return _stage() if is_open() else {"ok":true,"handled":false}

func close() -> void:
	_reset_materials()
	_material_grades.clear()
	_close_help()
	if _narrow_pack!=null:
		_pack=_narrow_pack
		_narrow_pack=null
	var previous: Node2D=_scene
	_scene=null
	_popup=null
	_lines=[]
	_shown={}
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func _runtime() -> Object:
	var world: Object=_world.get_ref() if _world!=null else null
	return world.get("domination_stones") if world!=null else null

## --- Generic original-tree binding --------------------------------------

## {scope, bindings} for `member` mounted under `key`: every node keeps its
## original record; spec entries (by original node-name path suffix) supply
## the live roles and visibility. `out` maps each key to {chain, offset}.
func _bind(member: String, key: String, chain: Array, spec: Dictionary, out: Dictionary, reads: Dictionary={}) -> Dictionary:
	var tree: Dictionary=StageReads.node_tree(_pack,member,reads)
	var scope: Array[int]=[]
	var bindings: Dictionary={}
	var external: Array=_pack.manifest.get("externally_bound_texture_nodes",{}).get(member,[])
	var roots: Array=[]
	if MEMBER_SCOPES.has(member):
		for offset: int in MEMBER_SCOPES[member]:roots.append(Scene._node_at_offset(tree,offset))
	else:roots=tree.get("children",[])
	# A rule can match only a node of its own last name (as in the window kit).
	var rules: Dictionary=spec
	if not spec.has(""):
		rules={"":true}
		for pattern: String in spec:
			var leaf: String=pattern.get_file()
			if not rules.has(leaf):rules[leaf]=[]
			rules[leaf].append(["/"+pattern,spec[pattern]])
	for node: Dictionary in roots:_walk(node,key,chain,rules,scope,bindings,external,out,reads)
	return {"scope":scope,"bindings":bindings}

func _walk(node: Dictionary, parent_key: String, chain: Array, rules: Dictionary, scope: Array[int], bindings: Dictionary, external: Array, out: Dictionary, reads: Dictionary) -> void:
	if node.is_empty():return
	var options: Dictionary=node.get("options",{})
	var widget: Dictionary=options.get("widgetOptions",options.get("nodeOptions",options))
	var offset: int=int(node.get("_offset",-1))
	var key: String=parent_key+"/"+str(widget.get("name",""))
	var kind: String=str(node.get("classname",""))
	# An excluded node (and its subtree) is left out of the node scope.
	var candidates: Array=rules.get(key.get_file(),[])
	for rule: Array in candidates:
		if key.ends_with(rule[0]) and bool(rule[1].get("exclude",false)):return
	scope.append(offset)
	var binding: Dictionary={}
	match kind:
		"ProjectNode":
			var member: String=str(options.get("fileName",""))
			if not member.begins_with("UI/"):member="UI/"+member
			var next_chain: Array=chain.duplicate()
			next_chain.append(offset)
			var child: Dictionary=_bind(member,key,next_chain,rules,out,reads)
			binding={"role":"project","source_node_offsets":child.scope,"bindings":child.bindings}
		"Button":
			binding={"role":"button","activate":Callable(self,"_ignore")}
			if not str(widget.get("callBackName","")).is_empty():binding["callback_name"]=str(widget.callBackName)
		"CheckBox":binding={"role":"checkbox","displaystate":false}
		"Text","TextBMFont":binding={"role":"static_source_text"}
		"ListView":
			var rows: Array=[]
			for row: Dictionary in node.get("children",[]):rows.append(int(row.get("_offset",-1)))
			binding={"role":"source_list","row_offsets":rows,"input":Callable(self,"_ignore_input")}
		"ScrollView":
			if bool(widget.get("touchEnabled",false)):binding={"role":"source_scroll","input":Callable(self,"_ignore_input")}
		"LoadingBar":binding={"role":"source_percent","percent":0.0}
	if offset in external and kind=="Sprite":binding={"role":"source_asset_slot","visible":false}
	elif bool(widget.get("touchEnabled",false)) and not binding.has("role") and kind!="ProjectNode":binding["role"]="consume"
	for rule: Array in candidates:
		if key.ends_with(rule[0]):binding.merge(rule[1],true)
	if not binding.is_empty():bindings[offset]=binding
	out[key]={"chain":chain,"offset":offset,"kind":kind,"member":""}
	if kind=="ProjectNode":return
	for child: Dictionary in node.get("children",[]):_walk(child,key,chain,rules,scope,bindings,external,out,reads)

## The player owning `key` and the node offset in it.
static func _locate(root: Node2D, out: Dictionary, suffix: String) -> Dictionary:
	for key: String in out:
		if not key.ends_with("/"+suffix):continue
		var entry: Dictionary=out[key]
		var player: Dictionary=root.project_player(entry.chain) if not (entry.chain as Array).is_empty() else {"ok":true,"player":root}
		if not player.get("ok",false):return player
		return {"ok":true,"player":player.player,"offset":int(entry.offset),"key":key}
	return {"ok":false,"error":"source_domination_node_missing","suffix":suffix}

func _scene_of(member: String, spec: Dictionary, out: Dictionary) -> Dictionary:
	var bound: Dictionary=_bind(member,"",[],spec,out)
	var scene:=Scene.new()
	var result: Dictionary=scene.configure_nodes(_pack,member,bound.scope,bound.bindings)
	if not result.get("ok",false):
		scene.free()
		return result
	return {"ok":true,"scene":scene}

## Places an original row scene top-down in a ListView's content (Cocos y up,
## content origin at the list's lower-left).
func _add_row(content: Node2D, member: String, row: Node2D, index: int, list_size: Vector2, gap: float=0.0) -> void:
	var tree: Dictionary=_pack.scene(member).get("nodeTree",{})
	var panel: Dictionary=(tree.get("children",[]) as Array)[0] if not (tree.get("children",[]) as Array).is_empty() else {}
	var widget: Dictionary=panel.get("options",{}).get("widgetOptions",{})
	var size: Array=widget.get("size",[0,0])
	var position: Array=widget.get("position",[0,0])
	var anchor: Array=widget.get("anchorPoint",[0,0])
	var height: float=float(size[1])
	var bottom: float=list_size.y-(height+gap)*float(index+1)
	var x: float=(list_size.x-float(size[0]))*0.5-(float(position[0])-float(anchor[0])*float(size[0]))
	var y: float=bottom-(float(position[1])-float(anchor[1])*float(size[1]))
	row.position=Vector2(x,-y)
	content.add_child(row)

static func _list_size(out: Dictionary, pack: RefCounted, member: String, suffix: String) -> Vector2:
	for key: String in out:
		if not key.ends_with("/"+suffix):continue
		var node: Dictionary=Scene._node_at_offset(pack.scene(member).get("nodeTree",{}),int(out[key].offset))
		var size: Array=node.get("options",{}).get("widgetOptions",{}).get("size",[0,0])
		return Vector2(float(size[0]),float(size[1]))
	return Vector2.ZERO

## --- Stage --------------------------------------------------------------

func _stage() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var runtime: Object=_runtime()
	if parent==null or runtime==null:return _fail("source_domination_window_host_unavailable")
	var spec: Dictionary=_window_spec(runtime)
	_popup=null
	_lines=[]
	_slot_pictures=[]
	var out: Dictionary={}
	var built: Dictionary=_scene_of(ROOT,spec,out)
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	var filled: Dictionary={"ok":true}
	match _tab:
		"power":filled=_fill_power(next,out,runtime)
		"dismantle":filled=_fill_dismantle(next,out,runtime)
		"fusion":filled=_fill_fusion(next,out,runtime)
		"quest":filled=_fill_quest(next,out,runtime)
	if not filled.get("ok",false):
		next.free()
		last_result=filled
		return filled
	var previous: Node2D=_scene
	parent.add_child(next)
	next.z_index=150
	_scene=next
	_last_out=out
	_shown=spec
	_shown_tab=_tab
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	last_result={"ok":true,"handled":true,"member":ROOT,"tab":_tab,"filled":filled}
	return last_result

func _window_spec(runtime: Object) -> Dictionary:
	_disabled.clear()
	var spec: Dictionary=_all_spec()
	match _tab:
		"power":spec.merge(_power_spec(runtime))
		"dismantle":spec.merge(_dismantle_spec(runtime))
		"fusion":spec.merge(_fusion_spec(runtime))
		"quest":spec.merge(_quest_spec(runtime))
	for suffix: String in _disabled:
		var entry: Dictionary=spec.get(suffix,{})
		entry["displaystate"]=not bool(_disabled[suffix])
		spec[suffix]=entry
	return spec

## A press on the 합성 tab writes the slots, marks and buttons it changed. The
## window is built again for another tab, a result or another stone list.
func _refresh_fusion() -> Dictionary:
	var runtime: Object=_runtime()
	if not is_open() or runtime==null or _shown_tab!="fusion" or _tab!="fusion" or _lines.is_empty():return _stage()
	# Its odds are of the stones before this press.
	_close_chances()
	var stones: Array=_inventory_stones.map(func(stone: Dictionary) -> String:return stone.instance_id)
	var before: Dictionary=_shown
	var spec: Dictionary=_window_spec(runtime)
	if stones!=_inventory_stones.map(func(stone: Dictionary) -> String:return stone.instance_id) or not Kit._same_unbound(before,spec) or not Kit._apply_changed_bindings(_scene,_last_out,before,spec):return _stage()
	_shown=spec
	var pictures: int=_fill_fusion_slots(_scene,_last_out,runtime)
	for at: int in _inventory_stones.size():
		var line: Dictionary=_lines[at/SET_SLOTS.size()]
		var mark: Dictionary=_locate(line.scene,line.out,"Nd_Slot/"+SET_SLOTS[at%SET_SLOTS.size()]+"/Sp_Select")
		if mark.get("ok",false):mark.player.set_bound_visible(mark.offset,str(_inventory_stones[at].instance_id) in _fusion)
	last_result.filled.merge({"registered":_fusion.size(),"pictures":pictures},true)
	return last_result

func _all_spec() -> Dictionary:
	var spec: Dictionary={}
	var tabs: Dictionary={"power":"Btn_Power","fusion":"Btn_Fusion","quest":"Btn_Quest"}
	for tab: String in tabs:
		spec[P_ALL+"Nd_TabMenu/"+tabs[tab]+"_On"]={"visible":_tab==tab,"activate":Callable(self,"_select_tab").bind(tab)}
		spec[P_ALL+"Nd_TabMenu/"+tabs[tab]+"_Off"]={"visible":_tab!=tab,"activate":Callable(self,"_select_tab").bind(tab)}
	spec[P_ALL+"Nd_TabMenu/Btn_Disassemble_On"]={"visible":_tab=="dismantle"}
	spec[P_ALL+"Nd_TabMenu/Btn_Disassemble_Off"]={"visible":_tab!="dismantle","activate":Callable(self,"_dismantle")}
	spec[P_ALL+"Nd_TabMenu/Sprite_New1"]={"visible":false}
	spec[P_ALL+"Nd_TabMenu/Sprite_New2"]={"visible":false}
	spec[P_ALL+"Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec[P_ALL+"Btn_HelpBox"]={"activate":Callable(self,"_open_help")}
	# Only the shown tab is built: each tab is a full screen of its own.
	spec[P_ALL+"DominationStone_Tab_Power"]={"visible":true,"exclude":_tab!="power"}
	spec[P_ALL+"DominationStone_Tab_Fusion"]={"visible":true,"exclude":_tab!="fusion"}
	spec[P_ALL+"DominationStone_Tab_Dismantle"]={"visible":true} if _tab=="dismantle" else {"exclude":true}
	spec[P_ALL+"DominationStone_Tab_Quest"]={"visible":true,"exclude":_tab!="quest"}
	return spec

## --- 지배석 tab ------------------------------------------------------------

func _power_spec(runtime: Object) -> Dictionary:
	var spec: Dictionary={}
	var set_state: Dictionary=runtime.active_set()
	for index: int in range(3):
		var stone: String=P_POWER+"DominationStone_List_Stone0%d/Node/" % (index+1)
		var entry: Dictionary=runtime.slot(index)
		# Stone glow and slot visibility follow the original clips (_fill_power).
		spec[stone+"Nd_Stone/Nd_Lock"]={"visible":not runtime.slot_unlocked(index)}
		spec[stone+"Btn"]={"activate":Callable(self,"_stone_tapped").bind(index)}
		spec[stone+"DominationStone_Slot/Panel/Common_Slot/Btn"]={"activate":Callable(self,"_stone_tapped").bind(index)}
		spec[stone+"DominationStone_Slot/Panel/Common_Slot/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		spec[stone+"DominationStone_Slot/Panel/Common_Slot/Sp_SlotBg"]={"visible":not entry.is_empty()}
		# The scene carries one lit set per grade; the clip runs all of them.
		var light: String=str(STONE_LIGHTS.get(int(entry.get("info",{}).get("grade",0)),""))
		for color: String in STONE_LIGHTS.values():
			for part: String in ["Nd_%s_On" % color,"Fx_Aura_%s" % color]:spec[stone+part]={"exclude":color!=light,"visible":true}
	var info: String="DominationStone_Power_Effect/Nd_Power_Info/"
	var active: bool=set_state.get("active",false)
	spec[P_POWER+info+"Nd_BasicEffect/Label_Title"]={"role":"source_text","text":"지배석 효과"}
	spec[P_POWER+info+"Nd_OptionEffect"]={"visible":active or int(set_state.get("equipped",0))==3}
	spec[P_POWER+info+"Nd_OptionEffect/Label_Title"]={"role":"source_text","text":str(set_state.get("title","")) if active else "그림 리퍼의 권능"}
	spec[P_POWER+info+"Label_Tip"]={"visible":not _any_stone(runtime)}
	spec[P_POWER+"DominationStone_Power_Effect/Nd_Power_Info"]={"visible":_choosing<0}
	spec[P_POWER+"Nd_Probability/Btn_Probability"]={"activate":Callable(self,"_power_probability")}
	return spec

static func _any_stone(runtime: Object) -> bool:
	for index: int in 3:
		if not runtime.slot(index).is_empty():return true
	return false

func _fill_power(root: Node2D, out: Dictionary, runtime: Object) -> Dictionary:
	var pictures: int=0
	var clips: Array[String]=[]
	for index: int in range(3):
		# The original List_Stone clips: Fx_Stone_On_Loop with a stone in the
		# slot, Fx_Stone_Loop for an open empty slot (a locked one stays still).
		var stone: Dictionary=_locate(root,out,"DominationStone_Tab_Power/DominationStone_List_Stone0%d" % (index+1))
		if not stone.get("ok",false):continue
		var holder: Node2D=stone.player.source_nodes.get(stone.offset)
		var player: Variant=(holder.get_meta("source_project_player") if holder.has_meta("source_project_player") else null) if is_instance_valid(holder) else null
		if player==null:continue
		var clip: String="Fx_Stone_On_Loop" if not runtime.slot(index).is_empty() else ("Fx_Stone_Loop" if runtime.slot_unlocked(index) else "")
		if not clip.is_empty() and player.play(clip,true).get("ok",false):clips.append(clip)
	for index: int in range(3):
		var entry: Dictionary=runtime.slot(index)
		if entry.is_empty():continue
		var located: Dictionary=_locate(root,out,"DominationStone_List_Stone0%d/Node/DominationStone_Slot/Panel/Common_Slot/Sp_IconSample" % (index+1))
		if located.get("ok",false) and _picture(located.player,located.offset,entry.record):pictures+=1
	# Equipped stone effects (the item rows) and the active set's original rows.
	var basic: Array[String]=[]
	var mr: int=0
	var xp: float=0.0
	for index: int in range(3):
		var entry: Dictionary=runtime.slot(index)
		if entry.is_empty():continue
		mr+=int(entry.record.get("mr",0))
		xp+=float(entry.record.get("xp",0.0))
	if mr!=0:basic.append("마법 방어 +%d" % mr)
	if xp!=0.0:basic.append("경험치 획득 +%s%%" % String.num(xp*100.0,2))
	var set_state: Dictionary=runtime.active_set()
	var options: Array[String]=[]
	if set_state.get("active",false):
		for row: Dictionary in set_state.entries:
			if row.type=="FixedDesc" and not str(row.get("text","")).is_empty():options.append(str(row.text))
		options.append("※ 지배 몬스터 효과는 지배의 탑 몬스터에게 적용됩니다")
	elif int(set_state.get("equipped",0))==3:
		var least: int=0
		for bonuses: Variant in runtime.contract().get("sets",{}).values().map(func(row: Dictionary) -> Array:return row.bonuses.keys()):
			for grade: Variant in bonuses:least=int(grade) if least==0 else mini(least,int(grade))
		options.append("%s 등급 이상의 같은 종류 지배석 3개를 장착하면 권능이 활성화됩니다" % str(SRC.GRADE_NAMES.get(least,"")))
	var rows: Array=_set_rows(runtime,set_state,options)
	var info: String="DominationStone_Power_Effect/Nd_Power_Info/"
	var placed: int=0
	for pair: Array in [[info+"Nd_BasicEffect/ListView",ROW_BASIC,basic,"Panel_BasicEffect/Text_List"],[info+"Nd_OptionEffect/ListView","",rows,""]]:
		var list: Dictionary=_locate(root,out,str(pair[0]))
		if not list.get("ok",false):return list
		var node: Node2D=list.player.source_nodes.get(list.offset)
		var content: Variant=(node.get_meta("source_list_content") if node.has_meta("source_list_content") else null) if is_instance_valid(node) else null
		if not content is Node2D:return _fail("source_domination_list_content_missing")
		var size: Vector2=_list_size(out,_pack,POWER_EFFECT,str(pair[0]))
		var lines: Array=pair[2]
		if str(pair[1]).is_empty():
			var top: float=0.0
			for entry: Dictionary in lines:
				var built: Dictionary=_scene_of(entry.member,entry.spec,{})
				if not built.get("ok",false):return built
				_add_row(content,entry.member,built.scene,0,Vector2(size.x,size.y-top))
				top+=float(entry.height)
				placed+=1
			continue
		for index: int in range(lines.size()):
			var row_out: Dictionary={}
			var row: Dictionary=_scene_of(str(pair[1]),{str(pair[3]):{"role":"source_text","text":str(lines[index]),"cocos_wrap":str(pair[1])==ROW_OPTION}},row_out)
			if not row.get("ok",false):return row
			_add_row(content,str(pair[1]),row.scene,index,size)
			placed+=1
	if _choosing>=0:
		var opened: Dictionary=_mount_choice(root,out,runtime)
		if not opened.get("ok",false):return opened
	return {"ok":true,"pictures":pictures,"rows":placed,"set":set_state.get("active",false),"clips":clips,"choosing":_choosing}

## The set's grades, highest first, as HelpBox_DominationStone 2 lists them: a
## grade and its power name, then its effects; the working grade in its colour,
## the others grey. `notes`: the last line of TWILIGHT's own.
func _set_rows(runtime: Object, set_state: Dictionary, notes: Array[String]) -> Array:
	var rows: Array=[]
	# A sentence instead of a set takes the row that wraps.
	if not _pack.manifest.scenes.has(ROW_SET_INFO) or not set_state.get("active",false):
		for text: String in notes:rows.append({"member":ROW_OPTION,"height":80.0,"spec":{"Panel_OptionEffect/Text_List":{"role":"source_text","text":text,"cocos_wrap":true}}})
		return rows
	if set_state.get("active",false):
		var set_row: Dictionary=runtime.contract().get("sets",{}).get(int(set_state.set_id),{})
		var grades: Array=set_row.get("bonuses",{}).keys()
		grades.sort()
		grades.reverse()
		for grade: Variant in grades:
			var color: Array=GRADE_COLORS.get(int(grade),[255,255,255]) if int(grade)==int(set_state.grade) else [130,130,130]
			rows.append({"member":ROW_SET_TITLE,"height":42.0,"spec":{"Text_List":{"role":"source_text","text":str(SRC.GRADE_NAMES.get(int(grade),"")),"color":color},
				"Text_List_PowerName":{"role":"source_text","text":str(set_row.get("desc",{}).get(grade,"")),"color":color}}})
			for bonus: Dictionary in set_row.bonuses[grade]:
				if bonus.type=="FixedDesc" and not str(bonus.get("text","")).is_empty():rows.append(_set_line(str(bonus.text),color))
	if not notes.is_empty():rows.append(_set_line(notes[-1],[130,130,130]))
	return rows

static func _set_line(text: String, color: Array) -> Dictionary:
	return {"member":ROW_SET_INFO,"height":22.0,"spec":{"Text_List":{"role":"source_text","text":text,"color":color}}}

## The original stone inventory in the place of the effect panel.
func _mount_choice(root: Node2D, out: Dictionary, runtime: Object) -> Dictionary:
	var at: Dictionary=_locate(root,out,"DominationStone_Tab_Power/DominationStone_Power_Effect")
	if not at.get("ok",false):return at
	var panel: Node2D=at.player.source_nodes.get(at.offset)
	var spec: Dictionary={}
	_inventory_spec(runtime,spec,"Nd_Inventory/")
	spec["Nd_Inventory/Label_Title"]={"role":"source_text","text":"지배석"}
	var choice_out: Dictionary={}
	var built: Dictionary=_scene_of(INVENTORY,spec,choice_out)
	if not built.get("ok",false):return built
	built.scene.position=panel.position
	panel.get_parent().add_child(built.scene)
	return _fill_inventory(built.scene,choice_out,"Nd_Inventory/")

func _worn(runtime: Object) -> Dictionary:
	if _choosing<0:return {}
	var entry: Dictionary=runtime.slot(_choosing)
	return {"instance_id":str(entry.instance_id),"record":entry.record,"info":entry.info,"locked":false} if not entry.is_empty() else {}

func _picture(player: Node2D, offset: int, record: Dictionary) -> bool:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or record.is_empty():return false
	var name: String=str(record.get("name",""))
	var context: Dictionary={"member":SLOT,"node_offset":SLOT_ICON,"reference":name}
	context["source_slot_contract"]=Scene.external_scene_slot_contract(_pack,SLOT,SLOT_ICON)
	var owner: Dictionary=InventoryImages.resolve_owned(hud,{"name":name,"reference":name,"record":record},context)
	if not owner.get("ok",false):return false
	var uploaded: Dictionary=player.set_bound_source_visual_result(offset,owner)
	if not uploaded.get("ok",false):return false
	return player.set_bound_visible(offset,true).get("ok",false)

## A stone slot opens the stone inventory for it (HelpBox_DominationStone 1:
## 지배석 슬롯을 터치하여 지배석 인벤토리를 활성화); a second tap closes it.
func _stone_tapped(index: int) -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return _fail("source_domination_window_host_unavailable")
	if not runtime.slot_unlocked(index) and runtime.slot(index).is_empty():
		var refused: Dictionary={"ok":false,"error":"지배석 슬롯 %d은 %d레벨에 해금됩니다" % [index+1,SRC.SLOT_LEVELS[index]]}
		_notify(refused,"")
		return refused
	_choosing=-1 if _choosing==index else index
	_inventory_scroller.y=null
	_stage()
	return {"ok":true,"choosing":_choosing}

## The tapped stone goes into the open slot; the slot's own stone is taken out.
func _choose_stone(stone: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	var worn: Dictionary=_worn(runtime)
	var result: Dictionary=runtime.unequip(_choosing) if not worn.is_empty() and str(worn.instance_id)==str(stone.instance_id) else runtime.equip(str(stone.instance_id),_choosing)
	_notify(result,"지배석 장착 변경")
	if result.get("ok",false):_choosing=-1
	else:_inventory_scroller.keep()
	_stage()
	return result

func _power_probability() -> Dictionary:
	var runtime: Object=_runtime()
	var set_state: Dictionary=runtime.active_set() if runtime!=null else {}
	var lines: PackedStringArray=[]
	for row: Dictionary in set_state.get("entries",[]):
		if row.type=="InvokeOption":lines.append("원본 발동 확률 %s%%" % String.num(float(row.probability_raw)/10000.0,2))
	_message("권능 비활성" if lines.is_empty() else " · ".join(lines))
	return {"ok":true}

## --- 합성 tab --------------------------------------------------------------

func _fusion_spec(runtime: Object) -> Dictionary:
	var spec: Dictionary={}
	var showing_result: bool=not _result.is_empty()
	for index: int in range(SRC.MERGE_MAX):
		var slot_key: String=P_FUSION+(FUSION_SLOT % (index+1))+"/Nd_Slot/"
		spec[slot_key+"Panel_Shining"]={"visible":false}
		spec[slot_key+"Nd_Fx"]={"visible":false}
		spec[slot_key+"Common_Slot/Btn"]={"activate":Callable(self,"_fusion_remove").bind(index)}
		spec[slot_key+"Common_Slot/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		var filled: bool=index<_fusion.size() and not showing_result
		spec[slot_key+"Common_Slot/Sp_SlotBg"]={"visible":filled}
	spec[P_FUSION+"DominationStone_FusionBox/Nd_Fusion/Nd_Fusion_Slot/Fx_FusionBox_FullSlot"]={"visible":_fusion.size()==SRC.MERGE_MAX}
	for fx: String in ["Nd_Spark_01","Nd_Spark_02","Nd_Spark_03","Fx_Seet_Lightning_Bottom","Fx_Seet_Lightning_Top"]:
		spec[P_FUSION+"DominationStone_FusionBox/Nd_Fusion/Panel_Gear/"+fx]={"visible":false}
	spec[P_FUSION+"Btn_Probability"]={"activate":Callable(self,"_fusion_probability")}
	for check: String in GRADE_CHECKS:
		var grade: int=GRADE_CHECKS[check]
		var on: bool=bool(_grades.get(grade,false))
		spec[P_FUSION+"Nd_GradeButton/"+check+"/Btn_Off"]={"visible":not on,"activate":Callable(self,"_toggle_grade").bind(grade)}
		spec[P_FUSION+"Nd_GradeButton/"+check+"/Btn_On"]={"visible":on,"activate":Callable(self,"_toggle_grade").bind(grade)}
		spec[P_FUSION+"Nd_GradeButton/"+check+"/Sp_Light"]={"visible":on}
	var quote: Dictionary=runtime.merge_quote(_fusion) if _fusion.size()>=SRC.MERGE_MIN else {}
	var can_merge: bool=quote.get("ok",false) and not showing_result
	spec[P_FUSION+"Nd_Btn_Fusion"]={"visible":not showing_result}
	spec[P_FUSION+"Nd_Btn_Fusion/Btn_Fusion"]={"activate":Callable(self,"_merge_requested")}
	spec[P_FUSION+"Nd_Btn_Fusion/Btn_Fusion/Normal"]={"visible":can_merge}
	spec[P_FUSION+"Nd_Btn_Fusion/Btn_Fusion/Disabled"]={"visible":not can_merge}
	# One merge's price (DominationStoneConstant).
	var cost: int=runtime.merge_cost()
	for part: String in ["Bg_Amount","Icon"]:spec[P_FUSION+"Nd_Btn_Fusion/Btn_Fusion/Normal/"+part]={"visible":cost>=0}
	spec[P_FUSION+"Nd_Btn_Fusion/Btn_Fusion/Normal/Label_Amount"]={"role":"source_text","text":_number(cost),"visible":cost>=0}
	spec[P_FUSION+"Nd_Btn_Fusion/Btn_Fusion/Normal/Fx_Active"]={"visible":can_merge}
	_disabled[P_FUSION+"Nd_Btn_Fusion/Btn_Fusion"]=not can_merge
	spec[P_FUSION+"Nd_Btn_Ok"]={"visible":showing_result}
	var roulette: String=P_FUSION+"DominationStone_Fusion_Roulette/Nd_Slot/"
	spec[P_FUSION+"DominationStone_Fusion_Roulette"]={"visible":showing_result}
	for index: int in range(1,6):
		spec[roulette+"Panel_Mask/Nd_Roulette/Common_Slot_%d" % index]={"visible":index<=_reel.size()}
		spec[roulette+"Panel_Mask/Nd_Roulette/Common_Slot_%d/Sp_IconSample" % index]={"role":"source_asset_slot","visible":false}
	spec[roulette+"Panel_Mask/Nd_Roulette/Common_Slot_0/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	spec[roulette+"Panel_Mask/Nd_Roulette/Common_Slot_0/Btn"]={"activate":Callable(self,"_result_info")}
	spec[roulette+"Nd_Name/Label_Name"]={"role":"source_text","text":"%s [%s]" % [str(_result.get("name","")).get_slice(" · ",0),str(SRC.GRADE_NAMES.get(int(_result.get("grade",0)),""))] if showing_result else ""}
	spec[P_FUSION+"Nd_Btn_Ok/Btn_Ok"]={"activate":Callable(self,"_clear_result")}
	spec[P_FUSION+"Nd_Btn_Ok/Btn_Ok/Disabled"]={"visible":false}
	var can_register: bool=not showing_result and _fusion.size()<SRC.MERGE_MAX
	spec[P_FUSION+"Btn_Registration"]={"activate":Callable(self,"_bulk_register")}
	spec[P_FUSION+"Btn_Registration/Normal"]={"visible":can_register}
	spec[P_FUSION+"Btn_Registration/Disabled"]={"visible":not can_register}
	_disabled[P_FUSION+"Btn_Registration"]=not can_register
	var can_clear: bool=not _fusion.is_empty() and not showing_result
	spec[P_FUSION+"Btn_Cancelation"]={"activate":Callable(self,"_clear_fusion")}
	spec[P_FUSION+"Btn_Cancelation/Normal"]={"visible":can_clear}
	spec[P_FUSION+"Btn_Cancelation/Disabled"]={"visible":not can_clear}
	_disabled[P_FUSION+"Btn_Cancelation"]=not can_clear
	spec[P_FUSION+"Nd__Touch"]={"visible":false}
	spec[P_FUSION+"Nd_Fx"]={"visible":false}
	# Stone inventory (present when the UI pack carries DominationStone_Inventory).
	_inventory_spec(runtime,spec,P_INVENTORY)
	return spec

func _inventory_spec(runtime: Object, spec: Dictionary, path: String) -> void:
	_inventory_stones=_inventory_rows(runtime)
	for tab: String in INVENTORY_TABS:
		var on: bool=tab==_inventory_tab
		spec[path+"Tab/"+tab+"_On"]={"visible":on,"activate":Callable(self,"_select_inventory_tab").bind(tab)}
		spec[path+"Tab/"+tab+"_Off"]={"visible":not on,"activate":Callable(self,"_select_inventory_tab").bind(tab)}
	spec[path+"ScrollView"]={"role":"source_scroll","input":Callable(_inventory_scroller,"input")}
	# UITextData_Korean 57003 / 56993 (the CSB's own text is a sample).
	spec[path+"Label_Title"]={"role":"source_text","text":"분해 재료" if _tab=="dismantle" else "합성 재료"}
	spec[path+"Nd_Number"]={"visible":true}
	# "3/100" in HelpBox_DominationStone 3: the listed stones of a hundred.
	spec[path+"Nd_Number/Label_Count"]={"role":"source_text","text":"%d/100" % _inventory_stones.size()}

## Bag stones of the inventory tab (전체, or the stones whose group's tower
## name starts with the tab's prefix).
func _inventory_rows(runtime: Object) -> Array[Dictionary]:
	var prefix: String=str(INVENTORY_TABS.get(_inventory_tab,""))
	var c: Dictionary=runtime.contract()
	var tower_names: Dictionary={}
	for tower: Dictionary in c.get("towers",{}).values():tower_names[int(tower.contents_id)]=str(tower.name)
	var result: Array[Dictionary]=[]
	var worn: Dictionary=_worn(runtime) if _tab=="power" else {}
	for stone: Dictionary in ([worn] if not worn.is_empty() else [])+runtime.bag_stones():
		if not prefix.is_empty():
			var group: Dictionary=c.get("groups",{}).get(int(stone.info.group),{})
			if not str(tower_names.get(int(group.get("tower_contents_id",0)),"")).begins_with(prefix):continue
		result.append(stone)
	return result

## Inventory_Slot_Set lines of the stone inventory (A안), four stones each.
func _fill_inventory(root: Node2D, out: Dictionary, path: String="") -> Dictionary:
	if path.is_empty():path=P_DISMANTLE+"DominationStone_Inventory/Nd_Inventory/" if _tab=="dismantle" else P_INVENTORY
	var marked: Array=_fusion
	if _tab=="dismantle":marked=_materials
	elif _tab=="power":marked=[str(_worn(_runtime()).get("instance_id",""))]
	var located: Dictionary=_locate(root,out,path+"ScrollView")
	if not located.get("ok",false) or not _pack.manifest.get("scenes",{}).has(SET):return {"ok":true,"lines":0,"stones":0,"mounted":false}
	var scroll: Variant=located.player.source_nodes.get(located.offset)
	var content: Variant=(scroll as Node).find_child("SourceOriginalScrollContent",true,false) if is_instance_valid(scroll) else null
	if not content is Node2D:return _fail("source_domination_inventory_content_missing")
	var lines: int=maxi(INVENTORY_LINES,ceili(float(_inventory_stones.size())/float(SET_SLOTS.size())))
	var pictures: int=0
	for line: int in range(lines):
		var spec: Dictionary={"Nd_Slot/Fx_Slot_UnLock":{"exclude":true},"Nd_Slot_Extension":{"exclude":true},"Nd_Slot_Extension_Lock":{"exclude":true}}
		for index: int in range(SET_SLOTS.size()):
			var at: int=line*SET_SLOTS.size()+index
			var stone: Dictionary=_inventory_stones[at] if at<_inventory_stones.size() else {}
			var key: String="Nd_Slot/"+SET_SLOTS[index]+"/"
			if stone.is_empty():
				for part: String in ["Btn","Sp_IconSample","Sp_Select","Sp_Left_Bottom"]:spec[key+part]={"exclude":true}
				continue
			spec[key+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
			spec[key+"Sp_Select"]={"visible":not stone.is_empty() and str(stone.instance_id) in marked}
			spec[key+"Sp_Left_Bottom"]={"visible":not stone.is_empty() and bool(stone.locked)}
			spec[key+"Btn"]={"activate":Callable(self,"_inventory_pressed").bind(at)}
		var row_out: Dictionary={}
		var built: Dictionary=_scene_of(SET,spec,row_out)
		if not built.get("ok",false):return built
		built.scene.position=INVENTORY_FIRST_LINE+Vector2(0.0,Storage.ROW_PITCH*float(line))
		(content as Node2D).add_child(built.scene)
		_lines.append({"scene":built.scene,"out":row_out})
		for index: int in range(SET_SLOTS.size()):
			var at: int=line*SET_SLOTS.size()+index
			_forward_drag(built.scene,row_out,"Nd_Slot/"+SET_SLOTS[index]+"/Btn")
			if at>=_inventory_stones.size():continue
			var icon: Dictionary=_locate(built.scene,row_out,"Nd_Slot/"+SET_SLOTS[index]+"/Sp_IconSample")
			if icon.get("ok",false) and _picture(icon.player,icon.offset,_inventory_stones[at].record):pictures+=1
	# The ScrollView's drag area sits under its content (slot taps first).
	var area: Variant=scroll.get_meta("source_scroll").input_control() if scroll.has_meta("source_scroll") else null
	if area is Control and area.get_parent()!=null:area.get_parent().move_child(area,0)
	_inventory_scroller.bind(content,INVENTORY_FIRST_LINE.y,lines)
	return {"ok":true,"lines":lines,"stones":_inventory_stones.size(),"pictures":pictures,"mounted":true,"tab":_inventory_tab}

func _forward_drag(root: Node2D, out: Dictionary, suffix: String) -> void:
	var located: Dictionary=_locate(root,out,suffix)
	if not located.get("ok",false):return
	var node: Variant=located.player.source_nodes.get(located.offset)
	var button: Variant=node.get_meta("source_button",null) if is_instance_valid(node) and node.has_meta("source_button") else null
	var area: Variant=button.get("_input_area") if is_instance_valid(button) else null
	if area is Control:preload("res://scripts/ui/original_ui/source_button_router.gd").connect_list_input(area,_inventory_scroller.input)

## A bag stone tapped in the inventory: registered stones leave the
## FusionBox, others join it under the same rules as 일괄 등록 (not locked,
## a merge price, room left).
func _inventory_pressed(index: int) -> Dictionary:
	if _inventory_scroller.moved>12.0:return {"ok":true,"ignored_after_drag":true}
	if index<0 or index>=_inventory_stones.size() or (_tab=="fusion" and not _result.is_empty()):return {"ok":true,"empty_slot":true}
	var stone: Dictionary=_inventory_stones[index]
	if _tab=="dismantle":return _material_pressed(stone)
	if _tab=="power":return _choose_stone(stone)
	var id: String=str(stone.instance_id)
	var result: Dictionary
	if id in _fusion:
		_fusion.erase(id)
		result={"ok":true,"removed":id}
	elif bool(stone.locked):result={"ok":false,"error":"잠긴 지배석은 등록할 수 없습니다"}
	elif int(stone.info.merge_price)<=0:result={"ok":false,"error":"합성할 수 없는 지배석입니다"}
	elif _fusion.size()>=SRC.MERGE_MAX:result={"ok":false,"error":"합성 슬롯이 가득 찼습니다"}
	else:
		_fusion.append(id)
		result={"ok":true,"registered":id}
	if not result.ok:_notify(result,"")
	_inventory_scroller.keep()
	_refresh_fusion()
	result["fusion"]=_fusion.size()
	return result

func _select_inventory_tab(tab: String) -> Dictionary:
	_pending=""
	_inventory_tab=tab
	_inventory_scroller.y=null
	_stage()
	return {"ok":true,"inventory_tab":tab}

func _fill_fusion(root: Node2D, out: Dictionary, runtime: Object) -> Dictionary:
	var pictures: int=0
	var world: Object=_world.get_ref()
	if not _result.is_empty():
		var located: Dictionary=_locate(root,out,"Nd_Roulette/Common_Slot_0/Sp_IconSample")
		if located.get("ok",false) and _picture(located.player,located.offset,_result.get("record",{})):pictures+=1
	else:pictures=_fill_fusion_slots(root,out,runtime)
	# Without an amount before it 합성 시작 stands in the middle, as when disabled.
	var start: Dictionary=_locate(root,out,"Btn_Fusion/Normal/Label") if runtime.merge_cost()<0 else {}
	if start.get("ok",false):(start.player.source_nodes[start.offset] as Node2D).position.x=0.0
	# The original Tab_Fusion "Ok_On" clip brings in the 확인 button.
	var clip: String=""
	if not _result.is_empty():
		var tab: Dictionary=_locate(root,out,"DominationStone_All_Layout/DominationStone_Tab_Fusion")
		var holder: Node2D=tab.player.source_nodes.get(tab.offset) if tab.get("ok",false) else null
		var player: Variant=(holder.get_meta("source_project_player") if holder.has_meta("source_project_player") else null) if is_instance_valid(holder) else null
		_rolling=false
		if player!=null and not _reel.is_empty() and _play_roulette(root,out,player):clip="Touch_On"
		elif player!=null and player.play("Ok_On",false).get("ok",false):clip="Ok_On"
	_reel=[]
	var inventory: Dictionary=_fill_inventory(root,out)
	if not inventory.get("ok",false):return inventory
	return {"ok":true,"pictures":pictures,"registered":_fusion.size(),"result":not _result.is_empty(),"world":world!=null,"clip":clip,"inventory":inventory}

## The authored order of a merge: Tab_Fusion "Touch_On" brings the roulette in
## with Roulette_Fx's flash of the result's grade, the roulette runs its "Stop"
## clip and ends on the result, then "Ok_On" brings 확인. The merge is already
## saved. 미확인: which stones the client puts on the reel; here it is stones
## this merge could give. The cube (Nd_Spine_Box) is not in the game's pack.
const GRADE_CLIPS={3:"Unique",4:"Legend",5:"Epic"}
func _play_roulette(root: Node2D, out: Dictionary, tab: Node2D) -> bool:
	var reel: Dictionary=_locate(root,out,"DominationStone_Fusion_Roulette/Nd_Slot")
	if not reel.get("ok",false) or not reel.player.play("Stop",false).get("ok",false):return false
	tab.play("Touch_On",false)
	var flash: Dictionary=_locate(root,out,"DominationStone_Fusion_Roulette_Fx/Nd_Fx")
	if flash.get("ok",false):flash.player.play(str(GRADE_CLIPS.get(int(_result.get("grade",3)),"Unique")),false)
	for index: int in _reel.size():
		var icon: Dictionary=_locate(root,out,"Nd_Roulette/Common_Slot_%d/Sp_IconSample" % (index+1))
		if icon.get("ok",false):preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd").show_item(icon.player,icon.offset,SourceImages.describe_item_class(int(_reel[index]),""),_hud.get_ref())
	_rolling=true
	reel.player.clip_finished.connect(func(_name: String) -> void:
		_rolling=false
		if is_instance_valid(tab):tab.play("Ok_On",false)
		if is_instance_valid(reel.player):reel.player.play("Stop_Loop",true),CONNECT_ONE_SHOT)
	return true

## Uploads the pictures of the slots whose stone changed.
func _fill_fusion_slots(root: Node2D, out: Dictionary, runtime: Object) -> int:
	var pictures: int=0
	for index: int in SRC.MERGE_MAX:
		var id: String=_fusion[index] if index<_fusion.size() else ""
		if index<_slot_pictures.size() and _slot_pictures[index]==id:
			pictures+=1 if not id.is_empty() else 0
			continue
		var located: Dictionary=_locate(root,out,(FUSION_SLOT % (index+1))+"/Nd_Slot/Common_Slot/Sp_IconSample")
		if not located.get("ok",false):continue
		var record: Dictionary=runtime._record_of(id) if not id.is_empty() else {}
		if record.is_empty():located.player.set_bound_visible(located.offset,false)
		elif _picture(located.player,located.offset,record):pictures+=1
	_slot_pictures=range(SRC.MERGE_MAX).map(func(index: int) -> String:return _fusion[index] if index<_fusion.size() else "")
	return pictures

func _bulk_register() -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null or not _result.is_empty():return {"ok":false}
	var added: int=0
	for stone: Dictionary in runtime.bag_stones():
		if _fusion.size()>=SRC.MERGE_MAX:break
		if stone.locked or int(stone.info.merge_price)<=0 or not bool(_grades.get(int(stone.info.grade),false)) or str(stone.instance_id) in _fusion:continue
		_fusion.append(str(stone.instance_id))
		added+=1
	if added==0:_message("등록할 지배석이 없습니다 (장착·잠금 제외, 선택한 등급만)")
	_refresh_fusion()
	return {"ok":true,"added":added,"registered":_fusion.size()}

func _fusion_remove(index: int) -> Dictionary:
	if _result.is_empty() and index<_fusion.size():_fusion.remove_at(index)
	_refresh_fusion()
	return {"ok":true,"registered":_fusion.size()}

func _clear_fusion() -> Dictionary:
	_fusion.clear()
	_refresh_fusion()
	return {"ok":true}

func _toggle_grade(grade: int) -> Dictionary:
	_grades[grade]=not bool(_grades.get(grade,false))
	_refresh_fusion()
	return {"ok":true,"grades":_grades.duplicate()}

func _fusion_probability() -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return {"ok":false}
	var quote: Dictionary=runtime.merge_quote(_fusion)
	if not quote.get("ok",false):
		_message(str(quote.get("error","")))
		return quote
	if is_open() and _pack.manifest.scenes.has(POPUP) and _open_chances(chances(runtime.contract(),quote)).get("ok",false):return quote
	var parts: PackedStringArray=[]
	for pair: Array in quote.grades:parts.append("%s %s%%" % [str(SRC.GRADE_NAMES.get(int(pair[0]),pair[0])),String.num(float(pair[1])/10000.0,2)])
	var text: String="합성 가격 %d · %s" % [int(quote.price)," · ".join(parts)]
	if int(quote.same_group)>0:
		var final_percent: float=float(SRC.same_group_outcome_numerator(quote))*100.0/(float(SRC.PROBABILITY_SCALE)*SRC.PROBABILITY_SCALE)
		text+=" · 같은 종류 최종 %s%% (우선 추첨 %s%% · 실패 시 기본 추첨 포함)" % [String.num(final_percent,2),String.num(float(quote.same_group_probability_raw)/10000.0,2)]
	_message(text)
	return quote

## [[item_class_id, percent], ...] of every stone this merge can give, highest
## grade first: the grade draw times the kind draw (the same kind first when
## the five stones are alike), exactly as domination_stone_runtime.merge.
static func chances(contract: Dictionary, quote: Dictionary) -> Array:
	var scale: float=float(SRC.PROBABILITY_SCALE)
	var kinds: Dictionary={}
	var kept: float=clampf(float(quote.get("same_group_probability_raw",0))/scale,0.0,1.0) if int(quote.get("same_group",-1))>0 else 0.0
	for pair: Array in quote.base_groups:kinds[int(pair[0])]=float(kinds.get(int(pair[0]),0.0))+(1.0-kept)*float(pair[1])/scale
	if kept>0.0:kinds[int(quote.same_group)]=float(kinds.get(int(quote.same_group),0.0))+kept
	var grades: Array=(quote.grades as Array).duplicate()
	grades.sort_custom(func(a: Array,b: Array) -> bool:return int(a[0])>int(b[0]))
	var groups: Array=kinds.keys()
	groups.sort()
	var rows: Array=[]
	for grade: Array in grades:
		for group: int in groups:
			var percent: float=100.0*float(grade[1])/scale*float(kinds[group])
			var item: int=int(contract.get("output_item",{}).get("%d:%d" % [group,int(grade[0])],0))
			if percent>0.0 and item>0:rows.append([item,percent])
	return rows

func _open_chances(rows: Array) -> Dictionary:
	_close_chances()
	var out: Dictionary={}
	var built: Dictionary=_scene_of(POPUP,{"Bg/Text_Title":{"role":"source_text","text":"합성 성공 확률"},"Btn_Confirm":{"activate":Callable(self,"_close_chances")},
		"ListView":{"input":Callable(self,"_chances_input")},"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true}},out)
	if not built.get("ok",false):return built
	var list: Dictionary=_locate(built.scene,out,"ListView")
	var node: Node2D=list.player.source_nodes.get(list.offset) if list.get("ok",false) else null
	var content: Variant=node.get_meta("source_list_content") if node!=null and node.has_meta("source_list_content") else null
	if not content is Node2D:
		(built.scene as Node).free()
		return _fail("source_domination_list_content_missing")
	var size: Vector2=_list_size(out,_pack,POPUP,"ListView")
	for line: int in ceili(float(rows.size())/5.0):
		var spec: Dictionary={"Panel":{"input":Callable(self,"_chances_input")}}
		for column: int in 5:
			var at: int=line*5+column
			var cell: String="Panel/Panel_%d" % (column+1)
			spec[cell]={"visible":at<rows.size(),"input":Callable(self,"_chances_input")}
			if at>=rows.size():continue
			spec[cell+"/Inventory_Slot/CommonSlot/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
			spec[cell+"/Inventory_Slot/CommonSlot/Btn"]={"activate":Callable(self,"_reward_info").bind(int(rows[at][0])),"route_feature_slot":true}
			spec[cell+"/Label_Probability"]={"role":"source_text","text":("%.5f" % float(rows[at][1])).rstrip("0").rstrip(".")+"%"}
		var row_out: Dictionary={}
		var row: Dictionary=_scene_of(POPUP_ROW,spec,row_out)
		if not row.get("ok",false):
			(built.scene as Node).free()
			return row
		_add_row(content,POPUP_ROW,row.scene,line,size)
		for column: int in mini(5,rows.size()-line*5):
			var icon: Dictionary=_locate(row.scene,row_out,"Panel_%d/Inventory_Slot/CommonSlot/Sp_IconSample" % (column+1))
			var id: int=int(rows[line*5+column][0])
			if icon.get("ok",false):preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd").show_item(icon.player,icon.offset,SourceImages.describe_item_class(id,""),_hud.get_ref())
	_popup=built.scene
	# Right of the FusionBox, over the stone inventory (HelpBox_DominationStone 4).
	_popup.position=Vector2(770.0,-337.5)
	_popup.set_meta("scroll",[content,minf(0.0,size.y-78.0*ceilf(float(rows.size())/5.0))])
	_scene.add_child(_popup)
	return {"ok":true,"stones":rows.size()}

func _chances_input(event: InputEvent) -> void:
	if not is_instance_valid(_popup) or not (event is InputEventScreenDrag or (event is InputEventMouseMotion and event.button_mask!=0)):return
	var scroll: Array=_popup.get_meta("scroll")
	var content: Node2D=scroll[0]
	content.position.y=clampf(content.position.y+event.relative.y/maxf(0.001,absf(content.get_global_transform_with_canvas().get_scale().y)),scroll[1],0.0)

func _close_chances() -> Dictionary:
	if is_instance_valid(_popup):
		_popup.hide()
		_popup.queue_free()
	_popup=null
	return {"ok":true}

## 합성 asks first with the client's own sentences (UITextData_Korean 57023,
## 57033); what cannot run is refused with its reason, not asked about.
func _merge_requested() -> Dictionary:
	var runtime: Object=_runtime()
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if runtime==null or hud==null:return {"ok":false}
	var quote: Dictionary=runtime.merge_quote(_fusion)
	if quote.get("ok",false) and int(_world.get_ref().gold)<int(quote.cost):quote={"ok":false,"error":runtime.NO_ADENA}
	if not quote.get("ok",false):
		_notify(quote,"")
		return quote
	_merge_ticket+=1
	var dialog: Variant=hud.confirm_source_action("","합성을 진행하시겠습니까?\n합성 시작 시 모든 재료 아이템이 사라집니다.","확인",_merge_confirmed.bind(_merge_ticket,_fusion.duplicate()),true)
	return {"ok":is_instance_valid(dialog),"confirming":true}

## 확인: once, and only for the stones it was asked about.
func _merge_confirmed(_count: int, ticket: int, stones: Array) -> void:
	if ticket!=_merge_ticket or not is_open() or _tab!="fusion" or stones!=_fusion:return
	_merge_ticket+=1
	_merge()

func _merge() -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return {"ok":false}
	var possible: Array=chances(runtime.contract(),runtime.merge_quote(_fusion)) if runtime.merge_quote(_fusion).get("ok",false) else []
	var result: Dictionary=runtime.merge(_fusion)
	if result.get("ok",false):
		var world: Object=_world.get_ref()
		result["record"]=runtime._record_of(str(result.instance_id)) if not str(result.instance_id).is_empty() else world._catalog_item_from_source_id("m523:item:%d" % int(result.item_class_id))
		_result=result
		possible.shuffle()
		_reel=possible.slice(0,5).map(func(row: Array) -> int:return int(row[0]))
		_fusion.clear()
		# The roulette tells the result; without the window it is a line of text.
		if _reel.is_empty() or not is_open():_message("합성 결과: %s [%s]" % [str(result.name),str(SRC.GRADE_NAMES.get(int(result.grade),""))])
	else:_notify(result,"")
	_stage()
	return result

## The merged stone's slot in the Roulette opens its item information.
func _result_info() -> Dictionary:
	if _result.is_empty():return {"ok":false,"handled":false,"code":"domination_no_result"}
	return _reward_info(int(_result.get("item_class_id",0)))

func _clear_result() -> Dictionary:
	_result={}
	_stage()
	return {"ok":true}

## --- 퀘스트 tab ------------------------------------------------------------

func _quest_spec(runtime: Object) -> Dictionary:
	var spec: Dictionary={}
	# Default selection: the first floor of the first tower.
	Quest.turn_week(runtime)
	var board: Array[Dictionary]=runtime.board()
	var floor_ok: bool=false
	for floor: Dictionary in board:
		if int(floor.floor_id)==_floor and int(floor.tower)==_tower:floor_ok=true
	if not floor_ok:
		for floor: Dictionary in board:
			if _tower<0:_tower=int(floor.tower)
			if int(floor.tower)==_tower:
				_floor=int(floor.floor_id)
				break
	var accepted: Dictionary=runtime.state.get("accepted",{})
	var cost: Dictionary=runtime.next_reroll_cost()
	var total: int=(runtime.contract().get("reroll",[]) as Array).size()
	var left: int=maxi(0,total-int(runtime.state.get("rerolls",0)))
	var can_reroll: bool=accepted.is_empty() and not cost.is_empty() and _floor>0
	for state: String in ["Normal","Disabled"]:
		var button: String=P_QUEST+"Nd_List_Quest/Btn_Refresh/"+state+"/"
		spec[button+"Label_Money"]={"role":"source_text","text":_number(int(cost.get("amount",0))) if not cost.is_empty() else "-"}
		spec[button+"Label"]={"role":"source_text","text":"새로 고침(%d)" % left}
		# Authored as the diamond; an adena price shows the adena coin (_fill_quest).
		spec[button+"Sp_Icon"]={"visible":not cost.is_empty()}
	spec[P_QUEST+"Nd_List_Quest/Btn_Refresh"]={"activate":Callable(self,"_reroll")}
	spec[P_QUEST+"Nd_List_Quest/Btn_Refresh/Normal"]={"visible":can_reroll}
	spec[P_QUEST+"Nd_List_Quest/Btn_Refresh/Disabled"]={"visible":not can_reroll}
	_disabled[P_QUEST+"Nd_List_Quest/Btn_Refresh"]=not can_reroll
	# 퀘스트 수락, then 보상 받기 (disabled until the goal is met), then 완 료.
	# Last week's untaken reward comes first; then this week's quest.
	var late: bool=not Quest.carried(runtime).is_empty()
	var claimed: bool=Quest.claimed(runtime) and not late
	var done: bool=Quest.done(runtime) or late
	for state: String in ["Normal","Disabled"]:spec[P_QUEST+"Nd_List_Quest/Btn_Reward/"+state+"/Label"]={"role":"source_text","text":"지난주 보상 받기" if late else "보상 받기"}
	for button: Array in [["Btn_Quest",Callable(self,"_accept"),accepted.is_empty() and not late,_floor>0],["Btn_Reward",Callable(self,"_claim"),late or (not accepted.is_empty() and not claimed),done]]:
		var path: String=P_QUEST+"Nd_List_Quest/"+str(button[0])
		spec[path]={"activate":button[1],"visible":button[2]}
		spec[path+"/Normal"]={"visible":button[3]}
		spec[path+"/Disabled"]={"visible":not button[3]}
		_disabled[path]=not button[3]
	spec[P_QUEST+"Nd_List_Quest/Btn_Complete"]={"visible":claimed}
	var days: int=maxi(1,7-posmod(floori(float(runtime._now()+4*3600)/86400.0)-runtime.week_key(runtime._now()),7))
	spec[P_QUEST+"Nd_List_Quest/Label_Time"]={"role":"source_text","text":"%d일" % days}
	spec[P_QUEST+"Nd_List_Quest/Label_Time_R"]={"visible":false}
	spec[P_QUEST+"Nd_List_Quest/Label_Title"]={"role":"source_text","text":"퀘스트 선택"}
	# Five slots, as the original draws them; the pictures and amounts follow the
	# selected quest (_show_rewards).
	for index: int in range(1,6):
		var slot: String=P_QUEST+"Nd_List_Reward/Quest_Slot_Set/Slot_%d/" % index
		spec[slot+"Sp_SlotBg"]={"visible":true}
		spec[slot+"Text_Amount"]={"role":"source_text","visible":false,"text":""}
		# A tap on a reward opens its original item information popup. This bespoke
		# scene binding bypasses NamedTree: these slots belong to the feature
		# router, never to bag transfers.
		spec[slot+"Btn"]={"activate":Callable(self,"_reward_pressed").bind(index-1),"route_feature_slot":true}
	return spec

func _reward_pressed(index: int) -> Dictionary:
	var rewards: Array=_selected_rewards(_runtime())
	return _reward_info(int(rewards[index].get("item_class_id",0))) if index<rewards.size() else {"ok":true,"empty_slot":true}

func _reward_info(item_class_id: int) -> Dictionary:
	return preload("res://scripts/ui/original_ui/source_reward_item_info.gd").toggle(_hud.get_ref() if _hud!=null else null,item_class_id)

func _selected_rewards(runtime: Object) -> Array:
	for floor: Dictionary in runtime.board():
		if int(floor.floor_id)!=_floor:continue
		for slot: Dictionary in floor.slots:
			if int(slot.slot)==_quest_slot:return slot.quest.get("rewards",[])
	return []

func _fill_quest(root: Node2D, out: Dictionary, runtime: Object) -> Dictionary:
	var board: Array[Dictionary]=runtime.board()
	var c: Dictionary=runtime.contract()
	if board.is_empty():return {"ok":true,"floors":0}
	var towers: Array[int]=[]
	for floor: Dictionary in board:
		if int(floor.tower) not in towers:towers.append(int(floor.tower))
	if _tower not in towers:_tower=towers[0]
	var floors: Array[Dictionary]=[]
	for floor: Dictionary in board:
		# The top floor stands on top.
		if int(floor.tower)==_tower:floors.push_front(floor)
	var selected: Dictionary={}
	for floor: Dictionary in floors:
		if int(floor.floor_id)==_floor:selected=floor
	if selected.is_empty():
		selected=floors[-1]
		_floor=int(selected.floor_id)
	var accepted: Dictionary=runtime.state.get("accepted",{})
	if not accepted.is_empty() and int(accepted.floor_id)==_floor:_quest_slot=int(accepted.slot)
	var lists: Dictionary={"Nd_List_Tower/ListView_Tower":[],"Nd_List_Floor/ListView_Floor":[],"Nd_List_Quest/ListView_Quest":[]}
	var placed: Dictionary={}
	for list_suffix: String in lists:
		var list: Dictionary=_locate(root,out,"Nd_Quest/"+list_suffix)
		if not list.get("ok",false):return list
		var node: Node2D=list.player.source_nodes.get(list.offset)
		var content: Variant=(node.get_meta("source_list_content") if node.has_meta("source_list_content") else null) if is_instance_valid(node) else null
		if not content is Node2D:return _fail("source_domination_list_content_missing")
		var size: Vector2=_list_size(out,_pack,TAB_QUEST,"Nd_Quest/"+list_suffix)
		var rows: Array[Dictionary]=[]
		match list_suffix:
			"Nd_List_Tower/ListView_Tower":
				for tower: int in towers:
					var on: bool=tower==_tower
					var name: String=str(c.towers.get(tower,{}).get("name",""))
					rows.append({"member":ROW_TOWER,"spec":{"Panel/Btn_Normal":{"visible":not on,"activate":Callable(self,"_select_tower").bind(tower)},"Panel/Btn_Pressed":{"visible":on,"activate":Callable(self,"_select_tower").bind(tower)},"Btn_Normal/Label":{"role":"source_text","text":name},"Btn_Pressed/Label":{"role":"source_text","text":name},"Panel/Sp_New":{"visible":false}}})
			"Nd_List_Floor/ListView_Floor":
				for floor: Dictionary in floors:
					var done: bool=not accepted.is_empty() and int(accepted.floor_id)==int(floor.floor_id)
					rows.append({"member":ROW_FLOOR,"floor_id":int(floor.floor_id),"spec":{"Panel/Label_Number":{"role":"source_text","text":"%d층" % int(floor.floor)},"Panel/Btn_Select":{"activate":Callable(self,"_select_floor").bind(int(floor.floor_id))},"Panel/Sp_New":{"visible":done}}})
			"Nd_List_Quest/ListView_Quest":
				rows=_quest_row_specs(runtime,selected)
		for index: int in range(rows.size()):
			var row_out: Dictionary={}
			var built: Dictionary=_scene_of(str(rows[index].member),rows[index].spec,row_out)
			if not built.get("ok",false):return built
			_add_row(content,str(rows[index].member),built.scene,index,size,3.0)
			rows[index].merge({"scene":built.scene,"out":row_out})
		placed[list_suffix]=rows.size()
		if list_suffix.ends_with("ListView_Floor"):_floor_rows=rows
		elif list_suffix.ends_with("ListView_Quest"):_quest_rows=rows
	_mark_rows()
	for state: String in ["Normal","Disabled"]:
		var coin: Dictionary=_locate(root,out,"Btn_Refresh/"+state+"/Sp_Icon")
		if int(runtime.next_reroll_cost().get("currency_id",0))==1 and coin.get("ok",false):
			_show_coin(coin.player.source_nodes.get(coin.offset))
	return {"ok":true,"towers":towers.size(),"floors":floors.size(),"rows":placed,"floor_id":_floor,"slot":_quest_slot,"reward_pictures":_show_rewards(root,out)}

const ADENA_ICON={"path":"Com_Icn_Adena.png","plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1}

## Swaps the authored diamond for the adena coin of the same atlas, as the
## teleport window does (source_main_teleport_window._price_icon).
func _show_coin(node: Variant) -> void:
	var sprite: Variant=node.get_meta("source_sprite") if node is Node2D and node.has_meta("source_sprite") else null
	var icon: Texture2D=_pack.texture(ADENA_ICON,true)
	if not sprite is Sprite2D or icon==null:return
	sprite.texture=icon
	sprite.position.y=-icon.get_height()
	(node.get_meta("source_origin") as Node2D).position=Vector2(-0.5*icon.get_width(),0.5*icon.get_height())

## The three quests of a floor; a goal shows its count as "( 0/180 )".
func _quest_row_specs(runtime: Object, floor: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary]=[]
	var accepted: Dictionary=runtime.state.get("accepted",{})
	for slot: Dictionary in floor.slots:
		var quest: Dictionary=slot.quest
		var is_accepted: bool=not accepted.is_empty() and int(accepted.quest_id)==int(quest.get("quest_id",-1)) and int(accepted.floor_id)==int(floor.floor_id)
		var claimed: bool=is_accepted and Quest.claimed(runtime)
		var row_spec: Dictionary={"Panel/Nd_Normal":{"visible":accepted.is_empty() or (is_accepted and not claimed)},"Panel/Nd_Disabled":{"visible":not accepted.is_empty() and not is_accepted},"Panel/Nd_Complete":{"visible":claimed},
			"Nd_Disabled/Label_Fail":{"visible":false},"Nd_Complete/Label_Complete":{"visible":claimed},"Panel/Nd_CheckBox":{"visible":true},
			"Nd_CheckBox/Fx_DominationStone_Quest_CheckBox":{"visible":is_accepted},"Panel/Btn_Select":{"activate":Callable(self,"_select_quest").bind(int(slot.slot))}}
		for state: String in ["Nd_Normal","Nd_Disabled","Nd_Complete"]:
			row_spec["Panel/"+state+"/Label"]={"role":"source_text","text":str(quest.get("title",""))}
			row_spec["Panel/"+state+"/Label_Amount"]={"role":"source_text","text":_goal_text(quest,Quest.progress(runtime) if is_accepted else 0)}
		rows.append({"member":ROW_QUEST,"spec":row_spec,"slot":int(slot.slot)})
	return rows

static func _goal_text(quest: Dictionary, count: int) -> String:
	return " · ".join(quest.get("goals",[]).map(func(goal: Dictionary) -> String:return "%s ( %d/%d )" % [str(goal.text),mini(count,int(goal.amount)),int(goal.amount)]))

## The original selection of the rows: a floor runs its Select_Loop clip, a
## quest stands at the end of its Click clip, the others at Normal.
func _mark_rows() -> void:
	for row: Dictionary in _floor_rows:
		if int(row.floor_id)==_floor:row.scene.play("Select_Loop",true)
		else:row.scene.play("Normal",false)
	for row: Dictionary in _quest_rows:row.scene.seek_frame(50.0 if int(row.slot)==_quest_slot else 5.0)

## Pictures and amounts of the selected quest's rewards.
func _show_rewards(root: Node2D, out: Dictionary) -> int:
	var world: Object=_world.get_ref()
	var rewards: Array=_selected_rewards(_runtime())
	var pictures: int=0
	for index: int in 5:
		var slot: String="Quest_Slot_Set/Slot_%d/" % (index+1)
		var icon: Dictionary=_locate(root,out,slot+"Sp_IconSample")
		var amount: Dictionary=_locate(root,out,slot+"Text_Amount")
		var used: bool=index<rewards.size()
		if icon.get("ok",false):
			icon.player.set_bound_visible(icon.offset,false)
			if used and _picture(icon.player,icon.offset,world._catalog_item_from_source_id("m523:item:%d" % int(rewards[index].item_class_id))):pictures+=1
		if amount.get("ok",false):
			amount.player.set_bound_text(amount.offset,_number(int(rewards[index].amount)) if used else "")
			amount.player.set_bound_visible(amount.offset,used)
	return pictures

func _select_tower(tower: int) -> Dictionary:
	_tower=tower
	_floor=-1
	_stage()
	return {"ok":true,"tower":tower}

## A floor changes the marks, the three quest rows and the rewards.
func _select_floor(floor_id: int) -> Dictionary:
	if floor_id==_floor and is_open():return {"ok":true,"floor_id":floor_id}
	_floor=floor_id
	var runtime: Object=_runtime()
	var list: Dictionary=_locate(_scene,_last_out,"Nd_Quest/Nd_List_Quest/ListView_Quest") if is_open() else {}
	var node: Variant=list.player.source_nodes.get(list.offset) if list.get("ok",false) else null
	var content: Variant=node.get_meta("source_list_content") if is_instance_valid(node) and node.has_meta("source_list_content") else null
	var rows: Array[Dictionary]=[]
	for floor: Dictionary in runtime.board() if content is Node2D else []:
		if int(floor.floor_id)==floor_id:rows=_quest_row_specs(runtime,floor)
	if rows.is_empty():
		_stage()
		return {"ok":true,"floor_id":floor_id}
	for row: Dictionary in _quest_rows:
		row.scene.hide()
		row.scene.queue_free()
	_quest_rows=[]
	var accepted: Dictionary=runtime.state.get("accepted",{})
	if not accepted.is_empty() and int(accepted.floor_id)==floor_id:_quest_slot=int(accepted.slot)
	var size: Vector2=_list_size(_last_out,_pack,TAB_QUEST,"Nd_Quest/Nd_List_Quest/ListView_Quest")
	for index: int in rows.size():
		var row_out: Dictionary={}
		var built: Dictionary=_scene_of(ROW_QUEST,rows[index].spec,row_out)
		if not built.get("ok",false):return built
		_add_row(content,ROW_QUEST,built.scene,index,size,3.0)
		rows[index].merge({"scene":built.scene,"out":row_out})
	_quest_rows=rows
	_mark_rows()
	_show_rewards(_scene,_last_out)
	return {"ok":true,"floor_id":floor_id}

func _select_quest(slot: int) -> Dictionary:
	_quest_slot=slot
	if not is_open() or _quest_rows.is_empty():
		_stage()
		return {"ok":true,"slot":slot}
	_mark_rows()
	_show_rewards(_scene,_last_out)
	return {"ok":true,"slot":slot}

## The accepted quest counted while its tab is open: its count, and 보상 받기
## once the goal is met.
func quest_progressed() -> void:
	if not is_open() or _tab!="quest":return
	var runtime: Object=_runtime()
	var accepted: Dictionary=runtime.state.get("accepted",{})
	for row: Dictionary in _quest_rows if int(accepted.get("floor_id",-1))==_floor else []:
		if int(row.slot)!=int(accepted.slot):continue
		var label: Dictionary=_locate(row.scene,row.out,"Panel/Nd_Normal/Label_Amount")
		if label.get("ok",false):label.player.set_bound_text(label.offset,_goal_text(Quest.accepted(runtime),Quest.progress(runtime)))
	var path: String=P_QUEST+"Nd_List_Quest/Btn_Reward"
	if not Quest.done(runtime) or not bool(_disabled.get(path,false)):return
	_disabled[path]=false
	var button: Dictionary=_locate(_scene,_last_out,"Nd_List_Quest/Btn_Reward")
	var node: Variant=button.player.source_nodes.get(button.offset) if button.get("ok",false) else null
	if is_instance_valid(node) and node.has_meta("source_button"):node.get_meta("source_button").set_source_state("normal")
	for state: String in ["Normal","Disabled"]:
		var shown: Dictionary=_locate(_scene,_last_out,"Nd_List_Quest/Btn_Reward/"+state)
		if shown.get("ok",false):shown.player.set_bound_visible(shown.offset,state=="Normal")

## 보상 받기: the runtime grants the original reward items and saves the claim.
func _claim() -> Dictionary:
	var runtime: Object=_runtime()
	var result: Dictionary=Quest.claim(runtime) if runtime!=null else {"ok":false}
	_notify(result,"%s 보상을 받았습니다" % str(result.get("title","")))
	_stage()
	return result

func _reroll() -> Dictionary:
	var runtime: Object=_runtime()
	var result: Dictionary=runtime.reroll(_floor) if runtime!=null else {"ok":false}
	_notify(result,"퀘스트 새로고침")
	_stage()
	return result

func _accept() -> Dictionary:
	var runtime: Object=_runtime()
	var result: Dictionary=runtime.accept(_floor,_quest_slot) if runtime!=null else {"ok":false}
	if result.get("ok",false):_message("퀘스트 수락: %s" % str(result.get("title","")))
	else:_notify(result,"")
	_stage()
	return result

static func _number(value: int) -> String:
	var digits: String=str(absi(value))
	var parts: PackedStringArray=[]
	while digits.length()>3:
		parts.insert(0,digits.right(3))
		digits=digits.left(digits.length()-3)
	parts.insert(0,digits)
	return ("-" if value<0 else "")+",".join(parts)

## --- Help, menu tile, shared ---------------------------------------------

func _open_help() -> Dictionary:
	_help_page=0
	return _stage_help()

func _stage_help() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if parent==null:return _fail("source_domination_window_host_unavailable")
	var spec: Dictionary={"Nd/Btn_Left":{"activate":Callable(self,"_help_step").bind(-1)},"Nd/Btn_Right":{"activate":Callable(self,"_help_step").bind(1)}}
	for page: int in range(HELP_PAGES):spec["Nd/Nd_Page/Panel_%d" % (page+1)]={"visible":page==_help_page}
	var built: Dictionary=_scene_of(HELP,spec,{})
	if not built.get("ok",false):return built
	_close_help()
	_help=built.scene
	_help.position=Vector2(600.0,-337.5)
	_help.z_index=160
	parent.add_child(_help)
	return {"ok":true,"help_page":_help_page+1}

func _help_step(delta: int) -> Dictionary:
	_help_page+=delta
	if _help_page<0 or _help_page>=HELP_PAGES:
		_close_help()
		return {"ok":true,"help_closed":true}
	return _stage_help()

func _close_help() -> void:
	if is_instance_valid(_help) and not _help.is_queued_for_deletion():
		_help.hide()
		_help.queue_free()
	_help=null

## The original MainMenu_DominationStone tile for the existing menu grid.
func menu_tile(activate: Callable) -> Dictionary:
	if _pack==null or not _pack.manifest.get("scenes",{}).has(MENU_TILE):return _fail("source_domination_menu_tile_missing")
	return _scene_of(MENU_TILE,{"Panel/Button":{"activate":activate},"Panel/Sp_Event":{"visible":false},"Panel/Sp_New":{"visible":false},"Panel/Img_Disabled":{"visible":false}},{})

func _select_tab(tab: String) -> Dictionary:
	var old: String=_tab
	_tab=tab
	_close_help()
	_choosing=-1
	var staged: Dictionary=_stage()
	if not staged.ok:
		_tab=old
		_stage()
		return staged
	if old=="dismantle" and tab!=old:_reset_materials()
	# The result is saved: leaving the tab is its 확인.
	if tab!="fusion":
		_result={}
		_reel=[]
	if tab=="dismantle":_fusion.clear()
	return {"ok":true,"tab":tab}

## The original Tab_Dismantle shares its inventory, grade controls and
## Fusion_Slot project with fusion. Never share the pending transaction.
func _dismantle() -> Dictionary:
	if not _dismantle_pack():
		_message("지금은 지배석을 분해할 수 없습니다")
		return {"ok":false,"error":"domination_dismantle_pack_missing"}
	return _select_tab("dismantle")

## Read on the first press of the tab and kept until the window closes.
func _dismantle_pack() -> bool:
	if _pack.manifest.scenes.has(TAB_DISMANTLE) and _pack.manifest.scenes.has(DISMANTLE_BOX):return true
	var wider: RefCounted=ExtendedPack.over(_pack,DISMANTLE_SPANS,DISMANTLE_FILES,{ALL:_all_with_dismantle()})
	if wider==null:return false
	_narrow_pack=_pack
	_pack=wider
	return true

func _all_with_dismantle() -> Dictionary:
	var record: Dictionary=_pack.scene(ALL)
	if not Scene._node_at_offset(record.get("nodeTree",{}),TAB_DISMANTLE_NODE).is_empty():return record
	var children: Array=record.nodeTree.children
	for at: int in children.size():
		if int(children[at]._offset)!=TAB_FUSION_NODE:continue
		var node: Dictionary=children[at].duplicate(true)
		node._offset=TAB_DISMANTLE_NODE
		node.options.fileName=TAB_DISMANTLE.trim_prefix("UI/")
		node.options.nodeOptions.name="DominationStone_Tab_Dismantle"
		node.options.nodeOptions.visible=0
		children.insert(at+1,node)
		if record.has("_selected_source_offsets"):record._selected_source_offsets.append(TAB_DISMANTLE_NODE)
		break
	return record

func _reset_materials() -> void:
	_materials.clear()
	_pending=""
	_received=0

func _dismantle_spec(runtime: Object) -> Dictionary:
	var spec: Dictionary={}
	var box: String=P_DISMANTLE+"DominationStone_DismantleBox/Nd_Dismantle/Nd_Dismantle_Slot/"
	var quote: Dictionary=Dismantle.quote(runtime,_materials)
	var can_start: bool=quote.ok and not _busy
	var amount: int=int(quote.get("amount",_received))
	for i: int in range(Dismantle.DISMANTLE_MAX+1):
		var reward: bool=i==Dismantle.DISMANTLE_MAX
		var slot: String=box+DISMANTLE_SLOT+("Item" if reward else "0%d"%(i+1))+"/Nd_Slot/"
		var used: bool=amount>0 if reward else i<_materials.size()
		spec[slot+"Common_Slot/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		spec[slot+"Common_Slot/Sp_SlotBg"]={"visible":used}
		spec[slot+"Common_Slot/Btn"]={"activate":Callable(self,"_reward_info").bind(Dismantle.FRAGMENT_ID) if reward else Callable(self,"_remove_material").bind(i)}
		spec[slot+"Panel_Shining"]={"visible":used}
		spec[slot+"Nd_Fx"]={"visible":used}
	if amount>0:
		spec[box+"Label_Title"]={"role":"source_text","text":("획득 %d" if _received>0 else "확정 획득 %d")%amount}
	for key: String in GRADE_CHECKS:
		var grade: int=GRADE_CHECKS[key]
		var on: bool=_material_grades.has(grade)
		var path: String=P_DISMANTLE+"Nd_GradeButton/"+key+"/"
		spec[path+"Btn_On"]={"visible":on,"activate":Callable(self,"_material_grade").bind(grade)}
		spec[path+"Btn_Off"]={"visible":not on,"activate":Callable(self,"_material_grade").bind(grade)}
		spec[path+"Sp_Light"]={"visible":on}
	var controls: Dictionary={
		"Btn_Registration":[_bulk_materials,not _material_grades.is_empty() and _materials.size()<Dismantle.DISMANTLE_MAX],
		"Btn_Cancelation":[_clear_materials,not _materials.is_empty()],
		"Nd_Btn_Dismantle/Btn_Dismantle":[_commit_materials,can_start]}
	for path: String in controls:
		var active: bool=controls[path][1]
		# Cocos displaystate changes the artwork only. Do not dispatch a
		# transaction from an empty or disabled control.
		spec[P_DISMANTLE+path]={"activate":controls[path][0] if active else _ignore}
		spec[P_DISMANTLE+path+"/Normal"]={"visible":active}
		spec[P_DISMANTLE+path+"/Disabled"]={"visible":not active}
		_disabled[P_DISMANTLE+path]=not active
	_inventory_spec(runtime,spec,P_DISMANTLE+"DominationStone_Inventory/Nd_Inventory/")
	return spec

func _fill_dismantle(root: Node2D, out: Dictionary, runtime: Object) -> Dictionary:
	var inv: Dictionary=_fill_inventory(root,out)
	if not inv.get("mounted",false):return _fail("domination_dismantle_inventory_missing")
	var pictures: int=0
	var box: String=P_DISMANTLE+"DominationStone_DismantleBox"
	var prefix: String=box+"/Nd_Dismantle/Nd_Dismantle_Slot/"+DISMANTLE_SLOT
	var preview: bool=_received>0 or not _materials.is_empty()
	for i: int in range(_materials.size()+int(preview)):
		var reward: bool=i==_materials.size()
		var key: String=prefix+("Item" if reward else "0%d"%(i+1))
		var icon: Dictionary=_locate(root,out,key+"/Nd_Slot/Common_Slot/Sp_IconSample")
		var record: Dictionary=_world.get_ref()._catalog_item_from_source_id("m523:item:%d"%Dismantle.FRAGMENT_ID) if reward else runtime._record_of(_materials[i])
		if icon.get("ok",false) and _picture(icon.player,icon.offset,record):pictures+=1
		_stone_clip(root,out,key,"Fx_Registration")
	var clip: String="Active" if _received>0 else "Equip"
	var played: bool=_stone_clip(root,out,box,clip)
	return {"ok":true,"registered":_materials.size(),"pictures":pictures,"inventory":inv,
		"received":_received,"clip":clip if played else ""}

func _stone_clip(root: Node2D, out: Dictionary, key: String, clip: String) -> bool:
	var at: Dictionary=_locate(root,out,key)
	if not at.ok:return false
	var holder: Node=at.player.source_nodes.get(at.offset)
	if holder==null or not holder.has_meta("source_project_player"):return false
	return holder.get_meta("source_project_player").play(clip,false).get("ok",false)

func _material_pressed(stone: Dictionary) -> Dictionary:
	var id: String=stone.instance_id
	var result: Dictionary=Dismantle.quote(_runtime(),[id])
	if not result.ok:
		_pending=""
		_notify(result,"")
		return result
	elif id in _materials:return _remove_material(_materials.find(id))
	elif _materials.size()>=Dismantle.DISMANTLE_MAX:
		_message("분해 슬롯이 가득 찼습니다")
		return {"ok":false,"error":"full"}
	elif _pending!=id:
		_pending=id
		_received=0
		_message("한 번 더 누르면 분해 재료로 등록됩니다")
		return {"ok":true,"pending":id}
	else:
		_pending=""
		_materials.append(id)
	_inventory_scroller.keep()
	_stage()
	return result

func _material_grade(grade: int) -> Dictionary:
	if _material_grades.has(grade):_material_grades.erase(grade)
	else:_material_grades[grade]=true
	_pending=""
	return _stage()

func _bulk_materials() -> Dictionary:
	var runtime: Object=_runtime()
	var before: int=_materials.size()
	_pending=""
	for stone: Dictionary in _inventory_stones:
		if _materials.size()>=Dismantle.DISMANTLE_MAX:break
		if not _material_grades.has(int(stone.info.grade)) or stone.instance_id in _materials:continue
		if Dismantle.quote(runtime,[stone.instance_id]).ok:_materials.append(stone.instance_id)
	if _materials.size()==before:_message("등록할 지배석이 없습니다")
	else:_received=0
	return _stage()

func _remove_material(index: int) -> Dictionary:
	if index<0 or index>=_materials.size():return {"ok":false}
	_materials.remove_at(index)
	_pending=""
	return _stage()

func _clear_materials() -> Dictionary:
	_reset_materials()
	return _stage()

func _commit_materials() -> Dictionary:
	if _busy or _tab!="dismantle" or not is_open() or _materials.is_empty():return {"ok":false}
	_busy=true
	var result: Dictionary=Dismantle.commit(_runtime(),_materials.duplicate())
	if result.ok:
		_reset_materials()
		_received=int(result.amount)
		_message("지배석 파편 (각인) %d개 획득"%_received)
	else:_notify(result,"")
	_busy=false
	_stage()
	return result

func _notify(result: Dictionary, success: String) -> void:
	if result.get("ok",false):
		if not success.is_empty():_message(success)
	else:_message(str(result.get("error","실패")))

func _message(text: String) -> void:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud!=null and hud.has_method("show_message"):hud.call("show_message",text)

func _ignore() -> Dictionary:
	return {"ok":true}

func _ignore_input(_event: InputEvent) -> void:
	pass

func _close_requested() -> Dictionary:
	close()
	closed.emit()
	return {"ok":true,"closed":true}

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}

## Double tap (presentation_skip.gd): the reel of a merge already saved.
func skippable() -> bool:
	return is_open() and _rolling and not _result.is_empty()

func skip_presentation() -> bool:
	return Skip.finish(_scene)
