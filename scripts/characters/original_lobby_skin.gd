extends Control
## The original 523 character lobby (UI/CharacterSelectScene.csb, ui51) over
## character_lobby.gd. The lobby keeps every rule: the account store, the
## 13 slots, name checks, saving, entering the world, and every state that is
## not the plain roster or creation (save problems, legacy migration, account
## upgrade, legacy gender completion), which keep the lobby's own screen.
## This node only draws the original select/create layouts and reports taps.
##
## The lobby's own name field (NativeTouchLineEdit, the phone keyboard path
## fixed in #1583) and status label are lent to this screen while it shows
## and handed back when the lobby's own screen returns. A missing pack or a
## pack without these scenes leaves the lobby's own screen.
const SELECT = preload("res://scripts/characters/original_lobby_select_window.gd")
const CREATE = preload("res://scripts/characters/original_lobby_create_window.gd")
## CharacterSelectScene design size (its layouts' Layer size).
const DESIGN := Vector2(1200.0, 675.0)
## Where the lent controls sit (design space, y down): the name field in
## the bottom bar between 이전 and 확 인, the status line top right (the
## original layouts leave both areas empty).
const NAME_RECT := Rect2(300.0, 592.0, 480.0, 52.0)
const STATUS_RECT := Rect2(640.0, 20.0, 520.0, 40.0)

var lobby: Control
var pack: RefCounted
var mode: String = ""
var _coordinates: Node2D
var _overlay: Control
var _select = SELECT.new()
var _create = CREATE.new()
var _lent: Dictionary = {}
var last_result: Dictionary = {}

## True when `candidate` carries every scene this screen mounts.
static func supports(candidate: RefCounted) -> bool:
	if candidate == null or not candidate.get("manifest") is Dictionary: return false
	var scenes: Dictionary = candidate.manifest.get("scenes", {})
	for member: String in SELECT.new().required_members() + CREATE.new().required_members():
		if not scenes.has(member): return false
	return true

func setup(owner: Control, original_pack: RefCounted) -> bool:
	lobby = owner
	pack = original_pack
	name = "OriginalCharacterLobby"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not supports(pack): return false
	if not _select.configure(pack, self).get("ok", false) or not _create.configure(pack, self).get("ok", false): return false
	_coordinates = Node2D.new()
	_coordinates.name = "OriginalLobbyCoordinates"
	add_child(_coordinates)
	_overlay = Control.new()
	_overlay.name = "OriginalLobbyOverlay"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Above the mounted windows (the window kit draws them at z 150).
	_overlay.z_index = 200
	add_child(_overlay)
	resized.connect(_fit)
	hide()
	return true

func active() -> bool:
	return visible and not mode.is_empty()

## The fitted design space (letterboxed, Cocos y up as source_main_hud).
func _fit() -> void:
	if not is_instance_valid(_coordinates): return
	var factor: float = minf(size.x / DESIGN.x, size.y / DESIGN.y)
	if factor <= 0.0: return
	var padding: Vector2 = (size - DESIGN * factor) * 0.5
	_coordinates.position = padding + Vector2(0.0, DESIGN.y * factor)
	_coordinates.scale = Vector2(factor, factor)
	_overlay.position = padding
	_overlay.size = DESIGN
	_overlay.scale = Vector2(factor, factor)
	for key: String in _lent:
		var control: Control = _lent[key].control
		if is_instance_valid(control) and control.get_parent() == _overlay:
			var rect: Rect2 = _lent[key].rect
			control.position = rect.position
			control.size = rect.size

## Shows the original 캐릭터 선택 for the lobby's roster.
func show_roster() -> Dictionary:
	_create.close()
	_select.characters = lobby.snapshot.get("characters", [])
	_select.selected_id = lobby.selected_id
	_select.can_create = lobby.snapshot.get("characters", []).size() < 13 and str(lobby.catalog.problem).is_empty()
	_select.job_name = lobby.catalog.job_name
	_select.on_select = func(id: String) -> void: lobby._select(id)
	_select.on_create = func() -> void: lobby._show_creation()
	_select.on_enter = func() -> void: lobby._enter()
	_return_lent()
	_lend("status", lobby.status, STATUS_RECT)
	last_result = _select.open_window(_coordinates) if not _select.is_open() else _select.refresh()
	return _shown("roster", last_result)

## Shows the original 캐릭터 생성 for the lobby's creation state.
func show_creation() -> Dictionary:
	_select.close()
	_create.classes = lobby.catalog.classes
	_sync_creation()
	_create.on_class = func(id: int) -> void: lobby._choose_class(id)
	_create.on_gender = func(gender: int) -> void: lobby._choose_gender(gender)
	_create.on_create = func() -> void: lobby._create()
	_create.on_back = func() -> void: lobby._show_roster(lobby.selected_id)
	_return_lent()
	_lend("name", lobby.name_input, NAME_RECT)
	_lend("status", lobby.status, STATUS_RECT)
	last_result = _create.open_window(_coordinates)
	return _shown("creation", last_result)

## Redraws the open screen after the lobby changed its state; nothing is
## rebuilt when what it shows did not change (typing a name).
func refresh() -> void:
	if mode == "roster":
		if _select.selected_id == lobby.selected_id: return
		_select.selected_id = lobby.selected_id
		last_result = _select.refresh()
	elif mode == "creation":
		var before: Array = [_create.selected_class, _create.selected_gender, _create.ready_to_create]
		_sync_creation()
		if before == [_create.selected_class, _create.selected_gender, _create.ready_to_create]: return
		last_result = _create.refresh()
	else: return
	if not last_result.get("ok", false): fall_back()

## Gives the lent controls back before the lobby clears its own screen.
func release() -> void:
	_return_lent()

func _sync_creation() -> void:
	_create.selected_class = lobby.selected_class
	_create.selected_gender = lobby.selected_gender
	_create.ready_to_create = is_instance_valid(lobby.create_button) and not lobby.create_button.disabled

## Hands everything back and leaves the lobby's own screen.
func fall_back() -> void:
	_select.close()
	_create.close()
	_return_lent()
	mode = ""
	hide()
	if lobby != null: lobby.original_screen_changed(false)

func _shown(next: String, result: Dictionary) -> Dictionary:
	if not result.get("ok", false):
		fall_back()
		return result
	mode = next
	show()
	_fit()
	lobby.original_screen_changed(true)
	return result

func _lend(key: String, control: Control, rect: Rect2) -> void:
	if not is_instance_valid(control): return
	_lent[key] = {"control": control, "parent": control.get_parent(), "index": control.get_index(), "rect": rect}
	control.reparent(_overlay, false)

func _return_lent() -> void:
	for key: String in _lent:
		var entry: Dictionary = _lent[key]
		var control: Control = entry.control
		var parent: Node = entry.parent
		if not is_instance_valid(control) or not is_instance_valid(parent) or control.get_parent() != _overlay: continue
		control.reparent(parent, false)
		parent.move_child(control, mini(int(entry.index), parent.get_child_count() - 1))
	_lent.clear()
