extends RefCounted
## The original words of the hero (left) and of the stage's boss (right) before
## the middle boss and before the boss of a running 오림의 흔적: the bands
## Set_L_Top_Orim_Character and Set_R_Top_Orim_Boss with their clip Fx_On, one
## per row of OrimsTrailStageMessage (stage and hero) when the time left comes
## down to its RemainTime. OrimsTrailMessageType: GroupID 2 = left, 12 = right
## with the boss's picture (Value = AssetView.AssetId).
## Not shown, their scene is not to be told from the tables or not in every
## pack: the "○○ 등장" lines (GroupID 32) and the entry cut-in (GroupID 22; its
## words are the entry notice).
## TWILIGHT 추정: RemainTime counts the seconds left of the run's 420; a row
## already passed when the screen is built (a loaded run) is not said again.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Slots=preload("res://scripts/ui/original_ui/source_orim_skill_slots.gd")
const Pictures=preload("res://scripts/ui/original_ui/source_orim_pictures.gd")
const Tables=preload("res://scripts/resources/current523_definition_rows.gd")
const LEFT="UI/Main/Set_L_Top_Orim_Character.csb"
const RIGHT="UI/Main/Set_R_Top_Orim_Boss.csb"
const SPANS: Dictionary={
	LEFT:[115748643,785090,"3c35ee2be971770aaad07db6320a76ee671ac0d5bd9934eab35bc2ac74c220bb"],
	RIGHT:[117008189,77699,"3e9238acf1cb6c1656e635346b3fadc35c3fc73a81c43bc4c7e3d4c9342ece38"]}
const CLIP="Fx_On"
## Fully in from frame 15 to 200 of the clip.
const STILL: float=100.0
const STILL_MSEC: int=3400
## Under every window (their z starts at 140 on the HUD's plane).
const Z_MOST: int=139
const BOSS="Nd_OrimBoss"
const BOSS_PICTURE="Sp_Boss"
## OrimsTrailCharacter.ID -> [node, picture node, AssetView ID of the picture].
## The two later heroes have no AssetView row: their file has the authored name.
const HEROES: Dictionary={2:["Kaspa",302662],12:["Balthazar",302652],22:["Melchior",302672],32:["Sema",302472],43:["Xeon",0],53:["Mave",0]}
const GROUP_SIDE: Dictionary={2:LEFT,12:RIGHT}
## The run's lines still to come: [remaining seconds, side, words, picture asset].
var lines: Array=[]
## side -> {scene, out, asset}
var bands: Dictionary={}
## [remaining seconds, side, words] of what was shown, for the checks.
var said: Array=[]
var _still: bool=false
var _pack: RefCounted

## The lines of `stage_messages` (OrimsTrailStageMessage rows of one stage) for
## this hero, the earliest first.
static func lines_of(stage_messages: Array, character: int) -> Array:
	var found: Array=[]
	for link: Dictionary in stage_messages:
		if int(link.get("OrimsTrailCharacterID",0))!=character:continue
		var message: Dictionary=Tables.row("OrimsTrailMessage",int(link.get("MessageID",0)))
		var type: Dictionary=Tables.row("OrimsTrailMessageType",int(message.get("MessageTypeID",0)))
		if not GROUP_SIDE.has(int(type.get("GroupID",0))):continue
		var words: String=str(Tables.row("DescData_Korean",int(message.get("DescID",0))).get("Description","")).replace("\r\n","\n").strip_edges()
		if words.is_empty():continue
		var side: String=GROUP_SIDE[int(type.GroupID)]
		found.append([int(link.get("RemainTime",0)),side,words,int(type.get("Value",0)) if side==RIGHT else 0])
	found.sort_custom(func(a: Array, b: Array) -> bool:return a[0]>b[0])
	return found

## `part` builds one scene at its authored place (source_orim_run_hud._part).
## Built with the run's screen, before the first line: nothing is read in the fight.
func mount(pack: RefCounted, parent: Node, part: Callable, stage_messages: Array, character: int, left: int, still: bool, minimap: Variant) -> void:
	_pack=pack
	_still=still
	# Over the field minimap, which has the right band's place.
	var z: int=clampi(depth(minimap)-depth(parent)+1,0,Z_MOST) if minimap is CanvasItem and is_instance_valid(minimap) else 0
	lines=lines_of(stage_messages,character).filter(func(line: Array) -> bool:return int(line[0])<=left)
	for side: String in [LEFT,RIGHT]:
		if not lines.any(func(line: Array) -> bool:return line[1]==side):continue
		var hero: String=str(HEROES.get(character,[""])[0])
		if side==LEFT and hero.is_empty():continue
		var spec: Dictionary={}
		if side==LEFT:
			for id: int in HEROES:spec["Nd_Orim"+str(HEROES[id][0])]=Slots.only(id==character)
			spec["Nd_Orim"+hero+"/Label"]={"role":"source_text","text":""}
		else:spec[BOSS+"/Label"]={"role":"source_text","text":""}
		var out: Dictionary={}
		var scene: Node2D=part.call(pack,side,spec,out)
		if scene==null:continue
		scene.visible=false
		scene.z_index=z
		parent.add_child(scene)
		scene.clip_finished.connect(func(_clip: String) -> void:scene.visible=false)
		var band: Dictionary={"scene":scene,"out":out,"node":"Nd_Orim"+hero if side==LEFT else BOSS,"asset":-1,"until":0}
		bands[side]=band
		if side==LEFT:_picture(band,"Sp_"+hero,_hero_picture(pack,character))

## The z a canvas item is drawn at.
static func depth(node: Node) -> int:
	var sum: int=0
	while node is CanvasItem:
		sum+=(node as CanvasItem).z_index
		if not (node as CanvasItem).z_as_relative:break
		node=node.get_parent()
	return sum

static func _hero_picture(pack: RefCounted, character: int) -> Dictionary:
	var asset: int=int(HEROES[character][1])
	if asset>0:return Pictures.ui_image(pack,asset)
	return Pictures.ui_file("CutScene_OrimHero_%s.png" % HEROES[character][0])

static func _picture(band: Dictionary, name: String, picture: Dictionary) -> void:
	var node: Dictionary=NamedTree.locate(band.scene,band.out,name)
	if node.get("ok",false) and not Pictures.show(node.player,node.offset,picture):node.player.set_bound_visible(node.offset,false)

## Says the lines whose time has come. Of several at once (a stalled second)
## each side says its last.
func update(left: int) -> void:
	for band: Dictionary in bands.values():
		if band.until>0 and Time.get_ticks_msec()>=int(band.until):
			band.until=0
			band.scene.visible=false
	var due: Dictionary={}
	while not lines.is_empty() and int(lines[0][0])>=left:
		var line: Array=lines.pop_front()
		due[line[1]]=line
	for side: String in due:_say(side,due[side])

func _say(side: String, line: Array) -> void:
	if not bands.has(side):return
	var band: Dictionary=bands[side]
	if side==RIGHT and int(band.asset)!=int(line[3]):
		band.asset=int(line[3])
		_picture(band,BOSS_PICTURE,Pictures.ui_image(_pack,int(line[3])))
	var label: Dictionary=NamedTree.locate(band.scene,band.out,str(band.node)+"/Label")
	if label.get("ok",false):label.player.set_bound_text(label.offset,str(line[2]))
	band.scene.visible=true
	if _still:
		band.scene.play(CLIP)
		band.scene.stop()
		band.scene.seek_frame(STILL)
		band.until=Time.get_ticks_msec()+STILL_MSEC
	else:band.scene.play(CLIP)
	said.append(line.slice(0,3))

func close() -> void:
	for band: Dictionary in bands.values():
		if is_instance_valid(band.scene) and not band.scene.is_queued_for_deletion():
			band.scene.hide()
			band.scene.queue_free()
	bands.clear()
	lines.clear()
	said.clear()
