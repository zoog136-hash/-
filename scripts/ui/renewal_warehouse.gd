extends VBoxContainer
const FixedReview = preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
# Shop-style local UI. World owns transaction validation and persistence.
const UI = preload("res://scripts/ui/renewal_theme.gd")
const AutoInventory = preload("res://scripts/ui/renewal_auto_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const MAINTENANCE=preload("res://scripts/warehouse/inventory_maintenance.gd")
const HELD_TRADE=preload("res://scripts/quests/quest_held_trade523.gd")
var auto_controls
const TransferSheet=preload("res://scripts/ui/transfer_detail_sheet.gd")
var transfer_sheet: RefCounted
var hud: Node
var world: Node
var mode: OptionButton
var listing: ItemList
var quantity: SpinBox
var action: Button
var summary: Label
var entries: Array[Dictionary] = []
var selected_index: int = -1
## Not filled since it was last hidden.
var _stale: bool = false

## `fill` false: behind the original window this list is not seen, and its rows
## and pictures cost as much as the window's own. Everything that reads it needs
## it on the screen (PointerTransfer, the transfer sheet, 자동 보관), so it is
## filled whenever it comes to be shown.
func configure(controller: Node, fill: bool = true) -> void:
	hud = controller
	world = hud.get_parent()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var heading := Label.new()
	heading.text = "창고 보관 / 찾기"
	add_child(heading)
	var row := HBoxContainer.new()
	add_child(row)
	mode = OptionButton.new()
	mode.name = "WarehouseMode"
	mode.add_item("보관")
	mode.add_item("찾기")
	mode.item_selected.connect(func(_index: int) -> void: _refresh())
	row.add_child(mode)
	quantity = SpinBox.new()
	quantity.name = "WarehouseQuantity"
	quantity.min_value = 1
	quantity.max_value = 1
	quantity.step = 1
	quantity.value = 1
	quantity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(quantity)
	action = UI.button("선택 아이템 이동",Callable())
	action.name = "WarehouseTransfer"
	action.text = "선택 아이템 이동"
	UI.primary_button(action)
	action.pressed.connect(_transfer)
	listing = ItemList.new()
	listing.set_script(preload("res://scripts/ui/native_touch_list.gd"))
	listing.name = "WarehouseItems"
	listing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	listing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	listing.fixed_icon_size = Vector2i(32,32)
	listing.item_selected.connect(_selected)
	add_child(listing)
	add_child(action)
	summary = Label.new()
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_theme_font_size_override("font_size",12)
	add_child(summary)
	transfer_sheet=TransferSheet.new();transfer_sheet.bind(self,true)
	if fill: _refresh()
	else:
		_stale = true
		visibility_changed.connect(func() -> void:
			if not is_visible_in_tree(): _stale = true
			elif _stale: _refresh())
	auto_controls = AutoInventory.new()
	add_child(auto_controls)
	auto_controls.configure(self,"deposit")

func _is_equipment(item_name: String) -> bool:
	var record: Dictionary = world.call("_find_catalog_item_record", item_name)
	if record.is_empty():
		return false
	return str(world.call("_enhancement_kind_for_record", record)) != ""

## Items the world keeps one physical record per unit for: enhanceable gear and
## the original 523 equipment-like items (성물·지배석·낚싯대 등) whose record
## (bless, attributes, reward proof) must travel with that unit, not the name.
func _is_physical(item_name: String) -> bool:
	var record: Dictionary = world.call("_find_catalog_item_record", item_name)
	return not record.is_empty() and bool(world.call("_needs_physical_item", record))

func _add_entry(item_name: String, count: int, instance_id: String = "", description: String = "") -> void:
	entries.append({"name":item_name,"count":count,"instance_id":instance_id})
	var label: String = item_name + (" · " + description if description != "" else "") + "  ×" + str(count)
	var record: Dictionary = world._find_catalog_item_record(item_name)
	var physical: Dictionary = world.item_instances if mode.selected == 0 else world.warehouse.instances
	if not instance_id.is_empty() and physical.has(instance_id): record = physical[instance_id].get("record",record)
	# Carry the same authoritative record into the existing selection picture.
	# Reconstructing it from the label would lose native source identity.
	entries[entries.size()-1]["record"] = record.duplicate(true)
	listing.add_item(label,UI.item_icon(record,item_name,hud.lineage_inventory_ui.item_image_index.get("아이템",{})))

## The rows the transfer list shows: bag rows to deposit (deposit) or
## warehouse rows to withdraw, one row per physical equipment instance.
## The original storage window (source_main_storage_window) lists the same.
func rows_for(is_deposit: bool) -> Array[Dictionary]:
	return rows_of(is_deposit, {})

## The same rows for the item names in `only` alone, or for every name when empty.
func rows_of(is_deposit: bool, only: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary]=[]
	var storage: Object = world.get("warehouse")
	var stacks: Dictionary = storage.get("stacks")
	var physical: Dictionary = world.get("item_instances") if is_deposit else storage.get("instances")
	var amounts: Dictionary = world.get("inventory") if is_deposit else stacks
	# The worn copy by its physical ID, a stone in the second or third domination
	# slot included; the bag's own mark alone knows worn ammunition by name.
	var bag: Object = hud.get("lineage_inventory_ui") if is_instance_valid(hud) else null
	var worn: Callable = func(reference: String) -> bool: return is_deposit and (reference.contains("@@@") and world._is_instance_equipped(reference.get_slice("@@@",1)) or is_instance_valid(bag) and bag.has_method("_is_item_equipped") and bag._is_item_equipped(reference))
	var physical_ids: Dictionary = {}
	var receipt_names: Dictionary = {}
	for id: String in physical:
		var entry: Variant = physical[id]
		if not entry is Dictionary: continue
		var name_value: String = str(entry.get("name", ""))
		if not only.is_empty() and not only.has(name_value): continue
		if not physical_ids.has(name_value): physical_ids[name_value] = []
		(physical_ids[name_value] as Array).append(id)
		if entry.has(STACK.RECEIPT): receipt_names[name_value] = true
	var names: Array = amounts.keys() if only.is_empty() else amounts.keys().filter(func(each: Variant) -> bool: return only.has(each))
	names.sort()
	for raw_name: Variant in names:
		var item_name: String = str(raw_name)
		var count: int = int(amounts[raw_name])
		if count <= 0 or item_name == "아데나":
			continue
		# 다이아 / 마일리지 / 수호석 are wallet balances, not bag items (the bag
		# hides them too): 모두 맡기기 emptied the wallet into the warehouse.
		# One already stored by an older build stays listed to be taken out.
		if is_deposit and item_name in MAINTENANCE.WALLET_ONLY: continue
		var source_record: Dictionary = world._find_catalog_item_record(item_name)
		if is_deposit and source_record.has("growth96_item_id") and not bool(source_record.get("storable",false)): continue
		var owned_ids: Array = physical_ids.get(item_name, [])
		owned_ids.sort()
		if is_deposit and item_name.begins_with(HELD_TRADE.PREFIX):
			var grouped: Array[Dictionary] = HELD_TRADE.rows(world,item_name,owned_ids)
			if grouped.is_empty():
				rows.append({"name":item_name,"count":count,"instance_id":"","description":""})
			else:
				rows.append_array(grouped)
			continue
		if receipt_names.has(item_name):
			var backed_count: int = 0
			for id: String in owned_ids:
				var owned: Dictionary = STACK.proof_entry(physical[id], id)
				if owned.is_empty(): continue
				backed_count += int(owned.remaining)
				if physical[id].has(STACK.TOKEN_RANK): continue
				if is_deposit and not STACK.warehouse_storable(owned): continue
				rows.append({"name":item_name,"count":int(owned.remaining),"instance_id":id,"description":"","native_stack":true,"worn":worn.call(item_name+"@@@"+id)})
			if backed_count < count:
				var legacy_count: int = STACK.warehouse_legacy_quantity(world, item_name, count, physical, owned_ids, is_deposit)
				if legacy_count > 0:
					rows.append({"name":item_name,"count":legacy_count,"instance_id":"","description":""})
			continue
		if is_deposit and not preload("res://scripts/cards/source_awakening_items.gd").storage_allowed(item_name,source_record,physical):continue
		if not _is_physical(item_name) and not preload("res://scripts/cards/source_awakening_items.gd").has_physical_item(item_name,physical):
			if is_deposit and world.has_method("_warehouse_record_deposit_blocked") and world._warehouse_record_deposit_blocked(source_record):continue
			rows.append({"name":item_name,"count":count,"instance_id":"","description":"","worn":worn.call(item_name)})
			continue
		for id: String in owned_ids:
			var entry: Dictionary = physical[id]
			if is_deposit and world._warehouse_physical_deposit_blocked(entry):
				continue
			rows.append({"name":item_name,"count":1,"instance_id":id,"description":"+%d" % int(entry.get("level",0)),"level":int(entry.get("level",0)),"worn":worn.call(item_name+"@@@"+id)})
		# An older save kept gear in the warehouse by name only (no physical
		# record): those units stay listed and are found as +0 (local_warehouse).
		var unbacked: int = count - owned_ids.size()
		if not is_deposit and unbacked > 0:
			rows.append({"name":item_name,"count":unbacked,"instance_id":"","description":""})
	return rows

func _refresh() -> void:
	_stale = false
	listing.clear()
	entries.clear()
	selected_index = -1
	for row: Dictionary in rows_for(mode.selected == 0):
		_add_entry(str(row.name),int(row.count),str(row.instance_id),("E " if row.get("worn",false) else "")+str(row.description))
		entries[-1]["native_stack"] = row.get("native_stack", false)
	action.disabled = entries.is_empty()
	summary.text = "보관하기: 장착 장비 제외 · 찾기: 무게 제한 적용 · 모든 변경은 자동 저장"
	if not entries.is_empty():
		listing.select(0)
		_selected(0)
	transfer_sheet.refresh({},true)
	if auto_controls != null: auto_controls.refresh()

func _selected(index: int) -> void:
	if index < 0 or index >= entries.size():
		return
	selected_index = index
	var entry: Dictionary = entries[index]
	quantity.max_value = int(entry.get("count",1))
	quantity.value = 1
	transfer_sheet.refresh()
	if auto_controls != null: auto_controls.refresh()

func _transfer() -> void:
	if selected_index < 0 or selected_index >= entries.size():
		return
	var entry: Dictionary = entries[selected_index]
	var direction: String = "deposit" if mode.selected == 0 else "withdraw"
	var count: int = int(quantity.value)
	if count < 1 or count > int(entry.get("count",0)):
		return
	var item: String = str(entry["name"])
	var id: String = str(entry.get("instance_id",""))
	if direction == "deposit" and _refuse_worn(id): return
	FixedReview.request(hud,"보관 확인" if direction == "deposit" else "찾기 확인","%s ×%d" % [item,count],"이동",func(_amount: int) -> void:
		hud.emit_signal("warehouse_transfer_requested",item,count,direction,id))

## No original text or rule for depositing worn gear was found; the original
## refuses it for trade, deletion and transfer (UIErrorText 5251, UIText 31582,
## 45211). This refusal is the warehouse's earlier TWILIGHT one.
func _refuse_worn(id: String) -> bool:
	if id.is_empty() or not world._is_instance_equipped(id): return false
	hud.show_message("장착을 해제한 뒤 보관하세요")
	return true

func request_drop(reference: String) -> void:
	_request_slot_transfer(reference,true)

func request_withdraw(reference: String) -> void:
	_request_slot_transfer(reference,false)

func _request_slot_transfer(reference: String, deposit: bool) -> void:
	var item: String=reference.get_slice("@@@",0)
	# get_slice returns the whole text when "@@@" is absent: a name-only row
	# (테스트 지급 이름 수량·각인 묶음·옛 세이브) has no physical ID.
	var id: String=reference.get_slice("@@@",1) if reference.contains("@@@") else ""
	if deposit and _refuse_worn(id): return
	var count: int
	if item.begins_with(HELD_TRADE.PREFIX):
		var held: Dictionary = HELD_TRADE.quote(world,item,id,1,true)
		if not deposit or not held.ok:
			hud.show_message(str(held.get("reason",HELD_TRADE.NO_TRADE)))
			return
		count = int(held.maximum)
	else:
		count = _transfer_limit(item,id,deposit)
	if count <= 0: return
	var direction: String="deposit" if deposit else "withdraw"
	var transfer: Callable=func(amount: int) -> void:
		# AUTO potions may have drunk from the stack under the keypad.
		var left: int=count if item.begins_with(HELD_TRADE.PREFIX) else _transfer_limit(item,id,deposit)
		hud.warehouse_transfer_requested.emit(item,mini(amount,left) if left>0 else amount,direction,id)
	var controller: Variant=hud.get("original_main_ui_controller")
	var source_window: bool=is_instance_valid(controller) and controller.storage_window_is_open()
	var local_window: bool=is_instance_valid(controller) and is_visible_in_tree() and hud.transaction_view==self and hud.active_section=="warehouse"
	if source_window or local_window:
		var instances: Dictionary=world.item_instances if deposit else world.warehouse.instances
		var record: Dictionary=instances.get(id,{}).get("record",{})
		if record.is_empty():record=world._find_catalog_item_record(item)
		if record.is_empty():record=preload("res://scripts/loot/patch523_monster_drops.gd").bless_stack_record(item,Callable(world,"_find_catalog_item_record"))
		var identity=preload("res://scripts/ui/source523_item_identity.gd")
		var can_confirm: Callable=func() -> bool: return is_instance_valid(world) and not world.autosave_pending()
		var original: Dictionary=controller.try_open_storage_transfer(identity.clean_message(item),record,count,transfer,direction,can_confirm,self if local_window else null)
		if original.get("handled",false) or controller.drop_confirm_is_open():return
		if source_window:
			hud._report_original_window_unavailable("창고 이동 확인",original)
			return
	var action: String="보관" if deposit else "찾기"
	var instructions: String="보관할 수량을 선택하세요" if deposit else "찾을 수량을 선택하세요"
	hud.confirm_action("창고 "+action,item+"\n"+instructions,action,transfer,count,false,func(amount: int) -> String: return preload("res://scripts/ui/original_ui/source_main_quantity_review.gd").count_line(item,amount))

func _transfer_limit(item: String, id: String, deposit: bool) -> int:
	if id.is_empty(): return STACK.warehouse_name_limit(world,item,deposit)
	var instances: Dictionary = world.item_instances if deposit else world.warehouse.instances
	var entry: Dictionary = instances.get(id,{})
	if entry.get("name") != item: return 0
	if not entry.has(STACK.RECEIPT): return 1
	return int(STACK.proof_entry(entry,id).get("remaining",0))
