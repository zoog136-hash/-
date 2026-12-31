extends Control
## Skill_All/Btn_Property (요정, 속성) and Btn_MagicMaster (마법사, 매직
## 마스터(에이션트)의 발동 디버프) -> the paid choice of the same original panel,
## not the first free choice or item enchantment. Only views, no skill or
## currency changes. 투사: the free choice of an awakening on the 요정's panel, whose
## four elements are its dragons' (추정: no row names a panel).
const COMPLETE = preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const Tree523 = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Images = preload("res://scripts/ui/source523_image_assets.gd")
const Amount = preload("res://scripts/ui/korean_amount.gd")
const Payment = preload("res://scripts/ui/spell_group_conversion_view.gd")
const INDEX = "res://data/ui/current523_elf_property_index.json"
const MEMBER = "UI/FloatingUi/ChangeProperty_Listview.csb"
const ROW = "UI/FloatingUi/ChangeProperty_List_Slot.csb"
const SLOT = "UI/CommonUi/Common_Slot.csb"
## The 523 Apply_* containers are all at (0,0). Their Text / glow children
## are at -162, -54, 55 and 164 respectively, in a different order to their
## names. Align the active mark with Fire, Water, Wind and Ground button X.
## The 마법사's four Apply_Skill marks stand under their own buttons.
const PANELS = {
	"요정":{"root":"First","other":"Nd_MagicMaster","title":"속성 변경","ask":"%s 속성으로 변경하시겠습니까?","done":"속성을 변경했습니다.",
		"on":"%sOn","off":"%sOff","keys":{3:"Fire",4:"Ground",5:"Water",6:"Wind"},"applied":{3:"Fire",5:"Ground",6:"Water",4:"Wind"}},
	"투사":{"root":"First","other":"Nd_MagicMaster","title":"각성 선택","head":"각성을 선택해 주세요.","ask":"%s(으)로 바꾸시겠습니까?","done":"각성을 바꿨습니다.",
		"on":"%sOn","off":"%sOff","keys":{408:"Fire",428:"Ground",418:"Water",438:"Wind"},"applied":{408:"Fire",418:"Ground",438:"Water",428:"Wind"}},
	"마법사":{"root":"Nd_MagicMaster","other":"First","title":"디버프 변경","ask":"발동 디버프를 %s로 변경하시겠습니까?","done":"발동 디버프를 변경했습니다.",
		"on":"Skill_%s_On","off":"Skill_%s_Off","disable":"Skill_%s_Disable",
		"keys":{531:"Silence",511:"Slow",521:"Weakness",501:"Disease"},"applied":{531:"Silence",511:"Slow",521:"Weakness",501:"Disease"}}}
var _panel: Dictionary = {}
var _hud: Node
var _service: RefCounted
var _design: Vector2
var _scene: Node2D
var _labels: Dictionary = {}
var _choices: Array[int] = []
var _offsets: Dictionary = {}
var _rows: Dictionary = {}
var _selected: int = 0
var _review: Control

## The compact game pack ships these two exact decoded records in the pinned
## complete manifest, without separate CSB copies. Verify each compiled record
## and its declared source. All actual external files, including Common_Slot,
## remain subject to the standard complete scope checks.
static func layouts(pack: RefCounted) -> Dictionary:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	var file := FileAccess.open(pack.root.path_join("original_ui.json"),FileAccess.READ)
	if file == null or file.get_length() != index.manifest_bytes: return {}
	var reads: Dictionary = {}
	for member: String in [MEMBER,ROW]:
		var info: Dictionary = index.compiled_layouts[member]
		var span: Array = info.span
		file.seek(int(span[0]))
		var data := file.get_buffer(int(span[1]))
		if data.size() != span[1] or COMPLETE.Pack._sha256(data) != span[2]: return {}
		var parsed: Variant = JSON.parse_string(data.get_string_from_utf8())
		if not parsed is Dictionary or parsed.get("_source_sha256") != info.source.sha256 or parsed.get("_decode_blockers") != [] or parsed.get("_partial_source_scene",false): return {}
		var raw: String = pack.root.path_join("originals").path_join(member)
		if FileAccess.file_exists(raw) and FileAccess.get_sha256(raw) != info.source.sha256: return {}
		reads["scene|"+str(pack.get_instance_id())+"|"+member] = parsed
	return reads

func configure(hud: Node, design: Vector2) -> bool:
	_hud = hud
	_design = design
	_service = hud.get_parent().spell_group_conversion
	var pack: RefCounted = COMPLETE.open_selected(INDEX)
	if pack == null or minf(design.x,design.y) <= 0: return false
	var reads := layouts(pack)
	if reads.is_empty(): return false
	_panel = PANELS.get(str(hud.get_parent().job_class),{})
	if _panel.is_empty(): return false
	var base: String = _panel.root+"/"
	var tree := Tree523.new(pack,{SLOT:[15728,15316,15012]},true)
	var spec := {_panel.other:{"exclude":true},_panel.root:{"visible":true},
		base+"Btn_Cancel_Win":{"activate":_close}}
	if _panel.has("head"): spec[base+"Bg/Text"] = {"role":"source_text","text":_panel.head}
	for row: Dictionary in _service.candidates():
		var id := int(row.SpellGroupID)
		if not _panel.keys.has(id):return false
		_labels[id] = str(row.name)
		var key: String = _panel.keys[id]
		spec[base+"Apply_"+str(_panel.applied[id])] = {"visible":_service.current_groups().has(id)}
		# 미습득: the 마법사 picks among the debuff skills already learned.
		var learned: bool = not bool(row.CheckSpellLearned) or _service.owns_source(int(row.CheckLearnSpellClassID))
		if _panel.has("disable"): spec[base+_panel.disable % key] = {"visible":not learned}
		for state: String in ["on","off"]:
			var path: String = base+_panel[state] % key
			spec[path] = {"visible":state == "off" and learned,"activate":_choose.bind(id)}
			spec[path+"/Label"] = {"role":"source_text","text":str(row.name)}
		if learned: _choices.append(id)
	if _labels.size() != 4: return false
	var built := tree.scene_of(MEMBER,spec,_offsets,reads)
	if not built.get("ok",false): return false
	_scene = built.scene
	add_child(_scene)
	var list := Tree523.locate(_scene,_offsets,base+"ListView_Slot")
	if not list.ok: return false
	var content: Node2D = _scene.source_nodes[list.offset].get_meta("source_list_content")
	var extent := Tree523.list_size(_offsets,pack,MEMBER,base+"ListView_Slot",reads)
	for item: int in Payment.methods(_service):
		var nodes: Dictionary = {}
		var row := tree.scene_of(ROW,{
			"Btn_Normal":{"enabled_variants_only":true},
			"Btn_Normal/Label_Item_Name":{"role":"source_text","text":"변경 비용" if _service.free_choice() else Payment.PAYMENTS[item]},
			"Btn_Normal/Label_Count":{"role":"source_text","text":""},
			"Btn_Confirm":{"activate":_pay.bind(item),"displaystate":false}},nodes,reads)
		if not row.get("ok",false): return false
		tree.add_row(content,ROW,row.scene,_rows.size(),extent,0,reads)
		var icon: Dictionary = row.scene.project_player([2180])
		if not icon.ok: return false
		var art: Dictionary = Images.resolve_consumer("ItemClass",item,"IconID")
		if icon.player.set_bound_source_visual_result(15012,art).get("ok",false):
			icon.player.set_bound_visible(15012,true)
		_rows[item] = row.scene
	name = "SpellGroupConversionView"
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 390
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_fit)
	_fit()
	_refresh()
	return true

func _fit() -> void:
	_scene.scale = Vector2.ONE * minf(size.x/_design.x,size.y/_design.y)
	_scene.position = size * 0.5

func _choose(id: int) -> Dictionary:
	if is_instance_valid(_review): return {"ok":false}
	_selected = id
	for group: int in _choices:
		for state: String in ["on","off"]:
			var node := Tree523.locate(_scene,_offsets,_panel.root+"/"+_panel[state] % _panel.keys[group])
			_scene.set_bound_visible(node.offset,(state == "on") == (id == group))
	_refresh()
	return {"ok":true}

func _refresh() -> void:
	for item: int in _rows:
		var amount: int = _service.payment_amount(_selected,item)
		var held: int = _hud.get_parent().gold if item == 26 else _service.available_candles()
		var enabled: bool = _selected != 0 and not _service.current_groups().has(_selected) and amount >= 0 and held >= amount
		var line := "%d / %d" % [held,amount]
		if item == 26: line = Amount.full(held)+" / "+Amount.full(amount)
		if _service.free_choice(): line = "무료"
		_rows[item].set_bound_text(1344,line if amount >= 0 else "")
		_rows[item].set_bound_displaystate(192,enabled)

func _pay(item: int) -> Dictionary:
	if is_instance_valid(_review) or not _labels.has(_selected):return {"ok":false}
	var plan: Dictionary = _service.quote(_selected,item)
	if not plan.get("error","").is_empty():
		_refresh()
		_hud.show_message(Payment.payment_error(plan.error))
		return {"ok":false}
	var cost := Amount.full(plan.amount) if item == 26 else str(plan.amount)
	var body: String = _panel.ask % _labels[_selected]
	if _service.owns_dual() and _service.pushed_out() != 0: body += "\n먼저 고른 %s 대신 적용됩니다." % _labels[_service.pushed_out()]
	if not _service.free_choice(): body += "\n%s × %s" % [Payment.PAYMENTS[item],cost]
	_review = _hud.confirm_source_action(_panel.title,body,"변경",_accept.bind(plan),true)
	return {"ok":is_instance_valid(_review)}

func _accept(_amount: int, plan: Dictionary) -> void:
	if not is_visible_in_tree() or is_queued_for_deletion() or _selected != plan.group: return
	var error: String = _service.commit(plan)
	if error.is_empty():
		_close()
		_hud.show_message(_panel.done)
	else:
		_refresh()
		_hud.show_message(Payment.payment_error(error))

func _close() -> Dictionary:
	if is_instance_valid(_review) and not _review.is_queued_for_deletion():return {"ok":false}
	hide()
	queue_free()
	return {"ok":true}

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and not is_instance_valid(_review):
		_close()
		get_viewport().set_input_as_handled()
