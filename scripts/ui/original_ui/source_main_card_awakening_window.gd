extends "res://scripts/ui/original_ui/source_main_change_page.gd"
## The original 523 card skill awakening window (partial node scope):
## Change_Awaken_All (close, 스킬 각성 tab) with its Change_Awaken_Skill page:
## title, current awakened skill, the 각성서 slot (the existing book item's
## own icon), 각 성 (World.skill_awakening.request_operation, which keeps
## eligibility, book consumption, roll and save) and 돌아가기. The page's
## own 각성서 SlotSet (QuickSlotEdit_SlotSet) is absent from the 523 client and
## is left out of the pack scope (build_client523_main_ui_pack WHOLE_SCOPES);
## its ScrollView lists the books in Inventory_Slot_Set lines (below).
## 스킬 각성 경험치 (Nd_Awaken_Tab_2/Btn_Exp, Change_Awaken_SkillExp): the
## awakened skill's level and experience before / after one material
## (ProgressBar_Exp, Panel_Exp_Before / After), the material cards the
## existing growth rule accepts (skill_awakening growth_progress.materials:
## the same kind and grade, spare duplicates only) stepped with Btn_Prev /
## Btn_Next (Label_PageInfo, Nd_Notice names the card and its count),
## 자동 등록 picks the first, 등록 취소 clears, and the red button feeds it
## (World.skill_awakening.request_experience_feed after a confirmation, with
## the rule's adena fee). SkillExp shares the three authored 400x150
## candidate lists and material strip with option awakening. Use that page's
## grade prefabs and quantity overlays for the current group of nine. Keep
## the previous one-card stepping controls, including when art is absent.
## Trigger probability is separate from deterministic experience growth.
## 각성서 제작 / 각성서 조각 제작 (Nd_Inventory/Btn_Production_Book / _Piece,
## audit 2026-12-10 A13) open the original 제작 window on the 각성서 / 각성서
## 조각 recipe (ItemCraftView MainCategoryID 21 SubCategory 514: 희귀~유일
## 각성서 75184 / 75194 / 95624 / 118992 / 243043 and 각성서 조각 98454); the
## craft itself stays the 제작 window's.
## 각성서 list and candidate skills (phone report 2026-12-11: both were
## empty and 각 성 refused with an owner's internal reason):
##  - Nd_Inventory/ScrollView: the bag's 각성서 (skill_awakening.held_books:
##    every original book ItemClass the 523 tables tie to an awakening pool,
##    in every bag form the paid transaction spends), four per
##    Inventory_Slot_Set line at the original SlotSet's position (its
##    QuickSlotEdit_SlotSet is absent from the 523 client: the storage /
##    forge A안 lines). A touch on this card's book chooses the one 각 성
##    spends (Sp_Select); another grade's book shows its item information.
##  - Change_Upgrade_Skill_List/Nd_Skill/ListView ("다음 스킬 중 한 개가
##    랜덤하게 각성 됩니다."): one Change_Upgrade_Skill_List_Text row
##    (Panel_Skill / Label_Skill) per original candidate
##    (BuffCardSkillAwakenSkillEnchantProb of the book's group -> SpellClass
##    DescData name). The client names that row member beside the list
##    (Change_Upgrade_Skill_List / _List_Text, 360 wide each); the binding
##    code of the client was not read. Without that member in the UI pack the
##    list stays empty and the result says so (candidate_rows_missing).
##  - Refusals show player wording (use_refusal_text): a missing book reads
##    the original "%param%(이)(가) 부족합니다." with the book's name.
const ROOT="UI/Change/Change_Awaken_All.csb"
const SKILL="UI/Change/Change_Awaken_Skill.csb"
const SKILL_EXP="UI/Change/Change_Awaken_SkillExp.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const InventoryImages=preload("res://scripts/ui/original_ui/source_main_inventory_images.gd")
const OptionWindow=preload("res://scripts/ui/original_ui/source_main_option_awakening_window.gd")
const Page=preload("res://scripts/ui/original_ui/source_main_change_page.gd")
const Books=preload("res://scripts/cards/skill_awakening_books.gd")
const Locks=preload("res://scripts/cards/card_lock523.gd")
const Storage=preload("res://scripts/ui/original_ui/source_main_storage_window.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const UseRefusal=preload("res://scripts/ui/use_refusal_text.gd")
const SET="UI/FloatingUi/Inventory_Slot_Set.csb"
const SET_SLOTS: Array[String]=["Slot_1","Slot_2","Slot_3","Slot_4"]
## Change_Awaken_Skill's ScrollView/SlotSet (offset 23400, left out of the
## pack) sits at Cocos (164, 460) in the ScrollView's inner container.
const BOOK_FIRST_LINE=Vector2(164.0,-460.0)
const BOOK_SCROLL="Nd_Skill/Nd_Inventory/ScrollView"
const CANDIDATE_ROW="UI/Change/Change_Upgrade_Skill_List_Text.csb"
const CANDIDATE_LIST="Change_Upgrade_Skill_List/Nd_Skill/ListView"
## Common_Slot nodes left out (badges and states no rule here sets).
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
## The grade card the client puts in Nd_Skill/Nd_Card/Card (a
## Change_Card_A_Empty "+" placeholder, Nd_Card scale 0.8): the same prefab
## and picture slot the option awakening page mounts in its Nd_Card/Card.
const CARD_SPEC={"Panel_Root/CB_Check":{"exclude":true},"Nd_Character/CardSample":{"role":"source_asset_slot","visible":false},
	"Nd_Character/CardSample_A":{"exclude":true},"Panel_Root/Panel_Fx":{"exclude":true},"Panel_Root/Sp_Lock":{"exclude":true},"Panel_Root/Nd_Attribute":{"exclude":true}}
const P="Nd_Skill/Nd_Skill/"
## Results of the 각성서 / 각성서 조각 recipes (ItemCraftView, Other / 514).
const BOOK_ITEMS: Array[int]=[75184,75194,95624,118992,243043]
const PIECE_ITEMS: Array[int]=[98454]
const CRAFT_OTHER: int=21
var identity: String=""
var submitting: bool=false
## skill (스킬 각성) / exp (스킬 각성 경험치).
var tab: String="skill"
var material: String=""
## The grade row of the 경험치 list that is lit.
var grade_row: String="전체"
## The chosen 각성서 row (skill_awakening_books row key) and the listed rows.
var book_key: String=""
var _books: Array[Dictionary]=[]
var _scroller=Storage.Scroller.new()
const X="Change_Awaken_SkillExp/Nd_Content/"
const XL=X+"Nd_Awaken_SkillExp/Nd_LevelUp/"
const XC=X+"Nd_Awaken_SkillExp/Nd_List_Card/"

func configure(pack: RefCounted, host: Node) -> Dictionary:
	for member: String in required_members():
		if not pack.manifest.get("scenes",{}).has(member): return super.configure(pack, host)
	var files: Dictionary = pack.manifest.get("files", {})
	if files.get(ROOT, {}).get("sha256") != "1a790cb7a91c8eac69562dd904bc82c9bb52fe4ab7a8ab2c2202ea16b01d2836" or files.get(SKILL, {}).get("sha256") != "aa50bea00b320c43f01112cca2c49aee65293a7fc40852a78b7c23b6c5f99fdd":
		return _fail("source_skill_awakening_identity_required")
	return super.configure(pack, host)

func required_members() -> Array[String]:
	return [ROOT,SKILL,SKILL_EXP]

func _root_member() -> String:
	return ROOT

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("skill_awakening") if owner!=null else null

func open(parent: Node, category_name: String, card_identity: String, first_tab: String="skill") -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return _fail("source_card_awakening_runtime_unavailable")
	category=category_name
	identity=card_identity
	tab=first_tab
	material=""
	grade_row="전체"
	book_key=""
	_scroller=Storage.Scroller.new()
	if not runtime.view(identity).get("ok",false):return _fail("source_card_awakening_view_unavailable")
	return open_window(parent)

func _spec() -> Dictionary:
	var runtime: Object=_runtime()
	var snapshot: Dictionary=_unlocked(runtime.view(identity))
	var spec: Dictionary={}
	spec["Change_Awaken_Option"]={"exclude":true}
	var exp: bool=tab=="exp"
	# Only the shown page is built (a tab press builds the window again).
	spec["Change_Awaken_SkillExp"]={"visible":true} if exp else {"exclude":true}
	spec["Change_Awaken_Skill"]={"exclude":true} if exp else {"visible":true}
	_exp_spec(spec,snapshot)
	spec["Btn_Close"]={"activate":Callable(self,"_close_requested")}
	# Tab_1 (옵션 각성 / 스킬 각성 / 경험치 합성) is the bar Change_Awaken_All
	# shows; the hidden Tab_2 has no 옵션 각성 and serves a card without one.
	for bar: String in ["Nd_Awaken_Tab_1","Nd_Awaken_Tab_2"]:spec[bar]={"visible":bar==_tab_bar()}
	spec["Nd_Awaken_Tab_1/Btn_Option_On"]={"visible":false}
	spec["Nd_Awaken_Tab_1/Btn_Option_Off"]={"visible":true,"activate":Callable(self,"_open_option")}
	# Awaken result effects (white flash, exp take) belong to the reveal, not the page.
	spec["Change_Awaken_Skill/Fx_Whitescreen"]={"exclude":true}
	spec["Change_Awaken_Skill/Fx_Exp_Take"]={"exclude":true}
	# The dimmed clipping panel and its server_bg are shown by the reveal timeline.
	spec[P+"Panel_Bg_Clipping"]={"exclude":true}
	for bar: String in ["Nd_Awaken_Tab_1","Nd_Awaken_Tab_2"]:
		spec[bar+"/Btn_Skill_On"]={"visible":not exp,"activate":Callable(self,"_set_tab").bind("skill")}
		spec[bar+"/Btn_Skill_Off"]={"visible":exp,"activate":Callable(self,"_set_tab").bind("skill")}
		spec[bar+"/Btn_Exp_On"]={"visible":exp,"activate":Callable(self,"_set_tab").bind("exp")}
		spec[bar+"/Btn_Exp_Off"]={"visible":not exp,"activate":Callable(self,"_set_tab").bind("exp")}
	for pair: Array in [["Btn_Production_Book","book"],["Btn_Production_Piece","piece"]]:
		var recipe: String=production_recipe(world(),str(pair[1]))
		spec["Nd_Inventory/"+str(pair[0])]={"visible":true,"activate":Callable(self,"_production").bind(str(pair[1])),"displaystate":not recipe.is_empty()}
		spec["Nd_Inventory/"+str(pair[0])+"/Normal"]={"visible":not recipe.is_empty()}
		spec["Nd_Inventory/"+str(pair[0])+"/Disabled"]={"visible":recipe.is_empty()}
	var spell: int=int(snapshot.entry.spell_id)
	var current: String="현재 각성 스킬 없음" if spell==0 else "%s · Lv.%d" % [str(runtime.core.data.spells.get(str(spell),{}).get("name","")),int(snapshot.entry.level)]
	spec[P+"Label_Title"]={"role":"source_text","text":"%s 각성" % str(snapshot.card.get("name",""))}
	spec[P+"Label_Skill"]={"role":"source_text","text":current}
	var required: Dictionary=snapshot.get("book_requirement",{})
	var cost: int=int(required.get("fee",0))
	var can: bool=not required.is_empty() and world().gold>=cost and snapshot.get("can_awaken",false) and not snapshot.get("save_blocked",false)
	spec[P+"Btn_Production"]={"activate":Callable(self,"_review"),"displaystate":can}
	spec[P+"Btn_Production/Text_Price"]={"visible":true,"role":"source_text","text":OptionWindow._number(cost)}
	spec[P+"Fx_Btn_Production"]={"visible":false}
	spec[P+"Fx_Item_Active_Right"]={"visible":false}
	spec["Btn_Back"]={"activate":Callable(self,"_back")}
	# User 2026-12-08: the target card belongs in the "+" placeholder (it
	# showed the empty slot). Its "+" button goes when the card is mounted.
	if not _target_card_member(snapshot.get("target_record",snapshot.get("card",{}))).is_empty():spec[P+"Nd_Card/Card/Panel_Root/Btn_Plus"]={"exclude":true}
	spec["Change_Awaken_Skill/Nd_Skill/Label_Tip"]={"role":"source_text","text":"※ 각성서는 제작 가능하며, 등급에 따라 각성 스킬의 종류가 다릅니다.\n재각성 시 스킬 Lv.1 · 경험치 0"}
	# 각성서 list: rows added in _fill (A안 Inventory_Slot_Set lines).
	_books=runtime.held_books() if runtime.has_method("held_books") else ([] as Array[Dictionary])
	var chosen: Dictionary=Books.choose(_books,int(required.get("item_class_id",0)),book_key)
	book_key=str(chosen.get("key",""))
	spec[BOOK_SCROLL]={"role":"source_scroll","input":Callable(_scroller,"input")}
	return spec

## The 각성서 row 각 성 spends ({} when the bag holds none).
func chosen_book() -> Dictionary:
	var runtime: Object=_runtime()
	var required: Dictionary=runtime.view(identity).get("book_requirement",{}) if runtime!=null else {}
	return Books.choose(_books,int(required.get("item_class_id",0)),book_key)

## The growth view of the card (levels, quote, materials).
func growth() -> Dictionary:
	return _unlocked(_runtime().view(identity)).get("growth_progress",{})

## `snapshot` without the locked cards among its materials (UITextData 439).
func _unlocked(snapshot: Dictionary) -> Dictionary:
	var progress: Dictionary=snapshot.get("growth_progress",{})
	if not progress.has("materials"):return snapshot
	var kind: String=str(snapshot.get("card",{}).get("category",category))
	progress["materials"]=progress.materials.filter(func(row: Dictionary) -> bool:return not Locks.locked(world(),kind,str(row.id)))
	return snapshot

func materials() -> Array:
	return _in_grade(growth().get("materials",[]))

## The materials of the chosen grade row. The growth rule takes only the
## card's own grade, so every other row lists none.
func _in_grade(list: Array) -> Array:
	return list if grade_row in ["전체",_target_grade()] else []

func _target_grade() -> String:
	var snapshot: Dictionary=_runtime().view(identity)
	return str(snapshot.get("target_record",snapshot.get("card",{})).get("grade",""))

func _pick_grade(grade: String) -> Dictionary:
	if hud().get_node_or_null("Root/TwilightConfirmation")!=null:return {"ok":false,"code":"skill_growth_stale"}
	grade_row=grade
	material=""
	return _stage()

func _fill_grades(root: Node2D,out: Dictionary,list: Array) -> void:
	if not _pack.manifest.scenes.has(GRADE_ROW):return
	var amount: int=0
	for row: Dictionary in list:amount+=int(row.quantity)
	var rows: Array=SIDEBAR.map(func(grade: String) -> Dictionary:
		return _grade_row(grade,"(%s)" % OptionWindow._number(amount if grade in ["전체",_target_grade()] else 0),grade==grade_row,Callable(self,"_pick_grade").bind(grade)))
	_fill_list(root,out,X+"Nd_Awaken_SkillExp/ListView_Class",rows)

## Tab_1 when the 옵션 각성 page exists for this card, else Tab_2.
func _tab_bar() -> String:
	var owner: Object=world()
	var options: Variant=owner.get("option_awakening") if owner!=null else null
	return "Nd_Awaken_Tab_2" if options==null or options.card_options(category,identity).is_empty() else "Nd_Awaken_Tab_1"

func _open_option() -> Dictionary:
	var owner: Object=hud()
	if owner==null or owner.get_node_or_null("Root/TwilightConfirmation")!=null:return {"ok":false,"code":"skill_growth_stale"}
	owner.option_awakening_open_requested.emit(category,identity)
	return {"ok":true}

## Change_Awaken_SkillExp has one 발동 확률 label (UIText 45744, 50124).
## Use the saved skill's invoke row only. The two EXP panels preview growth.
func _invoke_label(snapshot: Dictionary) -> String:
	if not snapshot.get("owned",false) or not snapshot.get("eligibility",{}).get("ok",false):return ""
	var entry: Dictionary=snapshot.get("entry",{})
	var spell_id:=int(entry.get("spell_id",0))
	var core: RefCounted=_runtime().core
	if not core.spell_allowed(identity,spell_id) or core.fixed_damage_profile(spell_id).is_empty():return ""
	var spell: Dictionary=core.data.spells[str(spell_id)].source_spell
	if int(spell.TargettingTypeID)!=2 or int(spell.TargetAreaRadius)!=0:return ""
	var row: Dictionary=snapshot.get("saved_profile",{}).get("invoke",{})
	if row.is_empty() or int(row.Level)!=int(entry.level):return ""
	var total:=int(row.get("CastTotalProb",0))
	var chance:=int(row.get("CastSuccessProb",-1))
	if total!=10000 or chance<0 or chance>total:return ""
	return "발동 확률 %.1f%%" % (100.0*chance/total)

## Level and 0..1 progress inside it for `experience` on the card's curve.
func _level_progress(level: int, experience: int) -> Dictionary:
	var runtime: Object=_runtime()
	var thresholds: Array=[0]
	for value: int in range(1,21):
		var row: Dictionary=runtime.core.profile(identity,value).get("experience_row",{})
		thresholds.append(int(row.get("CumExp",0)))
	while level<20 and experience>=int(thresholds[level]):level+=1
	var low: int=int(thresholds[level-1]) if level>=1 else 0
	var high: int=int(thresholds[level]) if level<thresholds.size() else low
	return {"level":level,"ratio":1.0 if high<=low else clampf(float(experience-low)/float(high-low),0.0,1.0)}

func _exp_spec(spec: Dictionary, snapshot: Dictionary) -> void:
	var view: Dictionary=snapshot.get("growth_progress",{})
	var entry: Dictionary=view.get("entry",snapshot.get("entry",{}))
	var list: Array=_in_grade(view.get("materials",[]))
	if not material.is_empty() and not list.any(func(row: Dictionary) -> bool:return str(row.id)==material):material=""
	var level: int=int(entry.get("level",0))
	var experience: int=int(str(entry.get("experience","0")))
	var quote: Dictionary=view.get("quote",{})
	var before: Dictionary=_level_progress(maxi(level,1),experience) if level>=1 else {"level":0,"ratio":0.0}
	var gained: int=int(str(quote.get("experience","0"))) if not material.is_empty() else 0
	var after: Dictionary=_level_progress(maxi(level,1),experience+gained) if level>=1 else before
	var kind: String=str(snapshot.get("card",{}).get("category",category))
	var picked: Dictionary={}
	var index: int=-1
	for i: int in range(list.size()):
		if str(list[i].id)==material:
			picked=list[i]
			index=i
	spec[X+"Nd_Awaken_SkillExp/Label_Tip"]={"role":"source_text","text":"※재료로 사용한 %s 카드는 복구되지 않습니다. 반드시 확인 후 등록바랍니다.\n※레벨상승에 따라 각성 스킬의 발동확률이 증가합니다." % kind}
	spec["Change_Awaken_SkillExp/Fx_Start"]={"exclude":true}
	spec[XL+"Label_Title"]={"role":"source_text","text":("재료로 사용할 %s 카드를 선택하세요." % kind) if picked.is_empty() else "%s × 1" % str(picked.name)}
	spec[XL+"Nd_Card/Card/Panel_Root/Btn_Plus"]={"exclude":true}
	spec[XL+"Fx_CardSelect_Material"]={"exclude":true}
	spec[XL+"Fx_Btn_Production"]={"visible":false}
	var chance:=_invoke_label(snapshot) if tab=="exp" else ""
	spec[XL+"Label_Skill_Percent"]={"visible":not chance.is_empty(),"role":"source_text","text":chance}
	spec[XL+"ProgressBar_Exp"]={"role":"source_percent","percent":100.0*float(before.ratio)}
	spec[XL+"Panel_Exp_Before/Label_Exp_0"]={"role":"source_text","text":"%.4f%%" % (100.0*float(before.ratio))}
	spec[XL+"Panel_Exp_Before/Label_Level"]={"role":"source_text","text":"Lv.%02d" % int(before.level)}
	spec[XL+"Panel_Exp_After/Label_Exp_0"]={"role":"source_text","text":"%.4f%%" % (100.0*float(after.ratio))}
	spec[XL+"Panel_Exp_After/Label_Level"]={"role":"source_text","text":"Lv.%02d" % int(after.level)}
	spec[XL+"Panel_Exp_After/Fx_Levelup"]={"exclude":true}
	var can: bool=bool(snapshot.get("can_feed",false)) and not picked.is_empty() and world().gold>=int(quote.get("fee",0))
	spec[XL+"Btn_Production"]={"activate":Callable(self,"_review_feed"),"displaystate":can}
	spec[XL+"Btn_Production/Normal"]={"visible":can}
	spec[XL+"Btn_Production/Disabled"]={"visible":not can}
	spec[XL+"Btn_Production/Text_Price"]={"role":"source_text","text":OptionWindow._number(int(quote.get("fee",0)))}
	spec[XL+"Btn_Back"]={"activate":Callable(self,"_back")}
	spec[XC+"Label_Title"]={"role":"source_text","text":"%s 카드" % kind}
	spec[XC+"Label_PageInfo"]={"role":"source_text","text":"(%d/%d)" % [index+1 if index>=0 else 0,list.size()]}
	spec[XC+"Btn_Prev"]={"activate":Callable(self,"_step_material").bind(-1)}
	spec[XC+"Btn_Next"]={"activate":Callable(self,"_step_material").bind(1)}
	spec[XC+"Btn_Use_All"]={"activate":Callable(self,"_auto_material"),"displaystate":not list.is_empty()}
	spec[XC+"Btn_Cancel_All"]={"activate":Callable(self,"_clear_material"),"displaystate":not picked.is_empty()}
	spec[XC+"ListView_Swipe"]={"visible":tab=="exp"}
	spec[XC+"Fx_CardSelect"]={"exclude":true}
	spec[XC+"Img_Dim"]={"visible":false}
	var notice: String="카드가 없습니다."
	if not str(view.get("blocked_reason","")).is_empty() and list.is_empty():notice=str(view.blocked_reason)
	elif not picked.is_empty():notice="%s (사용 가능 %d장)" % [str(picked.name),int(picked.quantity)]
	elif not list.is_empty():notice="재료 카드 %d종 · 자동 등록 또는 ◀ ▶로 선택" % list.size()
	spec[XC+"Nd_Notice/Text_Info"]={"role":"source_text","text":notice}

func _set_tab(key: String) -> Dictionary:
	if key==tab:return {"ok":true,"same_tab":true}
	tab=key
	material=""
	grade_row="전체"
	return _stage()

func _step_material(step: int) -> Dictionary:
	var list: Array=materials()
	if list.is_empty():
		_message("재료로 사용할 카드가 없습니다")
		return {"ok":false,"code":"skill_growth_material_missing"}
	var index: int=-1
	for i: int in range(list.size()):
		if str(list[i].id)==material:index=i
	index=posmod(index+step,list.size()) if index>=0 else (0 if step>0 else list.size()-1)
	material=str(list[index].id)
	_stage()
	return {"ok":true,"material":material}

func _auto_material() -> Dictionary:
	var list: Array=materials()
	if list.is_empty():
		_message("재료로 사용할 카드가 없습니다")
		return {"ok":false,"code":"skill_growth_material_missing"}
	material=str(list[0].id)
	_stage()
	return {"ok":true,"material":material}

func _clear_material() -> Dictionary:
	material=""
	_stage()
	return {"ok":true}

func _review_feed() -> Dictionary:
	var owner: Node=hud()
	var view: Dictionary=growth()
	if material.is_empty():
		_message("재료로 사용할 카드를 선택하세요")
		return {"ok":false,"code":"skill_growth_material_unselected"}
	if not bool(view.get("can_feed",false)):
		var reason: String=str(view.get("blocked_reason",""))
		_message(reason if not reason.is_empty() else "스킬 각성 경험치를 올릴 수 없습니다")
		return {"ok":false,"code":"skill_growth_unavailable"}
	if owner==null or owner.get_node_or_null("Root/TwilightConfirmation")!=null:return _fail("skill_growth_review_unavailable")
	var name: String=""
	for row: Dictionary in view.materials:
		if str(row.id)==material:name=str(row.name)
	var quote: Dictionary=view.get("quote",{})
	var body: String="%s × 1장 · 경험치 +%s · %s 아데나\n재료 카드는 복구되지 않습니다." % [name,str(quote.get("experience","0")),OptionWindow._number(int(quote.get("fee",0)))]
	var revision: int=_runtime().progress.revision
	owner.confirm_awakening_action("스킬 각성 경험치",body,"등록",Callable(self,"_feed").bind(identity,material,revision))
	return {"ok":true,"reviewing":true}

func _feed(_count: int, target: String, picked: String, revision: int) -> Dictionary:
	if not is_open() or tab!="exp" or identity!=target or picked!=material:return _fail("skill_growth_review_expired")
	var result: Dictionary=_runtime().request_experience_feed(identity,picked,revision)
	if result.get("ok",false):
		var entry: Dictionary=growth().get("entry",{})
		_message("스킬 각성 경험치 +%s · Lv.%d" % [str(result.get("granted_experience","0")),int(entry.get("level",0))])
		if not materials().any(func(row: Dictionary) -> bool:return str(row.id)==material):material=""
	else:
		_message(str(result.get("error","성장할 수 없습니다")))
	_stage()
	return result

func _pick_material(_checked: bool, id: String, scene_id: int) -> Dictionary:
	if not is_open() or tab!="exp" or _scene.get_instance_id()!=scene_id or _dragged() or hud().get_node_or_null("Root/TwilightConfirmation")!=null:
		return {"ok":false,"code":"skill_growth_stale"}
	if not materials().any(func(entry: Dictionary) -> bool:return str(entry.id)==id):
		return _fail("skill_growth_material_missing")
	material="" if material==id else id
	return _stage()

func _material_previews(root: Node2D,out: Dictionary,list: Array) -> Dictionary:
	if list.is_empty() or not _pack.manifest.scenes.has(OptionWindow.AMOUNT):return {}
	var first:=0
	for i: int in list.size():
		if str(list[i].id)==material:first=i-i%OptionWindow.PAGE_SIZE
	var rows: Array=list.slice(first,first+OptionWindow.PAGE_SIZE)
	var records: Dictionary={}
	for row: Dictionary in rows:records[str(row.id)]={}
	for record: Dictionary in world().catalog_db.get(category,[]):
		var id: String=Cards.card_id(record)
		if records.has(id):records[id]=record
	var shown: Dictionary={}
	var selected: Array=[]
	for line: int in 3:
		var cards: Array=[]
		for row: Dictionary in rows.slice(line*3,line*3+3):
			var id: String=str(row.id)
			var record: Dictionary=records[id]
			if _target_card_member(record).is_empty():continue
			var choice: Dictionary=_card_row(record,id==material,Callable(self,"_pick_material").bind(id,root.get_instance_id()))
			choice.id=id
			choice.amount=int(row.quantity)-int(id==material)
			cards.append(choice)
			if id==material:
				var current: Dictionary=choice.duplicate(true)
				current.amount=1
				selected.append(current)
		_material_line(root,out,XC+"ListView_Swipe/ListView_%d"%(line+1),cards,shown,false)
	_material_line(root,out,XL+"ListView_Material",selected,shown,true)
	if not shown.is_empty():
		var notice: Dictionary=_locate(root,out,XC+"Nd_Notice")
		if notice.get("ok",false):notice.player.source_nodes[notice.offset].hide()
	return shown

func _material_line(root: Node2D,out: Dictionary,path: String,cards: Array,shown: Dictionary,registered: bool) -> void:
	if cards.is_empty():return
	var line: Dictionary=_fill_list(root,out,path,cards,4.0 if registered else 2.0,registered,1 if registered else 3)
	if not line.get("ok",false):return
	for i: int in cards.size():
		var row: Dictionary=cards[i]
		var scene: Node2D=line.scenes[i]
		if not _card_picture(scene,line.outs[i],row.record):
			scene.hide()
			continue
		var count: Dictionary=_scene_of(OptionWindow.AMOUNT,OptionWindow._quantity_spec(row.amount),{})
		if count.get("ok",false):
			count.scene.position=AwakenMark.AMOUNT_ALIGN
			scene.add_child(count.scene)
		var key: String=("picked:" if registered else "")+str(row.id)
		scene.set_meta("skill_growth_card",key)
		shown[key]=row.amount

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	var snapshot: Dictionary=_unlocked(runtime.view(identity))
	var book: Dictionary=snapshot.get("book",{})
	var picture: bool=false
	var located: Dictionary=_locate(root,out,"Nd_Item/Inventory_Slot/Sp_IconSample")
	var owner: Object=hud()
	if located.get("ok",false) and not book.is_empty() and owner!=null:
		# The awakening book definition carries no item identity of its own
		# (the slot showed nothing: source523_item_identity_required); its
		# exact ItemClass row names the 523 item whose original icon it is.
		var record: Dictionary=book
		var item_id: int=int(book.get("item_row",{}).get("ID",0)) if book.get("item_row") is Dictionary else 0
		var host: Object=world()
		if item_id>0 and host!=null and host.has_method("_catalog_item_from_source_id"):
			var native: Dictionary=host._catalog_item_from_source_id("m523:item:%d" % item_id)
			if native.get("source")=="lineagem_patch523" and int(native.get("source_item_class_id",0))==item_id:record=native
		var name: String=str(record.get("name",book.get("name","")))
		var context: Dictionary={"member":SLOT,"node_offset":located.offset,"reference":name,"source_slot_contract":Scene.external_scene_slot_contract(_pack,SLOT,located.offset)}
		picture=_show_picture(located.player,located.offset,InventoryImages.resolve_owned(owner,{"name":name,"reference":name,"record":record},context))
	var record: Dictionary=snapshot.get("target_record",snapshot.get("card",{}))
	var card: Dictionary=_mount_target_card(root,out,record)
	var previews: Dictionary={}
	if tab=="exp":
		_mount_target_card(root,out,record,XL)
		var usable: Array=snapshot.get("growth_progress",{}).get("materials",[])
		_fill_grades(root,out,usable)
		previews=_material_previews(root,out,_in_grade(usable))
	var books: Dictionary=_fill_books(root,out,int(snapshot.get("book_requirement",{}).get("item_class_id",0)))
	if not books.get("ok",false):return books
	# An unavailable list leaves the rest of the page usable; the result names why.
	var listed: Dictionary=_fill_candidates(root,out,snapshot.get("candidates",[]))
	return {"ok":true,"previews":previews,"identity":identity,"can_awaken":bool(snapshot.get("can_awaken",false)),"book":str(book.get("name","")),"book_picture":picture,"candidates":(snapshot.get("candidates",[]) as Array).size(),
		"candidate_rows":int(listed.get("rows",0)),"candidate_rows_missing":str(listed.get("code",""))=="source_skill_awakening_candidate_row_missing","candidate_list_code":str(listed.get("code","")),"candidate_names":listed.get("names",[]),
		"books_listed":int(books.get("rows",0)),"book_lines":int(books.get("lines",0)),"book_pictures":int(books.get("pictures",0)),"book_key":book_key,"books_mounted":bool(books.get("mounted",false)),
		"target_card":bool(card.get("ok",false)),"target_picture":bool(card.get("picture",false))}

## The bag's 각성서, four per Inventory_Slot_Set line in the ScrollView;
## the chosen one is marked (Sp_Select), the count on each (Text_Amount).
func _fill_books(root: Node2D, out: Dictionary, required: int) -> Dictionary:
	var located: Dictionary=_locate(root,out,BOOK_SCROLL)
	var scenes: Dictionary=_pack.manifest.get("scenes",{}) if _pack!=null else {}
	if not located.get("ok",false) or not scenes.has(SET) or not scenes.has(SLOT):return {"ok":true,"rows":_books.size(),"lines":0,"pictures":0,"mounted":false}
	var scroll: Variant=located.player.source_nodes.get(located.offset)
	var content: Variant=(scroll as Node).find_child("SourceOriginalScrollContent",true,false) if is_instance_valid(scroll) else null
	if not content is Node2D:return {"ok":true,"rows":_books.size(),"lines":0,"pictures":0,"mounted":false,"code":"source_skill_awakening_book_content_missing"}
	var lines: int=maxi(1,ceili(float(_books.size())/float(SET_SLOTS.size())))
	var pictures: int=0
	for line: int in range(lines):
		var spec: Dictionary={"Nd_Slot/Fx_Slot_UnLock":{"exclude":true},"Nd_Slot_Extension":{"exclude":true},"Nd_Slot_Extension_Lock":{"exclude":true}}
		for index: int in range(SET_SLOTS.size()):
			var at: int=line*SET_SLOTS.size()+index
			var row: Dictionary=_books[at] if at<_books.size() else {}
			var key: String="Nd_Slot/"+SET_SLOTS[index]+"/"
			spec[key+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
			for name: String in SLOT_EXCLUDED:spec[key+name]={"exclude":true}
			spec[key+"Sp_Select"]={"visible":not row.is_empty() and str(row.key)==book_key}
			spec[key+"Sp_Left_Bottom"]={"visible":not row.is_empty() and bool(row.get("locked",false))}
			var text: String=_number(int(row.quantity)) if not row.is_empty() else ""
			spec[key+"Text_Amount"]={"role":"source_text","text":text,"visible":not text.is_empty()}
			spec[key+"Btn"]={"activate":Callable(self,"_book_pressed").bind(at,required)}
		var row_out: Dictionary={}
		var built: Dictionary=_scene_of(SET,spec,row_out)
		if not built.get("ok",false):return built
		built.scene.position=BOOK_FIRST_LINE+Vector2(0.0,Storage.ROW_PITCH*float(line))
		(content as Node2D).add_child(built.scene)
		for index: int in range(SET_SLOTS.size()):
			var at: int=line*SET_SLOTS.size()+index
			_forward_book_drag(built.scene,row_out,"Nd_Slot/"+SET_SLOTS[index]+"/Btn")
			if at>=_books.size():continue
			var icon: Dictionary=_locate(built.scene,row_out,"Nd_Slot/"+SET_SLOTS[index]+"/Sp_IconSample")
			var row: Dictionary=_books[at]
			if icon.get("ok",false) and _show_item_icon(icon.player,icon.offset,SourceImages.describe_item_class(int(row.item_class_id),str(row.label))):pictures+=1
	# The ScrollView's drag area sits under its content (slot taps first).
	var area: Variant=scroll.get_meta("source_scroll").input_control() if scroll.has_meta("source_scroll") else null
	if area is Control and area.get_parent()!=null:area.get_parent().move_child(area,0)
	_scroller.bind(content,BOOK_FIRST_LINE.y,lines)
	return {"ok":true,"rows":_books.size(),"lines":lines,"pictures":pictures,"mounted":true}

func _forward_book_drag(root: Node2D, out: Dictionary, suffix: String) -> void:
	var located: Dictionary=_locate(root,out,suffix)
	if not located.get("ok",false):return
	var node: Variant=located.player.source_nodes.get(located.offset)
	var button: Variant=node.get_meta("source_button",null) if is_instance_valid(node) and node.has_meta("source_button") else null
	var area: Variant=button.get("_input_area") if is_instance_valid(button) else null
	if area is Control:preload("res://scripts/ui/original_ui/source_button_router.gd").connect_list_input(area,_scroller.input)

## Rows of the candidate list: one Change_Upgrade_Skill_List_Text per
## original candidate, its Label_Skill the skill's original name.
static func candidate_rows(candidates: Array) -> Array:
	var rows: Array=[]
	for candidate: Variant in candidates:
		if not candidate is Dictionary or str(candidate.get("name","")).is_empty():continue
		rows.append({"member":CANDIDATE_ROW,"spec":{"Panel_Skill/Label_Skill":{"role":"source_text","text":str(candidate.name)}},"spell_id":int(candidate.get("spell_id",0))})
	return rows

func _fill_candidates(root: Node2D, out: Dictionary, candidates: Array) -> Dictionary:
	var rows: Array=candidate_rows(candidates)
	if _pack==null or not _pack.manifest.get("scenes",{}).has(CANDIDATE_ROW):
		return {"ok":false,"code":"source_skill_awakening_candidate_row_missing","rows":0}
	var placed: Dictionary=_fill_list(root,out,CANDIDATE_LIST,rows)
	if not placed.get("ok",false):return placed
	var names: Array=[]
	for row: Dictionary in rows:names.append(str(row.spec["Panel_Skill/Label_Skill"].text))
	return {"ok":true,"rows":int(placed.rows),"names":names}

## A touch on a listed 각성서: this card's book is chosen for 각 성; another
## grade's book shows its item information.
func _book_pressed(index: int, required: int) -> Dictionary:
	if _scroller.moved>12.0:return {"ok":true,"ignored_after_drag":true}
	if index<0 or index>=_books.size():return {"ok":true,"empty_slot":true}
	var row: Dictionary=_books[index]
	if int(row.item_class_id)!=required:return _open_item_info(int(row.item_class_id))
	if bool(row.get("locked",false)):
		_message(UseRefusal.original(UseRefusal.ITEM))
		return {"ok":false,"locked":true}
	book_key=str(row.key)
	_scroller.keep()
	_stage()
	return {"ok":true,"book_key":book_key}

## The installed grade prefab for the card, or "" (the placeholder stays).
func _target_card_member(record: Dictionary) -> String:
	var member: String=str(Page.GRADE_MEMBERS.get(str(record.get("grade","")),""))
	return member if not member.is_empty() and _pack!=null and _pack.manifest.get("scenes",{}).has(member) else ""

## Mounts the target's Change_Card_A_<grade> card in the placeholder, as
## the option awakening page does (source_main_option_awakening_window).
func _mount_target_card(root: Node2D, out: Dictionary, record: Dictionary, prefix: String=P) -> Dictionary:
	var member: String=_target_card_member(record)
	if member.is_empty():return {"ok":false,"code":"source_skill_awakening_card_prefab_missing"}
	var card_out: Dictionary={}
	var art: Dictionary=_scene_of(member,CARD_SPEC.duplicate(true),card_out)
	if not art.get("ok",false):return art
	var home: Dictionary=_locate(root,out,prefix+"Nd_Card/Card")
	if not home.get("ok",false):
		art.scene.free()
		return home
	(home.player.source_nodes.get(home.offset) as Node2D).add_child(art.scene)
	var picture: bool=false
	var sample: Dictionary=_locate(art.scene,card_out,"Nd_Character/CardSample")
	var shown: Dictionary=Presentation.detail(record,true,false)
	if sample.get("ok",false) and shown.get("status","")=="original" and shown.get("texture") is Texture2D:
		picture=_show_picture(sample.player,sample.offset,{"ok":true,"texture":shown.texture,"provenance":shown.get("provenance",{}).duplicate(true),"role":str(shown.get("role",""))})
	return {"ok":true,"picture":picture}

func _review() -> Dictionary:
	var owner: Node=hud()
	if not is_open() or owner == null or owner.get_node_or_null("Root/TwilightConfirmation") != null:
		return _fail("skill_awakening_review_unavailable")
	var snapshot: Dictionary = _unlocked(_runtime().view(identity))
	var requirement: Dictionary = snapshot.get("book_requirement",{})
	if requirement.is_empty() or not snapshot.get("can_awaken",false): return _fail("skill_awakening_target_unavailable")
	var held: Dictionary = chosen_book()
	if held.is_empty():
		_message(UseRefusal.material(Books.label(str(snapshot.book.get("name", "")))))
		return {"ok":false, "code":"insufficient_book"}
	if world().gold < int(requirement.fee):
		_message(UseRefusal.original(UseRefusal.ADENA))
		return {"ok":false, "code":"insufficient_gold"}
	var body: String = "%s\n%s × 1장 · %s 아데나" % [snapshot.card.name, str(held.label), OptionWindow._number(int(requirement.fee))]
	if int(snapshot.entry.spell_id) > 0: body += "\n현재 스킬을 교체하고 Lv.1 · 경험치 0부터 시작합니다."
	var revision: int = _runtime().progress.revision
	var scene_at_review: int = _scene.get_instance_id()
	owner.confirm_awakening_action("스킬 각성 확인",body,"각성",Callable(self,"_awaken").bind(identity, revision, scene_at_review))
	return {"ok":true,"reviewing":true}

func _awaken(_count: int, target: String, revision: int, scene_at_review: int) -> Dictionary:
	if submitting or not is_open() or identity != target or _scene.get_instance_id() != scene_at_review: return _fail("skill_awakening_review_expired")
	var runtime: Object=_runtime()
	submitting = true
	var result: Dictionary=runtime.request_operation(identity,{"expected_revision":revision,"book_key":book_key})
	submitting = false
	if result.get("ok",false):
		var snapshot: Dictionary = _unlocked(runtime.view(identity))
		var entry: Dictionary = snapshot.entry
		var spell: String = str(runtime.core.data.spells.get(str(int(entry.spell_id)),{}).get("name",""))
		_stage()
		var owner: Node = hud()
		var outcome: Dictionary = {"ok":true, "success":true, "skill_name":spell+" · Lv."+str(entry.level)}
		if not owner.present_source_awakening_result(snapshot.target_record, outcome, owner._option_awakening_settings()):
			_message("각성: " + str(outcome.skill_name))
	else:
		_message(refusal_text(str(result.get("error",""))))
	return result

## A refused 각 성 as the player reads it: the owners' internal reasons
## become the original sentences (use_refusal_text); a missing book names it.
static func refusal_text(reason: String) -> String:
	if reason.strip_edges().is_empty():return UseRefusal.original(UseRefusal.ITEM)
	return UseRefusal.item(reason)

func _back() -> Dictionary:
	return _route("open_catalog",[category])

## The world's 각성서 (book) / 각성서 조각 (piece) recipe: the first registry
## recipe making one of those items, an ItemCraftView MainCategoryID 21 (기타)
## one first; "" when the world has none.
static func production_recipe(owner: Object, kind: String) -> String:
	var crafting: Variant=owner.get("crafting") if owner!=null else null
	var recipes: Variant=crafting.get("recipes") if crafting is Object else null
	if not recipes is Dictionary:return ""
	var wanted: Array[int]=BOOK_ITEMS if kind=="book" else PIECE_ITEMS
	var fallback: String=""
	for id: Variant in recipes:
		var recipe: Variant=recipes[id]
		if not recipe is Dictionary:continue
		var result: String=str((recipe.get("result",{}) as Dictionary).get("source_id","")) if recipe.get("result") is Dictionary else ""
		if not result.is_valid_int() or int(result) not in wanted:continue
		var craft: Variant=recipe.get("source_craft_id")
		var views: Array=preload("res://scripts/resources/current523_definition_rows.gd").related("ItemCraftView","ItemCraftID",int(craft)) if craft is int or craft is float else []
		if not views.is_empty() and int(views[0].get("MainCategoryID",0))==CRAFT_OTHER:return str(id)
		if fallback.is_empty():fallback=str(id)
	return fallback

func _production(kind: String) -> Dictionary:
	var recipe: String=production_recipe(world(),kind)
	var host: Object=hud()
	if recipe.is_empty() or host==null or not host.has_method("open_crafting"):
		_message("각성서 제작식을 찾을 수 없습니다" if kind=="book" else "각성서 조각 제작식을 찾을 수 없습니다")
		return {"ok":false,"kind":kind}
	close()
	host.call("open_crafting",recipe)
	return {"ok":true,"kind":kind,"recipe_id":recipe}
