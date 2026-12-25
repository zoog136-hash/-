extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 강화 preview and result. GrowthRuntime owns the quote, roll,
## currency and save. As in the existing offline guardian search, tap the
## card to confirm a choice on touch screens. 강화 전 / 강화 후 list the slot's
## own tooltip lines at both stages on SkillTree_Text_EnchantInfo, the row as
## wide as that list (328); it is not in the main UI pack and is read from the
## installed complete one. Without it: SkillTree_Text_02, moved into the list.
const Skip=preload("res://scripts/ui/presentation_skip.gd")
const ROOT = "UI/SkillTree/SkillTree_Popup_SkillEnchant.csb"
const REVEAL = "UI/SkillTree/SkillTree_RandomOpen_Enchant.csb"
const CARD = "UI/SkillTree/SkillTree_Card_Enchant_Default.csb"
const RESULT = "UI/SkillTree/SkillTree_Card_Enchant_Result.csb"
const ROW = "UI/SkillTree/SkillTree_Text_02.csb"
const BACKGROUND = {"path":"FullFrameUI_BG01.png","plistFile":"UI_Resource/Atlas_Texture.plist","resourceType":1}
const R = "SkillTree_RandomOpen_Enchant_Layout/"
const Parts = preload("res://scripts/ui/original_ui/source_main_guardian_parts.gd")
const Wrap = preload("res://scripts/ui/original_ui/source_text_wrap.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")

enum Phase {PREVIEW, CARD, RESULT}
var phase: Phase = Phase.PREVIEW
var group: String
var slot: String
var before_level: int
var shown_level: int
var won: bool
var offer: Dictionary = {}
var _result_at: int = 0

func required_members() -> Array[String]:
	return [ROOT, REVEAL, CARD, RESULT, ROW]

func configure(pack: RefCounted, hud_node: Node) -> Dictionary:
	# A pack without the window's own scenes is refused before anything is added.
	var complete: bool = pack != null and required_members().all(func(member: String) -> bool: return pack.manifest.get("scenes",{}).has(member))
	var wider: RefCounted = Parts.ExtendedPack.over(pack,Parts.ENCHANT_SPANS) if complete else null
	return super.configure(wider if wider != null else pack,hud_node)

func _row_member() -> String:
	return Parts.ENCHANT_ROW if _pack.manifest.scenes.has(Parts.ENCHANT_ROW) else ROW

func _root_member() -> String:
	return ROOT

func _runtime() -> RefCounted:
	var owner: Object = world()
	return owner.get("growth") if owner != null else null

func open(parent: Node, star: String, id: String) -> Dictionary:
	var runtime: RefCounted = _runtime()
	if runtime == null or not (runtime.state.get("nodes",[]) as Array).has(id) or not runtime.guardian_source.has_node(id):
		return _fail("source_guardian_enchant_slot_unavailable")
	var level: int = runtime.guardian_level(id)
	if runtime.guardian_source.upgrade(id,level+1).is_empty():
		return _fail("source_guardian_enchant_level_unavailable")
	group = star
	slot = id
	before_level = level
	shown_level = level
	won = false
	offer = {}
	phase = Phase.PREVIEW
	return open_window(parent)

func close() -> void:
	offer = {}
	super.close()

func _spec() -> Dictionary:
	var preview: bool = phase == Phase.PREVIEW
	var card: bool = phase == Phase.CARD
	var result: bool = phase == Phase.RESULT
	var runtime: RefCounted = _runtime()
	var node: Dictionary = runtime.node(slot)
	var spec: Dictionary = {
		"Nd_Title":{"visible":preview or card},
		"Nd_Enchant":{"exclude":result},
		"Nd_Preview":{"exclude":not preview},
		"Img_Block":{"exclude":true},
		"Particle":{"exclude":true},
		"Fx_Img_BG_Particle":{"exclude":true},
		"Fx_Start_Loop":{"exclude":true},
		"Card_GuidBox":{"visible":card},
		"SkillTree_RandomOpen_Enchant_Layout":{"exclude":not result},
	}
	spec["Nd_Enchant/Btn_Cancle"] = {"activate":Callable(self,"_back")}
	if card:
		spec["Nd_Enchant/Btn_Enchant"] = {"exclude":true}
		spec["Nd_Enchant/Btn_Probability"] = {"exclude":true}
	if preview:
		var quote: Dictionary = runtime.quote("guardian_enchant",slot)
		var upgrade: Dictionary = runtime.guardian_source.upgrade(slot,before_level+1)
		var cost: String = _number(int(upgrade.get("CurrencyCost",0)))
		var enabled: bool = quote.get("ok",false)
		spec["Nd_Enchant/Btn_Enchant"] = {"activate":Callable(self,"_begin"),"displaystate":enabled}
		spec["Nd_Enchant/Btn_Enchant/Normal"] = {"visible":enabled}
		spec["Nd_Enchant/Btn_Enchant/Disabled"] = {"visible":not enabled}
		spec["Nd_Enchant/Btn_Enchant/Normal/Label_Amount"] = {"role":"source_text","text":cost}
		spec["Nd_Enchant/Btn_Enchant/Disabled/Label_Amount"] = {"role":"source_text","text":cost}
		spec["Nd_Enchant/Btn_Probability"] = {"activate":Callable(self,"_probability")}
		for preview_panel: String in ["Nd_Before","Nd_After"]:
			var level: int = before_level + int(preview_panel == "Nd_After")
			var skill: String = "Nd_Preview/"+preview_panel+"/Nd_Skill/"
			Parts.slot_spec(spec,skill+"Common_Slot")
			spec[skill+"Label_SkillName"] = {"role":"source_text","text":Parts.title(runtime,slot,level)}
	if result:
		spec[R+"Nd_DragLine"] = {"exclude":true}
		spec[R+"Btn_Close"] = {"exclude":true}
		spec[R+"Btn_Cancle"] = {"exclude":true}
		spec[R+"Text_Close"] = {"visible":true}
		spec[R+"Text_Success"] = {"visible":won}
		spec[R+"Text_Success_Level"] = {"role":"source_text","text":"Lv.%d" % shown_level,"visible":won}
		spec[R+"Text_Fail"] = {"visible":not won}
		spec[R+"SkillTree_Card_Enchant_Result"] = {"visible":true}
		spec[R+"SkillTree_Card_Enchant_Result/Nd_Success"] = {"visible":won}
		spec[R+"SkillTree_Card_Enchant_Result/Nd_Fail"] = {"visible":not won}
		spec[R+"SkillTree_Card_Enchant_Result/Nd_Success/Sp_Illust_Load"] = {"visible":false}
		spec[R+"SkillTree_Card_Enchant_Result/Nd_Success/Sp_SkillIcon"] = {"visible":false}
		spec[R+"SkillTree_Card_Enchant_Result/Nd_Success/Text"] = {"role":"source_text","text":str(node.get("name","")) if Parts.is_skill(node) else Parts.words(Parts.ABILITY)}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	# The popup and nested reveal start at a translucent authored frame.
	# Use the completed source entry pose before the controls accept input.
	var pose: String = "Fx_Enchant_Open" if phase == Phase.RESULT else "Fx_Start"
	for clip: Dictionary in root.source_tree.get("animationList",[]):
		if clip.name == pose:
			root.seek_frame(float(clip.endIndex))
			break
	var background: Dictionary = _locate(root,out,"Node_Bg")
	var texture: Texture2D = _pack.texture(BACKGROUND,true) if background.get("ok",false) else null
	if texture == null: return _fail("source_guardian_enchant_background_unavailable")
	var area := Control.new()
	area.position = Vector2(-800,-337.5)
	area.size = Vector2(1600,675)
	area.mouse_filter = Control.MOUSE_FILTER_STOP
	# Under the source buttons, this keeps the playfield from taking a tap.
	root.add_child(area)
	root.move_child(area,0)
	var image := Sprite2D.new()
	image.texture = texture
	image.scale = area.size / texture.get_size()
	image.z_index = -1
	background.player.source_nodes[background.offset].add_child(image)
	match phase:
		Phase.PREVIEW:
			# Entering: the window shows first, each side follows a frame later.
			if is_open():
				for side: String in ["Nd_Before","Nd_After"]:
					var list: Dictionary = _fill_side(root,out,side)
					if not list.get("ok",false): return list
			else: _fill_sides_late.call_deferred(root)
		Phase.CARD:
			# Keep the authored exit button while the card is awaiting confirmation.
			var card: Dictionary = _scene_of(CARD,{"Btn":{"activate":Callable(self,"_commit"),"touch_enabled":true}}, {})
			if not card.get("ok",false): return card
			var position: Dictionary = _locate(root,out,"Card_GuidBox")
			if not position.get("ok",false):
				card.scene.free()
				return position
			var host: Node2D = position.player.source_nodes[position.offset]
			var content: Node2D = host.get_node("SourceContentOrigin")
			var geometry: Dictionary = _row_geometry(CARD)
			_place(content,card.scene,geometry,(_node_size(out,"Card_GuidBox")-geometry.size)*0.5)
			card.scene.play("Fx_Start")
		Phase.RESULT:
			area.gui_input.connect(_close_result)
			var panel: Node2D = _project(root,out,"SkillTree_RandomOpen_Enchant_Layout")
			var card: Node2D = _project(root,out,R+"SkillTree_Card_Enchant_Result")
			if panel == null or card == null: return _fail("source_guardian_enchant_result_missing")
			if won:
				_picture(root,out,R+"SkillTree_Card_Enchant_Result/Nd_Success/Sp_Illust_Load",Parts.card_picture(int(_runtime().node(slot).get("category_id",0))))
				_picture(root,out,R+"SkillTree_Card_Enchant_Result/Nd_Success/Sp_SkillIcon",Parts.icon(_runtime(),slot,shown_level))
			panel.play("Fx_Open_End_Success" if won else "Fx_Open_End_Fail")
			card.play("Fx_Success_Start" if won else "Fx_Fail_Start")
	return {"ok":true,"phase":phase,"level":shown_level,"won":won}

func _fill_side(root: Node2D, out: Dictionary, side: String) -> Dictionary:
	var level: int = before_level + int(side == "Nd_After")
	var list: Dictionary = _fill_list(root,out,"Nd_Preview/"+side+"/ListView",_preview_rows(level))
	if not list.get("ok",false): return list
	# A row wider than the list keeps its first letters in view.
	var overhang: float = maxf(0,(_row_geometry(_row_member()).size.x-_node_size(out,"Nd_Preview/"+side+"/ListView").x)*0.5)
	for row: Node2D in list.scenes: row.position.x += overhang
	_picture(root,out,"Nd_Preview/"+side+"/Nd_Skill/Common_Slot/Sp_IconSample",Parts.icon(_runtime(),slot,level))
	return list

func _fill_sides_late(root: Node2D) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null: return
	# Keeps the window alive until the next check.
	var _held: RefCounted = self
	# A touch opens the window before this frame's process step: the first wait
	# ends in the same frame, before the window was drawn.
	await tree.process_frame
	for side: String in ["Nd_Before","Nd_After"]:
		await tree.process_frame
		if not is_instance_valid(root) or root != _scene or phase != Phase.PREVIEW: return
		var trees: Variant = _stage_trees
		if trees == null: _stage_trees = _first_stage_trees()
		_fill_side(root,_out,side)
		_stage_trees = trees

func _picture(root: Node2D, out: Dictionary, suffix: String, picture: Dictionary) -> void:
	var located: Dictionary = _locate(root,out,suffix)
	if located.get("ok",false): _show_picture(located.player,located.offset,picture)

func _preview_rows(level: int) -> Array:
	return Parts.list_rows(_fitted(Parts.info_rows(_runtime(),slot,level)),_row_member())

## The longest original sentences are wider than this list's narrower column:
## they go on in the next row instead of losing their last word.
func _fitted(lines: Array) -> Array:
	var nodes: Dictionary = {}
	_bind(_row_member(),"",[],{},nodes)
	var text: Dictionary = _node_options(nodes,"Nd_Skill/Text_Desc")
	var font: FontFile = _pack.font(text.fontResource) if text.get("fontResource") is Dictionary else null
	if font == null: return lines
	var fitted: Array = []
	for line: Array in lines:
		var wrapped: Dictionary = Wrap.flow_lines(font,str(line[1]),int(text.fontSize),_node_size(nodes,"Nd_Skill/Text_Desc").x)
		var parts: Array = Array(wrapped.lines) if wrapped.get("ok",false) and wrapped.lines.size() > 1 else [line[1]]
		for index: int in parts.size(): fitted.append([line[0] if index == 0 else "",parts[index],line[2]])
	return fitted

func _project(root: Node2D, out: Dictionary, suffix: String) -> Node2D:
	var located: Dictionary = _locate(root,out,suffix)
	if not located.get("ok",false): return null
	var node: Node2D = located.player.source_nodes.get(located.offset)
	if not is_instance_valid(node) or not node.has_meta("source_project_player"): return null
	return node.get_meta("source_project_player") as Node2D

func _probability() -> Dictionary:
	var upgrade: Dictionary = _runtime().guardian_source.upgrade(slot,before_level+1)
	if upgrade.is_empty(): return _fail("source_guardian_enchant_level_unavailable")
	var owner: Object = hud()
	if owner == null or not owner.has_method("confirm_source_action"): return _fail("source_guardian_enchant_probability_unavailable")
	owner.call("confirm_source_action","강화 확률",Parts.words(Parts.ENCHANT_ODDS,Parts._number(float(upgrade.Probability)/10000.0)),"확인",func(_count: int) -> void: pass)
	return {"ok":true}

func _begin() -> Dictionary:
	if not is_open() or phase != Phase.PREVIEW: return _fail("source_guardian_enchant_preview_inactive")
	var runtime: RefCounted = _runtime()
	if runtime.guardian_level(slot) != before_level: return _back()
	offer = runtime.quote("guardian_enchant",slot)
	if not offer.get("ok",false):
		_message(str(offer.get("message","수호성 강화 불가")))
		return offer
	phase = Phase.CARD
	var built: Dictionary = _stage()
	if not built.get("ok",false):
		phase = Phase.PREVIEW
		offer = {}
		_message("원본 수호성 강화 카드를 열 수 없습니다.")
	return built

func _commit() -> Dictionary:
	if not is_open() or phase != Phase.CARD or offer.is_empty(): return _fail("source_guardian_enchant_card_inactive")
	var quoted: Dictionary = offer
	offer = {}
	var runtime: RefCounted = _runtime()
	var response: Dictionary = runtime.execute("guardian_enchant",slot,1,int(quoted.revision),int(quoted.day))
	if not response.get("ok",false):
		_message(str(response.get("message","수호성 강화 불가")))
		_back()
		return response
	shown_level = runtime.guardian_level(slot)
	won = shown_level > before_level
	phase = Phase.RESULT
	_result_at = Time.get_ticks_msec()
	var started: int = FRAME_HITCH.now()
	var built: Dictionary = _stage()
	FRAME_HITCH.detail("growth.guardian_result",started)
	if not built.get("ok",false):
		# The result scene says it; the message only stands in for it.
		_message(str(response.get("message","")))
		_back()
	return response

func _close_result(event: InputEvent) -> void:
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		if not event.pressed and phase == Phase.RESULT and Parts.result_seen(_result_at):
			preload("res://scripts/ui/touch_guard.gd").hold(hud())
			_back()

func _back() -> Dictionary:
	offer = {}
	var owner: Object = hud()
	var controller: Variant = owner.get("original_main_ui_controller") if owner != null else null
	if is_instance_valid(controller):
		var opened: Dictionary = controller.try_open_feature_window("guardians",[group])
		if opened.get("handled",false): return opened
	return _close_requested()

## Double tap (presentation_skip.gd).
func skippable() -> bool:
	return is_open() and phase == Phase.RESULT and Skip.running(_scene)

func skip_presentation() -> bool:
	return Skip.finish(_scene)
