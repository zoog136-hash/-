extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 클래스 성별 변경 window (ClassGenderChangeScene,
## ClassGenderChange_All with its tabs 성별 변경 and 주의 사항), opened by the
## 상점 product of that name (gender_change523.gd holds the rules).
## - 남 / 여 choose; the character on the left and the lit button follow. 구 매
##   lights only for the other sex (주의 사항, 이용 방법 1 and 2).
## - 기 본 / 신 화: both sexes' own body, and as the 신화변신 of the class.
## - 구 매 asks UITextData 52782 first. Then the player is logged out.
## Left out: 클래스 선택 (Btn_Select). The original texts never say what it
## does in this window, and the class cannot change here.
const Change=preload("res://scripts/characters/gender_change523.gd")
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const Classes=preload("res://scripts/lineagem_base508.gd")
const Sample=preload("res://scripts/ui/original_ui/source_class_sample.gd")
const Lobby=preload("res://scripts/characters/lobby_source_presentation.gd")
const LobbyPack=preload("res://scripts/characters/lobby_pack_holder.gd")
const Portrait=preload("res://scripts/characters/lobby_class_portrait.gd")
const SourceRows=preload("res://scripts/resources/current523_definition_rows.gd")
const Blend=preload("res://scripts/ui/original_ui/source_blend.gd")
const Materials=preload("res://scripts/ui/original_ui/source_material.gd")
const ROOT="UI/ClassGenderChangeScene.csb"
const ALL="UI/ClassGenderChange/ClassGenderChange_All.csb"
const TAB_CHANGE="UI/ClassGenderChange/ClassGenderChange_Tab_Change.csb"
const TAB_NOTICE="UI/ClassGenderChange/ClassGenderChange_Tab_Notice.csb"
const FX_MALE="UI/ClassChange/Fx_Gender_Male.csb"
const FX_FEMALE="UI/ClassChange/Fx_Gender_Female.csb"
## The records UI52 lacks: [offset, length, SHA-256] in the complete manifest.
const SPANS={ROOT:[29434726,2380,"3f7d5d10b11b49e3aa6b9e8c3e8aa5ae79555fc0df86e6c81d02daa4b22ce3e9"],
	ALL:[29170751,69021,"b763b409b8adf3bfe3ec58fa3a2da1fb76fb8708347909ed32f82daad8c2cf33"],
	TAB_CHANGE:[29239829,154556,"280fc089c12a4846ac4a484bb2ddc9cfca52135344203615da42da8fffedbd20"],
	TAB_NOTICE:[29394442,40251,"a143001ac9130325a9b3af045696b59bfb2b096c4f192ea8aa55e95dd61c0e2e"],
	FX_MALE:[29141254,29447,"87399be55fcac4f7b56026e790059fb5d54c4c0bc8cfa5cb81ecf063f144a511"],
	FX_FEMALE:[29111750,29467,"c4534ce4884cdc3998c62810bda50076e29d48040778a2e4510f9ca0599d7700"]}
const A="ClassGenderChange_All_Layout/"
const C=A+"ClassGenderChange_Tab_Change/"
const N=A+"ClassGenderChange_Tab_Notice/"
const INFO=C+"Panel_AppearancePreview/Nd_ClassGenderInfo/"
const SELECT=C+"Panel_ClassSelect/"
const NAMES={1:"Male",2:"Female"}
## Atlas_Icon Icn_<stem>.png of a class.
const STEMS={1:"knight",2:"elf",3:"magician",4:"darkelf",5:"berserker",7:"warrior",8:"prince",34:"gunner",52:"darkknight",81:"saintpaladin",94:"reaper",111:"godthunder",142:"spellblade"}
## BuffCard 신화변신: each class and sex has its own body (BuffCardByClass).
const MYTH_CARD="transform:m508:1:11152"
## Img_Floor's centre in Panel_ClassSample and CardSample's own scale.
const FLOOR=Vector2(156.0,140.0)
const SAMPLE_SCALE: float=1.5
## Panel_ClassInfo, and Nd_Pic_Char in it.
const FIGURE_SIZE=Vector2(326.0,428.0)
const FIGURE_AT=Vector2(163.0,32.0)
## UIStaticTextData names the classes of one sex today; the csb still holds
## an older list.
const ONE_SEX_KEY="CLASSGENDERCHANGE_TAB_NOTICE\\LISTVIEW\\PANEL_BUSINESS\\LABEL_NOTICE_1_2"
const ONE_SEX="- 성별 정보가 1개인 클래스는 상품을 구매할 수 없습니다. (대상 클래스: 마검사)"
const SHORT_TEXT="보유한 다이아가 부족하여 아이템을 구매할 수 없습니다."

## 0 until a sex is chosen.
var chosen: int=0
var myth: bool=false
var notice: bool=false
var _built_spec: Dictionary={}
var _figure: Control
var _stand_in: TextureRect
var _figure_host: Node2D
## One opened lobby pack for every figure this window shows: a figure's own
## would open it again for each press and wait for its worker when freed.
var _lobby_pack: RefCounted=LobbyPack.new()

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE and _lobby_pack!=null:_lobby_pack.close()

func required_members() -> Array[String]:
	return [ROOT,ALL,TAB_CHANGE,TAB_NOTICE,FX_MALE,FX_FEMALE]

func _root_member() -> String:
	return ROOT

func _root_position() -> Vector2:
	return Vector2.ZERO

## A pack without scenes, or an install without the records, is refused by the
## kit's own member check.
func configure(pack: RefCounted, owner: Node) -> Dictionary:
	var scenes: Dictionary=pack.manifest.get("scenes",{}) if pack!=null else {}
	var wider: RefCounted=null
	if not scenes.is_empty() and not scenes.has_all(required_members()):wider=ExtendedPack.over(pack,SPANS)
	return super.configure(wider if wider!=null else pack,owner)

func open(parent: Node) -> Dictionary:
	chosen=0
	myth=false
	notice=false
	return open_window(parent)

func close() -> void:
	_drop_figure()
	super.close()

func _job() -> String:
	return str(world().get("job_class"))

func _now() -> int:
	return int(world().get("source_gender_id"))

func _ready_to_buy() -> bool:
	return chosen!=0 and chosen==Change.other(world())

func _price() -> int:
	var shop: Object=world().get("source_shop")
	var catalog: Object=shop.get("catalog") if shop!=null else null
	return int(catalog.payment_quote(Change.PURCHASE,1).get("total",0)) if catalog!=null else 0

func _spec() -> Dictionary:
	var spec: Dictionary={A+"Nd_TopMenu/Btn_Close":{"activate":Callable(self,"_close_requested")},
		A+"Nd_Cost/Nd_Base/Label_Cost":{"role":"source_text","text":_number(_price())},
		A+"Nd_Cost/Nd_Sale":{"exclude":true},
		A+"ClassGenderChange_Tab_Change":{"visible":not notice},A+"ClassGenderChange_Tab_Notice":{"visible":notice},
		N+"ListView/Panel_Business/Label_Notice_1_2":{"role":"source_text","text":ONE_SEX},
		SELECT+"Btn_Select":{"exclude":true},SELECT+"Btn_Bg_Select":{"exclude":true},SELECT+"Label_Title":{"exclude":true}}
	for page: Array in [["ClassChange",false],["Notice",true]]:
		for lit: bool in [true,false]:
			spec[A+"Nd_TabMenu/Btn_%s_%s" % [page[0],"On" if lit else "Off"]]={"visible":(notice==page[1])==lit,"activate":Callable(self,"_show_notice").bind(page[1])}
	for page: Array in [["Basic",false],["Myth",true]]:
		for lit: bool in [true,false]:
			spec[INFO+"Nd_Tab/Btn_%s_%s" % [page[0],"On" if lit else "Off"]]={"visible":(myth==page[1])==lit,"activate":Callable(self,"_show_myth").bind(page[1])}
	var allowed: Array=world().source_class_genders(_job())
	for gender: int in NAMES:
		var name: String=NAMES[gender]
		var detail: String=INFO+"Nd_Detail_%s/" % name
		spec[detail+"Nd_ClassText/Label_Class"]={"role":"source_text","text":Change.title(_job(),gender)}
		spec[detail+"Nd_ClassText/Label_MyClass"]={"visible":gender==_now()}
		for sample: String in ["ClassSample_Basic","ClassSample_Myth"]:
			for part: String in ["CardSample_Shadow","CardSample","CardSample_Multi","CardSample_Screen"]:spec[detail+"Panel_ClassSample/%s/%s" % [sample,part]]={"exclude":true}
		spec[detail+"Panel_ClassSample/ClassSample_Basic"]={"visible":not myth}
		spec[detail+"Panel_ClassSample/ClassSample_Myth"]={"visible":myth}
		for lit: bool in [true,false]:
			spec[SELECT+"Nd_Gender/Btn_%s_%s" % [name,"On" if lit else "Off"]]={"visible":gender in allowed and (chosen==gender)==lit,"activate":Callable(self,"_choose").bind(gender)}
	var ready: bool=_ready_to_buy()
	spec[SELECT+"Nd_Message/Nd_Pass"]={"visible":ready}
	spec[SELECT+"Nd_Message/Nd_Fail"]={"visible":not ready}
	spec[SELECT+"Nd_Message/Nd_Pass/Label"]={"role":"source_text","text":Change.sentence(_job(),chosen if chosen!=0 else _now())}
	spec[SELECT+"Nd_Message/Nd_Fail/Label"]={"role":"source_text","text":"변경할 클래스를 선택하지 않았습니다."}
	spec[C+"Btn_Change"]={"activate":Callable(self,"_buy"),"displaystate":ready}
	spec[C+"Btn_Change/Normal"]={"visible":ready}
	spec[C+"Btn_Change/Disabled"]={"visible":not ready}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	_built_spec=_spec()
	var class_id: int=Classes.source_class_id(_job())
	var icons: int=0
	for part: Array in [["Nd_Pass",""],["Nd_Fail","_Off_Gray"]]:
		icons+=int(_class_icon(root,out,SELECT+"Nd_Message/%s/Icon" % part[0],"Icn_%s%s.png" % [STEMS.get(class_id,""),part[1]]))
	var context: Dictionary=world().call("_source_visual_context")
	var samples: int=0
	for gender: int in NAMES:
		if not gender in world().source_class_genders(_job()):continue
		context.gender_id=gender
		for pair: Array in [["ClassSample_Basic","class:current523"],["ClassSample_Myth",MYTH_CARD]]:
			var located: Dictionary=_locate(root,out,INFO+"Nd_Detail_%s/Panel_ClassSample/%s" % [NAMES[gender],pair[0]])
			var host: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
			if not host is Node2D:return _fail("source_gender_window_sample_missing")
			var sample: Node2D=Sample.new()
			sample.setup(pair[1],context)
			sample.position=Vector2(FLOOR.x,-FLOOR.y)
			sample.scale=Vector2.ONE*SAMPLE_SCALE
			(host as Node2D).add_child(sample)
			samples+=1
		for fx: Array in [[1,"Btn_Male_On/Fx_Gender_Male"],[2,"Btn_Female_On/Fx_Gender_Female"]]:
			if fx[0]!=gender:continue
			var light: Node2D=_project_of(root,out,SELECT+"Nd_Gender/"+fx[1])
			if light!=null:light.play("Fx_On",true)
	var pic: Dictionary=_locate(root,out,C+"Panel_AppearancePreview/Nd_CharacterInfo/Panel_ClassInfo/Nd_Pic_Char")
	_figure_host=pic.player.source_nodes.get(pic.offset) if pic.get("ok",false) else null
	_show_figure()
	return {"ok":true,"icons":icons,"samples":samples}

func _project_of(root: Node2D, out: Dictionary, suffix: String) -> Node2D:
	var located: Dictionary=_locate(root,out,suffix)
	var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	var nested: Variant=node.get_meta("source_project_player") if is_instance_valid(node) and node.has_meta("source_project_player") else null
	return nested if nested is Node2D else null

## The class's own Atlas_Icon frame (all of one size) on the authored icon.
func _class_icon(root: Node2D, out: Dictionary, path: String, frame: String) -> bool:
	var located: Dictionary=_locate(root,out,path)
	var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	if not is_instance_valid(node) or not node.has_meta("source_sprite") or not node.has_meta("source_blend"):return false
	var texture: Texture2D=_pack.texture({"path":frame,"plistFile":"UI_Resource/Atlas_Icon.plist","resourceType":1},true)
	var material: ShaderMaterial=Blend.material(texture,node.get_meta("source_blend")) if texture!=null else null
	node.visible=material!=null
	if material==null:return false
	var sprite: Sprite2D=node.get_meta("source_sprite")
	sprite.texture=texture
	sprite.material=material
	Materials.bind_display(sprite,node.get_meta("source_display_color",Color.WHITE))
	return true

## The class's original full figure (ClassAssets LobbySpineID and its lights),
## read by workers after the window is shown.
func _show_figure() -> void:
	_drop_figure()
	if not is_instance_valid(_figure_host):return
	_figure=Lobby.new()
	_figure.load_body_in_background=true
	_figure.pack_holder=_lobby_pack
	_figure.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_figure.size=FIGURE_SIZE
	_figure.position=Vector2(-FIGURE_AT.x,FIGURE_AT.y-FIGURE_SIZE.y)
	_figure_host.add_child(_figure)
	var class_id: int=Classes.source_class_id(_job())
	var gender: int=chosen if chosen!=0 else _now()
	# As on the character selection: the portrait at its own size stands in
	# until the figure is mounted.
	_stand_in=TextureRect.new()
	_stand_in.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for row: Dictionary in SourceRows.rows_matching("ClassAssets","ClassID",{class_id:true}):
		if int(row.get("GenderID",0))==gender:_stand_in.texture=Portrait.resolve(row).get("texture")
	if _stand_in.texture!=null:_stand_in.position=_figure.position+(FIGURE_SIZE-_stand_in.texture.get_size())*0.5
	_figure_host.add_child(_stand_in)
	_figure.layers_changed.connect(func(_state: Dictionary) -> void:
		if is_instance_valid(_figure) and is_instance_valid(_stand_in):_stand_in.visible=not _figure.body_mounted())
	_figure.select_profile(class_id,gender)

func _drop_figure() -> void:
	if is_instance_valid(_figure):
		_figure.clear_selection()
		_figure.queue_free()
	if is_instance_valid(_stand_in):_stand_in.queue_free()
	_figure=null
	_stand_in=null

## Only the nodes a press changes.
func _restage() -> Dictionary:
	if not is_open():return {"ok":false,"code":"source_gender_window_closed"}
	var next: Dictionary=_spec()
	if _same_unbound(_built_spec,next) and _apply_changed_bindings(_scene,_out,_built_spec,next):
		_built_spec=next
		return {"ok":true}
	return _stage()

func _choose(gender: int) -> Dictionary:
	if gender==chosen:return {"ok":true,"unchanged":true}
	var shown: int=chosen if chosen!=0 else _now()
	chosen=gender
	var result: Dictionary=_restage()
	if shown!=chosen:_show_figure()
	return result

func _show_myth(value: bool) -> Dictionary:
	if value==myth:return {"ok":true,"unchanged":true}
	myth=value
	return _restage()

func _show_notice(value: bool) -> Dictionary:
	if value==notice:return {"ok":true,"unchanged":true}
	notice=value
	return _restage()

func _buy() -> Dictionary:
	if not _ready_to_buy():return {"ok":true,"ignored":"not_ready"}
	var quote: Dictionary=world().get("source_shop").quote(Change.PURCHASE,1)
	if not quote.get("ok",false):
		_message(refusal_text(world().get("source_shop"),quote))
		return {"ok":true,"refused":quote.get("reason","")}
	var target: int=chosen
	var asked: Variant=hud().call("confirm_source_action","클래스 성별 변경",Change.question(),"구매",func(_count: int=1) -> void:
		if is_open() and chosen==target:pay(world(),target))
	return {"ok":is_instance_valid(asked),"asked":is_instance_valid(asked)}

## The shop's refusal in the shop's own player sentences.
static func refusal_text(runtime: Object, quote: Dictionary) -> String:
	var shop: Script=load("res://scripts/ui/original_ui/source_main_shop_window.gd")
	var reason: String=str(quote.get("reason",Change.failed()))
	if reason==shop.SHORT_REASON:return Change.text("DescData_Korean",shop.DIAMOND_SHORT_DESC,SHORT_TEXT)
	return shop._limit_text(runtime,Change.PURCHASE,reason) if reason==shop.LIMIT_REASON else reason

## Pays and leaves; also the shop's way without this window's records.
static func pay(host: Object, gender: int) -> Dictionary:
	var result: Dictionary=host.get("source_shop").buy_gender_change(gender)
	if not result.get("ok",false):
		host.hud.show_message(str(result.get("reason",Change.failed())))
		return result
	if not Change.leave(host):host.hud.show_message(Change.sentence(str(host.job_class),gender))
	return result
