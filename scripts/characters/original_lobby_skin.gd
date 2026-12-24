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
const PRESENTATION = preload("res://scripts/characters/lobby_source_presentation.gd")
## CharacterSelectScene design size (its layouts' Layer size).
const DESIGN := Vector2(1200.0, 675.0)
## Where the lent controls sit (design space, y down): the name field in
## the bottom bar between 이전 and 확 인, the status line top right (the
## original layouts leave both areas empty).
const NAME_RECT := Rect2(300.0, 592.0, 480.0, 52.0)
const STATUS_RECT := Rect2(640.0, 20.0, 520.0, 40.0)
## The class Spine body (the lobby's own presentation, already loaded for the
## chosen class) sits in the original Nd_Char_Appear slot, so it draws over
## the background and under every original text and button, as authored.
## Design space, y down; the slot is the layout origin (Cocos y up).
const CHARACTER_RECT := Rect2(380.0, 40.0, 440.0, 560.0)

var lobby: Control
var pack: RefCounted
var mode: String = ""
var _coordinates: Node2D
var _overlay: Control
var _select = SELECT.new()
var _create = CREATE.new()
## The classes' original sentences, read when the 캐릭터 생성 first opens.
var _sentences = preload("res://scripts/characters/lobby_class_sentences.gd").new()
var _lent: Dictionary = {}
## The selected character on the 캐릭터 선택 (the same class presentation the
## creation uses), in that layout's own Nd_Char_Appear slot.
var roster_character: Control
## The picture in Nd_Char_Appear while no body is there: being read, refused
## for lack of memory, missing or damaged. Rebuilt with the slot's scene.
var stand_in: Control
const STAND_IN_CENTER := Vector2(600.0, 320.0)
const STAND_IN_TEXT_SIZE := Vector2(420.0, 40.0)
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
		if is_instance_valid(control) and control.get_parent() == _overlay and _lent[key].host == _overlay:
			var rect: Rect2 = _lent[key].rect
			control.position = rect.position
			control.size = rect.size

## Shows the original 캐릭터 선택 for the lobby's roster.
func show_roster() -> Dictionary:
	_return_lent()
	_create.close()
	_select.characters = lobby.snapshot.get("characters", [])
	_select.selected_id = lobby.selected_id
	_select.can_create = lobby.snapshot.get("characters", []).size() < 13 and str(lobby.catalog.problem).is_empty()
	_select.job_name = lobby.catalog.job_name
	_select.class_name_of = _class_name
	_select.on_select = _slot_tapped
	_select.on_create = func() -> void: lobby._show_creation()
	_select.on_enter = func() -> void: lobby._enter()
	_return_lent()
	_lend("status", lobby.status, STATUS_RECT)
	last_result = _select.open_window(_coordinates) if not _select.is_open() else _select.refresh()
	var shown: Dictionary = _shown("roster", last_result)
	if mode == "roster": _show_roster_character()
	return shown

func _class_name(id: int) -> String:
	for row: Dictionary in lobby.catalog.classes:
		if int(row.id) == id: return str(row.get("source", {}).get("Name", ""))
	return ""

func _show_roster_character() -> void:
	# The lobby's first frame is the plain screen; pictures from the next on.
	if not _select.icons_shown:
		await get_tree().process_frame
		if not is_instance_valid(self) or not is_inside_tree() or mode != "roster": return
		if not _select.icons_shown: _select.show_class_icons()
	var entry: Dictionary = _select._selected_entry()
	if int(entry.get("class_id", 0)) <= 0 or int(entry.get("gender_id", 0)) <= 0:
		drop_roster_character()
		return
	if not is_instance_valid(roster_character):
		roster_character = PRESENTATION.new()
		roster_character.name = "SelectedCharacter"
		roster_character.load_body_in_background = true
		roster_character.pack_holder = lobby.lobby_pack
		add_child(roster_character)
	_return_key("character")
	_lend_presentation(roster_character, _select)
	if _shows_selected(roster_character):
		# Also after a tap on another slot and back within one frame.
		roster_character.show()
		return
	# The rebuilt screen with the portrait first; the old body goes a frame later.
	roster_character.hide()
	await get_tree().process_frame
	if mode == "roster" and is_instance_valid(roster_character) and not _shows_selected(roster_character): _read_selected()

func _shows_selected(presentation: Control) -> bool:
	var entry: Dictionary = _select._selected_entry()
	var shown: Dictionary = presentation.presentation_status()
	return shown.get("class_id") == int(entry.get("class_id", 0)) and shown.get("gender_id") == int(entry.get("gender_id", 0))

func _read_selected() -> void:
	var entry: Dictionary = _select._selected_entry()
	roster_character.show()
	roster_character.select_profile(int(entry.get("class_id", 0)), int(entry.get("gender_id", 0)))

func _slot_tapped(id: String) -> void:
	var again: bool = id == lobby.selected_id
	lobby._select(id)
	if again and not lobby.busy: _retry_roster_character()

## A tap on the slot already selected asks again for a body that is not there
## (memory may be free by now).
func _retry_roster_character() -> void:
	if not is_instance_valid(roster_character) or not _shows_selected(roster_character): return
	if roster_character.body_mounted() or roster_character._run != null: return
	_read_selected()

## Frees the roster's character (creation, the lobby's own screen, entering).
func drop_roster_character() -> void:
	_return_key("character")
	if not is_instance_valid(roster_character): return
	roster_character.hide()
	roster_character.clear_selection()
	roster_character.queue_free()
	roster_character = null

## Shows the original 캐릭터 생성 for the lobby's creation state.
func show_creation() -> Dictionary:
	_return_lent()
	drop_roster_character()
	_select.close()
	_create.classes = lobby.catalog.classes
	_sentences.start()
	set_process(_sentences.reading())
	_sync_creation()
	_create.on_class = func(id: int) -> void: lobby._choose_class(id)
	_create.on_gender = _gender_tapped
	_create.on_create = func() -> void: lobby._create()
	_create.on_back = func() -> void: lobby._show_roster(lobby.selected_id)
	_return_lent()
	_lend("name", lobby.name_input, NAME_RECT)
	_lend("status", lobby.status, STATUS_RECT)
	last_result = _create.open_window(_coordinates)
	var shown: Dictionary = _shown("creation", last_result)
	if mode == "creation": _lend_character()
	return shown

## Runs only while the sentences are being read. The open window gets its text
## in place: a rebuild would drop a button that is being pressed.
func _process(_delta: float) -> void:
	if _sentences.finished():
		_create.sentences = _sentences.sentences
		if mode == "creation": _create.write_sentence()
	set_process(_sentences.reading())

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: _sentences.close()

## An already checked gender is a selection, not a request to reload
## the active body. Installation retries still call the lobby directly.
func _gender_tapped(gender: int) -> void:
	if gender == lobby.selected_gender and is_instance_valid(lobby.source_presentation):
		if lobby.source_presentation.showing_body(lobby.selected_class, gender) or lobby.source_presentation.loading_body(lobby.selected_class, gender): return
	lobby._choose_gender(gender)

## Redraws the open screen after the lobby changed its state; nothing is
## rebuilt when what it shows did not change (typing a name).
func refresh() -> void:
	if mode == "roster":
		if _select.selected_id == lobby.selected_id: return
		_select.selected_id = lobby.selected_id
		_return_key("character")
		last_result = _select.refresh()
		if last_result.get("ok", false): _show_roster_character()
	elif mode == "creation":
		var before: Array = [_create.selected_class, _create.selected_gender, _create.ready_to_create]
		_sync_creation()
		if before == [_create.selected_class, _create.selected_gender, _create.ready_to_create]: return
		# The rebuilt window frees its old scene: take the character back first.
		_return_key("character")
		last_result = _create.refresh()
		if last_result.get("ok", false): _lend_character()
	else: return
	if not last_result.get("ok", false): fall_back()

## Gives the lent controls back before the lobby clears its own screen.
func release() -> void:
	_return_lent()

func _sync_creation() -> void:
	_create.selected_class = lobby.selected_class
	_create.selected_gender = lobby.selected_gender
	_create.sentences = _sentences.sentences
	_create.ready_to_create = is_instance_valid(lobby.create_button) and not lobby.create_button.disabled

## Hands everything back and leaves the lobby's own screen.
func fall_back() -> void:
	_return_lent()
	drop_roster_character()
	_select.close()
	_create.close()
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

func _move_control(control: Control, host: Node) -> void:
	if control.has_method("reparent_in_lobby"):
		control.reparent_in_lobby(host)
	else:
		control.reparent(host, false)

func _lend(key: String, control: Control, rect: Rect2, host: Node = null) -> void:
	if not is_instance_valid(control): return
	if host == null: host = _overlay
	_lent[key] = {"control": control, "parent": control.get_parent(), "index": control.get_index(), "rect": rect, "host": host, "mouse": control.mouse_filter}
	_move_control(control, host)
	if host != _overlay:
		# Scene space: the slot's origin is the design bottom-left, y up.
		control.position = Vector2(rect.position.x, -(DESIGN.y - rect.position.y))
		control.size = rect.size
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE

## Lends the lobby's class presentation to the original Nd_Char_Appear slot.
func _lend_character() -> void:
	var presentation: Variant = lobby.get("source_presentation")
	if presentation is Control and is_instance_valid(presentation): _lend_presentation(presentation, _create)

func _lend_presentation(presentation: Control, window: RefCounted) -> void:
	if not window.is_open(): return
	var located: Dictionary = window._locate(window._scene, window._out, "Nd_Char_Appear")
	if not located.get("ok", false): return
	var slot: Variant = located.player.source_nodes.get(located.offset)
	if slot is Node2D:
		presentation.set("keep_selection_on_reparent", true)
		_lend("character", presentation, CHARACTER_RECT, slot)
		if presentation.has_method("set_layer_z_lift"): presentation.call("set_layer_z_lift", false)
		if not presentation.presentation_changed.is_connected(_stand_in_changed): presentation.presentation_changed.connect(_stand_in_changed)
		_make_stand_in(slot)

func _make_stand_in(slot: Node2D) -> void:
	if is_instance_valid(stand_in): stand_in.queue_free()
	stand_in = Control.new()
	stand_in.name = "CharacterPicture"
	stand_in.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# As the lent controls: design space, y down, the slot at the bottom left.
	stand_in.position = Vector2(STAND_IN_CENTER.x, STAND_IN_CENTER.y - DESIGN.y)
	var picture := TextureRect.new()
	picture.name = "Portrait"
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stand_in.add_child(picture)
	slot.add_child(stand_in)
	_show_stand_in()

func _stand_in_changed(_state: Dictionary) -> void:
	_show_stand_in()

## The original portrait of the chosen class and gender at its own size, until
## its body is mounted; a line of text when even that file is missing.
func _show_stand_in() -> void:
	if not is_instance_valid(stand_in) or stand_in.is_queued_for_deletion(): return
	var presentation: Variant = roster_character if mode != "creation" and is_instance_valid(roster_character) else lobby.get("source_presentation")
	var entry: Dictionary = _select._selected_entry() if presentation == roster_character else {"class_id": lobby.selected_class, "gender_id": lobby.selected_gender}
	var class_id: int = int(entry.get("class_id", 0))
	var gender: int = int(entry.get("gender_id", 0))
	var status: Dictionary = presentation.presentation_status() if is_instance_valid(presentation) else {}
	var body: bool = not status.is_empty() and presentation.body_mounted() and status.get("class_id") == class_id and status.get("gender_id") == gender
	stand_in.visible = class_id > 0 and gender > 0 and not status.is_empty() and not body
	if not stand_in.visible: return
	var picture: TextureRect = stand_in.get_node("Portrait")
	var texture: Texture2D = lobby._class_portrait({"class_id": class_id, "gender_id": gender}).get("texture") as Texture2D
	picture.texture = texture
	picture.visible = texture != null
	if texture != null:
		picture.size = texture.get_size()
		picture.position = -texture.get_size() * 0.5
	var text: Control = stand_in.get_node_or_null("Missing")
	if text != null: text.visible = texture == null
	elif texture == null: stand_in.add_child(_missing_text())

func _missing_text() -> Control:
	var text := preload("res://scripts/boot/boot_style.gd").label(lobby.PICTURE_MISSING, 18)
	text.name = "Missing"
	text.size = STAND_IN_TEXT_SIZE
	text.position = -STAND_IN_TEXT_SIZE * 0.5
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return text

func _return_key(key: String) -> void:
	if not _lent.has(key): return
	var entry: Dictionary = _lent[key]
	_lent.erase(key)
	_give_back(entry)

func _give_back(entry: Dictionary) -> void:
	var control: Control = entry.control
	var parent: Node = entry.parent
	if not is_instance_valid(control) or not is_instance_valid(parent) or control.get_parent() != entry.host: return
	_move_control(control, parent)
	control.mouse_filter = int(entry.get("mouse", control.mouse_filter))
	if "keep_selection_on_reparent" in control: control.set("keep_selection_on_reparent", false)
	if control.has_method("set_layer_z_lift"): control.call("set_layer_z_lift", true)
	parent.move_child(control, mini(int(entry.index), parent.get_child_count() - 1))

func _return_lent() -> void:
	for key: String in _lent: _give_back(_lent[key])
	_lent.clear()
