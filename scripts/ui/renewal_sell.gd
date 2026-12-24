extends VBoxContainer
const FixedReview = preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const UI = preload("res://scripts/ui/renewal_theme.gd")
const SOURCE_IMAGES = preload("res://scripts/ui/source523_image_assets.gd")
const AutoInventory = preload("res://scripts/ui/renewal_auto_inventory.gd")
var auto_controls
const TransferSheet=preload("res://scripts/ui/transfer_detail_sheet.gd")
var transfer_sheet: RefCounted
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const HELD_TRADE = preload("res://scripts/quests/quest_held_trade523.gd")
const BUYBACK = preload("res://scripts/shop/local_buyback.gd")
var hud: Node
var world: Node
var search: LineEdit
var category: OptionButton
var listing: ItemList
var quantity: SpinBox
var details: Label
var action: Button
var entries: Array[Dictionary] = []
var selected: int = -1

func configure(controller: Node) -> void:
	hud = controller
	world = hud.get_parent()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var title := Label.new()
	title.text = "판매할 아이템을 선택하세요"
	add_child(title)
	var filters := HBoxContainer.new()
	add_child(filters)
	search = preload("res://scripts/ui/native_touch_line_edit.gd").new()
	search.name = "SellSearch"
	search.placeholder_text = "매입 아이템 검색"
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(func(_query: String) -> void: _refresh())
	filters.add_child(search)
	category = OptionButton.new()
	category.name = "SellCategory"
	for name: String in ["전체","장비","소모품"]:
		category.add_item(name)
	category.item_selected.connect(func(_index: int) -> void: _refresh())
	filters.add_child(category)
	listing = ItemList.new()
	listing.set_script(preload("res://scripts/ui/native_touch_list.gd"))
	listing.name = "SellInventory"
	listing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	listing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	listing.item_selected.connect(_select)
	add_child(listing)
	var row := HBoxContainer.new()
	add_child(row)
	quantity = SpinBox.new()
	quantity.name = "SellQuantity"
	quantity.min_value = 1
	quantity.max_value = 99
	quantity.step = 1
	quantity.value = 1
	quantity.value_changed.connect(func(_value: float) -> void: _quote())
	row.add_child(quantity)
	action = UI.button("판매",Callable())
	action.name = "SellConfirm"
	action.text = "판매"
	UI.primary_button(action)
	action.pressed.connect(_sell)
	action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(action)
	details = Label.new()
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(details)
	transfer_sheet=TransferSheet.new();transfer_sheet.bind(self,false)
	_refresh()
	auto_controls = AutoInventory.new()
	add_child(auto_controls)
	auto_controls.configure(self,"sell")

func _refresh() -> void:
	listing.clear()
	entries.clear()
	selected = -1
	var inventory: Dictionary = world.get("inventory")
	var instances: Dictionary = world.get("item_instances")
	# Only this legacy name-only buyer reduces a plain count without
	# updating a physical receipt. Leave those units to the NPC buyer.
	var reserved: Dictionary={}
	for unit: Dictionary in instances.values():
		if unit.has(STACK.RECEIPT):
			var key: String=str(unit.get("name",""))
			reserved[key]=int(reserved.get(key,0))+int(unit.get(STACK.QUANTITY,0))
	var names: Array = inventory.keys()
	names.sort()
	var filter_kind: String = category.get_item_text(category.selected)
	var query: String = search.text.strip_edges().to_lower()
	for raw_name: Variant in names:
		var name: String = str(raw_name)
		var count: int = int(inventory[raw_name])
		if count <= 0:
			continue
		if query != "" and not name.to_lower().contains(query):
			continue
		var record: Dictionary = world._find_catalog_item_record(name)
		if record.is_empty():
			# Held reward gear has no catalog row; only what the original buys.
			if name.begins_with(HELD_TRADE.PREFIX) and filter_kind != "소모품":
				for id: String in instances:
					if instances[id].get("name") == name and HELD_TRADE.is_gear(world,name,id) and HELD_TRADE.listed(world,{"name":name,"instance_id":id}): _add_item(name,1,id,"+0")
			continue
		var equipment: bool = str(world._enhancement_kind_for_record(record)) != ""
		if filter_kind == "장비" and not equipment:
			continue
		if filter_kind == "소모품" and equipment:
			continue
		if not equipment:
			count-=int(reserved.get(name,0))
			if count<=0:continue
			_add_item(name,count,"","×%d" % count)
		else:
			var ids: Array[String] = []
			for raw_id: Variant in instances.keys():
				var id: String = str(raw_id)
				var value: Variant = instances[raw_id]
				if value is Dictionary and str((value as Dictionary).get("name","")) == name:
					if not bool(world.call("_is_instance_equipped",id)):
						ids.append(id)
			ids.sort()
			for id: String in ids:
				_add_item(name,1,id,"+%d" % int((instances[id] as Dictionary).get("level",0)))
	action.disabled = entries.is_empty()
	if not entries.is_empty():
		listing.select(0)
		_select(0)
	if auto_controls != null: auto_controls.refresh()
	transfer_sheet.refresh({},true)

func _add_item(name: String, count: int, instance_id: String, suffix: String) -> void:
	var catalog_record: Dictionary=world._find_catalog_item_record(name)
	var source_record: Dictionary=catalog_record
	var physical: Variant=world.item_instances.get(instance_id)
	if physical is Dictionary:
		var original: Variant=physical.get("record")
		if original is Dictionary and SOURCE_IMAGES.recognized_item(original): source_record=original
	entries.append({"name":name,"count":count,"instance_id":instance_id,"record":source_record.duplicate(true)})
	var images: Dictionary = hud.item_image_index.get("아이템",{})
	var visual_record: Dictionary=source_record if SOURCE_IMAGES.handles_item(source_record) else catalog_record
	listing.add_item(name + " · " + suffix,UI.item_icon(visual_record,name,images))

func _select(index: int) -> void:
	if index < 0 or index >= entries.size():
		return
	selected = index
	var entry: Dictionary = entries[index]
	quantity.max_value = 1 if str(entry.get("instance_id","")) != "" else mini(99,int(entry["count"]))
	quantity.value = 1
	_quote()
	if auto_controls != null: auto_controls.refresh()

func _quote() -> void:
	if selected < 0 or selected >= entries.size():
		return
	var entry: Dictionary = entries[selected]
	var report: Dictionary = world.inventory_automation.sale_quote(str(entry.name),int(quantity.value),str(entry.get("instance_id","")),world.inventory,world.item_instances,int(world.gold),false)
	details.text = "%s · %d개\n%s" % [
		str(entry["name"]),int(quantity.value),
		"매입 총액 %d 아데나 · %s" % [int(report["payment"]),str(report.get("price_basis","TWILIGHT 기존 매입가"))] if bool(report.get("ok",false)) else str(report.get("reason","매입 불가"))
	]
	action.disabled = not bool(report.get("ok",false))
	transfer_sheet.refresh(report)

func _sell() -> void:
	if selected < 0 or selected >= entries.size():
		return
	var entry: Dictionary = entries[selected]
	var item: String = str(entry["name"])
	var count: int = int(quantity.value)
	var id: String = str(entry.get("instance_id",""))
	if world._item_locked(item,id):
		hud.show_message("잠긴 아이템은 판매할 수 없습니다")
		return
	FixedReview.request(hud,"판매 확인",item+" ×%d\n" % count+details.text,"판매",func(_amount: int) -> void:
		hud.emit_signal("shop_sell_requested",item,count,id))

func request_drop(reference: String) -> void:
	var parts: PackedStringArray = reference.split("@@@")
	var item: String = parts[0]
	var id: String = parts[1] if parts.size() == 2 else ""
	for index: int in range(entries.size()):
		if str(entries[index].name) == item and str(entries[index].get("instance_id","")) == id:
			listing.select(index)
			_select(index)
			if action.disabled or world._item_locked(item,id):
				hud.show_message("판매할 수 없는 아이템입니다")
				return
			var maximum: int = int(quantity.max_value)
			var selected_count: Callable=func(count: int) -> void:
				# A refresh can replace the selected row while the keypad is open.
				if not is_inside_tree() or selected!=index or index>=entries.size():return
				var current: Dictionary=entries[index]
				if str(current.name)!=item or str(current.get("instance_id",""))!=id:return
				if count<1 or count>int(quantity.max_value):return
				quantity.value=count
				_quote()
				if not action.disabled:_sell()
			var controller: Variant=hud.get("original_main_ui_controller")
			if is_instance_valid(controller) and controller.has_method("try_open_quantity"):
				if controller.try_open_quantity(maximum,selected_count).get("handled",false):return
			hud.confirm_action("판매 수량",item+"\n다음 화면에서 최종 판매 금액을 확인합니다","금액 확인",selected_count,maximum,false,func(count: int) -> String: return preload("res://scripts/ui/original_ui/source_main_quantity_review.gd").count_line(item,count)+"\n다음 화면에서 최종 판매 금액을 확인합니다")
			return
	hud.show_message("장착 중이거나 판매할 수 없는 아이템입니다")
