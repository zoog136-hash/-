extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 카드 뽑기 result window (BMShop/BM_Gacha) for cards the
## existing rule already granted and saved: an opened card box or draw pack
## from the bag, a shop/cash-shop draw or a card ticket
## (renewal_hud.present_card_reveal without fusion, only when the UI pack
## has the members; otherwise the existing CardRevealStage). The HUD keeps
## its reveal busy state while this window is open.
## - One card: Nd_CardSet_One; up to five: Nd_CardSet_Five; more: Nd_CardSet
##   (ten cells a page). Each result is a Change_Fusion_Card cell with its
##   client prefab Change_Card_A_<grade>, its own picture and name.
## - The set's own clip deals the cells in (CardSet_One / CardSet_Five /
##   Fx_Start). Its cells name the inner clip "Fx_Start", which the card
##   scene does not list: the client picks the category clip, so the cell
##   plays Fx_Start_Change / Fx_Start_Doll / Fx_Start_HolyStuff (the card
##   back of 변신 / 마법인형 / 성물, Img_Card_Back_* of Atlas_Recovery_Card).
##   The face (Panel) stays hidden until the card is opened.
## - A tap on a card opens it: 영웅 이상 play the cell's Fx_Start_Active
##   with their grade light (source_main_card_grade_fx), the others the name
##   clip Fx_Cardname (Card_Back is off from frame 184 on). 모두 확인
##   (Nd_ButtonSet/Btn_Open) and the full-screen tap open every card of the
##   page; once all are open the full-screen tap turns the page, then closes.
##   Which clip runs for which grade and the full-screen tap opening the rest
##   are TWILIGHT 근사 (the client code is not in the data).
## - Label_Title: the opened box's name.
## - A draw's bonus card (result "bonus": true, the last one: e.g. the 11th
##   card of a 10-card 뽑기팩, user 523.1260 "뽑기팩은 보너스 포함 11장") takes
##   the ten-card set's own bonus cell Card_10 with its 보너스 mark (Nd_Bonus)
##   on the last page, beside the ten cards.
## The final settled pack can open the category's existing 합성 page.
## Btn_Retry can redeem one more pack from the same bag slot. Btn_Repeat
## is a separate purchase and stays out, as does exchange.
## 자동 사용 (Nd_Option, its own help HelpPopup_BMShop_Option): with the option
## checked the button is Btn_Auto; it opens the cards and redeems the next pack
## by the same _retry until the count is 0, Btn_Auto_Stop is pressed or, with
## its option checked, a card of 영웅 이상 came. Closing the window clears both
## options. The pauses between the steps are TWILIGHT 근사.
## Skill draws use the authored skill sets (Nd_SkillCardSet*, cells
## SkillCard_Fusion_Card) with the same paging and input: dealt face down
## (Img_SkillCard_Back), a tap spins the card's candidate reel in place of the
## back (Card_Roultte: SkillCard_Fusion_Roultte, SkillCard.spin) until it stops
## on the drawn skill, then the client's skill grade light
## (UI/SkillCard/Fx_Active_<grade> at Fx_Result_Start, 영웅 이상 also
## Fx_Skill_ActiveGreade_<grade> at Fx_Greade, clip Fx_Active each), the face
## (SkillCard_Slot_A: grade frame and the spell's own icon) at the card's
## place and the name (Fx_Cardname). A card new to the deck shows the cell's
## Nd_Info/Icon_New. Which clips and light run for a draw and the NEW mark are
## TWILIGHT 근사 (the client code is not in the data); the scenes and clips
## are the client's.
const Skip=preload("res://scripts/ui/presentation_skip.gd")
const Page=preload("res://scripts/ui/original_ui/source_main_change_page.gd")
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const Presentation=preload("res://scripts/ui/source_card_presentation.gd")
const FallbackNote=preload("res://scripts/ui/card_reveal_fallback_note.gd")
const SkillCard=preload("res://scripts/ui/original_ui/source_main_skill_card_window.gd")
const ROOT="UI/BMShop/BM_Gacha.csb"
const PackVersion=preload("res://scripts/ui/original_ui/source_ui_pack_version.gd")
const CARD="UI/Change/Change_Fusion_Card.csb"
const PER_PAGE: int=10
## Set node, cells used, the set's own bonus cell left out.
const SETS: Array=[["Nd_CardSet_One",1,""],["Nd_CardSet_Five",5,"Card_05"],["Nd_CardSet",10,"Card_10"]]
## The ten-card set's bonus cell (Card_10) and its 보너스 mark.
const BONUS_SET="Nd_CardSet"
const BONUS_CELL: int=10
const SKILL_CATEGORY="스킬 카드"
const SKILL_SETS: Array=[["Nd_SkillCardSet_One",1,""],["Nd_SkillCardSet_Five",5,"Card_05"],["Nd_SkillCardSet",10,"Card_10"]]
## The set's dealing clip (BM_Gacha animationList).
const DEAL={"Nd_CardSet_One":"CardSet_One","Nd_CardSet_Five":"CardSet_Five","Nd_CardSet":"Fx_Start",
	"Nd_SkillCardSet_One":"SkillCardSet_One","Nd_SkillCardSet_Five":"SkillCardSet_Five","Nd_SkillCardSet":"Skill_Fx_Start"}
## The card back clip of each category (Change_Fusion_Card animationList).
const BACK={"변신":"Fx_Start_Change","마법인형":"Fx_Start_Doll","성물":"Fx_Start_HolyStuff"}
## SkillCard_Fusion_Card's empty light ProjectNodes are filled per grade
## (GradeID: [Fx_Greade member, Fx_Result_Start member]).
const SKILL_LIGHT={1:["","UI/SkillCard/Fx_Active_Common.csb"],4:["UI/SkillCard/Fx_Skill_ActiveGreade_Legend.csb","UI/SkillCard/Fx_Active_Legend.csb"],
	5:["UI/SkillCard/Fx_Skill_ActiveGreade_Epic.csb","UI/SkillCard/Fx_Active_Epic.csb"],32:["UI/SkillCard/Fx_Skill_ActiveGreade_Myth.csb","UI/SkillCard/Fx_Active_Myth.csb"]}
const SKILL_LIGHT_CLIP="Fx_Active"
## The inner clip name the sets give their cells.
const SET_CELL_CLIP="Fx_Start"
const NAME_CLIP="Fx_Cardname"
## Above the other original windows (150..160) so a bag or shop rebuilt
## after the grant cannot cover it; the system message (180) is held by the
## HUD while this window is open.
const Z: int=170
var results: Array=[]
## Per result: the card has been opened (its face shown).
var opened: Array[bool]=[]
var category: String=""
var title: String=""
var page: int=0
var on_closed: Callable=Callable()
var reveal_effect: Callable
var _reel_data: Dictionary={}
const FUSION_BUTTON="Nd_ButtonSet/Btn_Fusion"
const RETRY_BUTTON="Nd_ButtonSet/Btn_Retry"
const OPEN_BUTTON="Nd_ButtonSet/Btn_Open"
const AUTO_BUTTON="Nd_ButtonSet/Btn_Auto"
const AUTO_STOP_BUTTON="Nd_ButtonSet/Btn_Auto_Stop"
const OPTION="Nd_ButtonSet/Nd_Option"
const Records=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const AUTO_HELP="UI/CsbFile/Help/HelpPopup_BMShop_Option.csb"
## member -> [byte offset, length, SHA-256] in the complete UI manifest.
const HELP_SPANS: Dictionary={
	AUTO_HELP:[56710574,79498,"05ef12d2f52f7a14b30a31a47068d0c2f611eeb6b1b11d73cb87714f8441d5ff"],
	HelpBox.LAYOUT:[54113545,16593,"d76a1b79048e361fcfe558b68df6f2652165e9792c56fda61e37ebd20934e79e"],
}
## Seconds: the dealt cards before they are opened, the shown cards before the
## next page or pack, and between two looks at turning reels.
const AUTO_DEAL: float=1.0
const AUTO_SHOW: float=1.2
const AUTO_POLL: float=0.2
const Packages=preload("res://scripts/shop/source523_cash_packages.gd")
var _fusion_available:=false
var _retry_key: String=""
var _retry_item_id: int=0
var _opened_frame: int=-1
var _pending_faces: Dictionary={}
var _guard_id: int=0
## 자동 사용 / 영웅 등급 이상 획득 시 중지 (Nd_Option) and whether it runs now.
var auto_use: bool=false
var stop_at_hero: bool=false
var auto_running: bool=false
## The opened page has been shown for AUTO_SHOW.
var _auto_shown: bool=false
## The mounted 자동 사용 controls (_mount_auto) of the shown page.
var _auto_scene: Node2D
var _auto_out: Dictionary={}
const HERO_GRADES: Array[String]=["영웅","전설","신화","유일"]
## A new step makes an older pending one void.
var _auto_step: int=0

func required_members() -> Array[String]:
	var members: Array[String]=[ROOT,CARD]
	for member: String in Page.GRADE_MEMBERS.values():members.append(member)
	return members

# The deal, its repeated ProjectNodes and the grade faces are staged
# synchronously. Never keep these records across packs or retry callbacks.
func _share_stage_records() -> bool:
	return true

## The few scene records of the last draws, for the pack they were read from:
## each draw used to read the same ones from the file again.
var _draw_trees: Dictionary={}
var _draw_trees_pack: int=0
func _first_stage_trees() -> Dictionary:
	var id: int=_pack.get_instance_id() if _pack!=null else 0
	if id!=_draw_trees_pack or _draw_trees.size()>=StageReads.MAX_MEMBERS:_draw_trees={}
	_draw_trees_pack=id
	return _draw_trees

func _root_member() -> String:
	return ROOT

## `views`: the granted cards (catalog record merged with the result: name,
## grade, ...); `done` runs when the window closes.
func open(parent: Node, views: Array, category_name: String, box_title: String="", done: Callable=Callable(), effect: Callable=Callable(), reel_data: Dictionary={}) -> Dictionary:
	if views.is_empty():return _fail("source_card_gacha_empty")
	if category_name==SKILL_CATEGORY:
		for member: String in [SkillCard.FUSION_CARD,SkillCard.SLOT,SkillCard.COMMON_SLOT]:
			if not _pack.manifest.get("scenes",{}).has(member):return _fail("source_skill_gacha_member_missing")
	_guard_id=0
	_fusion_available=false
	_retry_key=""
	_retry_item_id=0
	var owner: Object=hud()
	if owner!=null and owner.has_method("original_gacha_reveal_open") and owner.original_gacha_reveal_open():
		_guard_id=owner.card_reveal_stage.get_instance_id()
		var controller: Node=owner.original_main_ui_controller
		_fusion_available=category_name in Page.Cards.CATEGORIES and is_instance_valid(controller) and controller.feature_window_available("card_fusion")
		var reference: String=owner.card_reveal_stage.get_meta("original_bag_slot","")
		if not reference.is_empty():
			_retry_item_id=_pack_id(reference)
			if _retry_item_id>0:_retry_key=reference
	results=views.duplicate(true)
	category=category_name
	title=box_title
	page=0
	on_closed=done
	reveal_effect=effect
	_reel_data=reel_data
	opened.clear()
	opened.resize(results.size())
	opened.fill(false)
	_opened_frame=Engine.get_process_frames()
	if _retry_key.is_empty():auto_running=false
	var shown: Dictionary=open_window(parent)
	if is_open():
		if auto_running:_auto_later(AUTO_DEAL)
	else:
		# The caller shows its own reveal: no run or option may wait here for
		# the next pack the player opens.
		auto_use=false
		stop_at_hero=false
		auto_running=false
	return shown

## Taps queued while a draw was being worked out arrive in the same frame as
## its result. Nobody has seen that result yet: three of them turned the cards,
## closed the window and used the next pack from the quick slot below it.
func taps_wait_for_picture() -> bool:
	return is_open() and _opened_frame==Engine.get_process_frames()

# Use the issuing owner's identity, never the reveal title. In particular a
# physical ticket must not switch to another stack or an aggregate balance.
func _pack_id(reference: String) -> int:
	var host: Object=world()
	var slot: Dictionary=host._parse_enhancement_target(reference)
	var record: Dictionary=host._find_catalog_item_record(slot.name)
	var id:=int(record.get("source_item_class_id",0))
	if id<=0:return 0
	if record.get("source")==Packages.TAG:
		if not slot.id.is_empty():return 0
		var spec: Dictionary=Packages.definition(id)
		return id if spec.get("kind")=="gotcha" or preload("res://scripts/shop/shop_box_quantity.gd").card_bag(spec) else 0
	if host.source_shop.inventory_tickets.supports_bag_record(slot.name,record,slot.id):
		# The legacy name-only ticket owner may otherwise pick the first
		# receipt it finds. Never substitute one of those for a plain pack.
		if slot.id.is_empty() and record.get("source_m_native_item",false):
			if Packages.NATIVE_STACK.plain_balance_remaining(host,slot.name)!=int(host.inventory.get(slot.name,0)):return 0
		return id
	return 0

func _remaining() -> int:
	var host: Object=world()
	var slot: Dictionary=host._parse_enhancement_target(_retry_key)
	var balance:=int(host.inventory.get(slot.name,0))
	if slot.id.is_empty() or balance<1:return balance
	var owned: Dictionary=host.source_shop.inventory_tickets._selected_native_ticket(slot.name,slot.id,_retry_item_id)
	return mini(balance,int(owned.get("remaining",0)))

func _locked() -> bool:
	return world()._item_locked(_retry_key) or world()._item_locked(_retry_key.get_slice("@@@",0))

func _stage() -> Dictionary:
	_pending_faces.clear()
	_auto_scene=null
	var result: Dictionary=super._stage()
	# Older scopes may lack optional controls. Try each fallback separately
	# so a missing fusion icon does not suppress a supported retry.
	if not result.get("ok",false) and not _retry_key.is_empty():
		var key:=_retry_key
		_retry_key=""
		result=super._stage()
		if not result.get("ok",false):_retry_key=key
	if not result.get("ok",false) and _fusion_available and page==pages()-1:
		_fusion_available=false
		result=super._stage()
		if not result.get("ok",false) and not _retry_key.is_empty():
			_retry_key=""
			result=super._stage()
	if is_open():
		_scene.z_index=Z
		# A run going on (its stop button) or a restaged open page.
		_show_pack_controls()
	return result

func is_opened(index: int) -> bool:
	return index>=0 and index<opened.size() and opened[index]

func _size_opened() -> void:
	if opened.size()!=results.size():
		opened.resize(results.size())

## True when every card of the current page is open.
func page_open() -> bool:
	for pair: Array in page_cells():
		if not is_opened(int(pair[0])):return false
	return true

## The last result is a bonus card shown in the set's bonus cell.
func has_bonus() -> bool:
	return category!=SKILL_CATEGORY and results.size()>1 and results.back() is Dictionary and bool(results.back().get("bonus",false))

## Results dealt into the ordinary cells (all but a bonus card).
func _dealt_count() -> int:
	return results.size()-(1 if has_bonus() else 0)

## [result index, cell index] of every card of the current page.
func page_cells() -> Array:
	var cells: Array=[]
	for index: int in range(page*PER_PAGE,mini(_dealt_count(),(page+1)*PER_PAGE)):cells.append([index,index-page*PER_PAGE])
	if has_bonus() and page==pages()-1:cells.append([results.size()-1,BONUS_CELL])
	return cells

static func back_clip(card_category: String) -> String:
	return str(BACK.get(card_category,BACK["변신"]))

func pages() -> int:
	return maxi(1,ceili(float(_dealt_count())/float(PER_PAGE)))

## [set node, cells, bonus cell] for the current page.
func _card_set() -> Array:
	var count: int=mini(PER_PAGE,_dealt_count()-page*PER_PAGE)
	var sets: Array=SKILL_SETS if category==SKILL_CATEGORY else SETS
	# Only the ten-card set has the bonus cell.
	if has_bonus() and page==pages()-1:return SETS[SETS.size()-1]
	for entry: Array in sets:
		if count<=int(entry[1]):return entry
	return sets.back()

func _spec() -> Dictionary:
	var spec: Dictionary={}
	spec["Btn_Close"]={"activate":Callable(self,"_next")}
	if page_open() and _retry_key.is_empty():spec[OPEN_BUTTON]={"exclude":true}
	else:spec[OPEN_BUTTON]={"visible":not page_open() and not auto_running,"activate":Callable(self,"open_all")}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	for name: String in ["Payment","Btn_Repeat"]:spec["Nd_ButtonSet/"+name]={"exclude":true}
	if _fusion_available and page==pages()-1:
		spec[FUSION_BUTTON]={"visible":page_open() and not auto_running,"activate":Callable(self,"_go_to_fusion").bind(_guard_id)}
	else:spec[FUSION_BUTTON]={"exclude":true}
	if not _retry_key.is_empty():
		var stock:=_remaining()
		var enabled: bool=stock>0 and not _locked()
		_button_spec(spec,RETRY_BUTTON,_pack_controls()[RETRY_BUTTON],enabled,Callable(self,"_retry").bind(_guard_id),"(소지수량 %d)" % stock)
	else:spec[RETRY_BUTTON]={"exclude":true}
	# 자동 사용 comes with its own scene once it can be shown (_mount_auto).
	for name: String in [AUTO_BUTTON,AUTO_STOP_BUTTON,OPTION]:spec[name]={"exclude":true}
	if title.is_empty():spec["Nd_ButtonSet/Label_Title"]={"exclude":true}
	else:spec["Nd_ButtonSet/Label_Title"]={"role":"source_text","text":title}
	for name: String in ["FullFrameType_A/Fx_Img_BG_Particle","Nd_ButtonSet_Collection","Nd_Btn_Change","Fx_Screen"]:spec[name]={"exclude":true}
	var chosen: Array=_card_set()
	var pinned: bool=_pack!=null and _pack.get("manifest_sha256")==PackVersion.EXPECTED_SHA256
	for entry: Array in SETS+SKILL_SETS:
		var node: String=str(entry[0])
		if entry!=chosen:
			spec[node]={"exclude":true}
			continue
		spec[node]={"visible":true}
		var bonus: bool=node==BONUS_SET and has_bonus() and page==pages()-1
		spec[node+"/Fx_Card_Recall"]={"exclude":true}
		if bonus:spec[node+"/Nd_Bonus"]={"visible":true}
		else:spec[node+"/Nd_Bonus"]={"exclude":true}
		if not str(entry[2]).is_empty() and not bonus:spec[node+"/"+str(entry[2])]={"exclude":true}
		var cells: Dictionary={}
		for pair: Array in page_cells():cells[int(pair[1])]=int(pair[0])
		for index: int in range(int(entry[1])+(1 if bonus else 0)):
			var key: String="%s/Card_%02d/" % [node,index]
			if not cells.has(index):
				spec[key.trim_suffix("/")]={"exclude":true}
				continue
			var result_index: int=int(cells[index])
			var card: Dictionary=results[result_index]
			var grade: String=str(card.get("grade",""))
			var opened_card: bool=is_opened(result_index)
			if category==SKILL_CATEGORY:
				for child: String in ["Panel/Fx_Result_Loop_2","Fx_Result_Loop_1","Fx_Glow/Fx_Greade","Fx_Glow/Fx_Result_Start","Nd_Info/Text","Nd_Info/Sp_Change"]:
					spec[key+child]={"exclude":true}
				# A closed card keeps the client's turning reel (Card_Roultte).
				if opened_card:spec[key+SkillCard.REEL_HOST]={"exclude":true}
				else:SkillCard.reel_spec(spec,key,int(card.get("grade_id",1)))
				spec[key+"Nd_Info"]={"visible":opened_card and bool(card.get("new",false))}
			else:
				GradeFx.cell_spec(self,spec,key,grade,not opened_card)
				# This instance only ever plays the awarded grade's outline.
				# Build it now with that clip's entry and timeline textures.
				var outline: String=key+"Fx_Outline_Front"
				if pinned and GradeFx.OUTLINE.has(grade) and not spec[outline].get("exclude",false):
					spec[outline]["playback_clip"]=GradeFx.OUTLINE[grade]
			if category!=SKILL_CATEGORY and not opened_card:
				# Fx_Glow holds Card_Back; the outline lights only once open.
				spec.erase(key+"Fx_Glow")
			spec[key+"Text_Card_Name"]=GradeFx.name_spec(card,str(card.get("name","")),opened_card)
			spec[key+"Btn_Card"]={"activate":Callable(self,"open_card").bind(result_index)}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var chosen: Array=_card_set()
	var node: String=str(chosen[0])
	var pictures: int=0
	var lights: int=0
	var shown: int=0
	var backs: int=0
	# A restage with every card of the page already open plays no deal, so
	# the set would stay on the deal's first frame, where its cells are still
	# transparent; that opacity cascades into each mounted result face. Rest
	# the set on the deal's last frame first, as an open page does.
	var settled: bool=page_open() and _settle_deal(root,str(DEAL[node]))
	for pair: Array in page_cells():
		var result_index: int=int(pair[0])
		var card: Dictionary=results[result_index]
		var cell: String="%s/Card_%02d" % [node,int(pair[1])]
		shown+=1
		if category==SKILL_CATEGORY:
			var skill_cell: Node2D=GradeFx.project(self,root,out,cell)
			if skill_cell==null:return _fail("source_skill_gacha_cell_missing")
			if is_opened(result_index):
				if _show_skill_face(root,out,cell,card,false):pictures+=1
			else:
				skill_cell.seek_frame(60)
				backs+=1
			continue
		var face: Dictionary=GradeFx.prepare_face(self,root,out,cell,card,is_opened(result_index))
		if not face.get("ok",false):return face
		if face.picture:pictures+=1
		if is_opened(result_index):
			if _reveal(root,out,cell,card).get("lit",false):lights+=1
		elif _show_back(root,out,cell,str(card.get("category",category))):backs+=1
	# The set deals its cells in; each cell then holds its card back.
	var dealing: bool=backs>0 and root.play(str(DEAL[node]),false).get("ok",false)
	return {"ok":true,"set":node,"page":page,"pages":pages(),"shown":shown,"bonus":has_bonus() and page==pages()-1,"pictures":pictures,"lights":lights,"backs":backs,"dealing":dealing,"deal_settled":settled}

## Seeks `root` to the last frame of its deal clip `clip_name` and stops.
static func _settle_deal(root: Node2D, clip_name: String) -> bool:
	if not is_instance_valid(root) or not root.has_method("seek_frame"):return false
	for clip: Dictionary in root.source_tree.get("animationList",[]):
		if clip.name!=clip_name:continue
		root.seek_frame(float(clip.endIndex))
		if root.has_method("stop"):root.stop()
		return true
	return false

## Readies the closed cell at `cell`: the face hidden, the set's "Fx_Start"
## resolved to the category's card back clip.
func _show_back(root: Node2D, out: Dictionary, cell: String, card_category: String) -> bool:
	_set_visible(root,out,cell+"/Panel",false)
	var nested: Node2D=GradeFx.project(self,root,out,cell)
	if nested==null:return false
	return alias_back(nested.source_tree,back_clip(card_category))

## Adds the set's "Fx_Start" to `tree` as another name of its `clip`. Scenes of
## one member share their list (SpriteScene._scoped_trees), so this scene gets
## a list of its own: appended to the shared one, the back of the category drawn
## first stayed on every later draw (마법인형 dealt with the 변신 back).
static func alias_back(tree: Dictionary, clip: String) -> bool:
	var list: Array=tree.get("animationList",[])
	var found: Dictionary={}
	for entry: Dictionary in list:
		if entry.name==SET_CELL_CLIP:return true
		if entry.name==clip:found=entry
	if found.is_empty():return false
	var alias: Dictionary=found.duplicate(true)
	alias["name"]=SET_CELL_CLIP
	alias["twilight_alias_of"]=clip
	tree["animationList"]=list+[alias]
	return true

## Shows the face of the cell at `cell`: {lit}.
func _reveal(root: Node2D, out: Dictionary, cell: String, card: Dictionary) -> Dictionary:
	GradeFx.finish_reel(self,root,out,cell)
	GradeFx.set_visible(self,root,out,cell+"/Fx_Glow",true)
	var grade: String=str(card.get("grade",""))
	var lit: Dictionary=GradeFx.light(self,root,out,cell,grade,not reveal_effect.is_valid())
	if not lit.get("lit",false):
		# Text_Card_Name stays transparent until the client's Fx_Cardname
		# clip; Card_Back is off from frame 184 on.
		var nested: Node2D=GradeFx.project(self,root,out,cell)
		if nested!=null:nested.play(NAME_CLIP,false)
	return lit

func _set_visible(root: Node2D, out: Dictionary, suffix: String, value: bool) -> void:
	var located: Dictionary=_locate(root,out,suffix)
	if not located.get("ok",false):return
	var node: Variant=located.player.source_nodes.get(located.offset)
	if node is CanvasItem:(node as CanvasItem).visible=value

## Mounts the face of the skill card at `cell` (SkillCard_Slot_A) in the cell's
## Panel (the client's face layer, under Fx_Glow and Nd_Info) at the card's
## center (where Card_Back lies). The cell's nested player sits at the set's
## origin, its nodes carry the cell's place, so the center is read from them.
func _show_skill_face(root: Node2D, out: Dictionary, cell: String, card: Dictionary, animate: bool) -> bool:
	var host: Node2D=GradeFx.cell_node(self,root,out,cell+"/Panel")
	var anchor: Node2D=GradeFx.cell_node(self,root,out,cell+"/Fx_Glow/Card_Back")
	var nested: Node2D=GradeFx.project(self,root,out,cell)
	if host==null or anchor==null or nested==null or host.get_node_or_null("SkillCardResultFace")!=null:return false
	host.show()
	var face: Dictionary=SkillCard.mount_result_face(self,host,card)
	if face.get("face") is Node2D:(face.face as Node2D).global_position=anchor.global_position
	if not animate or not nested.play(NAME_CLIP,false).get("ok",false):nested.seek_frame(155)
	_set_bound_visible(root,out,cell+"/Nd_Info",bool(card.get("new",false)))
	return face.get("picture",false)

## Visibility through the scene's own binding (a bound node is kept by it).
func _set_bound_visible(root: Node2D, out: Dictionary, suffix: String, value: bool) -> void:
	var located: Dictionary=_locate(root,out,suffix)
	if not located.get("ok",false):return
	if located.player.has_method("set_bound_visible") and located.player.set_bound_visible(int(located.offset),value).get("ok",false):return
	var node: Variant=located.player.source_nodes.get(located.offset)
	if node is CanvasItem:(node as CanvasItem).visible=value

## The client's skill grade light at the cell's Fx_Glow: {lit, scenes}.
func _light_skill_cell(root: Node2D, out: Dictionary, cell: String, grade_id: int) -> Dictionary:
	var host: Node2D=GradeFx.cell_node(self,root,out,cell+"/Fx_Glow")
	if host==null:return {"lit":false,"scenes":0}
	var scenes: int=0
	for member: String in SKILL_LIGHT.get(grade_id,[]):
		if member.is_empty() or not _pack.manifest.get("scenes",{}).has(member):continue
		var built: Dictionary=_scene_of(member,{},{})
		if not built.get("ok",false):continue
		built.scene.name="SkillCardGradeLight"
		host.add_child(built.scene)
		if built.scene.play(SKILL_LIGHT_CLIP,false).get("ok",false):scenes+=1
	return {"lit":scenes>0,"scenes":scenes}

## The other skills of the page (the reel's other slots).
func _page_spells(index: int) -> Array:
	var spells: Array=[]
	for other: int in range(page*PER_PAGE,mini(results.size(),(page+1)*PER_PAGE)):
		if other!=index:spells.append(int(results[other].get("spell_class_id",0)))
	spells.shuffle()
	return spells

## A tap: the candidate reel spins (SkillCard.spin), then the face, the name and the
## grade light at the card's place. Reduced motion shows the face at once.
func _reveal_skill_cell(index: int, cell: String, card: Dictionary) -> Dictionary:
	var nested: Node2D=GradeFx.project(self,_scene,_out,cell)
	if not is_instance_valid(nested):return {"lit":false}
	var scene: Node2D=_scene
	var out: Dictionary=_out
	var settle: Callable=func() -> void:
		if not is_open() or _scene!=scene:return
		_light_skill_cell(scene,out,cell,int(card.get("grade_id",0)))
		_show_skill_face(scene,out,cell,card,true)
		_face_ready(cell)
	if SkillCard.motion_allowed(world()):
		var spells: Array=SkillCard.reel_spells(int(card.get("spell_class_id",0)),_page_spells(index))
		if SkillCard.prepare_reel(self,scene,out,cell,spells,_reel_data.get("skill_icons",{}))>0 and SkillCard.spin(self,scene,out,cell,settle):
			return {"lit":_light_available(int(card.get("grade_id",0))),"turning":true}
	_show_skill_face(scene,out,cell,card,false)
	_face_ready(cell)
	return {"lit":false}

func _light_available(grade_id: int) -> bool:
	for member: String in SKILL_LIGHT.get(grade_id,[]):
		if not member.is_empty() and _pack!=null and _pack.manifest.get("scenes",{}).has(member):return true
	return false

## --- Actions --------------------------------------------------------------------

## A tap on a card: opens it once (an open card does nothing).
func open_card(index: int) -> Dictionary:
	var cell_index: int=-1
	for pair: Array in page_cells():
		if int(pair[0])==index:cell_index=int(pair[1])
	if cell_index<0:return {"ok":false}
	if is_opened(index):return {"ok":true,"opened":false}
	_size_opened()
	_finish_deal()
	opened[index]=true
	var lit: Dictionary={}
	if is_open():
		var cell: String="%s/Card_%02d" % [str(_card_set()[0]),cell_index]
		var card: Dictionary = results[index]
		_pending_faces[cell]=true
		if category==SKILL_CATEGORY:lit=_reveal_skill_cell(index,cell,card)
		else:
			var settled: Callable = _settle_face.bind(_scene.get_instance_id(),cell,card)
			if _play_card_effect(reveal_effect, _scene, _out, cell + "/Panel", card, settled):
				GradeFx.start_reel(self,_scene,_out,cell)
				lit = {"lit": GradeFx.available(self, str(card.get("grade", "")))}
			else:
				lit = settled.call()
	if page_open():
		_set_visible(_scene,_out,OPEN_BUTTON,false)
		_show_pack_controls()
	return {"ok":true,"opened":true,"lit":bool(lit.get("lit",false))}

## open_card marks the slot before the reveal reel has actually settled.
## A late callback from a closed/replaced result cannot expose another one.
func _settle_face(scene_id: int, cell: String, card: Dictionary) -> Dictionary:
	if not is_open() or _scene.get_instance_id()!=scene_id or not _pending_faces.has(cell):return {}
	var result:=_reveal(_scene,_out,cell,card)
	ensure_face(cell,card)
	_face_ready(cell)
	return result

## The portrait slot (Nd_Character/CardSample) of the cell's award face:
## {player, offset} or {} when the cell has no face scene.
func _face_slot(cell: String) -> Dictionary:
	var panel: Node2D=GradeFx.cell_node(self,_scene,_out,cell+"/Panel")
	var face: Node2D=panel.get_node_or_null(GradeFx.FACE_NAME) if panel!=null else null
	if face==null or not face.has_meta("face_out"):return {}
	var located: Dictionary=_locate(face,face.get_meta("face_out"),"Nd_Character/CardSample")
	return located if located.get("ok",false) else {}

## True when the cell's card front shows its portrait.
func face_drawn(cell: String) -> bool:
	var slot: Dictionary=_face_slot(cell)
	if slot.is_empty():return false
	var node: Variant=slot.player.source_nodes.get(slot.offset)
	if not node is Node2D or not (node as Node2D).visible:return false
	if node.has_meta("source_asset_scene") and is_instance_valid(node.get_meta("source_asset_scene")):return true
	var sprite: Variant=node.get_meta("source_sprite") if node.has_meta("source_sprite") else null
	return sprite is Sprite2D and is_instance_valid(sprite) and (sprite as Sprite2D).texture!=null

## Once a cell's reel has stopped its card front must be drawn. The portrait is
## bound when the window is built; when its original picture was not ready
## then (the cell stayed an empty frame on the phone), bind it again now and
## note it for the phone report. A card without an original picture stays as
## it is (no substitute art).
func ensure_face(cell: String, card: Dictionary) -> bool:
	if face_drawn(cell):return true
	var slot: Dictionary=_face_slot(cell)
	if slot.is_empty():
		FallbackNote.note_face(cell,false,"no_face_slot")
		return false
	var detail: Dictionary=Presentation.detail(card,true,false)
	if detail.get("status")!="original" or not detail.get("texture") is Texture2D:
		FallbackNote.note_face(cell,false,str(detail.get("reason",detail.get("status","no_picture"))))
		return false
	detail["ok"]=true
	var drawn: bool=_show_picture(slot.player,slot.offset,detail) and face_drawn(cell)
	FallbackNote.note_face(cell,drawn,"rebound" if drawn else "bind_failed")
	return drawn

func _face_ready(cell: String) -> void:
	_pending_faces.erase(cell)
	if _guard_id!=0 and page==pages()-1 and _pending_faces.is_empty() and page_open():
		if _fusion_available:_set_bound_visible(_scene,_out,FUSION_BUTTON,not auto_running)
		_show_pack_controls()

## Which of the pack's controls the window shows now (node -> visible).
func _pack_controls() -> Dictionary:
	var settled: bool=page==pages()-1 and page_open() and _pending_faces.is_empty()
	var shown: Dictionary={RETRY_BUTTON:settled and not auto_running and not auto_use,AUTO_BUTTON:settled and not auto_running and auto_use,
		AUTO_STOP_BUTTON:auto_running,OPTION:settled or auto_running}
	for pair: Array in [["Nd_Auto",auto_use],["Nd_Auto_Option",stop_at_hero]]:
		shown[OPTION+"/%s/Btn_On" % pair[0]]=pair[1]
		shown[OPTION+"/%s/Btn_Off" % pair[0]]=not pair[1]
	return shown

## A pack button: UIStaticTextData_Korean BM_GACHA (the CSB's own text of
## Btn_Retry differs; the table is what the client shows).
func _button_spec(spec: Dictionary, button: String, shown: bool, on: bool, action: Callable, count: String) -> void:
	spec[button]={"visible":shown,"displaystate":on,"activate":action}
	for state: String in ["Normal","Disabled"]:
		spec[button+"/"+state]={"visible":on==(state=="Normal")}
		spec[button+"/"+state+"/Label_Num"]={"role":"source_text","text":count}

## The 자동 사용 buttons and options of the same root, mounted over the page when
## they are first shown (every card open, or a run going on): the result itself
## opens without their nodes.
func _mount_auto() -> bool:
	if is_instance_valid(_auto_scene):return true
	var spec: Dictionary={}
	var previous: Variant=_stage_trees
	_stage_trees=_window_trees()
	for branch: Dictionary in _read_stage_tree(ROOT).get("children",[]):
		var options: Dictionary=branch.get("options",{})
		var branch_name: String=str(options.get("widgetOptions",options.get("nodeOptions",options)).get("name",""))
		if branch_name!="Nd_ButtonSet":spec[branch_name]={"exclude":true}
	for name: String in ["Label_Title","Payment","Btn_Repeat","Btn_Retry","Btn_Open","Btn_Fusion"]:spec["Nd_ButtonSet/"+name]={"exclude":true}
	var shown: Dictionary=_pack_controls()
	var stock:=_remaining()
	_button_spec(spec,AUTO_BUTTON,shown[AUTO_BUTTON],stock>0 and not _locked(),Callable(self,"_auto_start"),"잔여 소지 수량 : %d개" % stock)
	_button_spec(spec,AUTO_STOP_BUTTON,shown[AUTO_STOP_BUTTON],true,Callable(self,"_auto_stop"),"잔여 소지 수량 : %d개" % stock)
	spec[OPTION]={"visible":shown[OPTION]}
	spec[OPTION+"/Nd_Auto/Btn_Help"]={"activate":Callable(self,"_auto_help")}
	for node: String in ["Nd_Auto","Nd_Auto_Option"]:
		for state: String in ["On","Off"]:
			spec[OPTION+"/%s/Btn_%s" % [node,state]]={"visible":shown[OPTION+"/%s/Btn_%s" % [node,state]],"activate":Callable(self,"_toggle_auto").bind(node)}
		spec[OPTION+"/%s/Btn_On/Fx_CheckBox" % node]={"exclude":true}
	var out: Dictionary={}
	var built: Dictionary=_scene_of(ROOT,spec,out)
	_stage_trees=previous
	# An older pack without them keeps the result and its 재사용.
	if not built.get("ok",false):return false
	_auto_scene=built.scene
	_auto_out=out
	_scene.add_child(_auto_scene)
	return true

func _show_pack_controls() -> void:
	if not is_open() or _retry_key.is_empty():return
	var shown: Dictionary=_pack_controls()
	_set_bound_visible(_scene,_out,RETRY_BUTTON,shown[RETRY_BUTTON])
	if (shown[OPTION] or is_instance_valid(_auto_scene)) and _mount_auto():
		for node: String in shown:
			if node!=RETRY_BUTTON:_set_bound_visible(_auto_scene,_auto_out,node,shown[node])
	_set_bound_visible(_scene,_out,OPEN_BUTTON,not page_open() and not auto_running)
	if _fusion_available and page==pages()-1:_set_bound_visible(_scene,_out,FUSION_BUTTON,page_open() and _pending_faces.is_empty() and not auto_running)

func _toggle_auto(node: String) -> Dictionary:
	if node=="Nd_Auto":
		auto_use=not auto_use
		if auto_running and not auto_use:return _auto_stop()
	else:stop_at_hero=not stop_at_hero
	_show_pack_controls()
	return {"ok":true,"auto_use":auto_use,"stop_at_hero":stop_at_hero}

func _auto_help() -> Dictionary:
	if _help_box==null:
		var records: RefCounted=Records.selected(_pack,HELP_SPANS,{})
		if records==null:return _fail("source_card_gacha_help_unavailable")
		_help_box=HelpBox.new()
		_help_box.configure(records)
	var opened: Dictionary=_help_box.open(_parent.get_ref(),AUTO_HELP)
	if _help_box.is_open():_help_box._scene.z_index=Z+1
	return opened

func _auto_start() -> Dictionary:
	if not is_open() or _retry_key.is_empty() or _locked() or _remaining()<1:
		return _retry(_guard_id)
	auto_running=true
	var used: Dictionary=_retry(_guard_id)
	if not used.get("ok",false):_auto_stop()
	return used

func _auto_stop() -> Dictionary:
	auto_running=false
	_auto_step+=1
	_show_pack_controls()
	return {"ok":true,"auto":false}

func _auto_later(seconds: float) -> void:
	_auto_step+=1
	var tree: SceneTree=Engine.get_main_loop() as SceneTree
	tree.create_timer(seconds).timeout.connect(_auto_next.bind(_auto_step))

## One step of 자동 사용: open the page, turn it, then stop or use the next pack.
func _auto_next(step: int) -> void:
	if step!=_auto_step or not auto_running or not is_open():return
	if not page_open():
		open_all()
		_auto_later(AUTO_POLL)
	elif not _pending_faces.is_empty():_auto_later(AUTO_POLL)
	elif not _auto_shown:
		_auto_shown=true
		_auto_later(AUTO_SHOW)
	elif page+1<pages():
		page+=1
		_auto_shown=false
		_stage()
		_auto_later(AUTO_DEAL)
	elif (stop_at_hero and has_hero()) or _remaining()<1:_auto_stop()
	else:
		_auto_shown=false
		# The next pack's own open() goes on from here.
		if not _retry(_guard_id).get("ok",false):_auto_stop()

## A card of 영웅 등급 이상 among the results.
func has_hero() -> bool:
	return results.any(func(card: Dictionary) -> bool:return str(card.get("grade","")) in HERO_GRADES or int(card.get("grade_id",0))>=4)

func _retry(guard_id: int) -> Dictionary:
	var owner: Object=hud()
	if not is_open() or _retry_key.is_empty() or guard_id==0 or guard_id!=_guard_id or owner==null or not owner.original_gacha_reveal_open() or owner.card_reveal_stage.get_instance_id()!=guard_id:
		return {"ok":false,"code":"source_draw_stale"}
	if page!=pages()-1 or not page_open() or not _pending_faces.is_empty():
		return {"ok":false,"code":"source_draw_not_settled"}
	if _pack_id(_retry_key)!=_retry_item_id or _locked() or _remaining()<1:
		owner.show_reveal_refusal("사용할 수 있는 뽑기팩이 없습니다.")
		return {"ok":false,"code":"source_draw_pack_unavailable"}
	return {"ok":owner.retry_original_pack(_retry_key,guard_id)}

func _go_to_fusion(guard_id: int) -> Dictionary:
	var owner: Object=hud()
	if not is_open() or guard_id==0 or guard_id!=_guard_id or owner==null or not owner.original_gacha_reveal_open() or owner.card_reveal_stage.get_instance_id()!=guard_id:
		return {"ok":false,"code":"source_draw_stale"}
	if category not in Page.Cards.CATEGORIES or page!=pages()-1 or not page_open() or not _pending_faces.is_empty():
		return {"ok":false,"code":"source_draw_not_settled"}
	var controller: Node=owner.original_main_ui_controller
	if not is_instance_valid(controller) or not controller.feature_window_available("card_fusion"):
		return {"ok":false,"code":"source_fusion_unavailable"}
	var destination:=category
	close() # Uses the existing single on_closed release.
	owner.open_card_fusion(destination)
	return {"ok":controller.feature_window_is_open("card_fusion"),"category":destination}

## 모두 확인: opens every closed card of the page.
func open_all() -> Dictionary:
	# Shuffled reels draw from the same candidate objects. Share their
	# original portraits only while this synchronous tap opens the page.
	var shared: Dictionary=_reel_data
	shared["portraits"]={}
	if category==SKILL_CATEGORY:shared["skill_icons"]={}
	var count: int=0
	var lit: int=0
	for pair: Array in page_cells():
		var result: Dictionary=open_card(int(pair[0]))
		if result.get("opened",false):count+=1
		if result.get("lit",false):lit+=1
	shared.erase("portraits")
	shared.erase("skill_icons")
	return {"ok":true,"opened":count,"lit":lit}

## Ends the set's dealing clip at its last frame, so every cell has entered
## its card back before one is opened (a later cell entry would close it).
func _finish_deal() -> void:
	if not is_open() or not _scene.has_method("playback_status"):return
	var status: Dictionary=_scene.playback_status()
	if not bool(status.get("playing",false)):return
	for clip: Dictionary in _scene.source_tree.get("animationList",[]):
		if clip.name==str(status.get("clip","")):
			_scene.seek_frame(float(clip.endIndex))
			break
	_scene.stop()

## The full-screen tap: opens the page's closed cards first, then the next
## page, then close.
func _next() -> Dictionary:
	if not page_open():return open_all()
	# 자동 사용 turns the pages itself; only its stop button or X ends it.
	if auto_running:return {"ok":true,"auto":true}
	# The full-screen background is directly below Open All. Until the
	# reels settle a second tap there must not dismiss the unseen cards.
	# The explicit top close button remains available throughout.
	if not _pending_faces.is_empty():
		return {"ok":true,"waiting_for_faces":true}
	if page+1<pages():
		page+=1
		return _stage()
	preload("res://scripts/ui/touch_guard.gd").hold(hud())
	return _close_requested()

func close() -> void:
	_retry_key=""
	_guard_id=0
	_pending_faces.clear()
	_auto_step+=1
	_auto_shown=false
	# Replaced by the next pack's result: the options and the run go on.
	var owner: Object=hud()
	if owner==null or owner.get("_replacing_gacha")!=true:
		auto_use=false
		stop_at_hero=false
		auto_running=false
	super.close()
	var done: Callable=on_closed
	on_closed=Callable()
	reveal_effect=Callable()
	_reel_data={}
	if done.is_valid():done.call()

func _close_requested() -> Dictionary:
	close()
	return {"ok":true,"closed":true}

## --- Double tap (presentation_skip.gd): every card of the page; 자동 사용 goes
## on by itself, each pack is its own purchase -----------------------------------

func skippable() -> bool:
	return is_open() and not taps_wait_for_picture() and (not page_open() or not _pending_faces.is_empty() or Skip.running(_scene))

func skip_presentation() -> bool:
	if not page_open():open_all()
	return Skip.finish(_scene) or skippable()
