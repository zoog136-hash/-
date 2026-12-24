extends VBoxContainer
## 퀵슬롯 아이템 등록 검색 (touching an empty quick slot with the bag closed).
## 원본 근거 없음 → 사용자 결정으로 유지 (2026-12-09): the original 523 UI has
## no item search for quick slots (UI/QuickSlotScene.csb, Main/Hud_QuickSlot_All
## and Main/Hud_QuickSlotSet hold no search or list node; the client registers
## from the bag). This TWILIGHT convenience screen stays by the user's decision.
## Held bag rows are listed first, then each catalogue variant as its own row
## (legacy twin rows are not offered: their 523 item is).

const UI = preload("res://scripts/ui/renewal_theme.gd")
const TouchButton = preload("res://scripts/ui/native_touch_button.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const BINDING = preload("res://scripts/quickslots/item_binding.gd")
const IMAGES = preload("res://scripts/ui/source523_image_assets.gd")
const FLAGS = preload("res://scripts/boot/build_flags.gd")
const PAGE_SIZE := 6

var _world: Node
var _slot: int
var _assign: Callable
var _search: LineEdit
var _summary: Label
var _rows: Array[Button] = []
var _back: Button
var _next: Button
var _hits: Array = []
var _page: int = 0

func configure(world: Node, slot: int, assign: Callable) -> void:
	name = "QuickslotItemSearch"
	_world = world
	_slot = slot
	_assign = assign
	var bar := HBoxContainer.new()
	add_child(bar)
	_search = preload("res://scripts/ui/native_touch_line_edit.gd").new() # a plain LineEdit never takes a tap on Android
	_search.name = "QuickslotSearchQuery"
	_search.placeholder_text = "아이템 이름 또는 번호" if FLAGS.developer_ui() else "아이템 이름"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size.y = 40
	bar.add_child(_search)
	_search.text_submitted.connect(_run_search)
	var go: Button = _button("QuickslotSearchSubmit", "검색", bar)
	go.pressed.connect(func() -> void: _run_search(_search.text))
	_summary = Label.new()
	_summary.text = "가방의 모든 아이템과 가방에 없는 아이템도 등록할 수 있습니다."
	add_child(_summary)
	for i: int in range(PAGE_SIZE):
		var row: Button = _button("QuickslotSearchResult%d" % i, "", self)
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_theme_constant_override("icon_max_width", 26)
		row.pressed.connect(_choose.bind(i))
		row.hide()
		_rows.append(row)
	var pager := HBoxContainer.new()
	add_child(pager)
	_back = _button("QuickslotSearchPrevious", "이전", pager)
	_next = _button("QuickslotSearchNext", "다음", pager)
	_back.pressed.connect(_move.bind(-1))
	_next.pressed.connect(_move.bind(1))
	_back.hide()
	_next.hide()

func _button(id: String, caption: String, parent: Control) -> Button:
	var button: Button = UI.button(caption, Callable(), Vector2(80, 40))
	button.set_script(TouchButton)
	button.name = id
	parent.add_child(button)
	return button

func _run_search(value: String) -> void:
	_search.release_focus()
	var query: String = value.strip_edges().to_lower()
	_hits.clear()
	_page = 0
	if not query.is_empty():
		# Held bag units first (user 2026-12-06 "큇슬롯에 안올라가는거"): every
		# bag row registers as that held unit, including a name stack shared by
		# several definitions ("(각인)" boxes) that no catalogue row matched.
		# Each hit is [kind, id, label].
		var exact: Array = []
		var partial: Array = []
		_held_hits(query, exact, partial)
		var numeric_key: String = "m523:item:" + query if query.is_valid_int() else ""
		var seen: Dictionary = {}
		var catalog_exact: Array = []
		var catalog_partial: Array = []
		var grades: Dictionary = {}
		for raw: Variant in _world.catalog_db.get("아이템", []):
			if not raw is Dictionary:
				continue
			var record: Dictionary = raw
			# A legacy twin row is not offered: its 523 item is.
			var twins: Variant = _world.get("legacy_twin_ids")
			if twins is Dictionary and record.get("source") == "inven" and (twins as Dictionary).has(str(record.get("name", ""))): continue
			var label: String = str(record.get("source_display_name", record.get("name", ""))).strip_edges()
			if label.is_empty():
				label = str(record.get("name", ""))
			var name_value: String = label.to_lower()
			var source: String = str(record.get("sourceId", ""))
			var stored_name: String = str(record.get("name", ""))
			var exact_hit: bool = query == name_value or query == stored_name.to_lower() or query == source.to_lower() \
				or (not numeric_key.is_empty() and source == numeric_key)
			if not exact_hit and not name_value.contains(query) and not stored_name.to_lower().contains(query):
				continue
			var key: String = _world._quickslot_catalog_key(record)
			if key.is_empty() or seen.has(key) or not _world._quickslot_registration_error("catalog_item", key).is_empty():
				continue
			seen[key] = true
			var suffix: String = stored_name if key.begins_with("catalog-name:m523-growth-item:") else source
			var result: Array = ["catalog_item", key, IDENTITY.plain_text(label).strip_edges() if not FLAGS.developer_ui() else label if suffix.is_empty() else "%s  ·  %s" % [label, suffix]]
			if exact_hit:
				catalog_exact.append(result)
			else:
				catalog_partial.append(result)
			grades[key] = str(record.get("grade", ""))
		_hits = exact + catalog_exact + partial + catalog_partial
		if not FLAGS.developer_ui(): _tell_twins_apart(grades)
	_render()

## Different items of one name: the grade, then a running number, tells them
## apart (a developer build shows the item numbers instead).
func _tell_twins_apart(grades: Dictionary) -> void:
	for with_grade: bool in [true, false]:
		var seen: Dictionary = {}
		for hit: Array in _hits: seen[hit[2]] = int(seen.get(hit[2], 0)) + 1
		var number: Dictionary = {}
		for hit: Array in _hits:
			var label: String = hit[2]
			if hit[0] != "catalog_item" or int(seen[label]) < 2: continue
			if with_grade:
				if not str(grades.get(hit[1], "")).is_empty(): hit[2] = "%s · %s" % [label, grades[hit[1]]]
			else:
				number[label] = int(number.get(label, 0)) + 1
				hit[2] = "%s (%d)" % [label, number[label]]

## Bag rows whose shown name (or stored name / original number) matches.
func _held_hits(query: String, exact: Array, partial: Array) -> void:
	var hud: Node = _world.get("hud")
	var bag: Variant = hud.get("lineage_inventory_ui") if is_instance_valid(hud) else null
	if not is_instance_valid(bag) or not bag.has_method("_inventory_entries"):
		return
	for entry: Dictionary in bag._inventory_entries():
		var reference: String = str(entry.get("reference", ""))
		if reference.is_empty() or not _world._quickslot_registration_error("item", reference).is_empty():
			continue
		var record: Dictionary = bag._find_item_record(reference)
		var label: String = IDENTITY.plain_text(str(bag._enhanced_display_name(record, reference))).strip_edges()
		var plain: String = IDENTITY.plain_text(str(bag._display_item_name(record, reference))).strip_edges().to_lower()
		var stored: String = reference.get_slice("@@@", 0).to_lower()
		var number: String = str(record.get("source_item_class_id", ""))
		var exact_hit: bool = query == plain or query == stored or query == number
		if not exact_hit and not plain.contains(query) and not stored.contains(query):
			continue
		var count: int = BINDING.count(_world._parse_enhancement_target(reference), _world.inventory, _world.item_instances)
		var result: Array = ["item", reference, "[보유 %d] %s" % [count, label]]
		if exact_hit:
			exact.append(result)
		else:
			partial.append(result)

func _render() -> void:
	var begin: int = _page * PAGE_SIZE
	_summary.text = "검색 결과가 없습니다." if _hits.is_empty() else "%d~%d / %d" % [begin + 1, mini(begin + PAGE_SIZE, _hits.size()), _hits.size()]
	for i: int in range(PAGE_SIZE):
		var index: int = begin + i
		_rows[i].visible = index < _hits.size()
		if index < _hits.size():
			_rows[i].text = _hits[index][2]
			var held: bool = _hits[index][0] == "item"
			_rows[i].icon = _picture(_hits[index][1], held)
			_rows[i].set_meta("catalog_key", "" if held else _hits[index][1])
			_rows[i].set_meta("bag_reference", _hits[index][1] if held else "")
	_back.visible = _page > 0
	_next.visible = begin + PAGE_SIZE < _hits.size()

## The item's own picture, as the quick slot will show it.
func _picture(id: String, held: bool) -> Texture2D:
	var record: Dictionary = _world.hud.lineage_inventory_ui._find_item_record(id) if held else _world._quickslot_catalog_record(id)
	return IMAGES.describe_item(record).get("texture") as Texture2D if not record.is_empty() else null

func _move(step: int) -> void:
	var page: int = _page + step
	if page >= 0 and page * PAGE_SIZE < _hits.size():
		_page = page
		_render()

func _choose(i: int) -> void:
	var index: int = _page * PAGE_SIZE + i
	if index >= _hits.size() or _slot >= _world.quickslots.size() or not (_world.quickslots[_slot] as Dictionary).is_empty():
		return
	_assign.call(_slot, _hits[index][0], _hits[index][1])
