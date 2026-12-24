extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 버프 정보 window: Inventory_Buff_Info_All (frame, the
## 버프 / 디버프 / 발동 마법 tabs, close) over the existing active effects
## (world._combined_active_buffs: skill buffs, timed item buffs, the dragon
## orb). Each effect is one Inventory_Buff_List_Item row: its original
## BuffClass ON icon in the Common_Slot picture (the HUD buff row's own
## Source523SkillImages.describe_buff), the effect name, the item / skill
## description and the remaining time, updated every second while open.
## 디버프 lists the effects on the player now: the player's own status timers
## (스턴 / 사일런스 / 홀드 / 공포 / 중독 / 출혈, player.gd) and the original
## BuffClass effects monsters put on the player (patch523_npc_spells
## .player_buffs, IsGood false: BuffClass DescID name, EffectDescID text, ON
## icon); a good BuffClass effect from there joins the 버프 list. 발동 마법
## lists the worn equipment's invokes the combat runtime rolls
## (patch523_equipment_combat.active, every kind it handles): the invoked
## SpellClass name and icon for a spell invoke, the item name otherwise, the
## original chance. Times follow the runtime every second.
## Learned passives with a visible original BuffClass share the buff list.
## 상세보기 uses the original blue button and tooltip project under each tab.
const SkillImages=preload("res://scripts/ui/source523_skill_buff_images.gd")
const ROOT="UI/FloatingUi/Inventory_Buff_Info_All.csb"
const ROW="UI/FloatingUi/Inventory_Buff_List_Item.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const TOOLTIP="UI/ToolTip/ToolTip_HudType_Buff.csb"
const TEXT_WRAP=preload("res://scripts/ui/original_ui/source_text_wrap.gd")
const DETAIL_LIST="ItemInfo/ListView_SetBuff"
const EquipmentCombat=preload("res://scripts/crafting/patch523_equipment_combat.gd")
const Rows=preload("res://scripts/resources/current523_definition_rows.gd")
## player.gd status timers -> the name the debuff list shows.
const PLAYER_STATUS: Array=[["stun_remaining","스턴"],["silence_remaining","사일런스"],["hold_remaining","홀드"],["fear_remaining","공포"],["poison_remaining","중독"],["bleed_remaining","출혈"]]
## patch523_equipment_combat kinds, in list order -> the content text.
const INVOKE_KINDS: Array=["attack_source_spell","attack_fixed_damage","attack_weapon_scale","defence_flat_reduction","defence_fixed_counter"]
## The empty notices (the authored text is the 버프 one for all three tabs).
const NOTICES={"buff":"","debuff":"적용 중인 디버프가 없습니다.","spell":"발동하는 마법이 없습니다."}

## These are the values already consumed by the running character. Timers,
## icons, and source links are not ability modifiers.
const ITEM_VALUES := {
	"hp_flat":["최대 HP",""], "mp_flat":["최대 MP",""], "def":["AC","",-1.0], "mr":["MR",""],
	"melee_damage":["근거리 대미지",""], "ranged_damage":["원거리 대미지",""],
	"melee_accuracy":["근거리 명중",""], "ranged_accuracy":["원거리 명중",""], "magic_accuracy":["마법 명중",""], "sp":["SP",""],
	"damage_reduction":["대미지 리덕션",""], "pve_damage_reduction":["PVE 대미지 리덕션",""],
	"pvp_damage_reduction":["PVP 대미지 리덕션",""], "pve_damage_reduction_pct":["PVE 대미지 감소","%"],
	"pvp_damage_reduction_pct":["PVP 대미지 감소","%"], "stun_resistance":["스턴 내성","%"],
	"melee_evasion_ignore":["근거리 회피력 무시",""], "ranged_evasion":["원거리 회피력",""],
	"ranged_evasion_ignore":["원거리 회피력 무시",""], "move_speed":["이동 속도","%"], "attack_speed":["공격 속도","%"],
	"cast_speed":["시전 속도","%"], "hp_regen_tick":["HP 회복 (1회)",""], "mp_regen_tick":["MP 회복 (1회)",""],
	"potion_heal_pct":["물약 회복량","%"], "carry":["무게 보너스",""], "xp":["경험치 보너스","%"],
	"ain_saving_pct":["아인하사드 소모 감소","%"], "source_npc_adena_drop_pct":["아데나 획득량","%"],
}
const SKILL_VALUES := {
	"hp":["최대 HP",""], "mp":["최대 MP",""], "hpPct":["최대 HP","%",100.0], "mpPct":["최대 MP","%",100.0],
	"referenceArmor":["AC",""], "def":["AC","",-1.0], "mr":["MR",""], "dg":["근거리 회피력",""], "er":["원거리 회피력",""], "sp":["SP",""],
	"meleeDamage":["근거리 대미지",""], "rangedDamage":["원거리 대미지",""],
	"meleeHit":["근거리 명중",""], "rangedHit":["원거리 명중",""], "magicHit":["마법 명중",""],
	"meleeCrit":["근거리 치명타","%"], "rangedCrit":["원거리 치명타","%"], "magicCrit":["마법 치명타","%"], "meleeCritDamage":["근거리 치명타 대미지",""],
	"attackSpeed":["공격 속도","%"], "castSpeed":["시전 속도","%"],
	"potionPct":["물약 회복량","%"], "potionFlat":["물약 회복량",""], "xpBonus":["경험치 보너스","%"],
	"magicDamage":["마법 대미지",""], "damageReduction":["대미지 리덕션",""], "pveDamageReduction":["PVE 대미지 리덕션",""], "weight":["무게 보너스",""],
	"stunResistance":["스턴 내성","%"], 
	"receivedMeleeReductionPct":["근거리 대미지 감소","%"], "receivedRangedReductionPct":["원거리 대미지 감소","%"],
	"dualPotionPct":["물약 2개 사용 확률","%"], "potionCooldownPct":["물약 쿨타임 감소","%"], "mpRegenOverWeightPct":["과무게 MP 회복","%"],
	"pvpDamageReduction":["PVP 대미지 리덕션",""], "pvpDamageReductionPct":["PVP 대미지 감소","%"],
	"pvpDg":["PVP 근거리 회피력",""], "pvpEr":["PVP 원거리 회피력",""],
	"receivedReductionPct":["대미지 감소","%"], "receivedPveReductionPct":["PVE 대미지 감소","%"],
	"holdResistance":["홀드 내성","%"], "fearResistance":["공포 내성","%"], "silenceResistance":["침묵 내성","%"], "poisonResistance":["독 내성","%"],
	"stunAccuracy":["스턴 적중","%"], "reductionIgnore":["대미지 리덕션 무시",""], "rangedReductionIgnore":["원거리 대미지 리덕션 무시",""],
	"reductionIgnorePct":["대미지 감소 무시","%"], "meleeReductionIgnorePct":["근거리 대미지 감소 무시","%"],
	"rangedCritDamage":["원거리 치명타 대미지",""],
	"finalBlowChance":["결정타 확률","%"], "finalBlowScale":["결정타 증폭","%"], "undeadDamageMax":["언데드 추가 대미지",""],
	"regenHp":["HP 회복 (1회)",""], "regenHpAbsolute":["HP 절대 회복 (1회)",""], "regenMp":["MP 회복 (1회)",""], "attackDrainHp":["공격 시 HP 흡수",""],
}
const NPC_VALUES := {
	"ArmorClassBonus":["AC","",-1.0], "MagicResist":["MR",""], "MeleeHit":["근거리 명중",""],
	"RangeHit":["원거리 명중",""], "MagicHit":["마법 명중",""], "DamageReduction":["대미지 리덕션",""],
}
## tab -> [pressed button, released button, list node]
const TABS={"buff":["Btn_BuffInfo_On","Btn_BuffInfo_Off","Nd_Tab_Buff"],"debuff":["Btn_DebuffInfo_On","Btn_DebuffInfo_Off","Nd_Tab_Debuff"],"spell":["Btn_SpellInfo_On","Btn_SpellInfo_Off","Nd_Tab_Spell"]}
## Common_Slot keeps its button, frame and picture.
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Text_Amount","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
var tab: String="buff"
var _times: Array=[]
var _shown_keys: Array=[]
var _timer: Timer
var _selected: String=""
var _selection_marks: Dictionary={}
var _detail_open: bool=false

func required_members() -> Array[String]:
	return [ROOT,ROW,SLOT]

func _root_member() -> String:
	return ROOT

## Inventory_Buff_Info_All_Layout sits at (191.3, 345) in FloatingUiScene.
func _root_position() -> Vector2:
	return Vector2(191.3,-345.0)

func open(parent: Node, selected: String="") -> Dictionary:
	if not world() is Object or not world().has_method("_combined_active_buffs"):return _fail("source_buff_window_runtime_unavailable")
	tab="buff"
	_selected=selected
	_detail_open=false
	return open_window(parent)

func _buffs() -> Dictionary:
	var owner: Object=world()
	var buffs: Variant=owner.call("_combined_active_buffs") if owner!=null and owner.has_method("_combined_active_buffs") else {}
	var result: Dictionary=(buffs as Dictionary).duplicate() if buffs is Dictionary else {}
	for row: Dictionary in _source_effects(true):result[row.key]=row.effect
	var receiver: Object=hud()
	if receiver!=null and receiver.has_method("passive_buff_rows"):result.merge(receiver.call("passive_buff_rows"))
	return result

## The rows of `kind` (buff / debuff / spell): key -> effect dictionary with
## remaining (seconds, -1 none), desc, and source_buff_class / source_spell_class
## when the original row is known.
func rows_of(kind: String) -> Dictionary:
	if kind=="buff":return _buffs()
	var result: Dictionary={}
	if kind=="debuff":
		var player: Object=world().get("player") if world()!=null else null
		if is_instance_valid(player):
			for status: Array in PLAYER_STATUS:
				var left: float=float(player.get(str(status[0])) if player.get(str(status[0]))!=null else 0.0)
				if left>0.0:result[str(status[1])]={"remaining":left,"desc":"","player_status":str(status[0])}
		for row: Dictionary in _source_effects(false):result[row.key]=row.effect
	elif kind=="spell":
		for row: Dictionary in _invokes():result[row.key]=row.effect
	return result

## Original BuffClass effects monsters put on the player (good or not).
func _source_effects(good: bool) -> Array:
	var owner: Object=world()
	var service: Variant=owner.get("patch523_npc_spells") if owner!=null else null
	if not service is Object or not (service as Object).get("player_buffs") is Dictionary:return []
	var found: Array=[]
	var buffs: Dictionary=(service as Object).get("player_buffs")
	for id: Variant in buffs:
		var buff: Variant=buffs[id]
		if not buff is Dictionary:continue
		var source: Dictionary=(service as Object).catalog.row("BuffClass",int(id))
		if source.is_empty() or bool(source.get("IsGood",false))!=good or source.get("IsShownBuffIcon",true)==false or source.get("IsHide",false)==true:continue
		var title: String=desc(int(source.get("DescID",0)))
		if title.is_empty():title=str(source.get("Name",id))
		var key: String=title
		if found.any(func(r: Dictionary) -> bool: return r.key==key):key="%s #%d" % [title,int(id)]
		found.append({"key":key,"effect":{"remaining":float((buff as Dictionary).get("remaining",0.0)),"desc":desc(int(source.get("EffectDescID",0))),"source_buff_class":source,"source_snapshot":"patch523","buff_id":int(id),"npc_values":buff.get("values",{})}})
	return found

## The worn equipment's invokes the combat runtime rolls.
func _invokes() -> Array:
	var owner: Object=world()
	if owner==null or not owner.get("equipped_items") is Dictionary or owner.get("patch523_equipment")==null or not owner.has_method("_physical_enhancement_record"):return []
	var found: Array=[]
	for kind: String in INVOKE_KINDS:
		for effect: Dictionary in EquipmentCombat.active(owner,kind):
			var option: Dictionary=effect.get("option",{})
			var chance: String="%s%%" % String.num(float(effect.get("probability",0))/10000.0,2).trim_suffix(".00")
			var title: String=str(effect.get("item_name",""))
			var text: String=""
			var spell: Dictionary={}
			match kind:
				"attack_source_spell":
					spell=Rows.row("SpellClass",int(option.get("Param1",0)))
					var spell_name: String=desc(int(spell.get("DescID",0)))
					if not spell_name.is_empty():title=spell_name
					text="%s · 공격 시 %s" % [str(effect.get("item_name","")),chance]
				"attack_fixed_damage":text="공격 시 %s · 추가 대미지 %d" % [chance,int(option.get("Param1",0))]
				"attack_weapon_scale":text="공격 시 %s · 무기 대미지 %s%%" % [chance,String.num(float(option.get("Param1",0))/10000.0,1).trim_suffix(".0")]
				"defence_flat_reduction":text="피격 시 %s · 대미지 감소 %d" % [chance,int(option.get("Param1",0))]
				"defence_fixed_counter":text="피격 시 %s · 반격" % chance
			var key: String=title
			var n: int=2
			while found.any(func(r: Dictionary) -> bool: return r.key==key):
				key="%s (%d)" % [title,n]
				n+=1
			var row: Dictionary={"remaining":-1.0,"desc":text,"invoke_kind":kind,"option_id":int(option.get("ID",0)),"instance_id":str(effect.get("instance_id",""))}
			if not spell.is_empty():row["source_spell_class"]=spell
			found.append({"key":key,"effect":row})
	return found

static func desc(id: int) -> String:
	if id<=0:return ""
	var rows: Array[Dictionary]=Rows.related("DescData_Korean","ID",id)
	return str(rows[-1].get("Description","")).replace("\r\n","\n") if not rows.is_empty() else ""

static func remaining_text(seconds: float) -> String:
	var total: int=maxi(0,int(ceil(seconds)))
	if total>=3600:return "%d:%02d:%02d" % [total/3600,(total/60)%60,total%60]
	return "%02d:%02d" % [total/60,total%60]

static func _value_text(value: float) -> String:
	return ("%.4f" % value).rstrip("0").trim_suffix(".")

static func _append_values(lines: PackedStringArray, values: Dictionary, labels: Dictionary) -> void:
	for key: String in labels:
		var unit: Array = labels[key]
		var value: Variant = values.get(key, 0)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or value == 0: continue
		var displayed: float = float(value) * float(unit[2] if unit.size() > 2 else 1.0)
		lines.append("%s %s%s%s" % [unit[0], "+" if displayed > 0 else "", _value_text(displayed), unit[1]])

static func _effect_description(effect: Dictionary, weapon_matches: bool = true) -> String:
	var source: Dictionary=effect.get("source_buff_class",{})
	var body: String=desc(int(source.get("EffectDescID",0))) if effect.get("passive",false) else ""
	if body.is_empty(): body = str(effect.get("desc",""))
	if body.is_empty(): body = desc(int(source.get("EffectDescID",0)))
	body = body.strip_edges()
	var lines := PackedStringArray()
	if not weapon_matches:
		lines.append("무기 장착 조건을 충족해야 적용됩니다.")
	elif effect.has("npc_values"):
		_append_values(lines, effect.npc_values, NPC_VALUES)
	elif effect.has("skill_id"):
		_append_values(lines, effect.get("skill_stats", {}), SKILL_VALUES)
		var multiplier: float = float(effect.get("speed", 1.0))
		if is_finite(multiplier) and multiplier > 1.0:
			lines.append("이동 속도 +%s%%" % _value_text((multiplier - 1.0) * 100.0))
	else:
		_append_values(lines, effect, ITEM_VALUES)
	if not body.is_empty(): lines.append(body)
	return "\n".join(lines)

## A skill's running effect carries no words of its own: the original
## BuffClass row its icon comes from (EffectDescID) gives them.
func _worded(effect: Dictionary) -> Dictionary:
	if not effect.has("skill_id") or effect.has("source_buff_class") or not str(effect.get("desc","")).is_empty():return effect
	var from: Array=_skill_source(effect)
	var identity: Dictionary=SkillImages._skill_buff_identity(effect,from[0],from[1])
	if not identity.has("id"):return effect
	var worded: Dictionary=effect.duplicate()
	worded["desc"]=desc(int(Rows.row("BuffClass",int(identity.id)).get("EffectDescID",0)))
	return worded

## The one line of a list row: the first value, or the first `row_values`
## values of an effect that must show more than one.
static func _row_text(effect: Dictionary) -> String:
	return ", ".join(_effect_description(effect).split("\n").slice(0,maxi(1,int(effect.get("row_values",1)))))

func _tooltip_path() -> String:
	return str(TABS[tab][2])+"/ToolTip_HudType_Buff"

func _has_details() -> bool:
	return _pack.manifest.get("scenes",{}).has(TOOLTIP)

func _spec() -> Dictionary:
	var buffs: Dictionary=rows_of(tab)
	if not buffs.has(_selected):_selected=""
	_detail_open=false
	var details: bool=_has_details()
	var spec: Dictionary={}
	spec["Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Btn_ToolTip"]={"activate":Callable(self,"_show_details"),"displaystate":details and not _selected.is_empty()} if details else {"exclude":true}
	spec["Btn_ToolTip/Normal"]={"visible":not _selected.is_empty()}
	spec["Btn_ToolTip/Disabled"]={"visible":_selected.is_empty()}
	spec["Tab/Sprite_New"]={"visible":false}
	for name: String in TABS:
		var on: bool=name==tab
		spec["Tab/"+str(TABS[name][0])]={"visible":on,"activate":Callable(self,"_tab").bind(name)}
		spec["Tab/"+str(TABS[name][1])]={"visible":not on,"activate":Callable(self,"_tab").bind(name)}
		spec[str(TABS[name][2])]={"visible":true} if on else {"exclude":true}
	var tooltip: String=_tooltip_path()
	spec[tooltip]={"visible":false,"defer_until_shown":true} if details else {"exclude":true}
	if details:
		spec[tooltip+"/Title/Label"]={"role":"source_text","text":""}
		spec[tooltip+"/Btn_Close"]={"activate":Callable(self,"_hide_details")}
		for path: String in ["ItemInfo/ListView_BasicInfo","ItemInfo/Btn_Lock","ItemInfo/Btn_Unlock"]:
			spec[tooltip+"/"+path]={"exclude":true}
		spec[tooltip+"/"+DETAIL_LIST]={"visible":true}
		spec[tooltip+"/"+DETAIL_LIST+"/Panel_set/Text_Desc"]={"role":"source_text","text":""}
		spec[tooltip+"/ItemInfo/Text_Time"]={"role":"source_text","text":"","visible":false}
	var empty: bool=buffs.is_empty()
	var notice: Dictionary={"visible":empty}
	if empty and not str(NOTICES[tab]).is_empty():notice.merge({"role":"source_text","text":str(NOTICES[tab])})
	spec[str(TABS[tab][2])+"/Text_Notice"]=notice
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	_times.clear()
	_shown_keys.clear()
	_selection_marks.clear()
	var buffs: Dictionary=rows_of(tab)
	var rows: Array=[]
	for key: Variant in buffs:
		var effect: Dictionary=buffs[key] if buffs[key] is Dictionary else {}
		var select: Callable=Callable(self,"_select").bind(str(key))
		var remaining: float=float(effect.get("remaining",-1.0))
		var spec: Dictionary={"Panel/Btn_Normal":{"activate":select},"Panel/Btn_Pressed":{"exclude":true},"Panel/Btn_Disabled":{"exclude":true},
			"Btn_Normal/Label_Exp":{"role":"source_text","text":str(effect.get("display_name",key))},
			"Btn_Normal/Label_Content":{"role":"source_text","text":_row_text(_worded(effect))},
			"Btn_Normal/Lable_Info":{"role":"source_text","text":remaining_text(remaining)} if remaining>=0.0 else {"visible":false},
			"Btn_Normal/Lable_Id":{"visible":false},
			"Slot/Btn":{"activate":select},
			"Slot/Sp_Select":{"visible":str(key)==_selected},
			"Slot/Sp_IconSample":{"role":"source_asset_slot","visible":false}}
		for name: String in SLOT_EXCLUDED:spec["Slot/"+name]={"exclude":true}
		rows.append({"member":ROW,"spec":spec,"key":str(key),"effect":effect})
		_shown_keys.append(str(key))
	var list_names: Dictionary={"buff":"Nd_Tab_Buff/ListView_Buff","debuff":"Nd_Tab_Debuff/ListView_Debuff","spell":"Nd_Tab_Spell/ListView_Spell"}
	var placed: Dictionary=_fill_list(root,out,str(list_names[tab]),rows)
	if not placed.get("ok",false):return placed
	var icons: int=0
	for index: int in range(rows.size()):
		var scene: Node2D=placed.scenes[index]
		var row_out: Dictionary=placed.outs[index]
		if _icon(scene,row_out,rows[index].effect):icons+=1
		_selection_marks[rows[index].key]=_locate(scene,row_out,"Slot/Sp_Select")
		var time: Dictionary=_locate(scene,row_out,"Btn_Normal/Lable_Info")
		if time.get("ok",false) and float(rows[index].effect.get("remaining",-1.0))>=0.0:_times.append({"key":rows[index].key,"player":time.player,"offset":time.offset})
	_watch(root)
	return {"ok":true,"tab":tab,"rows":rows.size(),"icons":icons}

## [the 523 skill source, the skill's record] the effect's BuffClass is read by.
func _skill_source(effect: Dictionary) -> Array:
	var owner: Object=world()
	var service: Variant=owner.get("original_skills") if owner!=null else null
	if not service is Object or (service as Object).get("catalog")==null:return [null,{}]
	return [(service as Object).get("catalog").get("source523"),owner.call("_skill_record",str(effect.get("skill_id",""))) if owner.has_method("_skill_record") else {}]

## The effect's original BuffClass ON icon, as the HUD buff row resolves it.
func _icon(scene: Node2D, out: Dictionary, effect: Dictionary) -> bool:
	var from: Array=_skill_source(effect)
	var info: Dictionary=SkillImages.describe_spell_class_row(effect.source_spell_class) if effect.get("source_spell_class") is Dictionary else SkillImages.describe_buff(effect,"OnIconID",from[0],from[1])
	if not info.get("texture") is Texture2D:return false
	var located: Dictionary=_locate(scene,out,"Slot/Sp_IconSample")
	if not located.get("ok",false):return false
	return _show_picture(located.player,located.offset,{"ok":true,"texture":info.texture,"status":str(info.get("status","")),"provenance":info.get("provenance",{})})

## A one-second timer under the mounted tree: remaining times follow the
## live effects; a changed effect set rebuilds the list.
func _watch(root: Node2D) -> void:
	_timer=Timer.new()
	_timer.wait_time=1.0
	_timer.autostart=true
	_timer.timeout.connect(_tick)
	root.add_child(_timer)

func _tick() -> void:
	if not is_open():return
	var buffs: Dictionary=rows_of(tab)
	var keys: Array=[]
	for key: Variant in buffs:keys.append(str(key))
	if keys!=_shown_keys:
		_stage()
		return
	for row: Dictionary in _times:
		var effect: Variant=buffs.get(row.key)
		if effect is Dictionary and is_instance_valid(row.player):row.player.set_bound_text(int(row.offset),remaining_text(float(effect.get("remaining",0.0))))
	if _detail_open:_detail_time(buffs.get(_selected,{}))

static func _visible(located: Dictionary, value: bool) -> bool:
	return located.get("ok",false) and located.player.set_bound_visible(located.offset,value).get("ok",false)

func _select(key: String) -> Dictionary:
	if _dragged() or _selected==key or not _shown_keys.has(key):return {"ok":true}
	_visible(_selection_marks.get(_selected,{}),false)
	_selected=key
	_visible(_selection_marks.get(key,{}),true)
	if _has_details():
		var button: Dictionary=_locate(_scene,_out,"Btn_ToolTip")
		if button.get("ok",false):button.player.set_bound_displaystate(button.offset,true)
		_visible(_locate(_scene,_out,"Btn_ToolTip/Normal"),true)
		_visible(_locate(_scene,_out,"Btn_ToolTip/Disabled"),false)
	if _detail_open:return _show_details()
	return {"ok":true}

func _show_details() -> Dictionary:
	if _selected.is_empty() or not is_open():return {"ok":true,"opened":false}
	var effect: Dictionary=rows_of(tab).get(_selected,{})
	var path: String=_tooltip_path()
	if effect.is_empty() or not _visible(_locate(_scene,_out,path),true):return _fail("source_buff_detail_unavailable")
	var title: Dictionary=_locate(_scene,_out,path+"/Title/Label")
	var body: Dictionary=_locate(_scene,_out,path+"/"+DETAIL_LIST+"/Panel_set/Text_Desc")
	if not title.get("ok",false) or not body.get("ok",false):return _hide_details()
	title.player.set_bound_text(title.offset,str(effect.get("display_name",_selected)))
	var label: Node2D=body.player.source_nodes.get(body.offset)
	var text: Variant=label.get_meta("source_text",null) if label!=null and label.has_meta("source_text") else null
	if text==null:return _hide_details()
	var owner: Object = world()
	var weapon_matches: bool = not effect.has("source_buff_weapon_types") or (is_instance_valid(owner) and owner.has_method("_item_buff_weapon_matches") and owner.call("_item_buff_weapon_matches", effect.source_buff_weapon_types))
	var receiver: Object = hud()
	if effect.get("passive",false) and receiver!=null and receiver.has_method("passive_buff_detail_values"):
		effect=effect.duplicate()
		effect.merge(receiver.passive_buff_detail_values(str(effect.get("skill_id",""))),true)
	var description: String=_effect_description(_worded(effect), weapon_matches)
	var wrapped: Dictionary=TEXT_WRAP.lines(text.original_font,description,int(text.original_options.fontSize),text.original_size.x)
	var lines: PackedStringArray=wrapped.lines if wrapped.get("ok",false) else description.split("\n")
	if not _grow_text(text,lines):return _hide_details()
	var list: Dictionary=_list(_scene,_out,path+"/"+DETAIL_LIST)
	if list.get("ok",false):
		var height: float=lines.size()*text.source_line_height()
		_scrolls[list.key]={"content":list.content,"min":minf(0.0,list.size.y-height-20.0),"value":0.0}
		_scroll_to(list.key,0.0)
	_detail_open=true
	_detail_time(effect)
	return {"ok":true,"opened":true}

## The authored Text_Desc box is one line tall and a source text draws only the
## lines that fit its box: the box grows with the text and keeps its top.
func _grow_text(label: Node2D, lines: PackedStringArray) -> bool:
	if not label.has_meta("authored_box"):label.set_meta("authored_box",[label.original_size,label.position.y])
	var authored: Array=label.get_meta("authored_box")
	var height: float=maxf(authored[0].y,label.source_line_height()*lines.size())
	var options: Dictionary=label.original_options.duplicate(true)
	options.text="\n".join(lines)
	if not label.configure(label.original_font,options,Vector2(authored[0].x,height)).get("ok",false):return false
	label.position.y=float(authored[1])+height-authored[0].y
	return true

func _detail_time(effect: Dictionary) -> void:
	var time: Dictionary=_locate(_scene,_out,_tooltip_path()+"/ItemInfo/Text_Time")
	if not time.get("ok",false):return
	var remaining: float=float(effect.get("remaining",-1.0))
	_visible(time,remaining>=0.0)
	if remaining>=0.0:time.player.set_bound_text(time.offset,remaining_text(remaining))

func _hide_details() -> Dictionary:
	_visible(_locate(_scene,_out,_tooltip_path()),false)
	_detail_open=false
	return {"ok":true,"opened":false}

func _tab(name: String) -> Dictionary:
	if name==tab:return {"ok":true,"same":true}
	tab=name
	_selected=""
	return _stage()
