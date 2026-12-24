extends VBoxContainer
## Release (phone) builds show player wording only; the 523 rule ZIP installer
## and TWILIGHT rule notes are developer builds only (2026-12-10 release scan).
const FLAGS = preload("res://scripts/boot/build_flags.gd")
const UI = preload("res://scripts/ui/renewal_theme.gd")
const SOURCE_IMAGES = preload("res://scripts/ui/source523_image_assets.gd")
const Touch = preload("res://scripts/ui/inventory_settings_touch.gd")
const MAINTENANCE = preload("res://scripts/warehouse/inventory_maintenance.gd")
const SCHEDULE = preload("res://scripts/warehouse/schedule_return.gd")
var hud: Node
var world: Node
var service
var mode: String
var held_choice: OptionButton
var held_options: Array[Dictionary] = []
var source_status: Label
var source_only: CheckBox
var list: ItemList
var registered: ItemList
var registered_status: Label
var registered_remove: Button
var sale_question: Button
var details: Label
var register: Button
var fallback: SpinBox
var category_action: Button
var price_action: Button
var keep: SpinBox
var store: CheckBox
var sell: CheckBox
var timeout: SpinBox
var portal_choice: OptionButton
var maintenance_status: Label
var schedule_status: Label
var schedule_start: Button
var schedule_save_life: SpinBox
var schedule_keep_on_death: CheckBox
var schedule_restore: CheckBox
var schedule_buy: CheckBox
var schedule_buy_first: CheckBox
var schedule_buy_choice: OptionButton
var schedule_buy_count: SpinBox
var schedule_buy_preview: Label
var schedule_buy_status: Label
var schedule_buy_candidates: Array = []
var file_dialog: FileDialog
var source_rows: Array = []
var local_portals: Array = []
var selected: int = -1

func _button(caption: String, callback: Callable) -> Button:
	var button: Button = UI.button(caption,callback,Vector2(0,36))
	button.set_script(Touch)
	return button

func _label(text: String) -> Label:
	var label: Label = UI.label(text,12,UI.TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)
	return label

func configure(controller: Node, operation: String) -> void:
	hud = controller
	world = hud.get_parent()
	service = world.inventory_automation
	mode = operation
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	# Build in a temporary column, then mount it in the scroll container.
	source_status = _label("")
	if FLAGS.developer_ui():
		var install: Button = _button("523 원본 규칙 ZIP 설치",_choose_file)
		install.name = "Inventory523Install"
		add_child(install)
	source_only = CheckBox.new()
	source_only.set_script(Touch)
	source_only.text = _words("원본 ID·축복이 맞는 자동 대상만 처리","기본 목록에 있는 아이템만 처리")
	source_only.button_pressed = bool(service.state.get("source_only",false))
	source_only.toggled.connect(func(enabled: bool) -> void:
		var result: Dictionary = service.set_source_only(enabled)
		_report(result)
		source_only.set_pressed_no_signal(bool(service.state.get("source_only",false))))
	add_child(source_only)
	var selection := OptionButton.new()
	selection.add_item("보관할 아이템")
	selection.add_item("판매할 아이템")
	selection.selected = 0 if mode == "deposit" else 1
	selection.item_selected.connect(func(index: int) -> void:
		mode = "deposit" if index == 0 else "sell"
		_refresh())
	add_child(selection)
	registered_status = _label("")
	registered_status.name = "RegisteredTargetsInfo"
	registered = ItemList.new()
	registered.name = "RegisteredTargets"
	registered.set_script(preload("res://scripts/ui/native_touch_list.gd"))
	registered.custom_minimum_size.y = 110
	add_child(registered)
	var registered_actions := HBoxContainer.new()
	add_child(registered_actions)
	registered_remove = _button("고른 대상 빼기",_remove_registered)
	registered_remove.name = "RegisteredRemove"
	registered_actions.add_child(registered_remove)
	sale_question = _button("자동 판매 확인",func() -> void: hud.AUTO_SALE_QUESTION.ask(hud))
	sale_question.name = "AutoSaleQuestion"
	registered_actions.add_child(sale_question)
	list = ItemList.new()
	list.name = "Inventory523Candidates"
	list.set_script(preload("res://scripts/ui/native_touch_list.gd"))
	list.custom_minimum_size.y = 150
	list.item_selected.connect(_select)
	add_child(list)
	category_action = _button("TWILIGHT 자체 범주 · 현재 장비 ID 직접 선택" if FLAGS.developer_ui() else "장비 범주 직접 선택",func() -> void:
		if selected >= 0: hud.open_equipment_category_settings(int(source_rows[selected].ItemClassID)))
	category_action.name = "InventoryEquipmentCategory"
	category_action.hide()
	add_child(category_action)
	held_choice = OptionButton.new()
	held_choice.name = "Inventory523HeldIdentity"
	held_choice.item_selected.connect(func(_index: int) -> void: _update_held_selection())
	add_child(held_choice)
	details = _label("")
	var row := HBoxContainer.new()
	add_child(row)
	keep = SpinBox.new()
	keep.min_value = 0
	keep.max_value = preload("res://scripts/warehouse/local_warehouse.gd").MAX_STORED
	keep.step = 1
	keep.prefix = "남길 수량 "
	row.add_child(keep)
	register = _button("선택한 소지품 등록",_register)
	register.name = "Inventory523Register"
	row.add_child(register)
	fallback = SpinBox.new()
	fallback.min_value = 0
	fallback.max_value = 1000000000
	fallback.step = 1
	fallback.prefix = "판매 가격 "
	add_child(fallback)
	price_action = _button(_words("원본 매입 목록 가격만 사용","판매 가격은 바꿀 수 없음"),_save_price)
	add_child(price_action)
	_label("가방 정비 → 기존 이동진 이용 (TWILIGHT 자체 동작)" if FLAGS.developer_ui() else "가방 정비 → 이동진 이용")
	if FLAGS.developer_ui(): _label("현재 가방/창고 메뉴 거래를 사용합니다. 원본 M의 창고 NPC 좌표·스케줄 활성화를 추정하지 않습니다.")
	var settings: Dictionary = service.maintenance.settings()
	store = CheckBox.new()
	store.set_script(Touch)
	store.text = "먼저 자동 보관"
	store.button_pressed = settings.deposit
	add_child(store)
	sell = CheckBox.new()
	sell.set_script(Touch)
	sell.text = "이어서 자동 판매"
	sell.button_pressed = settings.sell
	add_child(sell)
	portal_choice = OptionButton.new()
	portal_choice.name = "MaintenancePortal"
	add_child(portal_choice)
	timeout = SpinBox.new()
	timeout.min_value = 1
	timeout.max_value = 600
	timeout.step = 1
	timeout.value = settings.timeout_seconds
	timeout.prefix = "기다릴 시간(초) "
	add_child(timeout)
	var start: Button = _button("한 번 정비 예약 · 이동진으로 걷기",_arm)
	start.name = "MaintenanceStart"
	add_child(start)
	_label("스케줄 자동 귀환")
	# Option names and descriptions are the original UIStaticTextData_Korean
	# rows (SCHEDULE.OPTION_LABELS); the short fallback shows only while the
	# pack row is missing.
	var help: Label = _label(_option_text("help",""))
	help.name = "ScheduleHelp"
	help.visible = not help.text.is_empty()
	var schedule_options: Dictionary = service.maintenance.schedule_settings()
	schedule_save_life = SpinBox.new()
	schedule_save_life.name = "ScheduleSaveLifePercent"
	schedule_save_life.min_value = 0
	schedule_save_life.max_value = 100
	schedule_save_life.step = 1
	schedule_save_life.prefix = _option_text("save_life","자동 귀환")+" HP"
	schedule_save_life.suffix = "%"
	schedule_save_life.value = int(schedule_options.save_life_percent)
	schedule_save_life.value_changed.connect(func(value: float) -> void: _schedule_option("save_life_percent",int(value)))
	add_child(schedule_save_life)
	_option_description("ScheduleSaveLifeDesc","save_life_desc")
	schedule_keep_on_death = _schedule_check("ScheduleKeepOnDeath",_option_text("keep_on_death","사망 시 스케줄 유지"),"keep_on_death",schedule_options)
	_option_description("ScheduleKeepOnDeathDesc","keep_on_death_desc")
	schedule_restore = _schedule_check("ScheduleAutoRestore",_option_text("restore","자동 복구"),"restore",schedule_options)
	_option_description("ScheduleAutoRestoreDesc","restore_desc")
	schedule_buy = _schedule_check("ScheduleAutoBuy",_option_text("buy","자동 구매"),"buy",schedule_options)
	_option_description("ScheduleAutoBuyDesc","buy_desc")
	schedule_buy_first = _schedule_check("ScheduleBuyFirst",_option_text("buy_first","소모품 구매 먼저 시작"),"buy_first",schedule_options)
	_option_description("ScheduleBuyFirstDesc","buy_first_desc")
	var buy_load: Button = _button("잡화상 상품 목록 불러오기",_load_buy_candidates)
	buy_load.name = "ScheduleBuyLoad"
	add_child(buy_load)
	schedule_buy_choice = OptionButton.new()
	schedule_buy_choice.name = "ScheduleBuyChoice"
	add_child(schedule_buy_choice)
	schedule_buy_count = SpinBox.new()
	schedule_buy_count.name = "ScheduleBuyCount"
	schedule_buy_count.min_value = 1
	schedule_buy_count.max_value = 1000000
	schedule_buy_count.step = 1
	schedule_buy_count.prefix = "유지할 개수 "
	add_child(schedule_buy_count)
	schedule_buy_preview=_label("")
	schedule_buy_preview.name="ScheduleBuyPreview"
	schedule_buy_choice.item_selected.connect(func(_index:int) -> void: _buy_preview())
	schedule_buy_count.value_changed.connect(func(_value:float) -> void: _buy_preview())
	var buy_register: Button = _button("자동 구매 등록",_register_buy)
	buy_register.name = "ScheduleBuyRegister"
	add_child(buy_register)
	var buy_remove: Button = _button("선택 상품 자동 구매 해제",func() -> void:
		if schedule_buy_choice.selected >= 0 and schedule_buy_choice.selected < schedule_buy_candidates.size():
			_report(service.maintenance.schedule_unregister_buy(int(schedule_buy_candidates[schedule_buy_choice.selected].item_class_id)))
		_refresh_maintenance())
	buy_remove.name = "ScheduleBuyRemove"
	add_child(buy_remove)
	schedule_buy_status = _label("")
	schedule_buy_status.name = "ScheduleBuyInfo"
	schedule_start = _button("스케줄 자동 귀환 켜기",func() -> void: _report(service.maintenance.enable_schedule(store.button_pressed,sell.button_pressed)); _refresh_maintenance())
	schedule_start.name = "ScheduleReturnEnable"
	add_child(schedule_start)
	var schedule_stop: Button = _button("스케줄 자동 귀환 끄기",func() -> void: _report(service.maintenance.disable_schedule()); _refresh_maintenance())
	schedule_stop.name = "ScheduleReturnDisable"
	add_child(schedule_stop)
	schedule_status = _label("")
	schedule_status.name = "ScheduleReturnInfo"
	add_child(_button("정비 예약 취소",func() -> void: _report(service.maintenance.cancel()); _refresh_maintenance()))
	maintenance_status = _label("")
	add_child(_button("현재 보관/판매 대상 설정 비우기",func() -> void: _report(service.clear(mode)); _refresh()))
	add_child(_button("창고/판매로 돌아가기",func() -> void:
		if mode == "deposit": hud.open_warehouse()
		else: hud.open_item_sell()))
	var controls: Array[Node] = get_children().duplicate()
	for control: Node in controls:
		if control != scroll: control.reparent(body)
	for button: Node in body.find_children("*","Button",true,false):
		if button.get_script() == Touch: button.inventory_scroll = scroll
	_refresh()

func _report(result: Dictionary) -> void:
	hud.show_message("설정 저장 완료" if result.get("ok",false) else str(result.get("reason","설정할 수 없습니다")))

func _choose_file() -> void:
	if not FLAGS.developer_ui(): return
	file_dialog = FileDialog.new()
	file_dialog.name = "Inventory523FileDialog"
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.add_filter("*.zip","TWILIGHT 523 원본 규칙")
	file_dialog.file_selected.connect(func(path: String) -> void:
		_report(service.source_rules.install_zip(path))
		_refresh()
		file_dialog.queue_free())
	file_dialog.canceled.connect(func() -> void: file_dialog.queue_free())
	add_child(file_dialog)
	file_dialog.popup_centered_ratio(.85)

## Developer builds keep the source detail; a phone reads plain words.
static func _words(developer: String, player: String) -> String:
	return developer if FLAGS.developer_ui() else player

func _refresh() -> void:
	list.clear()
	if list.has_meta("source523_images"): list.remove_meta("source523_images")
	source_rows.clear()
	selected = -1
	var data: Dictionary = service.source_rules.document
	var registration: Dictionary = service.refresh_catalog()
	var developer: bool = FLAGS.developer_ui()
	source_status.text = (service.source_rules.problem if developer else preload("res://scripts/ui/source523_item_identity.gd").unavailable()) if data.is_empty() else "523 실제 등록 ID 연결 보관%d/84행·매입%d/25행 · 확인 가격11종" % [int(registration.get("deposit",0)),int(registration.get("sell",0))] if developer else "자동으로 처리할 수 있는 아이템 · 보관 %d종 · 판매 %d종" % [int(registration.get("deposit_allowed",0)),int(registration.get("sell_allowed",0))]
	if developer and not data.is_empty(): source_status.text += "\n원본 규칙상 허용 보관%d/매입%d · 소지·잠금은 별도 검사" % [int(registration.get("deposit_allowed",0)),int(registration.get("sell_allowed",0))]
	var pending: Array[String] = []
	for missing: Dictionary in registration.get("missing",[]):
		if int(missing.id) in [235,237,313,385] and not pending.has(str(int(missing.id))): pending.append(str(int(missing.id)))
	pending.sort()
	if developer and not pending.is_empty(): source_status.text += "\n원본 정의 확인 · 공급자 카탈로그 등록 대기: "+", ".join(pending)
	source_only.set_pressed_no_signal(bool(service.state.get("source_only",false)))
	for row: Dictionary in data.get("storage_rows" if mode == "deposit" else "sell_rows",[]):
		source_rows.append(row)
		var definition: Dictionary = service.source_rules.definition(str(int(row.ItemClassID)))
		list.add_item("#%d %s%s" % [int(row.ItemClassID),str(definition.label)," · 축복ID%d" % int(row.ItemBlessCodeID) if mode == "deposit" else ""] if developer else str(definition.label)+str({2:" (축복)",3:" (저주)"}.get(int(row.get("ItemBlessCodeID",1)),"")))
		_bind_option_image(list,list.item_count-1,int(row.ItemClassID))
	if not source_rows.is_empty(): list.select(0); _select(0)
	else:
		_clear_register_image()
		details.text = _words("원본 규칙을 설치하면 전체 정의와 정확한 ID 연결을 확인할 수 있습니다.","")
		register.disabled = true
		price_action.disabled = true
	_refresh_registered()
	_refresh_maintenance()

## Every target of this list, held or not; the candidates below are only the
## items the original offers.
func _refresh_registered() -> void:
	registered.clear()
	for rule: Dictionary in service.state.get(mode,[]):
		var id: String = str(rule.get("id",""))
		var held: int = int(world.inventory.get(rule.name,0)) if id == "" else int(world.item_instances.has(id))
		registered.add_item("%s · 가방 %s개" % [preload("res://scripts/ui/source523_item_identity.gd").plain_text(str(rule.name)),UI.number_text(held)]+(" · 남길 수량 %s" % UI.number_text(int(rule.keep)) if int(rule.get("keep",0)) > 0 else ""))
	var waiting: bool = mode == "sell" and not service.sale_confirmed()
	registered_status.text = ("보관" if mode == "deposit" else "판매")+" 등록 %d개" % registered.item_count + ("\n확인하기 전에는 새로 얻은 아이템 일부를 자동으로 판매하지 않습니다." if waiting else "")
	registered.visible = registered.item_count > 0
	registered_remove.visible = registered.visible
	sale_question.visible = waiting

func _remove_registered() -> void:
	var chosen: PackedInt32Array = registered.get_selected_items()
	if chosen.is_empty() or chosen[0] >= service.state.get(mode,[]).size(): return
	var rule: Dictionary = service.state[mode][chosen[0]]
	_report(service.set_target(mode,str(rule.name),str(rule.get("id","")),false))
	_refresh()

func _held_matches(row: Dictionary) -> Array[Dictionary]:
	var matches: Array[Dictionary] = []
	var wanted: int = int(row.ItemClassID)
	var bless: int = int(row.get("ItemBlessCodeID",1))
	for raw: Variant in world.inventory:
		var name: String = str(raw)
		if int(world.inventory[raw]) <= 0: continue
		var record: Dictionary = service.item_record(name)
		var resolved: Dictionary = service.source_rules.resolve(record)
		if not resolved.is_empty() and int(resolved.item.id) == wanted and int(resolved.bless) == bless and service.source_rules.eligible(resolved,mode): matches.append(record)
	return matches

func _select(index: int) -> void:
	if index < 0 or index >= source_rows.size(): return
	selected = index
	var row: Dictionary = source_rows[index]
	var id: String = str(int(row.ItemClassID))
	var item: Dictionary = service.source_rules.definition(id)
	held_options = _held_matches(row)
	held_choice.clear()
	held_choice.add_item("가지고 있는 아이템을 선택하세요")
	if held_choice.has_meta("source523_images"): held_choice.remove_meta("source523_images")
	for record: Dictionary in held_options:
		held_choice.add_item(_held_label(record))
		_bind_option_image(held_choice,held_choice.item_count-1,int(row.ItemClassID))
	if held_options.size() == 1: held_choice.select(1)
	held_choice.visible = not item.virtual
	var held: Dictionary = _chosen_held()
	keep.value = 0
	for target: Dictionary in service.state.get(mode,[]):
		if not held.is_empty() and target.name == held.name and str(target.get("id","")) == "":
			keep.value = int(target.get("keep",0))
			break
	# The sale price is the original BuyList row only (audit #1539): shown,
	# never edited; an item off the BuyList is not bought.
	var original: Dictionary = service.original_buy_price({"source_item_class_id":int(id)},"",{})
	var unit: int = int(original.get("unit",0)) if original.get("ok",false) else 0
	fallback.prefix = _words("원본 매입 목록 매입가 ","판매 가격 ") if original.get("ok",false) else _words("원본 매입 목록에 없음 · 판매 안 함 ","판매할 수 없음 ")
	fallback.value = unit
	fallback.visible = mode == "sell" and not item.virtual
	price_action.visible = fallback.visible and FLAGS.developer_ui()
	fallback.editable = false
	price_action.disabled = true
	register.disabled = held.is_empty()
	_bind_register_image(held)
	category_action.visible = mode == "sell" and bool(item.virtual)
	var state_note: String = _words("범주 선택자 · 실제 아이템 등록 안 함","아래 단추로 장비를 직접 선택하세요") if item.virtual else _words("원본 TestItem · 자동 처리 보류","자동으로 처리할 수 없는 아이템입니다") if item.test_item else ("소지: "+_held_label(held) if not held.is_empty() else _words("일치하는 소지품 없음 · 이름 추정 연결 안 함","가지고 있지 않은 아이템입니다"))
	details.text = "%s%s\n%s" % ["#%s " % id if FLAGS.developer_ui() else "",str(item.label),state_note]
	# What automatic sale leaves alone although it is held (locked, bought for
	# diamonds) says why; an item only diamonds buy is no "cannot be sold".
	var refusal: String = service.sale_refusal(str(held.name),"") if mode == "sell" and not held.is_empty() and str(world._enhancement_kind_for_record(held)).is_empty() else ""
	var by_hand: bool = refusal == service.DIAMOND_BY_HAND
	if by_hand and not original.get("ok",false): details.text += "\n자동 판매 안 함: "+refusal
	elif mode == "sell" and not item.virtual: details.text += ("\n판매 가격 %s 아데나" % UI.number_text(unit))+_words(" · "+str(original.get("price_basis","")),"") if original.get("ok",false) else "\n"+_words(str(original.get("reason","원본 매입 대상이 아닙니다")),"상점에 팔 수 없는 아이템입니다")
	if not refusal.is_empty() and original.get("ok",false): details.text += "\n자동 판매 안 함: "+refusal

func _source_item_image(item_class_id: int) -> Dictionary:
	return SOURCE_IMAGES.describe_item_class(item_class_id) if SOURCE_IMAGES.selected() else {}

func _bind_option_image(control: Control, index: int, item_class_id: int) -> void:
	var image: Dictionary = _source_item_image(item_class_id)
	control.call("set_item_icon",index,image.get("texture") as Texture2D)
	if image.is_empty(): return
	var evidence: Dictionary = image.duplicate(true)
	evidence.erase("texture")
	var images: Dictionary = control.get_meta("source523_images",{})
	images[index] = evidence
	control.set_meta("source523_images",images)

func _clear_register_image() -> void:
	register.icon = null
	if register.has_meta("source523_image"): register.remove_meta("source523_image")

func _bind_register_image(record: Dictionary) -> void:
	_clear_register_image()
	if record.is_empty() or not SOURCE_IMAGES.selected(): return
	var identity: Dictionary = service.source_rules.resolve(record)
	if identity.is_empty(): return
	var image: Dictionary = _source_item_image(int(identity.item.id))
	register.icon = image.get("texture") as Texture2D
	register.expand_icon = true
	var evidence: Dictionary = image.duplicate(true)
	evidence.erase("texture")
	register.set_meta("source523_image",evidence)

func _chosen_held() -> Dictionary:
	return held_options[held_choice.selected-1] if held_choice.selected > 0 and held_choice.selected <= held_options.size() else {}

## A held item in the chooser: its name (the stored key in developer builds).
func _held_label(record: Dictionary) -> String:
	return _words(str(record.name)+" · "+_registered_key(record),preload("res://scripts/ui/source523_item_identity.gd").plain_text(str(record.name)))

func _registered_key(record: Dictionary) -> String:
	return "shop523:item:"+str(int(record.source523_shop_item_id))+" · 일반 축복ID1" if record.get("source") == "twilight-shop523-consumable" else str(record.get("sourceId",""))

func _update_held_selection() -> void:
	var held: Dictionary = _chosen_held()
	register.disabled = held.is_empty()
	_bind_register_image(held)
	keep.value = 0
	if held.is_empty(): return
	for target: Dictionary in service.state.get(mode,[]):
		if target.name == held.name and str(target.get("id","")) == "": keep.value = int(target.get("keep",0))
	details.text = _words("선택한 소지 키: "+str(held.name)+" · "+_registered_key(held)+"\n각인 표기와 축복 키·동일 이름의 다른 ID는 합치지 않습니다.","선택한 아이템: "+_held_label(held)+"\n각인과 축복이 다른 아이템은 따로 등록하세요.")

func _register() -> void:
	if selected < 0: return
	var item: Dictionary = _chosen_held()
	if item.is_empty(): return
	_report(service.set_target(mode,str(item.name),"",true,int(keep.value)))
	_refresh()

func _save_price() -> void:
	if selected < 0: return
	_report(service.set_native_price(str(int(source_rows[selected].ItemClassID)),int(fallback.value)))
	_select(selected)

func _refresh_maintenance() -> void:
	portal_choice.clear()
	local_portals = service.maintenance.portals()
	var settings: Dictionary = service.maintenance.settings()
	for index: int in range(local_portals.size()):
		portal_choice.add_item(str(local_portals[index].get("name",local_portals[index].id)))
		if str(local_portals[index].id) == str(settings.portal_id): portal_choice.selected = index
	maintenance_status.text = service.maintenance.status if service.maintenance.status != "" else ("예약됨 · 재확인 필요" if settings.armed else "정비 예약 없음")
	if local_portals.is_empty(): maintenance_status.text += "\n현재 지역에는 이동진이 없습니다."
	var schedule: Dictionary = service.maintenance.schedule_settings()
	var available: Dictionary = service.maintenance.schedule_availability()
	schedule_start.disabled = not available.get("ok",false)
	schedule_start.tooltip_text = "" if available.get("ok",false) else str(available.get("reason",""))
	schedule_status.text = "스케줄 자동 귀환 %s%s" % ["켜짐" if schedule.enabled else "꺼짐",_words(" · 진행 "+str(schedule.phase)," · 진행 중") if schedule.phase != "idle" else ""]
	if not available.get("ok",false): schedule_status.text += "\n사용 불가 · "+str(available.get("reason",""))
	if service.maintenance.schedule_machine.status != "": schedule_status.text += "\n"+service.maintenance.schedule_machine.status
	var definitions: Dictionary = available.get("definitions",{})
	var lines: Array[String] = []
	for entry: Dictionary in schedule.buy_list: lines.append("%s · 유지 %d · 보유 %d" % [str(entry.key),int(entry.count),service.maintenance.schedule_owned(str(entry.key))])
	schedule_buy_status.text = "자동 구매 등록 %d/%d · 목표에 모자란 만큼 묶음 구매\n%s" % [schedule.buy_list.size(),int(definitions.get("auto_buy_max",0)),"\n".join(lines)]
	# Each option is usable only while its original report rows exist and no
	# run is in progress.
	var idle: bool = schedule.phase == "idle"
	schedule_save_life.editable = idle and SCHEDULE.feature(definitions,"save_life")
	schedule_keep_on_death.disabled = not idle or not SCHEDULE.feature(definitions,"dead")
	schedule_restore.disabled = not idle or not SCHEDULE.feature(definitions,"restore")
	schedule_buy.disabled = not idle or not SCHEDULE.feature(definitions,"buy")
	schedule_buy_first.disabled = schedule_buy.disabled
	if int(schedule.save_life_percent) > 0 and service.maintenance.schedule_scroll_key(int(definitions.get("scroll_id",0))).is_empty():
		# The original disabled label (PANEL_AUTOTELEPORT BTN_DISABLED).
		schedule_status.text += "\n"+_option_text("save_life_disabled","자동 귀환 · 귀환 주문서 없음")

## The original option text (SCHEDULE.OPTION_LABELS), else `fallback`.
func _option_text(name: String, fallback: String) -> String:
	var text: String = SCHEDULE.option_label(name)
	return text if not text.is_empty() else fallback

## The original description line of an option; hidden when the row is missing.
func _option_description(node_name: String, name: String) -> Label:
	var label: Label = _label(SCHEDULE.option_label(name))
	label.name = node_name
	label.visible = not label.text.is_empty()
	return label

func _schedule_check(node_name: String, caption: String, key: String, options: Dictionary) -> CheckBox:
	var check := CheckBox.new()
	check.set_script(Touch)
	check.name = node_name
	check.text = caption
	check.button_pressed = bool(options.get(key,false))
	check.toggled.connect(func(enabled: bool) -> void: _schedule_option(key,enabled))
	add_child(check)
	return check

func _schedule_option(key: String, value: Variant) -> void:
	var result: Dictionary = service.maintenance.schedule_set_options({key:value})
	_report(result)
	_refresh_maintenance()

func _load_buy_candidates() -> void:
	schedule_buy_candidates = service.maintenance.schedule_buy_candidates()
	schedule_buy_choice.clear()
	for entry: Dictionary in schedule_buy_candidates: schedule_buy_choice.add_item("%s · 한 묶음 %d개" % [str(entry.key),int(entry.get("bundle",1))])
	if schedule_buy_candidates.is_empty(): hud.show_message("자동 구매할 수 있는 잡화상 상품이 없습니다")

	_buy_preview()

func _buy_preview() -> void:
	var at: int=schedule_buy_choice.selected
	if at<0 or at>=schedule_buy_candidates.size():
		schedule_buy_preview.text=""
		return
	var entry: Dictionary=schedule_buy_candidates[at]
	var held: int=service.maintenance.schedule_owned(str(entry.key))
	var lots: int=preload("res://scripts/warehouse/inventory_maintenance.gd").lots_for_target(int(schedule_buy_count.value)-held,int(entry.bundle))
	schedule_buy_preview.text="보유 %d개 · 현재 부족분 %d묶음(%d개) · 구매 후 %d개" % [held,lots,lots*int(entry.bundle),held+lots*int(entry.bundle)]

func _register_buy() -> void:
	if schedule_buy_choice.selected < 0 or schedule_buy_choice.selected >= schedule_buy_candidates.size():
		hud.show_message("잡화상 상품을 선택해주세요")
		return
	_report(service.maintenance.schedule_register_buy(int(schedule_buy_candidates[schedule_buy_choice.selected].item_class_id),int(schedule_buy_count.value),schedule_buy_candidates[schedule_buy_choice.selected]))
	_refresh_maintenance()

func _arm() -> void:
	if portal_choice.selected < 0 or portal_choice.selected >= local_portals.size():
		hud.show_message("이동진을 선택해주세요")
		return
	var plan: Dictionary = service.maintenance.preview(store.button_pressed,sell.button_pressed)
	if not plan.get("ok",false): _report(plan); return
	var id: String = str(local_portals[portal_choice.selected].id)
	_confirm("이동진으로 한 번 정비","선택 대상에 남길 수량을 유지하며 보관 → 판매 순서로 처리합니다.\n이동 중 새로 얻은 아이템도 포함됩니다. 장비는 직접 선택한 것만 처리합니다.\n설정을 바꾸거나 취소하면 멈추고, 게임을 다시 시작하면 다시 예약해야 합니다.","예약하고 걷기",func(_amount: int) -> void:
		var result: Dictionary = service.maintenance.arm(id,store.button_pressed,sell.button_pressed,int(timeout.value))
		_report(result)
		if result.get("ok",false): hud._close_workspace()
		else: _refresh_maintenance())

func _confirm(title: String, description: String, action: String, accept: Callable) -> void:
	preload("res://scripts/ui/auto_inventory_confirmation.gd").present(hud,title,description,action,accept)
