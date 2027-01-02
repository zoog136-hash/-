extends Control
## Uses the original two-button message box. Charge only when the player
## acknowledges the last page of the complete review.
const Kit = preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const Pack = preload("res://scripts/ui/original_ui/source_awakening_result_pack.gd")
const Wrap = preload("res://scripts/ui/original_ui/source_text_wrap.gd")
var confirm_button: Control
var cancel_button: Control
var _callback: Callable
var _scene: Node2D
var _design: Vector2
var _height: float
var _pages: PackedStringArray
var _page: int
var _title: String
var _title_label: Node2D
var _body_label: Node2D
var _action_label: Node2D
var _action: String = "확인"
var _refused: Callable
var _cancel_label: Node2D
var _live: Callable
var _body: String

## Fixed-count original feature actions share the HUD's checked 523
## Common_MessageBox and its modal guard. Never retry a refused request
## via the legacy dialog, which could bypass an already open review.
static func request(host: Object, title: String, body: String, action: String, accept: Callable) -> void:
	if not is_instance_valid(host):return
	if host.has_method("confirm_source_action"):
		var release_text=preload("res://scripts/ui/release_text.gd")
		host.call("confirm_source_action",release_text.line(title),release_text.body(body),action,accept)
	elif host.has_method("confirm_action"):
		host.call("confirm_action",title,body,action,accept)

func configure(pack: RefCounted, design: Vector2, title: String, body: String, accept: Callable) -> bool:
	if pack == null or minf(design.x,design.y) <= 0.0: return false
	var kit := Kit.new()
	kit._pack = pack
	var offsets: Dictionary = {}
	var spec: Dictionary = {"Bg/Text_Title":{"role":"source_text","text":title},
		"Bg/Text_Info":{"role":"source_text","text":""},
		"Btn_Cancel":{"activate":Callable(self,"_cancel")}, "Btn_Yes":{"activate":Callable(self,"_accept")}}
	var built: Dictionary = kit._scene_of(Pack.REVIEW, spec, offsets)
	if not built.get("ok",false): return false
	_scene = built.scene
	add_child(_scene)
	_cancel_label = _node(offsets, "Btn_Cancel").get_meta("source_button")._title
	confirm_button = _button(offsets, "Btn_Yes")
	cancel_button = _button(offsets, "Btn_Cancel")
	if confirm_button == null or cancel_button == null: return false
	_title = title
	_title_label = _node(offsets, "Bg/Text_Title").get_meta("source_text")
	_body_label = _node(offsets, "Bg/Text_Info").get_meta("source_text")
	_action_label = _node(offsets, "Btn_Yes").get_meta("source_button")._title
	if not is_instance_valid(_action_label): return false
	_pages = _paged(body)
	if _pages.is_empty() or not _show_page(): return false
	_callback = accept
	_body = body
	set_process(false)
	_design = design
	_height = kit._node_size(offsets, "Bg/Bg").y
	name = "TwilightConfirmation"
	z_index = 400
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_fit)
	_fit()
	return true

## `body` cut into the box's own pages; none when it cannot be laid out.
func _paged(body: String) -> PackedStringArray:
	var pages: PackedStringArray = []
	var wrapped: Dictionary = Wrap.flow_lines(_body_label.original_font, body, int(_body_label.original_options.fontSize), _body_label.original_size.x)
	var per_page: int = floori(_body_label.original_size.y / _body_label.source_line_height())
	if not wrapped.get("ok",false) or per_page <= 0: return pages
	for first: int in range(0,wrapped.lines.size(),per_page):
		pages.append("\n".join(wrapped.lines.slice(first,first+per_page)))
	return pages

## The text follows `text` while the box is open, on the page being read.
func keep_current(text: Callable) -> void:
	_live = text
	set_process(true)

func _process(_delta: float) -> void:
	var body: String = str(_live.call()) if _live.is_valid() else _body
	if body == _body: return
	_body = body
	var pages: PackedStringArray = _paged(body)
	if pages.is_empty(): return
	_pages = pages
	_page = mini(_page, _pages.size() - 1)
	_show_page()

## A one-page question: `head`, then as many of `rows` as the page holds. When
## some are left out the last line is `rest(shown rows)`.
func show_rows(head: String, rows: PackedStringArray, rest: Callable) -> void:
	for shown: int in range(rows.size(),-1,-1):
		var lines: PackedStringArray = [head]
		lines.append_array(rows.slice(0,shown))
		if shown < rows.size(): lines.append(str(rest.call(shown)))
		# No row takes less than one line: a longer text needs no measuring.
		if "\n".join(lines).count("\n") >= floori(_body_label.original_size.y / _body_label.source_line_height()): continue
		var pages: PackedStringArray = _paged("\n".join(lines))
		if pages.size() != 1: continue
		_pages = pages
		_page = 0
		_show_page()
		return

func _button(offsets: Dictionary, suffix: String) -> Control:
	var owner: Node2D = _node(offsets,suffix)
	if owner == null or not owner.has_meta("source_button"): return null
	return owner.get_meta("source_button")._input_area as Control

func _node(offsets: Dictionary, suffix: String) -> Node2D:
	var node: Dictionary = Kit._locate(_scene, offsets, suffix)
	if not node.ok: return null
	return node.player.source_nodes[node.offset]

func _show_page() -> bool:
	var title: String = _title if _pages.size() == 1 else "%s (%d/%d)" % [_title, _page+1, _pages.size()]
	return _title_label.set_source_text(title).ok and _body_label.set_source_text(_pages[_page]).ok and _action_label.set_source_text("다음" if _page+1 < _pages.size() else _action).ok

func _fit() -> void:
	var scale_factor: float = minf(size.x/_design.x, size.y/_design.y)
	_scene.scale = Vector2.ONE * scale_factor
	_scene.position = (size - Vector2(0,_height*scale_factor)) / 2.0

func dismiss() -> void:
	_callback = Callable()
	_live = Callable()
	set_process(false)
	hide()
	name = "CompletedConfirmation"
	queue_free()

## A question with two answers: the last page's right button reads `action`, the
## left one `other` and calls `refused`. Escape and the back key call neither.
func relabel(action: String, other: String, refused: Callable) -> void:
	_action = action
	_refused = refused
	if is_instance_valid(_cancel_label): _cancel_label.set_source_text(other)
	_show_page()

func _cancel() -> Dictionary:
	dismiss()
	if _refused.is_valid(): _refused.call()
	return {"ok":true}

func _accept() -> Dictionary:
	if _page+1 < _pages.size():
		_page += 1
		if not _show_page():
			dismiss()
			return {"ok":false}
		return {"ok":true}
	var apply: Callable = _callback
	dismiss()
	if apply.is_valid(): apply.call(1)
	return {"ok":true}

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		dismiss()
		get_viewport().set_input_as_handled()
