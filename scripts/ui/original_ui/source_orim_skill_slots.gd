extends RefCounted
## 오림 skill slots shared by the original 523 Orim screens: the picture, frame
## and level of Hud_Orim_SkillSlot (cards, 확률 and 시너지 popups) and of the
## owned-skill group Hud_Orim_SkillSlotGroup (공격 5 · 유틸리티 3 · 시너지 1).
## A skill is an entry of dungeon_play.orim_status(): {type, level, view} with
## `view` from scripts/orim523/orim523_cards.gd view.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const SLOT="UI/CommonUi/Common_Slot.csb"
## Common_Slot: its background and Sp_IconSample (the picture's slot).
const SLOT_NODES: Array=[15316,15012]
## OrimsTrailSpellType.Name -> [frame node suffix, owned-slot set].
const TYPES={"Attack":["Attack","A_Attack"],"Utility":["Utility","B_Utility"],"Synergy":["Synergy","C_Synergy"]}
const FRAMES: Array[String]=["Attack","Utility","Synergy","Max","Max_Synergy"]
const SETS={"Attack":["Nd_Skill_01","Nd_Skill_02","Nd_Skill_03","Nd_Skill_04","Nd_Skill_05"],"Utility":["Nd_Skill_01","Nd_Skill_02","Nd_Skill_03"],"Synergy":["Nd_Skill"]}
const PANELS={"Attack":"Panel","Utility":"Panel_Orim_SkillSet_B","Synergy":"Panel_Orim_SkillSet_C"}
const PICTURE="Panel_Slot/Common_Slot/Sp_IconSample"

## "Lv.0" .. "Lv.4", "Lv.Max" at the group's last level (the original help
## picture Img_Tooltip_TracesOrim02/03 captions them so).
static func level_text(level: int, at_max: bool) -> String:
	return "Lv.Max" if at_max else "Lv.%d" % level

## The one frame a skill shows: its type's, or the gold / synergy max frame.
static func frame_of(type: String, at_max: bool) -> String:
	if at_max:return "Max_Synergy" if type=="Synergy" else "Max"
	return str(TYPES[type][0]) if TYPES.has(type) else ""

## A variant node that is shown, or left out of the scene: every state change
## builds the scene again, so the others need no nodes.
static func only(on: bool) -> Dictionary:
	return {"visible":true} if on else {"exclude":true}

## Spec of one Hud_Orim_SkillSlot whose key ends with `slot`. `caption` shows
## its own level label; `disabled` darkens the frame (a skill not owned).
static func slot_spec(slot: String, type: String, level: int, at_max: bool, caption: bool, disabled: bool=false) -> Dictionary:
	var spec: Dictionary={}
	var at: String=slot+"/" if not slot.is_empty() else ""
	var frame: String=frame_of(type,at_max)
	for name: String in FRAMES:spec[at+"Panel/Nd_Type/Skill_"+name]=only(name==frame)
	spec[at+"Panel/Nd_Type/Skill_Disabled"]=only(disabled)
	spec[at+"Panel/Panel_Lv"]=only(caption)
	if not caption:return spec
	var label: String="Max" if at_max and type!="Synergy" else frame_of(type,false)
	for name: String in ["Attack","Utility","Synergy","Max"]:
		spec[at+"Panel/Panel_Lv/Label_Level_"+name]={"role":"source_text","text":level_text(level,at_max),"visible":true} if name==label else {"exclude":true}
	return spec

## Spec of Hud_Orim_SkillSlotGroup for the owned skills, in their own order.
## `pictures` receives node suffix -> SpellClass ID.
static func group_spec(skills: Array, pictures: Dictionary) -> Dictionary:
	var spec: Dictionary={}
	var held: Dictionary={}
	for skill: Dictionary in skills:
		if not held.has(str(skill.type)):held[str(skill.type)]=[]
		held[str(skill.type)].append(skill)
	for type: String in SETS:
		var mine: Array=held.get(type,[])
		for index: int in (SETS[type] as Array).size():
			var key: String="Orim_SkillSlot_%s/%s" % [TYPES[type][1],_node_path(type,index)]
			var skill: Dictionary=mine[index] if index<mine.size() else {}
			var view: Dictionary=skill.get("view",{})
			var at_max: bool=bool(view.get("max",false))
			var frame: String="" if skill.is_empty() else frame_of(type,at_max)
			for name: String in FRAMES:
				spec[key+"/Nd_Skill_"+name]=only(name==frame)
				if name==frame:spec[key+"/Nd_Skill_"+name+"/Label_Level"]={"role":"source_text","text":level_text(int(skill.level),at_max)}
			if not skill.is_empty():pictures[key+"/"+PICTURE]=int(view.get("spell",0))
	var synergy: bool=held.has("Synergy")
	spec["Panel_Orim_SkillSet_C/Nd_Skill_Off"]=only(not synergy)
	spec["Panel_Orim_SkillSet_C/Nd_Skill"]=only(synergy)
	return spec

static func _node_path(type: String, index: int) -> String:
	return "%s/%s/Panel_Slot/Orim_SkillSlot/Panel_OrimSlot" % [PANELS[type],SETS[type][index]]

## The authored loops of the mounted group: the glow of each maxed skill and
## the aura of the locked synergy slot.
static func play_group(root: Node2D, out: Dictionary, skills: Array) -> void:
	var counts: Dictionary={}
	for skill: Dictionary in skills:
		var type: String=str(skill.type)
		var index: int=int(counts.get(type,0))
		counts[type]=index+1
		if not SETS.has(type) or index>=(SETS[type] as Array).size() or not bool(skill.get("view",{}).get("max",false)):continue
		var slot: Dictionary=NamedTree.locate(root,out,"Orim_SkillSlot_%s/%s" % [TYPES[type][1],_node_path(type,index)])
		if slot.get("ok",false):slot.player.play("Fx_Max_Synergy_Loop" if type=="Synergy" else "Fx_Max_Loop",true)
	if not counts.has("Synergy"):
		var locked: Dictionary=NamedTree.locate(root,out,"Panel_Orim_SkillSet_C/Nd_Skill_Off")
		if locked.get("ok",false):locked.player.play("Fx_Loop",true)

## Puts SpellClass.IconID's original picture into the slot at `suffix`. One the
## image pack lacks leaves the empty authored slot.
static func show_picture(root: Node2D, out: Dictionary, suffix: String, spell_id: int) -> bool:
	var picture: Dictionary=Images.resolve_consumer("SpellClass",spell_id,"IconID") if spell_id>0 else {}
	if not picture.get("ok",false):return false
	var node: Dictionary=NamedTree.locate(root,out,suffix)
	if not node.get("ok",false) or not node.player.set_bound_source_visual_result(node.offset,picture).get("ok",false):return false
	return node.player.set_bound_visible(node.offset,true).get("ok",false)
