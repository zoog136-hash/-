extends Control
## Skill_All/Btn_Property -> the paid elf choice, not the first free choice,
## MagicMaster or item enchantment. Only views, no skill or currency changes.
const COMPLETE = preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const Tree523 = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Images = preload("res://scripts/ui/source523_image_assets.gd")
const Amount = preload("res://scripts/ui/korean_amount.gd")
const Payment = preload("res://scripts/ui/spell_group_conversion_view.gd")
const INDEX = "res://data/ui/current523_elf_property_index.json"
const MEMBER = "UI/FloatingUi/ChangeProperty_Listview.csb"
const ROW = "UI/FloatingUi/ChangeProperty_List_Slot.csb"
const SLOT = "UI/CommonUi/Common_Slot.csb"
const ELEMENTS = {3:"Fire",4:"Ground",5:"Water",6:"Wind"}
## The 523 Apply_* containers are all at (0,0). Their Text / glow children
## are at -162, -54, 55 and 164 respectively, in a different order to their
## names. Align the active mark with Fire, Water, Wind and Ground button X.
const APPLIED = {3:"Fire",5:"Ground",6:"Water",4:"Wind"}
var _hud: Node
var _service: RefCounted
var _design: Vector2
var _scene: Node2D
var _labels: Dictionary = {}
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
	var tree := Tree523.new(pack,{SLOT:[15728,15316,15012]},true)
	var spec := {"Nd_MagicMaster":{"exclude":true},"First":{"visible":true},
		"First/Btn_Cancel_Win":{"activate":_close}}
	for row: Dictionary in _service.candidates():
		var id := int(row.SpellGroupID)
		if not ELEMENTS.has(id):return false
		_labels[id] = str(row.name)
		var key: String = ELEMENTS[id]
		spec["First/Apply_"+str(APPLIED[id])] = {"visible":id == _service.current_group()}
		for suffix: String in ["On","Off"]:
			var path := "First/"+key+suffix
			spec[path] = {"visible":(suffix == "Off"),"activate":_choose.bind(id)}
			spec[path+"/Label"] = {"role":"source_text","text":str(row.name)}
	if _labels.size() != 4: return false
	var built := tree.scene_of(MEMBER,spec,_offsets,reads)
	if not built.get("ok",false): return false
	_scene = built.scene
	add_child(_scene)
	var list := Tree523.locate(_scene,_offsets,"First/ListView_Slot")
	if not list.ok: return false
	var content: Node2D = _scene.source_nodes[list.offset].get_meta("source_list_content")
	var extent := Tree523.list_size(_offsets,pack,MEMBER,"First/ListView_Slot",reads)
	for item: int in Payment.methods(_service):
		var nodes: Dictionary = {}
		var row := tree.scene_of(ROW,{
			"Btn_Normal":{"enabled_variants_only":true},
			"Btn_Normal/Label_Item_Name":{"role":"source_text","text":Payment.PAYMENTS[item]},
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
	for group: int in ELEMENTS:
		for suffix: String in ["On","Off"]:
			var node := Tree523.locate(_scene,_offsets,"First/"+str(ELEMENTS[group])+suffix)
			_scene.set_bound_visible(node.offset,(suffix == "On") == (id == group))
	_refresh()
	return {"ok":true}

func _refresh() -> void:
	for item: int in _rows:
		var amount: int = _service.payment_amount(_selected,item)
		var held: int = _hud.get_parent().gold if item == 26 else _service.available_candles()
		var enabled: bool = _selected != 0 and _selected != _service.current_group() and amount >= 0 and held >= amount
		var line := "%d / %d" % [held,amount]
		if item == 26: line = Amount.full(held)+" / "+Amount.full(amount)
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
	var body := "%s 속성으로 변경하시겠습니까?\n%s × %s" % [_labels[_selected],Payment.PAYMENTS[item],cost]
	_review = _hud.confirm_source_action("속성 변경",body,"변경",_accept.bind(plan),true)
	return {"ok":is_instance_valid(_review)}

func _accept(_amount: int, plan: Dictionary) -> void:
	if not is_visible_in_tree() or is_queued_for_deletion() or _selected != plan.group: return
	var error: String = _service.commit(plan)
	if error.is_empty():
		_close()
		_hud.show_message("속성을 변경했습니다.")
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
