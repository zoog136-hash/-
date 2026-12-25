extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 작위 심사 결과 screen (Title_Result) over the 작위 window: the
## closed letter with its arrow (Fx_Start, Fx_Loop), the letter opening on a
## touch or a pull (Fx_Open_Down), then the result with its stamp, title and
## gained options (Fx_Success / Fx_Fail and their loops). A touch closes it.
## - The scene is not in the main UI pack: its records are read by exact span and
##   hash from the installed complete UI manifest, its pictures from the main UI
##   pack, and the opening light (CharSelectEffect_LightBall) from add-on a9.
##   Without any of them the window keeps its message.
## - It shows what title_runtime523.attempt already saved. Nothing is rolled,
##   spent or saved here; closing early loses nothing.
## - Left out: Sp_Aura of the seal light, whose picture page
##   (Atlas_Z_Fx_Seet_Aura_Fire) is not on the phones yet, and the sounds.
## 미확인 (the client code is not in the data): which of the letters of a result
## the client picks (TitleLetterMessage gives both the same MessageProb).
const Skip=preload("res://scripts/ui/presentation_skip.gd")
const Records=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const ROOT="UI/Title/Title_Result.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={
	ROOT:[179060508,420889,"d6370237d3d5d44b276f2c4aa0500ae27a2bf313ec665e4f53dc926f5e9b5b97"],
	"UI/Title/Fx_Arrow.csb":[178448640,33691,"1c73702924bfb87bf694f602e944077535d88573c5229f32018b074a2b406c20"],
	"UI/Title/Fx_Light.csb":[178482356,72724,"652859b9937410b6e0ec6de93a01689276b74c2978606c1252be0101bcebd954"],
}
const LIGHT_MEMBER="UI/Effect/CharSelectEffect_LightBall.png"
const LIGHT_BYTES=8999
const LIGHT_SHA="879e1d9434a2c868a283f6bd9bdd2ab3d95ef86c0ed3543163cc9f72ebc3dc1b"
## Nd_Light/Sp_Line_B and Sp_Line_T: the two sprites that draw it.
const LIGHT_SLOTS: Array=[14228,13940]
const PARCHMENT="Nd_Parchment/"
## Nd_Parchment is a ProjectNode without a file that holds the letter as its
## children. Cocos makes a plain node of it; this window's own record says so.
const PARCHMENT_NODE=2988
const GAINED="Nd_Success/Nd_TextSet/ListView"
## Nd_TextSet's ListView, Sp_Flag, Sp_Flag_Light and the badge Sprite.
const OPTION_LIST=5840
const FLAG=8908
const FLAG_LIGHT=8556
const BADGE=8068
const Tables=preload("res://scripts/resources/current523_definition_rows.gd")
const Z_INDEX: int=160
## {success, letter, result, title, options, badge, flag}
var shown: Dictionary={}
var _record: Dictionary={}
var _light: Dictionary={}
## The window behind: fully covered, so not drawn until this screen closes.
var _covered: CanvasItem

func required_members() -> Array[String]:
	return [ROOT]

func _root_member() -> String:
	return ROOT

func configure(pack: RefCounted, hud_node: Node) -> Dictionary:
	_light=_light_picture()
	if _light.is_empty():return _fail("source_title_result_light_missing")
	var installed: RefCounted=Records.selected(pack,SPANS,{ROOT:LIGHT_SLOTS+[BADGE]})
	if installed==null:return _fail("source_title_result_not_in_pack")
	_record=installed.manifest.scenes[ROOT]
	for offset: int in [PARCHMENT_NODE,OPTION_LIST,FLAG,FLAG_LIGHT]:
		if Scene._node_at_offset(_record.nodeTree,offset).is_empty():return _fail("source_title_result_node_missing")
	Scene._node_at_offset(_record.nodeTree,PARCHMENT_NODE).classname="SingleNode"
	return super.configure(installed,hud_node)

## This result's own record: the list's one authored line once per gained
## option (as a Cocos ListView copies its item model), and the flag of the
## stage's MainTitle in place of the authored sample.
func _shape_record() -> void:
	var record: Dictionary=_record.duplicate(true)
	var list: Dictionary=Scene._node_at_offset(record.nodeTree,OPTION_LIST)
	var model: Dictionary=list.children[0]
	list.children=[]
	for index: int in shown.options.size():
		var line: Dictionary=model.duplicate(true)
		line._offset=-(index*2+1)
		line.options.widgetOptions.name="Line_%d" % index
		line.children[0]._offset=-(index*2+2)
		list.children.append(line)
	var flag: String=str(shown.flag)
	if flag!="" and _pack.manifest.atlases.get("UI/UI_Resource/Atlas_Texture7.plist",{}).get("frames",{}).has(flag):
		for offset: int in [FLAG,FLAG_LIGHT]:Scene._node_at_offset(record.nodeTree,offset).options.fileNameData.path=flag
	_pack.manifest.scenes[ROOT]=record

## The pictures of a stage: SubTitle.BadgeIconID (Icn_Badge_NN, its numeral) and
## MainTitle.SymbolID (Icn_Symbol_*, a frame of Atlas_Texture7), by AssetView.
static func pictures(stage: Dictionary) -> Dictionary:
	if Tables.not_installed():return {"badge":{},"flag":""}
	var symbol: Array=Tables.related("AssetView","AssetId",int(Tables.row("MainTitle",int(stage.get("main",0))).get("SymbolID",0)))
	return {"badge":Records.Images.resolve_asset(int(Tables.row("SubTitle",int(stage.get("id",0))).get("BadgeIconID",0))),
		"flag":"" if symbol.is_empty() else str(symbol[0].get("FilePath",""))}

static func _light_picture() -> Dictionary:
	var choice: Dictionary=Records.Images.original_ui_selection(OS.get_cmdline_user_args(),
		OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS"),OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS_SHA256"))
	if choice.get("sha256")!=Records.Scope.SELECTION_SHA:return {}
	var file:=FileAccess.open(str(choice.path).get_base_dir().path_join("complete_pack/originals").path_join(LIGHT_MEMBER),FileAccess.READ)
	if file==null or file.get_length()!=LIGHT_BYTES:return {}
	var bytes:=file.get_buffer(LIGHT_BYTES)
	var image:=Image.new()
	if Records.Source._sha256(bytes)!=LIGHT_SHA or image.load_png_from_buffer(bytes)!=OK:return {}
	return {"ok":true,"texture":ImageTexture.create_from_image(image),"provenance":{"member":{"format":"PNG","path":LIGHT_MEMBER,"sha256":LIGHT_SHA}}}

## The sentences of `stage`'s result from the original tables: a letter
## (TitleLetterMessage, {0} the character) and its TitleResultMessage. `variant`
## rotates the letters, as title_source523.result_text does.
static func sentences(source: Object, stage: Dictionary, success: bool, variant: int, character: String) -> Dictionary:
	var kind: int=1 if success else 0
	var letters: Array=source.letters.filter(func(row: Dictionary) -> bool:return int(row.ResultType)==kind)
	return {"letter":"" if letters.is_empty() else str(letters[posmod(variant,letters.size())].text).replace("\r","").replace("{0}",character),
		"result":str(source.result_messages.get(int(stage.get("id",0)),{}).get(kind,"")).replace("{0}",str(stage.get("name","")))}

func open(parent: Node, success: bool, text: Dictionary, title: String, options: Array, art: Dictionary={}) -> Dictionary:
	close()
	shown={"success":success,"letter":str(text.get("letter","")),"result":str(text.get("result","")),"title":title,"options":options,
		"badge":art.get("badge",{}),"flag":art.get("flag","")}
	_shape_record()
	return open_window(parent)

func _spec() -> Dictionary:
	var success: bool=shown.success
	var spec: Dictionary={"Btn_Close":{"activate":Callable(self,"_touched")},
		"Nd_Parchment/Nd_Fail" if success else "Nd_Parchment/Nd_Success":{"exclude":true},
		"Fx_Light/Nd_Light/Panel/Sp_Aura":{"exclude":true},
		PARCHMENT+"Nd_Bg/Panel/Label":{"role":"source_text","text":shown.letter},
		PARCHMENT+"Nd_Bg/Panel/Label_Result":{"role":"source_text","text":shown.result},
		PARCHMENT+"Nd_Success/Nd_TextSet/Label_Title":{"role":"source_text","text":shown.title},
		PARCHMENT+"Nd_Light/Sp_Line_B":{"role":"source_asset_slot"},
		PARCHMENT+"Nd_Light/Sp_Line_T":{"role":"source_asset_slot"}}
	for index: int in shown.options.size():
		spec["Line_%d/Label" % index]={"role":"source_text","text":shown.options[index]}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	for offset: int in LIGHT_SLOTS:
		if not _show_picture(root,offset,_light):return _fail("source_title_result_light_unavailable")
	# Without the badge picture the title beside it still carries the numeral.
	if shown.success:_show_picture(root,BADGE,shown.badge)
	return {"ok":true,"success":shown.success,"options":shown.options.size()}

func _stage() -> Dictionary:
	var result: Dictionary=super._stage()
	if not result.get("ok",false) or not is_open():return result
	# The kit puts every window at 150.
	_scene.z_index=Z_INDEX
	_scene.clip_finished.connect(_clip_finished)
	for part: String in ["Fx_Arrow",PARCHMENT+"Nd_Bg/Panel/Fx_Light"]:_loop_part(part)
	var played: Dictionary=_scene.play("Fx_Start")
	if not played.get("ok",false):
		close()
		last_result=played
	return last_result

func _loop_part(suffix: String) -> void:
	var located: Dictionary=_locate(_scene,_out,suffix)
	var holder: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	if is_instance_valid(holder) and holder.has_meta("source_project_player"):holder.get_meta("source_project_player").play("Fx_Loop",true)

func _clip_finished(clip: String) -> void:
	if not is_open():return
	var result: String="Fx_Success" if shown.success else "Fx_Fail"
	match clip:
		"Fx_Start":_scene.play("Fx_Loop")
		"Fx_Open_Down":_scene.play(result)
		"Fx_Success","Fx_Fail":_scene.play(result+"Loop",true)

func current_clip() -> String:
	return str(_scene.playback_status().clip) if is_open() else ""

## A touch opens the waiting letter; once the result stands it closes the screen.
func _touched() -> Dictionary:
	match current_clip():
		"Fx_Loop":return _scene.play("Fx_Open_Down")
		"Fx_SuccessLoop","Fx_FailLoop":
			preload("res://scripts/ui/touch_guard.gd").hold(hud())
			return _close_requested()
	return {"ok":true,"ignored":true}

func cover(behind: CanvasItem) -> void:
	_covered=behind
	behind.hide()

func close() -> void:
	if is_instance_valid(_covered):_covered.show()
	_covered=null
	super.close()

## The back key: only this screen closes.
func _close_requested() -> Dictionary:
	close()
	return {"ok":true,"closed":true}

## Double tap (presentation_skip.gd): the letter opens and its result stands.
func skippable() -> bool:
	return is_open() and not current_clip() in ["Fx_SuccessLoop","Fx_FailLoop"]

func skip_presentation() -> bool:
	if current_clip()=="Fx_Loop":_touched()
	Skip.finish(_scene)
	return true
