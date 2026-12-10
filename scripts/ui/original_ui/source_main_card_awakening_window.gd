extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 card skill awakening window (partial node scope):
## Change_Awaken_All (close, 스킬 각성 tab) with its Change_Awaken_Skill page:
## title, current awakened skill, the 각성서 slot (the existing book item's
## own icon), 각 성 (World.skill_awakening.request_operation, which keeps
## eligibility, book consumption, roll and save) and 돌아가기. The page's
## 각성서 inventory (QuickSlotEdit_SlotSet) is absent from the 523 client and
## is left out of the pack scope (build_client523_main_ui_pack WHOLE_SCOPES).
## 스킬 각성 경험치 (Nd_Awaken_Tab_2/Btn_Exp, Change_Awaken_SkillExp): the
## awakened skill's level and experience before / after one material
## (ProgressBar_Exp, Panel_Exp_Before / After), the material cards the
## existing growth rule accepts (skill_awakening growth_progress.materials:
## the same kind and grade, spare duplicates only) stepped with Btn_Prev /
## Btn_Next (Label_PageInfo, Nd_Notice names the card and its count),
## 자동 등록 picks the first, 등록 취소 clears, and the red button feeds it
## (World.skill_awakening.request_experience_feed after a confirmation, with
## the rule's adena fee). Not connected: the candidate skill list
## (Change_Upgrade_Skill_List names no row member), the material card
## pictures (ListView_Swipe names no row member), 옵션 각성 (its own window,
## source_main_option_awakening_window) and 발동 확률.
## 각성서 제작 / 각성서 조각 제작 (Nd_Inventory/Btn_Production_Book / _Piece,
## audit 2026-12-10 A13) open the original 제작 window on the 각성서 / 각성서
## 조각 recipe (ItemCraftView MainCategoryID 21 SubCategory 514: 희귀~유일
## 각성서 75184 / 75194 / 95624 / 118992 / 243043 and 각성서 조각 98454); the
## craft itself stays the 제작 window's.
const ROOT="UI/Change/Change_Awaken_All.csb"
const SKILL="UI/Change/Change_Awaken_Skill.csb"
const SKILL_EXP="UI/Change/Change_Awaken_SkillExp.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const InventoryImages=preload("res://scripts/ui/original_ui/source_main_inventory_images.gd")
const OptionWindow=preload("res://scripts/ui/original_ui/source_main_option_awakening_window.gd")
const Page=preload("res://scripts/ui/original_ui/source_main_change_page.gd")
const Presentation=preload("res://scripts/ui/source_card_presentation.gd")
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
var category: String="변신"
var identity: String=""
var submitting: bool=false
## skill (스킬 각성) / exp (스킬 각성 경험치).
var tab: String="skill"
var material: String=""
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

func open(parent: Node, category_name: String, card_identity: String) -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return _fail("source_card_awakening_runtime_unavailable")
	category=category_name
	identity=card_identity
	tab="skill"
	material=""
	if not runtime.view(identity).get("ok",false):return _fail("source_card_awakening_view_unavailable")
	return open_window(parent)

func _spec() -> Dictionary:
	var runtime: Object=_runtime()
	var snapshot: Dictionary=runtime.view(identity)
	var spec: Dictionary={}
	spec["Change_Awaken_Option"]={"exclude":true}
	var exp: bool=tab=="exp"
	spec["Change_Awaken_SkillExp"]={"visible":exp}
	spec["Change_Awaken_Skill"]={"visible":not exp}
	_exp_spec(spec,snapshot)
	spec["Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Nd_Awaken_Tab_1"]={"visible":false}
	# Change_Awaken_All authors the skill/exp tab bar hidden (the client shows it).
	spec["Nd_Awaken_Tab_2"]={"visible":true}
	# Awaken result effects (white flash, exp take) belong to the reveal, not the page.
	spec["Change_Awaken_Skill/Fx_Whitescreen"]={"exclude":true}
	spec["Change_Awaken_Skill/Fx_Exp_Take"]={"exclude":true}
	# The dimmed clipping panel and its server_bg are shown by the reveal timeline.
	spec[P+"Panel_Bg_Clipping"]={"exclude":true}
	spec["Nd_Awaken_Tab_2/Btn_Skill_On"]={"visible":not exp,"activate":Callable(self,"_set_tab").bind("skill")}
	spec["Nd_Awaken_Tab_2/Btn_Skill_Off"]={"visible":exp,"activate":Callable(self,"_set_tab").bind("skill")}
	spec["Nd_Awaken_Tab_2/Btn_Exp_On"]={"visible":exp,"activate":Callable(self,"_set_tab").bind("exp")}
	spec["Nd_Awaken_Tab_2/Btn_Exp_Off"]={"visible":not exp,"activate":Callable(self,"_set_tab").bind("exp")}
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
	spec["Change_Awaken_Skill/Nd_Skill/Label_Tip"]={"role":"source_text","text":"각성서 1장 소모\n재각성 시 스킬 Lv.1 · 경험치 0"}
	return spec

## The growth view of the card (levels, quote, materials).
func growth() -> Dictionary:
	var snapshot: Dictionary=_runtime().view(identity)
	return snapshot.get("growth_progress",{})

func materials() -> Array:
	return growth().get("materials",[])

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
	var list: Array=view.get("materials",[])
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
	spec[X+"Nd_Awaken_SkillExp/ListView_Class"]={"visible":false}
	spec[X+"Nd_Awaken_SkillExp/Label_Tip"]={"role":"source_text","text":"※재료로 사용한 %s 카드는 복구되지 않습니다. 반드시 확인 후 등록바랍니다." % kind}
	spec["Change_Awaken_SkillExp/Fx_Start"]={"exclude":true}
	spec[XL+"Label_Title"]={"role":"source_text","text":("재료로 사용할 %s 카드를 선택하세요." % kind) if picked.is_empty() else "%s × 1" % str(picked.name)}
	spec[XL+"ListView_Material"]={"visible":false}
	spec[XL+"Fx_CardSelect_Material"]={"exclude":true}
	spec[XL+"Fx_Btn_Production"]={"visible":false}
	spec[XL+"Label_Skill_Percent"]={"visible":false}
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
	spec[XC+"Btn_Prev"]={"activate":Callable(self,"_step_material").bind(-1),"displaystate":not list.is_empty()}
	spec[XC+"Btn_Next"]={"activate":Callable(self,"_step_material").bind(1),"displaystate":not list.is_empty()}
	spec[XC+"Btn_Use_All"]={"activate":Callable(self,"_auto_material"),"displaystate":not list.is_empty()}
	spec[XC+"Btn_Cancel_All"]={"activate":Callable(self,"_clear_material"),"displaystate":not picked.is_empty()}
	spec[XC+"ListView_Swipe"]={"visible":false}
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
	if not is_open() or identity!=target:return _fail("skill_growth_review_expired")
	var result: Dictionary=_runtime().request_experience_feed(identity,picked,revision)
	if result.get("ok",false):
		var entry: Dictionary=growth().get("entry",{})
		_message("스킬 각성 경험치 +%s · Lv.%d" % [str(result.get("granted_experience","0")),int(entry.get("level",0))])
		if not materials().any(func(row: Dictionary) -> bool:return str(row.id)==material):material=""
	else:
		_message(str(result.get("error","성장할 수 없습니다")))
	_stage()
	return result

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	var snapshot: Dictionary=runtime.view(identity)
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
	var card: Dictionary=_mount_target_card(root,out,snapshot.get("target_record",snapshot.get("card",{})))
	return {"ok":true,"identity":identity,"can_awaken":bool(snapshot.get("can_awaken",false)),"book":str(book.get("name","")),"book_picture":picture,"candidates":(snapshot.get("candidates",[]) as Array).size(),
		"target_card":bool(card.get("ok",false)),"target_picture":bool(card.get("picture",false))}

## The installed grade prefab for the card, or "" (the placeholder stays).
func _target_card_member(record: Dictionary) -> String:
	var member: String=str(Page.GRADE_MEMBERS.get(str(record.get("grade","")),""))
	return member if not member.is_empty() and _pack!=null and _pack.manifest.get("scenes",{}).has(member) else ""

## Mounts the target's Change_Card_A_<grade> card in the placeholder, as
## the option awakening page does (source_main_option_awakening_window).
func _mount_target_card(root: Node2D, out: Dictionary, record: Dictionary) -> Dictionary:
	var member: String=_target_card_member(record)
	if member.is_empty():return {"ok":false,"code":"source_skill_awakening_card_prefab_missing"}
	var card_out: Dictionary={}
	var art: Dictionary=_scene_of(member,CARD_SPEC.duplicate(true),card_out)
	if not art.get("ok",false):return art
	var home: Dictionary=_locate(root,out,P+"Nd_Card/Card")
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
	var snapshot: Dictionary = _runtime().view(identity)
	var requirement: Dictionary = snapshot.get("book_requirement",{})
	if requirement.is_empty() or not snapshot.get("can_awaken",false): return _fail("skill_awakening_target_unavailable")
	var body: String = "%s\n%s × 1장 · %s 아데나" % [snapshot.card.name, snapshot.book.name, OptionWindow._number(int(requirement.fee))]
	if int(snapshot.entry.spell_id) > 0: body += "\n현재 스킬을 교체하고 Lv.1 · 경험치 0부터 시작합니다."
	var revision: int = _runtime().progress.revision
	var scene_at_review: int = _scene.get_instance_id()
	owner.confirm_awakening_action("스킬 각성 확인",body,"각성",Callable(self,"_awaken").bind(identity, revision, scene_at_review))
	return {"ok":true,"reviewing":true}

func _awaken(_count: int, target: String, revision: int, scene_at_review: int) -> Dictionary:
	if submitting or not is_open() or identity != target or _scene.get_instance_id() != scene_at_review: return _fail("skill_awakening_review_expired")
	var runtime: Object=_runtime()
	submitting = true
	var result: Dictionary=runtime.request_operation(identity,{"expected_revision":revision})
	submitting = false
	if result.get("ok",false):
		var snapshot: Dictionary = runtime.view(identity)
		var entry: Dictionary = snapshot.entry
		var spell: String = str(runtime.core.data.spells.get(str(int(entry.spell_id)),{}).get("name",""))
		_stage()
		var owner: Node = hud()
		var outcome: Dictionary = {"ok":true, "success":true, "skill_name":spell+" · Lv."+str(entry.level)}
		if not owner.present_source_awakening_result(snapshot.target_record, outcome, owner._option_awakening_settings()):
			_message("각성: " + str(outcome.skill_name))
	else:
		_message(str(result.get("error","각성할 수 없습니다")))
	return result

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
