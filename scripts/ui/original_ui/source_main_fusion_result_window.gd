extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 합성 결과 window (Change_Fusion_All) for a card fusion the
## existing rule already rolled and saved (renewal_hud.present_card_reveal
## with is_fusion, only when the UI pack has the members; every other reveal
## keeps the existing CardRevealStage). The HUD keeps its reveal busy state
## while this window is open, exactly as for the stage.
## - Change_Fusion_CardSet pages (ten Change_Fusion_Card cells, the PageView
##   area): each result shows its client prefab Change_Card_A_<grade> with
##   its own picture and the card name (Text_Card_Name); the pity reward
##   comes last as in the existing reveal.
## - Individual taps turn cards over. Once the page has opened, the
##   full-screen Btn_Close advances or closes. The top Btn_Close closes.
## - 카드교체 바로가기 (Nd_Btn_Change, 변신 / 마법인형 / 성물 results) closes
##   the result and opens 카드 다시 뽑기 (CardChange_All).
## - 컬렉션 완성 바로가기 (Nd_ButtonSet_Collection): when a result card
##   completed a card collection the player has not looked at yet
##   (renewal_hud.collection_row_unseen, set by World's
##   note_card_collection_completion), Label_Text names it and 바로가기 closes
##   the result and opens that deck's 컬렉션 window on the card.
## - Successful 희귀 results use the original blue discharge and outline.
## - 스킬 카드 합성 (source_main_skill_card_window, as 변신 합성): the client's
##   SkillCard_Fusion_CardSet page of SkillCard_Fusion_Card cells, dealt face
##   down (Fx_Start, Img_SkillCard_Back); a tap spins its candidate reel until
##   it stops on the result (SkillCard.spin), then the original skill
##   grade light, the face (SkillCard_Slot_A) and the name.
const Skip=preload("res://scripts/ui/presentation_skip.gd")
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const Gacha=preload("res://scripts/ui/original_ui/source_main_card_gacha_window.gd")
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const Cards=preload("res://scripts/card_draw_fusion.gd")
const ROOT="UI/Change/Change_Fusion_All.csb"
const CARD_SET="UI/Change/Change_Fusion_CardSet.csb"
const CARD="UI/Change/Change_Fusion_Card.csb"
const SkillCard=preload("res://scripts/ui/original_ui/source_main_skill_card_window.gd")
const SKILL_CARD_SET="UI/SkillCard/SkillCard_Fusion_CardSet.csb"
const SKILL_BACK_CLIP="Fx_Start"
## The kinds 카드 다시 뽑기 handles (Nd_Btn_Change, 카드교체 바로가기).
const CHANGE_CATEGORIES: Array[String]=["변신","마법인형","성물"]
const PER_PAGE: int=10
const PER_ROW: int=5
## Change_Fusion_CardSet's 1200x675 panel over the centred PageView.
const SET_ORIGIN=Vector2(-600.0,337.5)
var results: Array=[]
var category: String=""
var success: bool=false
var page: int=0
## Called once when the window closes (the HUD's reveal guard).
var on_closed: Callable=Callable()
var reveal_effect: Callable
var _revealed: Dictionary = {}
var _opening: Dictionary = {}
var _opening_all: bool = false
var _cells: Node2D
var _cell_out: Dictionary = {}

func required_members() -> Array[String]:
	var members: Array[String]=[ROOT,CARD_SET,CARD]
	for member: String in GradeFx.Page.GRADE_MEMBERS.values():members.append(member)
	return members

func _root_member() -> String:
	return ROOT

## `views`: the reveal's result cards (catalog record merged with the
## result: name, grade, ...); `done` runs when the window closes.
func open(parent: Node, views: Array, category_name: String, succeeded: bool, done: Callable=Callable(), effect: Callable=Callable()) -> Dictionary:
	if views.is_empty():return _fail("source_fusion_result_empty")
	if category_name==Gacha.SKILL_CATEGORY and not skill_available(_pack):return _fail("source_skill_fusion_result_member_missing")
	results=views.duplicate(true)
	category=category_name
	success=succeeded
	page=0
	on_closed=done
	reveal_effect=effect
	_revealed.clear()
	_opening.clear()
	_opening_all=false
	return open_window(parent)

func pages() -> int:
	return maxi(1,ceili(float(results.size())/float(PER_PAGE)))

func is_revealed(index: int) -> bool:
	return _revealed.has(index)

func _page_revealed() -> bool:
	for index: int in range(page*PER_PAGE,mini(results.size(),(page+1)*PER_PAGE)):
		if not is_revealed(index):return false
	return true

func _stage() -> Dictionary:
	var result: Dictionary=super._stage()
	if is_open():_scene.z_index=Gacha.Z
	return result

func _spec() -> Dictionary:
	var spec: Dictionary={}
	spec["Btn_Close"]={"activate":Callable(self,"_next")}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["FullFrameType_A/Img_bg1"]={"touch_enabled":false}
	spec["PageView"]={"exclude":true}
	for name: String in ["Fx_Img_BG_Particle","Fx_Screen"]:spec[name]={"exclude":true}
	var completed: Dictionary=completed_collection()
	var shortcut: bool=not completed.is_empty()
	spec["Nd_ButtonSet_Collection"]={"visible":shortcut}
	spec["Nd_ButtonSet_Collection/Label_Text"]={"role":"source_text","text":str(completed.get("name",""))+" 컬렉션 완성"}
	spec["Nd_ButtonSet_Collection/Btn_Collection"]={"activate":Callable(self,"_open_collection"),"displaystate":shortcut}
	spec["Nd_ButtonSet_Collection/Btn_Collection/Normal"]={"visible":shortcut}
	spec["Nd_ButtonSet_Collection/Btn_Collection/Disabled"]={"visible":not shortcut}
	var change: bool=CHANGE_CATEGORIES.has(category)
	spec["Nd_Btn_Change"]={"visible":change}
	spec["Nd_Btn_Change/Button"]={"visible":change,"activate":Callable(self,"_open_card_change")}
	for child: String in ["Payment","Btn_Repeat","Btn_Retry","Btn_Auto","Btn_Auto_Stop","Btn_Fusion","Nd_Option","Label_Title"]:
		spec["Nd_ButtonSet/"+child]={"exclude":true}
	spec["Nd_ButtonSet/Btn_Open"]={"visible":not _page_revealed(),"activate":Callable(self,"_open_all")}
	# The CSB keeps the dark Disabled label shown; the button can be pressed.
	spec["Nd_ButtonSet/Btn_Open/Normal"]={"visible":true}
	spec["Nd_ButtonSet/Btn_Open/Disabled"]={"visible":false}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var start: int=page*PER_PAGE
	var shown: int=mini(PER_PAGE,results.size()-start)
	# The page's background touch belongs to the outer Btn_Close. The
	# authored CardSet panel holds the cards and does not swallow that tap.
	var spec: Dictionary={"Panel":{"touch_enabled":false}}
	var rare_outline: bool=GradeFx.rare_outline_available(_pack)
	var skill: bool=is_skill()
	for index: int in PER_PAGE:
		var cell: String="Panel/Card_%02d" % index
		if index>=shown:
			spec[cell]={"exclude":true}
			continue
		var card: Dictionary=results[start+index]
		var opened: bool=is_revealed(start+index)
		if skill:
			_skill_cell_spec(spec,cell+"/",card,opened)
			spec[cell+"/Btn_Card"]={"activate":Callable(self,"_card").bind(start+index)}
			continue
		var grade: String=str(card.get("grade",""))
		GradeFx.cell_spec(self,spec,cell+"/",grade,not opened)
		var outline: String=cell+"/Fx_Outline_Front"
		if grade=="희귀" and rare_outline:
			spec[outline]={"visible":opened,"playback_clip":GradeFx.RARE_OUTLINE_CLIP}
			spec.erase(cell+"/Fx_Glow")
		elif not opened:spec.erase(cell+"/Fx_Glow")
		if spec.has(outline) and not spec[outline].get("exclude",false):
			if GradeFx.OUTLINE.has(grade):spec[outline]["playback_clip"]=GradeFx.OUTLINE[grade]
			if not opened:spec[outline]["defer_until_shown"]=true
		var label: String=str(card.get("name",""))
		if card.get("pity_reward",false):label="보상 · "+label
		spec[cell+"/Text_Card_Name"]=GradeFx.name_spec(card,label,opened)
		spec[cell+"/Btn_Card"]={"activate":Callable(self,"_card").bind(start+index)}
	var set_out: Dictionary={}
	var built: Dictionary=_scene_of(SKILL_CARD_SET if skill else CARD_SET,spec,set_out)
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	# Change_Fusion_CardSet's panel is anchored at its corner; the skill set's
	# own panel is centered (anchor 0.5), so it already sits on the origin.
	scene.position=Vector2.ZERO if skill else SET_ORIGIN
	_center_cards(scene,set_out,shown)
	var pictures: int=0
	var lights: int=0
	var backs: int=0
	for index: int in shown:
		var card: Dictionary=results[start+index]
		var cell: String="Panel/Card_%02d" % index
		var grade: String=str(card.get("grade",""))
		if skill:
			if is_revealed(start+index):
				if _settle_skill(scene,set_out,cell,card,false):pictures+=1
			else:
				GradeFx.set_visible(self,scene,set_out,cell+"/Panel",false)
				var back: Node2D=GradeFx.project(self,scene,set_out,cell)
				if back!=null and back.play(SKILL_BACK_CLIP,false).get("ok",false):backs+=1
			continue
		if is_revealed(start+index):
			var face: Dictionary=GradeFx.prepare_face(self,scene,set_out,cell,card,false)
			if not face.get("ok",false):
				scene.free()
				return face
			if face.picture:pictures+=1
			if _reveal(scene,set_out,cell,grade):lights+=1
		else:
			GradeFx.set_visible(self,scene,set_out,cell+"/Panel",false)
			var nested: Node2D=GradeFx.project(self,scene,set_out,cell)
			if nested!=null and nested.play(Gacha.back_clip(category),false).get("ok",false):backs+=1
	var title: Node2D=GradeFx.cell_node(self,root,out,"Nd_Title")
	if title==null:
		root.add_child(scene)
	else:
		# Use the authored PageView's layer, between the backdrop and controls.
		var layer: Node2D=title.get_parent()
		scene.transform=layer.global_transform.affine_inverse()*root.global_transform*scene.transform
		layer.add_child(scene)
		layer.move_child(scene,title.get_index())
	_cells=scene
	_cell_out=set_out
	_opening.clear()
	_opening_all=false
	return {"ok":true,"page":page,"pages":pages(),"shown":shown,"backs":backs,"pictures":pictures,"lights":lights,"success":success}

func _reveal(scene: Node2D, out: Dictionary, cell: String, grade: String) -> bool:
	GradeFx.finish_reel(self,scene,out,cell)
	GradeFx.set_visible(self,scene,out,cell+"/Fx_Glow",true)
	GradeFx.set_visible(self,scene,out,cell+"/Fx_Glow/Card_Back",false)
	# The success discharge runs during the reel. Both outcomes get the
	# result-grade flash, name and outline when they settle.
	var started: int=FRAME_HITCH.now()
	var lit: Dictionary = GradeFx.light(self,scene,out,cell,grade,false,GradeFx.CONFIRMED_OUTLINE_ALPHA)
	FRAME_HITCH.detail("fusion.result_effects",started)
	if lit.get("lit", false): return true
	var nested: Node2D=GradeFx.project(self,scene,out,cell)
	if nested!=null:GradeFx.chain(nested,GradeFx.CELL_CLIP,"Fx_Cardname")
	if grade=="희귀" and GradeFx.rare_outline_available(_pack):
		return GradeFx.show_outline(self,scene,out,cell,GradeFx.RARE_OUTLINE_CLIP,GradeFx.CONFIRMED_OUTLINE_ALPHA)
	return false

static func skill_available(pack: RefCounted) -> bool:
	if pack==null:return false
	var scenes: Dictionary=pack.manifest.get("scenes",{})
	for member: String in [SKILL_CARD_SET,SkillCard.FUSION_CARD,SkillCard.SLOT,SkillCard.COMMON_SLOT]:
		if not scenes.has(member):return false
	return true

func is_skill() -> bool:
	return category==Gacha.SKILL_CATEGORY

## A skill cell: the result's grade light nodes are mounted on reveal, the
## reel (Card_Roultte) is kept while the card is closed.
func _skill_cell_spec(spec: Dictionary, key: String, card: Dictionary, opened: bool) -> void:
	for child: String in ["Panel/Fx_Result_Loop_2","Fx_Result_Loop_1","Fx_Glow/Fx_Greade","Fx_Glow/Fx_Result_Start","Nd_Info"]:
		spec[key+child]={"exclude":true}
	if opened:spec[key+SkillCard.REEL_HOST]={"exclude":true}
	else:SkillCard.reel_spec(spec,key,int(card.get("grade_id",1)))
	spec[key+"Text_Card_Name"]=GradeFx.name_spec(card,str(card.get("name","")),opened)

## The face (SkillCard_Slot_A) at the card's place, the name and, when
## `animate`, the original skill grade light: true when the icon shows.
func _settle_skill(scene: Node2D, out: Dictionary, cell: String, card: Dictionary, animate: bool) -> bool:
	var host: Node2D=GradeFx.cell_node(self,scene,out,cell+"/Panel")
	var anchor: Node2D=GradeFx.cell_node(self,scene,out,cell+"/Fx_Glow/Card_Back")
	var nested: Node2D=GradeFx.project(self,scene,out,cell)
	if host==null or anchor==null or nested==null or host.get_node_or_null("SkillCardResultFace")!=null:return false
	if animate:
		var glow: Node2D=GradeFx.cell_node(self,scene,out,cell+"/Fx_Glow")
		for member: String in Gacha.SKILL_LIGHT.get(int(card.get("grade_id",0)),[]):
			if glow==null or member.is_empty() or not _pack.manifest.get("scenes",{}).has(member):continue
			var built: Dictionary=_scene_of(member,{},{})
			if not built.get("ok",false):continue
			built.scene.name="SkillCardGradeLight"
			glow.add_child(built.scene)
			built.scene.play(Gacha.SKILL_LIGHT_CLIP,false)
	host.show()
	var face: Dictionary=SkillCard.mount_result_face(self,host,card)
	if face.get("face") is Node2D:(face.face as Node2D).global_position=anchor.global_position
	GradeFx.set_visible(self,scene,out,cell+"/Text_Card_Name",true)
	if not animate or not nested.play(Gacha.NAME_CLIP,false).get("ok",false):nested.seek_frame(155)
	return face.get("picture",false)

func _skill_card(index: int, cell: String, card: Dictionary) -> Dictionary:
	var scene: Node2D=_cells
	var out: Dictionary=_cell_out
	var settled: Callable=func() -> void:
		if not is_instance_valid(scene) or scene!=_cells:return
		_opening.erase(index)
		_revealed[index]=true
		_settle_skill(scene,out,cell,card,true)
		if _page_revealed():GradeFx.set_visible(self,_scene,_out,"Nd_ButtonSet/Btn_Open",false)
	_opening[index]=true
	if SkillCard.motion_allowed(world()):
		var spells: Array=SkillCard.reel_spells(int(card.get("spell_class_id",0)),card.get("candidate_spells",[]))
		if SkillCard.prepare_reel(self,scene,out,cell,spells)>0 and SkillCard.spin(self,scene,out,cell,settled):
			return {"ok":true,"opened":true}
	settled.call()
	return {"ok":true,"opened":true}

## Keep the authored spacing. Center partial rows in the same PageView;
## a single row uses its vertical center as well.
func _center_cards(scene: Node2D, out: Dictionary, count: int) -> void:
	for start: int in range(0,count,PER_ROW):
		var end: int=mini(start+PER_ROW,count)
		var first: Node2D=GradeFx.cell_node(self,scene,out,"Panel/Card_%02d" % start)
		var last: Node2D=GradeFx.cell_node(self,scene,out,"Panel/Card_%02d" % (end-1))
		if first==null or last==null:continue
		var dx: float=0.0 if end-start==PER_ROW else -SET_ORIGIN.x-(first.position.x+last.position.x)*0.5
		var dy: float=-SET_ORIGIN.y-first.position.y if count<=PER_ROW else 0.0
		for index: int in range(start,end):
			var card: Node2D=GradeFx.cell_node(self,scene,out,"Panel/Card_%02d" % index)
			if card!=null:card.position+=Vector2(dx,dy)

## --- Actions --------------------------------------------------------------------

func _card(index: int) -> Dictionary:
	if index<page*PER_PAGE or index>=mini(results.size(),(page+1)*PER_PAGE) or not is_instance_valid(_cells):return {"ok":false}
	if _opening.has(index) or is_revealed(index):return {"ok":true,"opened":false}
	var card: Dictionary=results[index]
	var cell: String="Panel/Card_%02d" % (index-page*PER_PAGE)
	if is_skill():return _skill_card(index,cell,card)
	var scene: Node2D=_cells
	var out: Dictionary=_cell_out
	var started: int=FRAME_HITCH.now()
	var face: Dictionary=GradeFx.prepare_face(self,scene,out,cell,card,false)
	FRAME_HITCH.detail("fusion.face_prepare",started)
	if not face.get("ok",false):
		if hud()!=null:hud().show_message("원본 결과 카드 표시 실패 · 다시 시도하세요")
		return face
	var settled: Callable=func() -> void:
		if not is_instance_valid(scene) or scene!=_cells:return
		_opening.erase(index)
		_revealed[index]=true
		_reveal(scene,out,cell,str(card.get("grade","")))
		if _page_revealed():GradeFx.set_visible(self,_scene,_out,"Nd_ButtonSet/Btn_Open",false)
	_opening[index]=true
	if _play_card_effect(reveal_effect,scene,out,cell+"/Panel",card,settled):
		GradeFx.start_reel(self,scene,out,cell)
	else:
		settled.call()
	return {"ok":true,"opened":true}

func _open_all() -> Dictionary:
	if not is_instance_valid(_cells):return {"ok":false}
	if not _opening_all:
		var first: int=page*PER_PAGE
		var end: int=mini(results.size(),first+PER_PAGE)
		_opening_all=true
		_open_all_on_frames.call_deferred(_cells.get_instance_id(),first,end)
	return {"ok":true}

func _open_all_on_frames(scene_id: int, first: int, end: int) -> void:
	# A deferred coroutine does not retain its RefCounted receiver. Keep it
	# alive until the next frame can notice the closed or replaced card page.
	var _lifetime: RefCounted=self
	var tree: SceneTree=Engine.get_main_loop()
	for index: int in range(first,end):
		await tree.process_frame
		if not is_instance_valid(_cells) or _cells.get_instance_id()!=scene_id or _cells.is_queued_for_deletion():return
		_card(index)
	_opening_all=false

## The full-screen tap: the next page, then close.
func _next() -> Dictionary:
	if not _page_revealed():return {"ok":true,"waiting":true}
	if page+1<pages():
		var previous: Node2D=_cells
		page+=1
		# The outer window and its Next/Close wiring stay mounted.
		var previous_trees: Variant=_stage_trees
		_stage_trees={}
		var filled: Dictionary=_fill(_scene,_out)
		_stage_trees=previous_trees
		if not filled.get("ok",false):
			page-=1
			return filled
		if is_instance_valid(previous):
			previous.hide()
			previous.queue_free()
		GradeFx.set_visible(self,_scene,_out,"Nd_ButtonSet/Btn_Open",true)
		last_result={"ok":true,"handled":true,"member":ROOT,"filled":filled}
		return last_result
	preload("res://scripts/ui/touch_guard.gd").hold(hud())
	return _close_requested()

func close() -> void:
	super.close()
	_cells=null
	_cell_out={}
	_opening.clear()
	_opening_all=false
	var done: Callable=on_closed
	on_closed=Callable()
	reveal_effect=Callable()
	if done.is_valid():done.call()

## 카드교체 바로가기: closes the result and opens 카드 다시 뽑기
## (source_main_card_change_window, where newly acquired cards wait).
func _open_card_change() -> Dictionary:
	var owner: Object=hud()
	close()
	if owner==null or not owner.has_method("open_card_change"):return {"ok":false,"code":"source_card_change_unavailable"}
	owner.call("open_card_change")
	return {"ok":true,"opened":"card_change"}

## The first unseen completed collection (world.card_collections) that
## requires one of the result cards: {id, name, card}, or {}.
func completed_collection() -> Dictionary:
	var owner: Object=hud()
	var game: Object=world()
	var runtime: Object=game.get("card_collections") if game!=null else null
	if not CHANGE_CATEGORIES.has(category) or runtime==null or owner==null or not owner.has_method("collection_row_unseen"):return {}
	for view: Variant in results:
		if not view is Dictionary or bool((view as Dictionary).get("pity_reward",false)):continue
		var card: String=Cards.card_id(view)
		if card.is_empty():continue
		for row: Dictionary in runtime.snapshot(category,card):
			if bool(row.get("completed",false)) and owner.collection_row_unseen("card",str(row.get("id",""))):
				return {"id":str(row.get("id","")),"name":str(row.get("name","")),"card":card}
	return {}

## 컬렉션 완성 바로가기: closes the result and opens the deck's 컬렉션
## window on the result card.
func _open_collection() -> Dictionary:
	var completed: Dictionary=completed_collection()
	if completed.is_empty():return {"ok":false,"code":"source_fusion_collection_none"}
	var owner: Object=hud()
	var deck: String=category
	close()
	if owner==null or not owner.has_method("open_normal_card_collections"):return {"ok":false,"code":"source_card_collection_unavailable"}
	owner.call("open_normal_card_collections",deck,str(completed.card))
	return {"ok":true,"opened":"card_collection","collection":completed.id}

## Only this window closes (the card window under it stays).
func _close_requested() -> Dictionary:
	close()
	return {"ok":true,"closed":true}

## --- Double tap (presentation_skip.gd): every card of the page -----------------

func skippable() -> bool:
	return is_open() and (not _page_revealed() or Skip.running(_scene))

func skip_presentation() -> bool:
	if not _page_revealed():_open_all()
	return Skip.finish(_scene) or skippable()
