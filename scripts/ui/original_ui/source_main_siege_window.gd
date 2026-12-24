extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 공성전 window (Siege_All: 성 이동 / 선포) and its declaration
## page (Siege_Etc_Proclaim) over the 켄트 성 공성전 (scripts/siege523/castle_war.gd,
## world.ai_users.war), which owns every rule, price and save. The castle row is
## the original Siege_List_Castle, read from the scoped complete pack.
## TWILIGHT choices, as the original data does not tell them: the holder's two
## inner places are 성문 안쪽 and 수호탑 (the original names three, 켄트 has two
## locations); 공성전 이동 becomes 면류관 획득 inside the castle once the tower
## has fallen (castle_war.gd says what is still missing).
## Left out (no TWILIGHT feature): 공격 설정, 공성 병기, help. The castle row
## opens the page of the castle's benefits (castle_panel.gd).
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const IMAGES=preload("res://scripts/ui/source523_image_assets.gd")
const COMPLETE=preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const ROWS_INDEX="res://data/ui/current523_siege_rows_index.json"
const ROOT="UI/FloatingUi/Siege_All.csb"
const PROCLAIM="UI/FloatingUi/Siege_Etc_Proclaim.csb"
const CASTLE_ROW="UI/FloatingUi/Siege_List_Castle.csb"
## move (성 이동) / declare (선포) of Siege_All, or proclaim (its own page).
var page: String="move"
## The castle the window is about (castle_rules.gd CASTLES).
var castle: int=0
var _rows_pack: RefCounted
var _rows_pack_read: bool=false
var _timer: Timer
var _shown: String=""

func required_members() -> Array[String]:
	return [ROOT,PROCLAIM]

func _root_member() -> String:
	return PROCLAIM if page=="proclaim" else ROOT

## Siege_All_Layout and Siege_Etc_Proclaim_Layout sit at (191.3, 345).
func _root_position() -> Vector2:
	return Vector2(191.3,-345.0)

func _pack_for(member: String) -> RefCounted:
	if member!=CASTLE_ROW or _pack.manifest.get("scenes",{}).has(member):return _pack
	if not _rows_pack_read:
		_rows_pack_read=true
		var pack: RefCounted=COMPLETE.open_selected(ROWS_INDEX)
		if pack!=null and pack.manifest.get("scenes",{}).has(member):_rows_pack=pack
	return _rows_pack if _rows_pack!=null else _pack

func _war() -> Object:
	var owner: Object=world()
	var users: Variant=owner.get("ai_users") if owner!=null else null
	if not users is Object:return null
	return users.castle_war(castle) if castle>0 else users.shown_war()

func _wars() -> Array:
	return world().ai_users.wars

func open(parent: Node, first: String="move") -> Dictionary:
	castle=0
	var war: Object=_war()
	if war==null or not war.status().get("ok",false):return _fail("source_siege_window_runtime_unavailable")
	castle=war.castle
	if not _pack_for(CASTLE_ROW).manifest.get("scenes",{}).has(CASTLE_ROW):return _fail("source_siege_window_row_unavailable")
	page=first
	var opened: Dictionary=open_window(parent)
	if opened.get("ok",false):_watch(parent)
	return opened

func close() -> void:
	if is_instance_valid(_timer):_timer.queue_free()
	_timer=null
	super.close()

## The clock runs in place; anything else that changed builds the page again.
func _watch(parent: Node) -> void:
	if is_instance_valid(_timer):_timer.queue_free()
	_timer=Timer.new()
	_timer.wait_time=1.0
	_timer.timeout.connect(_second)
	parent.add_child(_timer)
	_timer.start()

func _state(now: Dictionary) -> String:
	return JSON.stringify([now.running,now.declared,now.owner,now.get("holder",""),_war().crown_here(),_war().declare_problem()])

func _second() -> void:
	if not is_open() or world()==null:return
	var now: Dictionary=_war().status()
	if _state(now)!=_shown:_stage()
	elif page!="proclaim":_write_clock(now)

func _clock(now: Dictionary) -> String:
	return _war().RULES.clock(int(now.left if now.running else now.next))

func _write_clock(now: Dictionary) -> void:
	var at: Dictionary=_locate(_scene,_out,"Time/Label")
	if not at.get("ok",false):return
	var node: Node=at.player.source_nodes[at.offset]
	if node.has_meta("source_text"):node.get_meta("source_text").set_source_text(_clock(now))

func _spec() -> Dictionary:
	var war: Object=_war()
	var now: Dictionary=war.status()
	_shown=_state(now)
	var spec: Dictionary={"Btn_Close":{"activate":Callable(self,"_back" if page=="proclaim" else "_close_requested")}}
	if page=="proclaim":
		spec["Cost/Label_Cost"]={"role":"source_text","text":_number(war.cost()) if war.cost()>0 else "무료"}
		spec["Btn_Proclaim"]={"activate":Callable(self,"_declare"),"visible":not now.declared or now.running}
		spec["Btn_Cancel"]={"activate":Callable(self,"_withdraw"),"visible":now.declared and not now.running}
		return spec
	for name: String in ["Siege_Tap_Alliance","Siege_Tap_Weapon","Btn_Alliance_On","Btn_Alliance_Off","Btn_SiegeWeapon_On","Btn_SiegeWeapon_Off","Btn_SiegeWeapon_Disabled","Btn_HelpBox"]:spec[name]={"exclude":true}
	var moving: bool=page=="move"
	spec["Btn_Move_On"]={"visible":moving}
	spec["Btn_Move_Off"]={"visible":not moving,"activate":Callable(self,"_page").bind("move")}
	spec["Btn_Mercenary_On"]={"visible":not moving}
	spec["Btn_Mercenary_Off"]={"visible":moving,"activate":Callable(self,"_page").bind("declare")}
	spec["Time/Label"]={"role":"source_text","text":_clock(now)}
	if not moving:
		spec["Siege_Tap_Move"]={"exclude":true}
		spec["Siege_Tap_Etc"]={"visible":true}
		spec["Panel_Proclaim/Btn_Normal"]={"activate":Callable(self,"_page").bind("proclaim")}
		var tip: String=war.declare_problem() if not now.declared or now.running else ""
		if not tip.is_empty():spec["Siege_Tap_Etc/Label_Tip"]={"role":"source_text","text":tip,"cocos_wrap":true}
		return spec
	spec["Siege_Tap_Etc"]={"exclude":true}
	spec["Siege_Tap_Move/Cost/Label_Cost"]={"role":"source_text","text":_number(int(war.rules().travel))}
	if war.crown_here():
		for name: String in ["Nd_Outside","Nd_Inside"]:spec[name]={"exclude":true}
		spec["Btn_Move_Siege"]={"visible":true,"activate":Callable(self,"_claim")}
		spec["Btn_Move_Siege/Label"]={"role":"source_text","text":"면류관 획득"}
		return spec
	spec["Btn_Move_Siege"]={"exclude":true}
	if war.player_holds():
		spec["Nd_Outside"]={"exclude":true}
		spec["Nd_Inside/Btn_Move_Center"]={"exclude":true}
		for side: Array in [["Left","gate"],["Right","tower"]]:
			spec["Nd_Inside/Btn_Move_"+side[0]]={"activate":Callable(self,"_travel").bind(side[1])}
			spec["Nd_Inside/Btn_Move_%s/Label"%side[0]]={"role":"source_text","text":str(war.RULES.PLACE_NAMES[side[1]])}
	else:
		spec["Nd_Inside"]={"exclude":true}
		for side: Array in [["Left","left"],["Center","center"],["Right","right"]]:spec["Nd_Outside/Btn_Move_"+side[0]]={"activate":Callable(self,"_travel").bind(side[1])}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	if page=="declare":return {"ok":true}
	var war: Object=_war()
	var rows: Array=[]
	var shown: Array=_wars().filter(func(each: Object) -> bool:return each.status().ok)
	for each: Object in shown:
		var now: Dictionary=each.status()
		var keeper: String=str(now.holder if now.running else now.owner)
		var chosen: bool=each.castle==castle
		rows.append({"member":CASTLE_ROW,"spec":{
			"Label_Title":{"role":"source_text","text":str(now.name)},
			"Nd_Clan/Label_Clan":{"role":"source_text","text":war.RULES.text("UITextData_Korean",19203,"소유 혈맹 : {0}",[keeper])},
			"Nd_Proclaim":{"visible":now.declared and not now.running},
			"Btn_Normal":{"exclude":true} if chosen else {"enabled_variants_only":true,"activate":Callable(self,"_choose").bind(each.castle)},
			"Btn_Pressed":{"visible":true,"enabled_variants_only":true,"activate":Callable(self,"_castle")} if chosen else {"exclude":true},"Btn_Disabled":{"exclude":true}}})
	var filled: Dictionary=_fill_list(root,out,"ListView" if page=="proclaim" else "Siege_Tap_Move/ListView",rows)
	if not filled.get("ok",false):return filled
	# The row is drawn with 켄트 성's picture; the others have their own.
	for index: int in shown.size():
		if shown[index].castle!=war.RULES.KENT:_picture(filled.scenes[index],filled.outs[index],"Sprite_Location",int(war.RULES.SOURCE.row("CastleClass",shown[index].castle).get("AssetID",0)))
	if page=="proclaim" and not war.wallet().is_empty():_picture(root,out,"Cost/Ico_Time",war.RULES.COIN_PICTURE)
	return filled

## Another original picture in the place of the authored one.
func _picture(root: Node2D, out: Dictionary, suffix: String, asset: int) -> void:
	var found: Dictionary=IMAGES.resolve_asset(asset)
	var at: Dictionary=_locate(root,out,suffix)
	var node: Variant=at.player.source_nodes.get(at.offset) if at.get("ok",false) else null
	var sprite: Variant=node.get_meta("source_sprite") if is_instance_valid(node) and node.has_meta("source_sprite") else null
	if not found.get("texture") is Texture2D or not sprite is Sprite2D:return
	var area: Vector2=sprite.get_rect().size
	sprite.region_enabled=false
	sprite.texture=found.texture
	sprite.scale*=area/found.texture.get_size()

func _choose(id: int) -> Dictionary:
	castle=id
	return _stage()

## --- Actions -----------------------------------------------------------------

func _page(next: String) -> Dictionary:
	page=next
	return _stage()

func _back() -> Dictionary:
	return _page("declare")

func _declare() -> Dictionary:
	var war: Object=_war()
	var problem: String=war.declare_problem()
	if not problem.is_empty():
		_message(problem)
		return {"ok":true,"refused":problem}
	FeatureReview.request(hud(),"공성 선포","%s\n선포 비용: %s %s" % [war.RULES.text("UITextData_Korean",18863,"{0}에 선포하시겠습니까?",[war.rules().name]),_number(war.cost()),war.wallet_name()],"선포",func(_count: int) -> void:_done(war.declare()))
	return {"ok":true,"confirming":"declare"}

func _withdraw() -> Dictionary:
	var war: Object=_war()
	FeatureReview.request(hud(),"공성 선포 취소",war.RULES.text("UITextData_Korean",18873,"{0} 선포를 취소하시겠습니까?",[war.rules().name]),"선포 취소",func(_count: int) -> void:_done(war.withdraw()))
	return {"ok":true,"confirming":"withdraw"}

func _done(result: Dictionary) -> void:
	_message(str(result.reason))
	if is_open():_stage()

func _claim() -> Dictionary:
	var result: Dictionary=_war().claim()
	_message(str(result.reason))
	if result.ok:_close_requested()
	elif is_open():_stage()
	return result

func _castle() -> Dictionary:
	var owner: Object=hud()
	var id: int=castle
	_close_requested()
	owner.open_kent_castle523(id)
	return {"ok":true,"opened":"castle"}

func _travel(place: String) -> Dictionary:
	var war: Object=_war()
	var problem: String=war.travel_problem(place)
	if not problem.is_empty():
		_message(problem)
		return {"ok":true,"refused":problem}
	var owner: Object=hud()
	_close_requested()
	_go.call_deferred(war,place,owner)
	return {"ok":true,"moving":place}

static func _go(war: Object, place: String, owner: Object) -> void:
	var moved: Dictionary=await war.travel(place)
	if is_instance_valid(owner):owner.show_message(str(moved.reason))
