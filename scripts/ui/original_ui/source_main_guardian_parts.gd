extends RefCounted
## What the three original 523 수호성 windows (SkillTree_All with its slot
## popup, 수호성 찾기, 수호성 강화) say and show of a slot, as the client's own
## help pictures show them (SkillTree_Tooltip, Img_Tooltip_SkillTree01~05):
## - a skill slot is "발동:어스 붐" / "사용:리젠 바디", an ability slot 능력치
##   with one line per bonus ("근거리 명중 +1");
## - the slot popup lists 성향, 소모, 지속시간, 효과 (발동 확률 in orange, then
##   SpellClass.EffectDescID), 스킬그룹 and 스킬타입;
## - the pictures: the spell's IconID, SkillTreeConstant BonusSlotIconID for
##   an ability slot, SkillTreeCategory.CardAssetID on the found card and the
##   star's SkillTree_Symbol_<Category.Name> beside the graph.
## Only words and pictures: nothing is quoted, rolled, spent or saved here.
const Tables=preload("res://scripts/resources/current523_definition_rows.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const REFUSAL=preload("res://scripts/ui/use_refusal_text.gd")
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const SourceMaterial=preload("res://scripts/ui/original_ui/source_material.gd")
const TEXT: String="UITextData_Korean"
## [original table, ID, the same sentence when the tables are absent]
const ALIGNMENT: Array=[TEXT,154,"성향"]
## AlignmentType ID -> DescID (Lawful, Neutral, Chaotic, MaxLawful); that small
## table is not among the installed definitions.
const ALIGNMENTS: Dictionary={1:158,2:159,3:160,11:161}
const CONSUME: Array=[TEXT,155,"소모"]
const DURATION: Array=[TEXT,156,"지속시간"]
const INSTANT: Array=[TEXT,161,"순간"]
const SECONDS: Array=[TEXT,369,"초"]
const SPELL_GROUP: Array=[TEXT,43594,"스킬그룹"]
const SPELL_TYPE: Array=[TEXT,44011,"스킬타입"]
## SpecialResistanceType Name -> its DescID's word, before 내성 / 적중.
const RESISTED: Dictionary={"Stun":"스턴","Fear":"공포"}
const MAGIC: Array=[TEXT,44031,"마법형"]
const EFFECT: Array=[TEXT,10572,"효과"]
const ABILITY: Array=[TEXT,45704,"능력치"]
const ODDS: Array=[TEXT,45744,"발동 확률 {0}%"]
const INVOKES: Array=[TEXT,46422,"발동:{0}"]
const USES: Array=[TEXT,46432,"사용:{0}"]
const STAR_SKILL: Array=[TEXT,45844,"{0} 마법 발동 스킬 : {1}"]
const STAR_NO_SKILL: Array=[TEXT,46442,"{0} 마법 발동 스킬 : 없음"]
const ACTIVATE: Array=[TEXT,52573,"활성화"]
const ENCHANT: Array=[TEXT,52583,"강화"]
const ENCHANT_ODDS: Array=[TEXT,52603,"강화에 실패할 경우 재료로 사용된 아이템이 소실됩니다.\n\n강화에 성공할 확률은 {0}%입니다."]
## 발동 확률: the popup's own orange (Label_Represent), as in the help picture.
const ODDS_COLOR: Array=[247,168,29]
## SkillTree_Text_Buff01 Off/Label_Dsc: a slot that is not opened yet.
const CLOSED_COLOR: Array=[110,110,110]
const HELP="UI/SkillTree/SkillTree_Tooltip.csb"
const ENCHANT_ROW="UI/SkillTree/SkillTree_Text_EnchantInfo.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const HELP_SPANS: Dictionary={HELP:[103445358,82795,"62fecbbbe348a1faad3e4a643bad7a2548bc75e5c0c28c79c0419356d9ee9984"]}
const ENCHANT_SPANS: Dictionary={ENCHANT_ROW:[167525588,8705,"5109706467a1587bbaf05b2a6108d70faafe4e73b59083fd53e962de092f9615"]}
## Texts whose CSB copy is older than the client's own text table
## (UIStaticTextData_Korean, keyed by widget path). Constants, as in
## source_main_skill_window.gd: TextDesc has no index.
const GUIDE: String="수호성을 개방하려면 연결된 이전 수호성이 개방되어 있어야 합니다.\n수호성 슬롯 터치 후 출력되는 창에서 활성화 버튼을 누르면 개방 연출로 진입합니다.\n발동 스킬의 경우, 스킬 개방 후  '수호성 마법 발동 스킬'로 지정한 스킬만 사용 가능합니다."
const RESET_TIP: String="수호성 포인트는 수호성 초기화를 통해 회수할 수 있습니다."
const REPRESENT: String="수호성 마법 발동 스킬 설정"
const HELP_TEXTS: Dictionary={
	"Panel_2/Label_2":"수호성 마법 발동 스킬 설정",
	"Panel_2/Label_Help":"수호성 중 능력치 옵션의 경우 활성화 시 상시 적용됩니다.\n발동 스킬의 경우, 해당 스킬 개방 후 '수호성 마법 발동 스킬'로 지정해야만 사용이 가능합니다.\n마법 발동 스킬은 수호성 카테고리 별로 하나씩 지정할 수 있습니다.\n사용 스킬은 활성화 했다면 스킬 - 특수 탭에서 사용이 가능합니다.",
	"Panel_3/Label_Help":"수호성 슬롯을 선택하여 활성화 버튼을 터치하면 '수호성 찾기' 화면이 출력됩니다.\n각 슬롯마다 개방 시도 횟수(전체 카드 수량)는 다르며, 성공 카드는 1장으로 동일합니다.\n카드를 선택 후 필요한 재화를 지불하면 개방을 시도할 수 있습니다.",
	"Panel_4/Label_Help":"카드 찾기 실패 시 다른 카드를 선택하여 재도전 할 수 있고,\n성공하면 수호성이 활성화되며 나머지 카드는 모두 사라집니다.",
}
const SYMBOL_ATLAS: String="UI_Resource/Atlas_SkillTree.plist"
## Common_Slot around a skill icon: its frame (Sp_SlotBg) and picture.
const SLOT_EXCLUDED: Array[String]=["Btn","Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Select","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Text_Amount","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
## Icon.ID -> AssetID of every slot picture (the slots' spells and
## BonusSlotIconID). Constants: the first lookup in the Icon table reads all of
## it, 0.1 s on a PC while the window opens. The window's test compares them.
const ICON_ASSETS: Dictionary={135: 503, 48942: 201782, 48952: 201792, 48962: 201802, 48972: 201812, 48982: 201822, 48992: 201832, 49002: 201842, 49012: 201852, 49092: 201932, 49541: 204141, 54272: 217092, 54282: 217102, 54292: 217112, 54302: 217122, 54312: 217132, 54322: 217142, 54332: 217152, 57501: 240671, 57511: 240681, 57521: 240691, 65372: 256792, 65382: 256802, 65392: 256812, 76643: 284973, 76653: 284983, 76663: 284993, 76673: 285003, 76683: 285013, 76693: 285023, 105658: 399068, 105668: 399078, 105678: 399088, 105688: 399098, 105698: 399108, 105708: 399118}
static var _lines: Dictionary={}
static var _lines_generation: int=-1

## The sentence itself: the first lookup in the text table reads all of it,
## 0.04 s on a PC while the window opens. The window's test compares every one.
static func words(entry: Array, value: String="", second: String="") -> String:
	return str(entry[2]).replace("{0}",value).replace("{1}",second)

static func is_skill(node: Dictionary) -> bool:
	return str(node.get("kind",""))!="stat"

static func _number(value: float) -> String:
	return str(int(value)) if is_equal_approx(value,roundf(value)) else String.num(value,2)

static func _described(table: String, id: int) -> String:
	var row: Dictionary=Tables.row(table,id) if id>0 else {}
	return str(Tables.row("DescData_Korean",int(row.get("DescID",0))).get("Description","")).strip_edges() if int(row.get("DescID",0))>0 else ""

## The SpellClass row of the slot at `level`: the invoked or used spell, or
## (피해 감소 invokes, which name no spell) the row the original wrote for that
## slot's name, picture and description. {} for an ability slot.
static func spell(source: Object, id: String, level: int) -> Dictionary:
	for reward: Dictionary in source.rewards(id,level):
		var row: Variant=reward.get("spell",reward.get("description_spell_candidate"))
		if row is Dictionary and int(row.get("ID",0))>0:return row
	return {}

## One line per effect, the same for the star's list, the popup and 강화.
static func effect_lines(runtime: Object, id: String, level: int) -> Array:
	var generation: int=Tables.cache_generation()
	if generation!=_lines_generation:
		_lines={}
		_lines_generation=generation
	var key: String="%s|%d" % [id,level]
	if _lines.has(key):return _lines[key]
	var node: Dictionary=runtime.node(id)
	var lines: Array[String]=[]
	for reward: Dictionary in runtime.guardian_source.rewards(id,level):
		var line: String=""
		if is_skill(node):line=words(USES if node.kind=="active" else INVOKES,str(reward.get("label","")))
		else:line=_bonus_line(reward)
		if not line.is_empty() and line not in lines:lines.append(line)
	_lines[key]=lines
	return lines

## The line source_item_option_rows.line_of reads from the original tables,
## out of the slot's own original rows: UIBonusTypeView and its companions are
## not read only to open this window. The window's test compares every slot.
static func _bonus_line(reward: Dictionary) -> String:
	var type: Dictionary=reward.get("bonus_type",{})
	var amount: float=float(reward.get("value",reward.get("bonus",{}).get("Value",0)))
	var scope: Variant=reward.get("scope")
	var target: String=str(RESISTED.get(str(scope.get("Name","")),"")) if scope is Dictionary else ""
	return "%s%s %s%s%s" % ["" if target.is_empty() else target+" ",str(reward.get("label","")),"" if int(type.get("ValuePrefixDescID",0))<=0 else ("-" if str(type.get("Name",""))=="ArmorClass" else "+"),_number(absf(amount)),"%" if int(type.get("UnitID",0)) in [3,211] else ""]

## "발동:어스 붐", "발동:아이스 스트라이크 [Lv.2]", "능력치".
static func title(runtime: Object, id: String, level: int=0) -> String:
	var node: Dictionary=runtime.node(id)
	if not is_skill(node):return words(ABILITY)
	var text: String=words(USES if node.get("kind","")=="active" else INVOKES,str(node.get("name",id)))
	return text+" [Lv.%d]" % level if level>0 else text

## [title, description, colour] rows of the slot at `level`; an ability slot's
## rows have no title (Nd_Bonus).
static func info_rows(runtime: Object, id: String, level: int) -> Array:
	var node: Dictionary=runtime.node(id)
	if not is_skill(node):
		return effect_lines(runtime,id,level).map(func(line: String) -> Array:return ["",line,[]])
	var source: Object=runtime.guardian_source
	var row: Dictionary=spell(source,id,level)
	var rows: Array=[]
	var alignment: String=str(Tables.row("DescData_Korean",int(ALIGNMENTS.get(int(row.get("AlignmentTypeID",0)),0))).get("Description",""))
	if not alignment.is_empty():rows.append([words(ALIGNMENT),alignment,[]])
	var amount: int=int(row.get("SpellMaterialItemAmount",0))
	var material: String=_described("SpellMaterialType",int(row.get("SpellMaterialTypeID",0))) if int(row.get("SpellMaterialTypeID",0))>0 else ""
	rows.append([words(CONSUME),"" if material.is_empty() else "%s %d" % [material,amount],[]])
	rows.append([words(DURATION),_duration(source,int(row.get("ID",0))),[]])
	rows.append(["","",[]])
	var effects: Array=[]
	for reward: Dictionary in source.rewards(id,level):
		if not reward.has("invoke"):continue
		var odds: Array=[words(ODDS,_number(float(reward.bonus.Value)/10000.0)),ODDS_COLOR]
		if odds not in effects:effects.append(odds)
		# InvokeOptionType 5: its Param1 is the reduction the skill gives.
		if int(reward.invoke.get("InvokeOptionTypeID",0))==5:effects.append(["대미지 리덕션 +%d" % int(reward.invoke.get("Param1",0)),[]])
	for line: String in str(Tables.row("DescData_Korean",int(row.get("EffectDescID",0))).get("Description","")).replace("\r\n","\n").replace("\r","\n").strip_edges().split("\n"):
		if not (line.strip_edges().is_empty() and effects.is_empty()):effects.append([line.strip_edges(),[]])
	for index: int in effects.size():rows.append([words(EFFECT) if index==0 else "",effects[index][0],effects[index][1]])
	var group: String=_described("SpellGroup",int(row.get("SpellGroupID",0)))
	if not group.is_empty():rows.append([words(SPELL_GROUP),group,[]])
	if int(row.get("SpellTypeID",0))==1:rows.append([words(SPELL_TYPE),words(MAGIC),[]])
	return rows

static func _duration(source: Object, spell_id: int) -> String:
	for effect: Dictionary in source.data.get("spells",{}).get(str(spell_id),{}).get("effects",[]) if "data" in source else []:
		if str(effect.get("type",{}).get("Name",""))=="SpellDebuffMaxDuration" and float(effect.get("value",0))>0.0:return _number(float(effect.value))+words(SECONDS)
	return words(INSTANT)

## List rows of `lines` on SkillTree_Text_02 / SkillTree_Text_EnchantInfo.
static func list_rows(lines: Array, member: String) -> Array:
	var rows: Array=[]
	for line: Array in lines:
		var text: Dictionary={"role":"source_text","text":str(line[1])}
		if not (line[2] as Array).is_empty():text["color"]=line[2]
		if str(line[0]).is_empty() and lines.all(func(other: Array) -> bool:return str(other[0]).is_empty()):
			rows.append({"member":member,"spec":{"Nd_Skill":{"exclude":true},"Nd_Bonus":{"visible":true},"Nd_Bonus/Text_Bonus":text}})
		else:
			rows.append({"member":member,"spec":{"Nd_Skill":{"visible":true},"Nd_Bonus":{"exclude":true},
				"Nd_Skill/Text_Title":{"role":"source_text","text":str(line[0])},"Nd_Skill/Text_Desc":text}})
	return rows

## The slot's picture as an owner result of the image pack ({} without it).
static func icon(runtime: Object, id: String, level: int=0) -> Dictionary:
	var source: Object=runtime.guardian_source
	var icon_id: int=0
	if is_skill(runtime.node(id)):
		for reward: Dictionary in source.rewards(id,level):
			icon_id=int(reward.get("row",{}).get("IconID",0))
			if icon_id>0:break
		if icon_id<=0:icon_id=int(spell(source,id,level).get("IconID",0))
	else:icon_id=int(source.constant("BonusSlotIconID"))
	var asset: int=int(ICON_ASSETS.get(icon_id,0))
	if asset<=0 and icon_id>0:asset=int(Tables.row("Icon",icon_id).get("AssetID",0))
	return Images.resolve_asset_value(asset) if asset>0 else {}

## The star's painting on the found card.
static func card_picture(category: int) -> Dictionary:
	var asset: int=int(Tables.row("SkillTreeCategory",category).get("CardAssetID",0)) if category>0 else 0
	return Images.resolve_asset_value(asset) if asset>0 else {}

## Common_Slot at `path` of a spec: the frame and an empty picture slot.
static func slot_spec(spec: Dictionary, path: String) -> void:
	for name: String in SLOT_EXCLUDED:spec[path+"/"+name]={"exclude":true}

## Puts the star's symbol (the client's own Atlas_SkillTree frame) on the
## authored empty Sp_Symbol, or changes the one already there.
static func show_symbol(host: Node2D, pack: RefCounted, star: String) -> bool:
	var texture: Texture2D=pack.texture({"path":"SkillTree_Symbol_%s.png" % star,"plistFile":SYMBOL_ATLAS,"resourceType":1},true)
	var face: Variant=host.get_node_or_null("GuardianSymbol")
	if texture==null:
		if face!=null:face.hide()
		return false
	if face==null:
		face=Sprite2D.new()
		face.name="GuardianSymbol"
		host.add_child(face)
	face.texture=texture
	face.material=SourceMaterial.original_default(texture)
	face.show()
	return true

## A result closes on a touch only once its outcome was on screen: the second
## tap of a double tap would skip what the 수호석 just paid for.
const RESULT_HOLD_MSEC: int=1000
static func result_seen(shown_at: int) -> bool:
	return Time.get_ticks_msec()-shown_at>=RESULT_HOLD_MSEC
