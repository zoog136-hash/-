extends VBoxContainer

const UI = preload("res://scripts/ui/renewal_theme.gd")
const TouchButton = preload("res://scripts/ui/native_touch_button.gd")
const PAGE_SIZE := 4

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
	_search = LineEdit.new()
	_search.name = "QuickslotSearchQuery"
	_search.placeholder_text = "아이템 이름 또는 번호"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size.y = 40
	bar.add_child(_search)
	_search.text_submitted.connect(_run_search)
	var go: Button = _button("QuickslotSearchSubmit", "검색", bar)
	go.pressed.connect(func() -> void: _run_search(_search.text))
	_summary = Label.new()
	_summary.text = "가방에 없는 아이템도 등록할 수 있습니다."
	add_child(_summary)
	for i: int in range(PAGE_SIZE):
		var row: Button = _button("QuickslotSearchResult%d" % i, "", self)
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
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
		var exact: Array = []
		var numeric_key: String = "m523:item:" + query if query.is_valid_int() else ""
		var seen: Dictionary = {}
		for raw: Variant in _world.catalog_db.get("아이템", []):
			if not raw is Dictionary:
				continue
			var record: Dictionary = raw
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
			var result: Array = [key, label if suffix.is_empty() else "%s  ·  %s" % [label, suffix]]
			if exact_hit:
				exact.append(result)
			else:
				_hits.append(result)
		exact.append_array(_hits)
		_hits = exact
	_render()

func _render() -> void:
	var begin: int = _page * PAGE_SIZE
	_summary.text = "검색 결과가 없습니다." if _hits.is_empty() else "%d–%d / %d" % [begin + 1, mini(begin + PAGE_SIZE, _hits.size()), _hits.size()]
	for i: int in range(PAGE_SIZE):
		var index: int = begin + i
		_rows[i].visible = index < _hits.size()
		if index < _hits.size():
			_rows[i].text = _hits[index][1]
			_rows[i].set_meta("catalog_key", _hits[index][0])
	_back.visible = _page > 0
	_next.visible = begin + PAGE_SIZE < _hits.size()

func _move(step: int) -> void:
	var page: int = _page + step
	if page >= 0 and page * PAGE_SIZE < _hits.size():
		_page = page
		_render()

func _choose(i: int) -> void:
	var index: int = _page * PAGE_SIZE + i
	if index >= _hits.size() or _slot >= _world.quickslots.size() or not (_world.quickslots[_slot] as Dictionary).is_empty():
		return
	_assign.call(_slot, "catalog_item", _hits[index][0])
