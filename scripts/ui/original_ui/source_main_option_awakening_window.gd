extends "res://scripts/ui/original_ui/source_main_change_page.gd"
## Original, shared card option-awakening page. All prices, experience,
## cards, eligibility, RNG and persistence come from the existing World owner.
## Registered material is a UI-only selection; a separate review is mandatory.
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const ROOT="UI/Change/Change_Awaken_All.csb"
const OPTION="UI/Change/Change_Awaken_Option.csb"
const EMPTY="UI/Change/Change_Card_A_Empty.csb"
const AMOUNT="UI/Change/Change_Card_A_Amount.csb"
const ROOT_SHA="1a790cb7a91c8eac69562dd904bc82c9bb52fe4ab7a8ab2c2202ea16b01d2836"
const OPTION_SHA="07b1c4d81d3598b929e30db5857628131b1ec71c8df659db7d613508a50a87f5"
const P="Nd_Awaken_Option/"
const LEVEL=P+"Nd_LevelUp/"
const OUTSIDE=P+"Nd_List_Card/"
const RIGHT=OUTSIDE+"ListView_Swipe"
const PICKED=LEVEL+"ListView_Material"
const BONUS=LEVEL+"Nd_ChangeAwakenOption/ListView"
const Locks=preload("res://scripts/cards/card_lock523.gd")
const BONUS_LIST_OFFSET: int=40112
const BONUS_TEXT_OFFSET: int=40164
const BONUS_MARKER_OFFSET: int=40212
const BONUS_ROW_PITCH: float=18.0
const PRIMARY=LEVEL+"Btn_Production"
const PAGE_SIZE=9
var _snapshot: Dictionary={}
var _materials: Dictionary={}
var _selected: Dictionary={}
var _shown: Array[String]=[]
var _filter: String="전체"
var _page_index: int=0
var _dialog: WeakRef
var _epoch: int=0
var _candidate_views: Dictionary={}
var _registered_views: Dictionary={}

func required_members() -> Array[String]:
	var members: Array[String]=[ROOT,OPTION,EMPTY,AMOUNT,GRADE_ROW]
	for member: String in GRADE_MEMBERS.values():members.append(member)
	return members

func _root_member() -> String:
	return ROOT

func configure(pack: RefCounted, host: Node) -> Dictionary:
	# An absent authored scene is the kit's unavailable path, not a bad
	# identity. Do that check without binding a complete but untrusted pack.
	var scenes: Dictionary=pack.manifest.get("scenes",{})
	for member: String in required_members():
		if not scenes.has(member):return super.configure(pack,host)
	var files: Dictionary=pack.manifest.get("files",{})
	if files.get(ROOT,{}).get("sha256")!=ROOT_SHA or files.get(OPTION,{}).get("sha256")!=OPTION_SHA:
		return _fail("source_option_awakening_identity_mismatch")
	return super.configure(pack,host)

func open(parent: Node, snapshot: Dictionary) -> Dictionary:
	if not _supports(snapshot):return _fail("source_option_awakening_target_unsupported")
	_reset_selection()
	_scrolls.erase(BONUS)
	category=str(snapshot.category)
	_publish(snapshot)
	return open_window(parent)

func _supports(snapshot: Dictionary) -> bool:
	return snapshot.get("ok",false) and snapshot.get("category") in ["변신","마법인형","성물"] and not str(snapshot.get("target_id","")).is_empty() and GRADE_MEMBERS.has(str(snapshot.get("target_record",{}).get("grade","")))

func apply_snapshot(snapshot: Dictionary) -> Dictionary:
	if not _supports(snapshot) or snapshot.get("category")!=category or snapshot.get("target_id")!=_snapshot.get("target_id"):
		return _fail("source_option_awakening_target_changed")
	# An awakening attempt changes progress and gold. The same target,
	# portraits and option rows can keep their original scenes.
	var keep_rows: bool = is_open() and last_result.get("ok",false) and _selected.is_empty()
	for field: String in ["target_record", "materials", "bonus_options", "slot_definitions"]:
		keep_rows = keep_rows and _snapshot.get(field) == snapshot.get(field)
	var previous_options: Array = _bonus_option_lines(_snapshot) if keep_rows else []
	_epoch+=1
	cancel_review()
	if snapshot.get("revision")!=_snapshot.get("revision"):_selected.clear()
	_publish(snapshot)
	if keep_rows and _refresh_progress():
		var options: Array = _bonus_option_lines(_snapshot)
		if options == previous_options: return last_result
		var refreshed: Dictionary = _fill_bonus_options(_scene,_out,options)
		if refreshed.get("ok",false):
			last_result.filled.options_shown = refreshed.rows
			return last_result
	return _stage()

func _publish(snapshot: Dictionary) -> void:
	_snapshot=snapshot
	_materials.clear()
	for row: Dictionary in snapshot.get("materials",[]):
		if Locks.locked(world(),category,str(row.get("id",""))):continue
		if GRADE_MEMBERS.has(str(row.get("record",{}).get("grade",""))) and int(row.get("spare",0))>0 and int(row.get("experience_per_card",0))>0:
			_materials[str(row.id)]=row
	for id: String in _selected.keys():
		if int(_selected[id])>int(_materials.get(id,{}).get("spare",0)):_selected.erase(id)

func _reset_selection() -> void:
	_epoch+=1
	cancel_review()
	_selected.clear()
	_filter="전체"
	_page_index=0

func close() -> void:
	_reset_selection()
	_candidate_views.clear()
	_registered_views.clear()
	super.close()

func cancel_review() -> bool:
	var dialog: Variant=_dialog.get_ref() if _dialog!=null else null
	_dialog=null
	if not is_instance_valid(dialog) or dialog.is_queued_for_deletion() or not dialog.visible:return false
	dialog.dismiss()
	return true

func review_open() -> bool:
	var dialog: Variant=_dialog.get_ref() if _dialog!=null else null
	return is_instance_valid(dialog) and not dialog.is_queued_for_deletion() and dialog.visible

func _query() -> Array[String]:
	var out: Array[String]=[]
	for id: String in _materials:
		if _filter=="전체" or _filter==str(_materials[id].record.grade):out.append(id)
	return out

func _fee() -> int:
	var value: int=0
	for id: String in _selected:value+=int(_selected[id])*int(_materials[id].get("cost_per_card",0))
	return value

func _gained() -> int:
	var value: int=0
	for id: String in _selected:value+=int(_selected[id])*int(_materials[id].experience_per_card)
	return value

func _remaining() -> int:
	return maxi(0,int(_snapshot.required_experience)-int(_snapshot.experience))

## The label's place fits "00.0000%" and "Exp" hangs on its left edge.
static func _percent_text(value: float) -> String:
	return "100%" if value>=100.0 else "%.4f%%" % value

func _experience_percent(units: int) -> float:
	return 100.0*float(units)/float(maxi(1,int(_snapshot.required_experience)))

func _attempt_mode() -> bool:
	return _remaining()==0

func _can_register() -> bool:
	return bool(_snapshot.get("can_feed",false)) and _remaining()>0

func _can_submit() -> bool:
	if _attempt_mode():return bool(_snapshot.get("can_awaken",false))
	return _can_register() and not _selected.is_empty() and _fee()<=int(_snapshot.gold)

func _progress_spec() -> Dictionary:
	var attempted: bool=_attempt_mode()
	var current: int=int(_snapshot.experience)
	var after: int=current+mini(_remaining(),_gained())
	var was_awakened: bool=bool(_snapshot.get("awakened",false))
	var tip: String=str(_snapshot.get("blocked_reason",""))
	if tip.is_empty():
		if was_awakened:tip="이미 옵션 각성한 카드입니다."
		elif not _snapshot.get("owned",false):tip="먼저 대상 카드를 획득하세요."
		# UITextData_Korean 47452 / 47462 / 52658: one sentence per category.
		else:tip="※ 사용한 %s 카드는 복구 되지 않습니다. 반드시 확인 후 등록 바랍니다." % category
	return {P+"Label_Tip":_text(tip),
		LEVEL+"ProgressBar_Exp":{"role":"source_percent","percent":_experience_percent(current)},
		LEVEL+"Panel_Exp_Before/Label_Exp_0":_text(_percent_text(_experience_percent(current))),
		LEVEL+"Panel_Exp_After/Label_Exp_0":_text(_percent_text(_experience_percent(after))),
		LEVEL+"Label_Skill_Percent":_text("성공 확률 %.2f%%" % float(_snapshot.success_chance_pct)),
		LEVEL+"Nd_Exp_Retrieval":{"visible":attempted and not was_awakened},
		LEVEL+"Nd_Exp_Retrieval/Label_Exp_Retrieval_Percent":_text("실패 시 %.4f%% 유지" % _experience_percent(int(_snapshot.failure_refund_experience))),
		PRIMARY:{"activate":Callable(self,"_review"),"displaystate":_can_submit()},
		PRIMARY+"/Text_Price":_text(_number(int(_snapshot.attempt_cost) if attempted else _fee())),
		PRIMARY+"/Normal/Label":_text("각성 시도" if attempted else "경험치 주입"),
		PRIMARY+"/Disabled/Label":_text("각성 시도" if attempted else "경험치 주입"),
		OUTSIDE+"Btn_Use_All":{"activate":Callable(self,"_auto_register"),"displaystate":_can_register() and not _shown.is_empty()},
		OUTSIDE+"Btn_Cancel_All":{"activate":Callable(self,"_clear_selection"),"displaystate":not _selected.is_empty()}}

func _spec() -> Dictionary:
	_shown=_query()
	var pages: int=maxi(1,ceili(float(_shown.size())/float(PAGE_SIZE)))
	_page_index=clampi(_page_index,0,pages-1)
	var spec: Dictionary={"Change_Awaken_Skill":{"exclude":true},"Change_Awaken_SkillExp":{"exclude":true},
		"Nd_Awaken_Tab_2":{"exclude":true},"Nd_Awaken_Tab_1/Btn_Option_On":{"activate":Callable(self,"_ignore")},
		"Nd_Awaken_Tab_1/Btn_Skill_Off":({"exclude":true} if category=="성물" else {"visible":true, "activate":Callable(self, "_open_skill")}),"Nd_Awaken_Tab_1/Btn_Skill_On":{"exclude":true},
		"Nd_Awaken_Tab_1/Btn_Exp_Off":({"exclude":true} if category=="성물" else {"visible":true,"activate":Callable(self,"_open_skill").bind("exp")}),"Nd_Awaken_Tab_1/Btn_Exp_On":{"exclude":true},
		"Btn_Close":{"activate":Callable(self,"_close_requested")},
		"Nd_Awaken_Clear":{"exclude":true},"CardChange_Popup_CollectionView":{"exclude":true},
		"Nd_Bg/Fx_Img_BG_Particle":{"exclude":true},"Fx_Start":{"exclude":true},"Fx_Soul":{"exclude":true},
		"Fx_Result":{"exclude":true},"Fx_Awaken":{"exclude":true},"Fx_Whitescreen_0":{"exclude":true},
		"Particle_9_0":{"exclude":true},"Sprite_81":{"exclude":true},
		"Nd_Content/Btn_Back":{"activate":Callable(self,"_back")},
		# 실패 이력 (TJ coupon records) was removed with the coupon system (2026-12-08).
		"Nd_Fail_History":{"visible":false},
		P+"Btn_HelpBox":{"activate":Callable(self,"_explain")},
		LEVEL+"Label_Title":GradeFx.name_spec(_snapshot.target_record,str(_snapshot.target_record.get("name",""))),
		LEVEL+"Panel_Exp_After/Label_Level":{"visible":false},
		LEVEL+"Panel_Exp_After/Fx_Levelup":{"exclude":true},
		LEVEL+"Nd_Exp_Retrieval/Label_Notice":{"visible":false},
		LEVEL+"Nd_Card/Card/Panel_Root/Btn_Plus":{"exclude":true},
		LEVEL+"Fx_CardSelect_Material":{"exclude":true},
		LEVEL+"Fx_Btn_Production":{"exclude":true},
		LEVEL+"Btn_Probability":{"activate":Callable(self,"_explain")},
		BONUS:{"row_offsets":[],"input":Callable(self,"_list_input").bind(BONUS)},BONUS+"/Label_Option":{"exclude":true},
		# No displaystate: their Disabled picture is the editor's grey default
		# (Default/Button_Disable.png). A press at an end stays on the page.
		OUTSIDE+"Btn_Prev":{"activate":Callable(self,"_paginate").bind(-1)},
		OUTSIDE+"Btn_Next":{"activate":Callable(self,"_paginate").bind(1)},
		OUTSIDE+"Label_PageInfo":_text("%d / %d" % [_page_index+1,pages]),
		OUTSIDE+"Label_Title":_text(category+" 카드"),
		OUTSIDE+"Nd_Notice":{"visible":_shown.is_empty()},
		OUTSIDE+"Fx_CardSelect":{"exclude":true}}
	spec.merge(_progress_spec())
	return spec

func _refresh_progress() -> bool:
	var spec: Dictionary = _progress_spec()
	for path: String in spec:
		var hit: Dictionary = _locate(_scene,_out,path)
		if not hit.get("ok",false): return false
		for field: String in spec[path]:
			if field not in ["text","percent","visible","displaystate"]: continue
			var changed: Dictionary = hit.player.call("set_bound_"+field,hit.offset,spec[path][field])
			if not changed.get("ok",false): return false
	for id: String in _candidate_views:
		_set_bound(_candidate_views[id].check,"set_bound_displaystate",_can_register() and int(_materials[id].spare)>0)
	last_result.filled.cost = int(_snapshot.attempt_cost) if _attempt_mode() else 0
	return true

static func _text(value: String) -> Dictionary:
	return {"role":"source_text","text":value}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var classes: Array=[]
	for grade: String in SIDEBAR:
		var amount: int=0
		for id: String in _materials:
			if grade=="전체" or _materials[id].record.grade==grade:amount+=int(_materials[id].spare)
		classes.append(_grade_row(grade,"(%s)" % _number(amount),grade==_filter,Callable(self,"_select_filter").bind(grade)))
	var menu: Dictionary=_fill_list(root,out,P+"ListView_Class",classes)
	if not menu.get("ok",false):return menu
	var page: Array=[]
	for index: int in range(_page_index*PAGE_SIZE,mini(_shown.size(),(_page_index+1)*PAGE_SIZE)):
		var id: String=_shown[index]
		page.append(_material_row(id,false))
	var groups: Array=[]
	for row: int in range(3):
		var cards: Array=page.slice(row*3,row*3+3)
		var candidates: Dictionary=_fill_list(root,out,RIGHT+"/ListView_%d" % (row+1),cards,2.0,false,3)
		if not candidates.get("ok",false):return candidates
		groups.append([candidates,cards])
	var registered: Array=[]
	for id: String in _selected:registered.append(_material_row(id,true))
	var picked: Dictionary=_fill_list(root,out,PICKED,registered,4.0,true)
	if not picked.get("ok",false):return picked
	var title_card: Dictionary=_card_row(_snapshot.target_record,false,Callable())
	title_card.spec["Panel_Root/CB_Check"]={"exclude":true}
	var target_out: Dictionary={}
	var art: Dictionary=_scene_of(title_card.member,title_card.spec,target_out)
	if not art.get("ok",false):return art
	var home: Dictionary=_locate(root,out,LEVEL+"Nd_Card/Card")
	if not home.get("ok",false):
		art.scene.free()
		return home
	var anchor: Node2D=home.player.source_nodes.get(home.offset)
	anchor.add_child(art.scene)
	var picture: bool=_card_picture(art.scene,target_out,_snapshot.target_record)
	var painted: int=0
	var candidates_next: Dictionary={}
	var registered_next: Dictionary={}
	groups.append([picked,registered])
	for group: Array in groups:
		for i: int in range(group[1].size()):
			var row: Dictionary=group[1][i]
			var built: Dictionary=_decorate_material(group[0].scenes[i],group[0].outs[i],row)
			if not built.get("ok",false):return built
			if built.picture:painted+=1
			var entries: Dictionary=registered_next if row.registered else candidates_next
			entries[row.id]=built
	var options: Dictionary=_fill_bonus_options(root,out,_bonus_option_lines(_snapshot))
	if not options.get("ok",false):return options
	_candidate_views=candidates_next
	_registered_views=registered_next
	return {"ok":true,"category":category,"target_id":_snapshot.target_id,"target_picture":picture,
		"material_pictures":painted,"eligible":_materials.size(),"page_slots":page.size(),"registered":_selected.duplicate(),
		"cost":int(_snapshot.attempt_cost) if _attempt_mode() else _fee(),"options_shown":options.rows}

func _bonus_option_lines(snapshot: Dictionary) -> Array:
	var lines: Array=[]
	if snapshot.get("awakened",false):
		var applied: Array=snapshot.get("applied_options",[])
		var pending: Array=snapshot.get("pending_options",[])
		if not applied.is_empty():lines.append("각성 적용 효과")
		lines.append_array(applied)
		if not pending.is_empty():lines.append("현재 적용되지 않는 원본 옵션")
		lines.append_array(pending)
	else:
		var preview: Array=snapshot.get("bonus_options",[])
		if not preview.is_empty():lines.append("각성 시 추가 능력")
		lines.append_array(preview)
	if category in ["마법인형","성물"]:
		for slot: Dictionary in snapshot.get("slot_definitions",[]):
			if int(slot.get("group",{}).get("SlotIndex",0))!=11:continue
			lines.append("추가 성물 슬롯 각성 효과" if category=="성물" else "추가 인형 슬롯 각성 효과")
			lines.append_array(slot.get("labels",[]))
	if lines.is_empty():lines.append("확인된 각성 옵션이 없습니다.")
	return lines

func _fill_bonus_options(root: Node2D, out: Dictionary, lines: Array) -> Dictionary:
	var list: Dictionary=_list(root,out,BONUS)
	if not list.get("ok",false):return list
	var scope: Array[int]=[BONUS_TEXT_OFFSET,BONUS_MARKER_OFFSET]
	var bindings: Dictionary={BONUS_LIST_OFFSET:{"role":"source_list","row_offsets":[BONUS_TEXT_OFFSET],"input":Callable(self,"_list_input").bind(BONUS)}}
	var rows: Array[Node2D]=[]
	for index: int in lines.size():
		bindings[BONUS_TEXT_OFFSET]=_text(str(lines[index]))
		var template:=Scene.new()
		var built: Dictionary=template.configure_nodes(_pack,OPTION,scope,bindings)
		if not built.get("ok",false):
			template.free()
			for staged: Node2D in rows:staged.free()
			return built
		var row: Node2D=template.source_nodes[BONUS_TEXT_OFFSET]
		# The template includes the ListView and the entire authoring path
		# above it. Move just the arranged row to the live ListView so that
		# its parent coordinates and clip are applied once.
		row.position.y+=float(index)*BONUS_ROW_PITCH
		row.get_parent().remove_child(row)
		rows.append(row)
		template.free()
	var content: Node2D=list.content
	for old: Node in content.get_children():
		content.remove_child(old)
		old.queue_free()
	for row: Node2D in rows:content.add_child(row)
	var height: float=(list.size as Vector2).y
	var scroll: float=float(_scrolls.get(BONUS,{}).get("value",0.0))
	_scrolls[BONUS]={"content":content,"value":0.0,"min":minf(0.0,height-float(lines.size())*BONUS_ROW_PITCH)}
	_scroll_to(BONUS,scroll)
	return {"ok":true,"rows":lines.size()}

func _decorate_material(scene: Node2D, out: Dictionary, row: Dictionary) -> Dictionary:
	var picture: bool=_card_picture(scene,out,row.record)
	if not picture:_missing_portrait_name(scene,out,str(row.record.get("name","")),GradeFx.name_rgb(row.record))
	scene.set_meta("source_option_material",{"id":row.id,"selected":row.registered})
	var count_out: Dictionary={}
	var count: Dictionary=_scene_of(AMOUNT,_quantity_spec(int(row.amount)),count_out)
	if not count.get("ok",false):return count
	count.scene.position=AwakenMark.AMOUNT_ALIGN
	scene.add_child(count.scene)
	return {"ok":true,"scene":scene,"check":_locate(scene,out,"Panel_Root/CB_Check"),
		"count":_locate(count.scene,count_out,"Panel/Text_2"),"picture":picture}

## An inventory tap is only a draft edit. Keep the original shell, grades
## and nine source card rows mounted; refresh labels and just the newly
## added/removed registered card. Transactions still get a fresh snapshot.
func _update_selection() -> Dictionary:
	var list: Dictionary=_list(_scene,_out,PICKED)
	if not list.get("ok",false):return _stage()
	var previous: Variant=_stage_trees
	_stage_trees={}
	var gained: int=_gained()
	for id: String in _candidate_views:
		var view: Dictionary=_candidate_views[id]
		var left: int=int(_materials[id].spare)-int(_selected.get(id,0))
		_set_bound(view.count,"set_bound_text",str(left))
		_set_bound(view.check,"set_bound_displaystate",_can_register() and left>0 and gained<_remaining())
	for id: String in _registered_views.keys():
		if not _selected.has(id):
			var stale: Node2D=_registered_views[id].scene
			stale.hide()
			stale.queue_free()
			_registered_views.erase(id)
	var x: float=0.0
	var size: Vector2=list.size
	var key: String=list.key
	for id: String in _selected:
		var row: Dictionary=_material_row(id,true)
		if not _registered_views.has(id):
			var out: Dictionary={}
			var built: Dictionary=_scene_of(row.member,row.spec,out,key)
			if not built.get("ok",false):
				_stage_trees=previous
				return _stage()
			var added: Dictionary=_decorate_material(built.scene,out,row)
			if not added.get("ok",false):
				built.scene.free()
				_stage_trees=previous
				return _stage()
			_registered_views[id]=added
			built.scene.set_meta(ROW_LIST_META,key)
			_forward_row_drags(built.scene,key,_outer_list_key(_scene))
		var current: Dictionary=_registered_views[id]
		var geometry: Dictionary=_row_geometry(row.member)
		var bottom_left:=Vector2(x,size.y-geometry.size.y)
		if current.scene.get_parent()==null:_place(list.content,current.scene,geometry,bottom_left)
		else:
			var at: Vector2=bottom_left-(geometry.origin as Vector2)
			current.scene.position=Vector2(at.x,-at.y)
		_set_bound(current.count,"set_bound_text",str(row.amount))
		x+=float(geometry.size.x)+4.0
	_stage_trees=previous
	var covered: float=maxf(0.0,x-4.0)
	var saved_offset: float=float(_scrolls.get(key,{}).get("value",0.0))
	_scrolls[key]={"content":list.content,"min":minf(0.0,size.x-covered),"value":0.0,"axis":"x"}
	_scroll_to(key,saved_offset)
	_set_bound(_locate(_scene,_out,LEVEL+"Panel_Exp_After/Label_Exp_0"),"set_bound_text",_percent_text(_experience_percent(int(_snapshot.experience)+mini(_remaining(),gained))))
	_set_bound(_locate(_scene,_out,PRIMARY+"/Text_Price"),"set_bound_text",_number(_fee()))
	_set_bound(_locate(_scene,_out,PRIMARY),"set_bound_displaystate",_can_submit())
	_set_bound(_locate(_scene,_out,OUTSIDE+"Btn_Cancel_All"),"set_bound_displaystate",not _selected.is_empty())
	last_result.filled.registered=_selected.duplicate()
	last_result.filled.cost=_fee()
	return last_result

static func _set_bound(hit: Dictionary, method: String, value: Variant) -> void:
	if hit.get("ok",false):hit.player.call(method,hit.offset,value)

func _material_row(id: String, remove: bool) -> Dictionary:
	var row: Dictionary=_materials[id]
	var used: int=int(_selected.get(id,0))
	var choice: Dictionary=_card_row(row.record,false,Callable(self,"_select_material").bind(id,remove))
	choice.spec["Panel_Root/CB_Check"]["displaystate"]=remove or (_can_register() and used<int(row.spare) and _gained()<_remaining())
	choice["id"]=id
	choice["registered"]=remove
	choice["amount"]=used if remove else int(row.spare)-used
	return choice

## The original frame stays in place when a private portrait is unavailable.
## Show the exact card name within its slot; do not make anonymous duplicates
## selectable or substitute a different portrait.
static func _missing_portrait_name(scene: Node2D, out: Dictionary, title: String, rgb: Array=[]) -> void:
	var located: Dictionary=_locate(scene,out,"Panel_Root")
	if not located.get("ok",false):return
	var host: Node2D=located.player.source_nodes.get(located.offset)
	var origin: Node=host.get_node_or_null("SourceContentOrigin")
	if origin==null:return
	var name_view:=Label.new()
	name_view.position=Vector2(10,-106)
	name_view.size=Vector2(104,70)
	name_view.text=title
	name_view.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	name_view.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	name_view.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	name_view.clip_text=true
	name_view.add_theme_font_size_override("font_size",13)
	if rgb.size()==3:name_view.add_theme_color_override("font_color",Color8(int(rgb[0]),int(rgb[1]),int(rgb[2])))
	name_view.mouse_filter=Control.MOUSE_FILTER_IGNORE
	origin.add_child(name_view)

static func _quantity_spec(amount: int) -> Dictionary:
	return {"Panel/Img_ChageCard_Amount_Bg_1":{"exclude":true},"Panel/Img_Amount":{"exclude":true},"Panel/Text_1":{"exclude":true},
		"Panel/Text_2":_text(str(amount)),"Panel/Icon_New":{"exclude":true},"Panel/Btn_Book":{"exclude":true},
		"Panel/Change_Card_LevelUp":{"exclude":true},"Panel/Btn_Move":{"exclude":true},"Panel/Nd_Transcend":{"exclude":true}}

func _select_filter(grade: String) -> Dictionary:
	if review_open():return _fail("source_option_awakening_review_open")
	_filter=grade
	_page_index=0
	return _stage()

func _paginate(delta: int) -> Dictionary:
	if review_open():return _fail("source_option_awakening_review_open")
	var target: int=_page_index+delta
	if target<0 or target*PAGE_SIZE>=_shown.size():return {"ok":true,"same_page":true}
	_page_index=target
	return _stage()

func _select_material(_checked: bool, id: String, remove: bool) -> Dictionary:
	if review_open() or _dragged() or not _materials.has(id):return _fail("source_option_awakening_card_ineligible")
	var current: int=int(_selected.get(id,0))
	if remove:
		if current<=1:_selected.erase(id)
		else:_selected[id]=current-1
	elif _can_register() and current<int(_materials[id].spare) and _gained()<_remaining():
		_selected[id]=current+1
	else:return _fail("source_option_awakening_card_ineligible")
	return _update_selection()

func _clear_selection() -> Dictionary:
	if review_open():return _fail("source_option_awakening_review_open")
	_selected.clear()
	return _update_selection()

func _auto_register() -> Dictionary:
	if review_open() or not _can_register():return _fail("source_option_awakening_card_ineligible")
	var remaining: int=maxi(0,_remaining()-_gained())
	var available_gold: int=maxi(0,int(_snapshot.gold)-_fee())
	for id: String in _shown:
		if remaining<=0:break
		var row: Dictionary=_materials[id]
		var current: int=int(_selected.get(id,0))
		var unit: int=int(row.experience_per_card)
		var cost: int=int(row.get("cost_per_card",0))
		var count: int=mini(int(row.spare)-current,ceili(float(remaining)/float(unit)))
		if cost>0:count=mini(count,available_gold/cost)
		if count<=0:continue
		_selected[id]=current+count
		remaining-=count*unit
		available_gold-=count*cost
	return _update_selection()

func _open_skill(tab: String="skill") -> Dictionary:
	if review_open(): return _fail("source_option_awakening_review_open")
	var owner: Object = hud()
	if not is_instance_valid(owner): return _fail("source_skill_awakening_host_missing")
	owner.open_card_skill_awakening(category, str(_snapshot.target_id), tab)
	return {"ok":true}

func _back() -> Dictionary:
	return _route("open_catalog",[category])

func _explain() -> Dictionary:
	var text: String="성공 확률 %.2f%% · 각성 시도 %s 아데나\n실패하면 경험치 %.4f%%가 유지됩니다." % [
		float(_snapshot.success_chance_pct),_number(int(_snapshot.attempt_cost)),_experience_percent(int(_snapshot.failure_refund_experience))]
	_message(text)
	return {"ok":true,"probability":_snapshot.success_chance_pct}

func _review() -> Dictionary:
	if review_open() or not _can_submit():return _fail("source_option_awakening_review_unavailable")
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action") or owner.get_node_or_null("Root/TwilightConfirmation")!=null:
		return _fail("source_option_awakening_confirmation_unavailable")
	var attempt: bool=_attempt_mode()
	var frozen: Dictionary={"id":str(_snapshot.target_id),"category":category,"revision":int(_snapshot.revision),"epoch":_epoch,
		"materials":_selected.duplicate(),"terms":_terms(_snapshot,_selected,attempt),"attempt":attempt}
	var body: PackedStringArray=[str(_snapshot.target_record.get("name",""))]
	if attempt:
		body.append("시도 비용 %s 아데나 · 성공 확률 %.2f%%" % [_number(int(_snapshot.attempt_cost)),float(_snapshot.success_chance_pct)])
		body.append("실패해도 비용이 소모되고, 경험치 %.4f%%가 유지됩니다." % _experience_percent(int(_snapshot.failure_refund_experience)))
	else:
		for id: String in frozen.materials:body.append("%s × %d장" % [str(_materials[id].record.name),int(frozen.materials[id])])
		body.append("경험치 %.4f%% → %.4f%% · 비용 %s 아데나" % [_experience_percent(int(_snapshot.experience)),
			_experience_percent(int(_snapshot.experience)+mini(_remaining(),_gained())),_number(_fee())])
		if _gained()>_remaining():body.append("필요량을 넘는 경험치는 사라집니다.")
		body.append("최초 획득 카드는 보존됩니다.")
	var ask: String="confirm_awakening_action" if owner.has_method("confirm_awakening_action") else "confirm_action"
	var dialog: Control=owner.call(ask,"옵션 각성 확인","\n".join(body),"각성 시도" if attempt else "경험치 주입",
		Callable(self,"_confirm").bind(frozen))
	if not is_instance_valid(dialog):return _fail("source_option_awakening_confirmation_unavailable")
	_dialog=weakref(dialog)
	return {"ok":true,"reviewing":true}

static func _terms(snapshot: Dictionary, cards: Dictionary, attempt: bool) -> Dictionary:
	var terms: Dictionary={"exp":snapshot.get("experience"),"required":snapshot.get("required_experience")}
	if attempt:
		terms.merge({"allowed":snapshot.get("can_awaken"),"gold":snapshot.get("attempt_cost"),"chance":snapshot.get("success_chance_pct"),
			"refund":snapshot.get("failure_refund_experience")})
	else:
		terms["allowed"]=snapshot.get("can_feed")
		var remaining: Array=cards.keys()
		var rows: Dictionary={}
		for row: Dictionary in snapshot.get("materials",[]):
			var id: String=str(row.id)
			if cards.has(id) and int(cards[id])<=int(row.spare):
				rows[id]=[int(row.experience_per_card),int(row.get("cost_per_card",0))]
				remaining.erase(id)
		terms["materials"]=rows
		terms["unavailable"]=remaining
	return terms

func _confirm(_count: int, frozen: Dictionary) -> void:
	_dialog=null
	var owner: Object=hud()
	var game: Object=world()
	if owner==null or game==null or not is_open() or frozen.epoch!=_epoch:return
	var attempt: bool=bool(frozen.attempt)
	var latest: Dictionary=game.option_awakening.view(frozen.category,frozen.id)
	if not latest.get("ok",false) or frozen.revision!=int(latest.revision) or frozen.terms!=_terms(latest,frozen.materials,attempt):
		_message("보유 정보가 바뀌었습니다. 다시 확인해 주세요.")
		if latest.get("ok",false):apply_snapshot(latest)
		return
	_epoch+=1
	if attempt:owner.emit_signal("option_awakening_attempt_requested",frozen.category,frozen.id)
	else:owner.emit_signal("option_awakening_feed_requested",frozen.category,frozen.id,frozen.materials)
