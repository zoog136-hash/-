extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## 요정 숲 방어전 win rewards on the original Mission_List_ElfDefense_Quest
## row (the quest row of Mission_Dungeon_ElfDefense): Label_1 the quest's
## QuestView title ("요정 숲 방어전 I"), Label_2 its Goal text with the
## progress ("요정 숲 방어전 승리 1회 (0/1)"), the QuestReward items as
## Common_Slot pictures in ListView_ItemSlot, and the authored states
## 진행 중 / 보상 받기 / 완료. The claim is content523.claim_elf_reward as
## before. All twelve rows show in the page's scroll: how many rows the
## client shows at once is not in the data (TWILIGHT choice, 2026-12-22).
const ROW="UI/Mission/Mission_List_ElfDefense_Quest.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const NativeIcons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const Content=preload("res://scripts/content523/content523.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
## The item the claim actually gives (kept substitute, user decision
## 2026-12-08): its picture, name and information popup.
const ITEMS=preload("res://scripts/loot/patch523_item_inventory.gd")
## Common_Slot keeps its button, frame, picture and amount.
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Select","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]

func required_members() -> Array[String]:
	return [ROW,SLOT]

func _root_member() -> String:
	return ROW

## The row's quest (ElfForestDefenseRewardGroup.QuestID) for `win_no`, from
## the existing model: its QuestView title and its goal amount. Read here,
## not added to the model (content523 / elfforest523 key the phone's bakes).
static func quest_view(win_no: int) -> Dictionary:
	for win: Dictionary in Content.models().get("elf",{}).get("wins",[]):
		if int(win.get("win_no",0))!=win_no:continue
		var view: Dictionary=DEF.row("QuestView",int(win.get("quest",0)))
		var title: String=str(DEF.row("DescData_Korean",int(view.get("TitleDescID",0))).get("Description","")).strip_edges()
		var goals: Array=win.get("goals",[])
		return {"title":title,"goal_amount":int(goals[0].get("amount",win_no)) if not goals.is_empty() else win_no}
	return {"title":"","goal_amount":win_no}

## "요정 숲 방어전 승리 1회 (0/1)": the goal text and this week's wins
## against its amount, as the authored "… (0/1)".
static func goal_text(row: Dictionary, week_wins: int) -> String:
	var need: int=maxi(1,int(row.get("goal_amount",row.get("win_no",1))))
	return "%s (%d/%d)" % [str(row.get("goal","")),mini(week_wins,need),need]

## The row's authored state: 완료 once claimed, 보상 받기 when reached, else 진행 중.
static func state_of(row: Dictionary) -> String:
	if bool(row.get("claimed",false)):return "complete"
	return "claim" if bool(row.get("reached",false)) else "progress"

func _row_spec(row: Dictionary, week_wins: int, claim: Callable) -> Dictionary:
	var state: String=state_of(row)
	return {"Label_1":{"role":"source_text","text":str(row.get("title",""))},
		"Label_2":{"role":"source_text","text":goal_text(row,week_wins)},
		"Nd_State/Label_Progress":{"visible":state=="progress"},
		"Nd_State/Label_Complete":{"visible":state=="complete"},
		"Nd_State/Button":{"visible":state=="claim","activate":claim.bind(int(row.win_no))},
		# The new mark has no rule here; it stays hidden.
		"Sp_New":{"visible":false}}

func _slot_spec(reward: Dictionary) -> Dictionary:
	var spec: Dictionary={"Sp_IconSample":{"role":"source_asset_slot","visible":false},
		"Text_Amount":{"role":"source_text","text":str(int(reward.get("amount",0))),"visible":int(reward.get("amount",0))>1},
		# A tap opens the item's original information popup, as quest rewards do.
		"Btn":{"activate":Callable(self,"_open_item_info").bind(
			ITEMS.kept_id(int(reward.get("class_id",0))))}}
	for name: String in SLOT_EXCLUDED:spec[name]={"exclude":true}
	return spec

## One row scene with its reward slots; {ok, scene, button, origin, size}.
func row_scene(source_row: Dictionary, week_wins: int, claim: Callable) -> Dictionary:
	var row: Dictionary=source_row.duplicate()
	row.merge(quest_view(int(row.get("win_no",0))))
	var out: Dictionary={}
	var built: Dictionary=_scene_of(ROW,_row_spec(row,week_wins,claim),out)
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	var slots: Array=[]
	var rewards: Array=row.get("rewards",[])
	for reward: Dictionary in rewards:slots.append({"member":SLOT,"spec":_slot_spec(reward)})
	var placed: Dictionary=_fill_list(scene,out,"ListView_ItemSlot",slots,NAN,true)
	if not placed.get("ok",false):
		scene.free()
		return placed
	var unpictured: Array=[]
	for index: int in range(rewards.size()):
		var icon: Dictionary=_locate(placed.scenes[index],placed.outs[index],"Sp_IconSample")
		var id: int=ITEMS.kept_id(int(rewards[index].get("class_id",0)))
		var shown: bool=icon.get("ok",false) and id>0 and NativeIcons.show_item(icon.player,icon.offset,SourceImages.describe_item_class(id,Content._item_name(id)),hud())
		if not shown:unpictured.append("%s ×%d" % [Content._item_name(id),int(rewards[index].get("amount",0))])
	# TWILIGHT text (2026-12-22): a reward whose picture the pack does not
	# serve (a TestItem has its icon withheld) would leave an empty frame.
	# Label_1 then names the item as the old button did, in place of the
	# title (the goal line keeps the win count).
	if not unpictured.is_empty():
		var title: Dictionary=_locate(scene,out,"Label_1")
		if title.get("ok",false):title.player.set_bound_text(title.offset,", ".join(unpictured))
	var inputs: Array=[]
	for index: int in range(rewards.size()):
		var slot_button: Dictionary=_locate(placed.scenes[index],placed.outs[index],"Btn")
		var slot_node: Variant=slot_button.player.source_nodes.get(slot_button.offset) if slot_button.get("ok",false) else null
		var slot_source: Variant=slot_node.get_meta("source_button") if is_instance_valid(slot_node) and slot_node.has_meta("source_button") else null
		if is_instance_valid(slot_source) and slot_source.get("_input_area") is Control:inputs.append(slot_source._input_area)
	var target: Dictionary=_locate(scene,out,"Nd_State/Button")
	var node: Variant=target.player.source_nodes.get(target.offset) if target.get("ok",false) else null
	var button: Variant=node.get_meta("source_button") if is_instance_valid(node) and node.has_meta("source_button") else null
	var geometry: Dictionary=_row_geometry(ROW)
	return {"ok":true,"scene":scene,"button":button.get("_input_area") if is_instance_valid(button) else null,"inputs":inputs,"unpictured":unpictured,"origin":geometry.origin,"size":geometry.size}

## `row` as a Control (its child 0 is the original row), null when it cannot
## be built. Its slot buttons call this kit: the caller keeps it alive.
func cell(row: Dictionary, week_wins: int, claim: Callable) -> Control:
	var built: Dictionary=row_scene(row,week_wins,claim)
	if not built.get("ok",false):
		push_warning("elf_reward_rows: row %d not built: %s" % [int(row.get("win_no",0)),str(built).left(300)])
		return null
	var size: Vector2=built.size
	var made:=Control.new()
	made.name="ElfForest523Reward_%d" % int(row.win_no)
	made.custom_minimum_size=size
	made.size=size
	made.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	made.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var scene: Node2D=built.scene
	scene.position=Vector2(-(built.origin as Vector2).x,size.y+(built.origin as Vector2).y)
	made.add_child(scene)
	if built.button is Control:made.set_meta("claim",built.button)
	made.set_meta("slots",built.inputs)
	made.set_meta("unpictured",built.unpictured)
	made.set_meta("state",state_of(row))
	return made

## The twelve rows as Controls for the page's VBox; null when the pack has
## no row (the page keeps its own buttons then).
static func build(controller: Object, hud: Node, rows: Array, week_wins: int, claim: Callable) -> VBoxContainer:
	if not is_instance_valid(controller) or controller.get("_pack")==null or rows.is_empty():return null
	var kit=(load("res://scripts/content523/elf_reward_rows.gd") as Script).new()
	if not kit.configure(controller._pack,hud).get("ok",false):return null
	var list:=VBoxContainer.new()
	list.name="ElfForest523Rewards"
	# The rows' slot buttons call the kit; the list keeps it alive.
	list.set_meta("kit",kit)
	list.alignment=BoxContainer.ALIGNMENT_CENTER
	# The client's list between these rows is not in the data (TWILIGHT gap).
	list.add_theme_constant_override("separation",4)
	for row: Dictionary in rows:
		var made: Control=kit.cell(row,week_wins,claim)
		if made==null:
			list.free()
			return null
		list.add_child(made)
	return list
