extends VBoxContainer
## 용해 (축복의 가루) and 질서의 연금 window in the existing workspace; the
## menu's 질서의 연금 opens the original RefineScene window
## (source_main_refine_window) and 용해 asks through the original
## Common_MessageBox_Dissolution popup when the UI pack has them. This panel
## only calls the service.
const ORDER = preload("res://scripts/refine523/order_equipment.gd")
const SERVICE = preload("res://scripts/refine523/bless_refine523_service.gd")
const RULES = preload("res://scripts/refine523/bless_refine523_rules.gd")
const HONING = preload("res://scripts/honing/honing523_service.gd")
var hud: Node
var status: Label
var body: VBoxContainer
var selected: Dictionary = {}
var scroll_host: ScrollContainer

func _label(text: String, parent: Node) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _button(text: String, node_name: String, parent: Node, callback: Callable, enabled: bool = true) -> Button:
	var value := Button.new()
	value.name = node_name
	value.text = text
	value.disabled = not enabled
	value.custom_minimum_size.y = 42
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.pressed.connect(func() -> void:
		if scroll_host == null or not hud.workspace.was_scroll_dragged(scroll_host): callback.call())
	parent.add_child(value)
	if scroll_host != null: hud.workspace.register_scroll_drag(scroll_host,value)
	return value

var _entry_solvent_uid: String=""

func configure(owner_hud: Node, entry_solvent_uid: String="") -> void:
	hud = owner_hud
	_entry_solvent_uid=entry_solvent_uid
	scroll_host = get_parent() as ScrollContainer
	name = "BlessRefine523Panel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",8)
	status = _label("",self)
	status.name = "BlessRefineStatus"
	body = VBoxContainer.new()
	body.name = "BlessRefineBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(body)
	refresh()

func world() -> Node:
	return hud.get_parent()

func refresh() -> void:
	for child: Node in body.get_children(): child.queue_free()
	if not _entry_solvent_uid.is_empty():
		var exact: Dictionary=SERVICE.selected_solvent(world(),_entry_solvent_uid)
		if exact.is_empty():
			_label("가방에서 선택한 원본 용해제의 보유·잠금·기간을 다시 확인하세요.",body)
			return
		var use_id: int=int(exact.spec.item_class_id)
		_label("선택: %s ×%d · 용해할 장비를 선택하세요." % [str(exact.owned.record.name),int(exact.owned.remaining)],body)
		var targets: Array=SERVICE.selected_solvent_targets(world(),exact)
		for row: Dictionary in targets:_add_target(row,"%s → 가루 %d" % [row.label,int(row.amount)])
		_button("선택한 장비 용해 (선택한 용해제 · 기존 근사 규칙)","DissolveExactSolvent",body,_dissolve_advanced.bind(use_id),not targets.is_empty())
		return
	var snapshot: Dictionary = ORDER.snapshot(world(),true)
	if not snapshot.installed:
		_label("원본 523 정의 ZIP이 설치되지 않아 용해·질서의 연금을 보류합니다.",body)
		return
	_label("상급 축복의 가루 %d · 아데나 %d" % [int(snapshot.powder),int(snapshot.gold)],body)
	_label("[용해] 원본 BlessPowderAmount(등급·강화 수치)만큼 축복의 가루를 얻습니다. 상급·최상급 용해는 원본 표에 촉매 소모량·계산식이 없어 보류합니다.",body)
	for row: Dictionary in snapshot.dissolve:
		if not row.ok: continue
		_add_target(row,"%s → 축복의 가루 %d" % [row.label,int(row.amount)])
	_button("선택한 장비 용해","DissolveSelected",body,_dissolve)
	# TWILIGHT 근사: 상급·최상급 용해 with an owned 상급/최상급 용해제 (1 per item).
	for solvent: Dictionary in snapshot.get("solvents",[]):
		var label: String = "상급 용해" if int(solvent.method)==24 else "최상급 용해"
		_button("선택한 장비 %s (용해제 #%d · 근사)" % [label,int(solvent.item_class_id)],"DissolveAdvanced_%d" % int(solvent.item_class_id),body,_dissolve_advanced.bind(int(solvent.item_class_id)))
	_label("[질서의 연금] 대상 장비 + 상급 축복의 가루(원본 최소·최대 등록 수량) + 아데나. 실패해도 대상 장비는 돌아오고 재료·아데나는 소모됩니다.%s" % ("" if snapshot.refine_contents_enabled==true else " ※ 원본 523에서는 이 콘텐츠가 꺼져 있습니다(ContentsControl Refine)."),body)
	for row: Dictionary in snapshot.refine:
		var box := VBoxContainer.new()
		body.add_child(box)
		_label("%s → +%d %s · 아데나 %d" % [str(row.label)+(" (등급 확장)" if row.get("expanded",false) else ""),int(row.output_enchant),str(row.output_name),int(row.cost)],box)
		var line := HBoxContainer.new()
		box.add_child(line)
		_button("최소 %d개 (%s)" % [int(row.min),str(row.min_percent)],"RefineMin_" + str(row.uid),line,_refine.bind(str(row.uid),"min",row.identity),int(snapshot.powder)>=int(row.min))
		_button("최대 %d개 (%s)" % [int(row.max),str(row.max_percent)],"RefineMax_" + str(row.uid),line,_refine.bind(str(row.uid),"max",row.identity),int(snapshot.powder)>=int(row.max))
		# TWILIGHT 근사: register what the bag holds when it is between the endpoints.
		var held: int = int(snapshot.powder)
		if held>int(row.min) and held<int(row.max):
			var middle: Dictionary = RULES.registration({"input":row.get("input",{})},"amount:%d" % held)
			if middle.get("ok",false): _button("보유 %d개 (%s · 근사)" % [held,RULES.percent_text(int(middle.probability))],"RefineHeld_" + str(row.uid),line,_refine.bind(str(row.uid),"amount:%d" % held,row.identity))
	if snapshot.refine.is_empty(): _label("가방에 질서의 연금 대상 장비가 없습니다.",body)
	# 대장간 연마 (원본 ItemHoning 표 + TWILIGHT 근사, scripts/honing/honing523_service.gd).
	_label("[대장간 연마] +7 이상 신화 무기 · 신화 연금석 2 + 태고의 구 1 · 성공 시 수식어 '태고의'(대미지 +5%), 실패 시 재료만 소모됩니다.",body)
	var honing: Array = HONING.candidates(world())
	for row: Dictionary in honing:
		_button(("%s (연마 완료)" % str(row.label)) if bool(row.honed) else ("%s 연마 (%s)" % [str(row.label),str(row.percent)] if bool(row.ok) else "%s · %s" % [str(row.label),str(row.reason)]),"Honing_"+str(row.uid),body,_hone.bind(str(row.uid)),bool(row.ok))
	if honing.is_empty(): _label("가방에 연마할 수 있는 무기가 없습니다.",body)

func _add_target(row: Dictionary, text: String) -> void:
	var check := CheckBox.new()
	check.name="Dissolve_"+str(row.uid)
	check.text=text
	check.button_pressed=selected.has(row.uid)
	check.toggled.connect(func(on: bool) -> void:
		if on: selected[row.uid]=true
		else: selected.erase(row.uid))
	body.add_child(check)

func _show(result: Dictionary) -> void:
	status.text = str(result.get("detail","")) if result.get("ok",false) else str(result.get("reason","실패"))
	if result.get("ok",false) and hud.has_method("append_log"): hud.append_log(status.text)
	refresh()

func _dissolve() -> void:
	var ids: Array = selected.keys()
	# With the original UI pack the original 용해 confirmation
	# (Common_MessageBox_Dissolution) asks first; 확인 runs the same dissolve.
	var controller: Variant = hud.get("original_main_ui_controller")
	if not ids.is_empty() and is_instance_valid(controller) and controller.has_method("try_open_dissolve_confirm"):
		var opened: Dictionary = controller.try_open_dissolve_confirm(world(),ids,func(result: Dictionary) -> void:
			selected.clear()
			_show(result))
		if opened.get("handled",false): return
		if opened.has("reason"):
			_show({"ok":false,"reason":opened.reason})
			return
	selected.clear()
	_show(SERVICE.dissolve(world(),ids))

func _dissolve_advanced(solvent_item_class_id: int) -> void:
	var ids: Array = selected.keys()
	selected.clear()
	_show(SERVICE.dissolve_advanced(world(),ids,solvent_item_class_id,_entry_solvent_uid))

func _hone(uid: String) -> void:
	_show(HONING.attempt(world(),uid))

func _refine(uid: String, mode: String, shown: Array) -> void:
	_show(ORDER.execute(world(),uid,mode,shown))
