extends Control
## Local account roster. No network account, deletion or class-change shortcut.
const CATALOG = preload("res://scripts/characters/class_catalog.gd")
const PORTRAIT_PATH := "res://scripts/ui/source523_class_images.gd"
const CLASS_PORTRAIT = preload("res://scripts/characters/lobby_class_portrait.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const IMAGE_OWNER_PATH := "res://scripts/ui/source523_image_assets.gd"
const STYLE = preload("res://scripts/boot/boot_style.gd")
const PROFILE = preload("res://scripts/characters/save_profile.gd")
const PRESENTATION = preload("res://scripts/characters/lobby_source_presentation.gd")
const FLAGS = preload("res://scripts/boot/build_flags.gd")
const BACK_KEY = preload("res://scripts/ui/back_key.gd")
const PANEL_WIDTH := 860.0
const PORTRAIT_HEIGHT := 120.0
const PREVIEW_HEIGHT := 240.0
const ROW_PORTRAIT_WIDTH := 64
## Shown where a character's picture belongs when the pack has none to show.
const PICTURE_MISSING := "캐릭터 그림을 불러오지 못했습니다."
const ENTER_STYLE := &"RosterEnterButton"
# Native buttons suppress taps after a drag. Forward that drag to the roster
# scroll before the button marks it handled, so long lists work on touch too.
class ScrollButton extends "res://scripts/ui/native_touch_button.gd":
	var scroll_host: ScrollContainer
	func _input(event: InputEvent) -> void:
		if finger != -1 and event is InputEventScreenDrag and event.index == finger and scroll_host != null:
			scroll_host.scroll_vertical -= int(event.relative.y)
		super._input(event)
const MAIN := "res://Main.tscn"
const LOADING_SCREEN := "res://scripts/boot/loading_screen.gd"
var store: RefCounted
# Explicitly injected stores keep their caller-selected path. Only the normal
# boot route resolves the namespace and authoritative map-migration pointer.
var profile_resolver: Callable
var _managed_profile: bool = false
var _profile_problem: String = ""
var catalog: RefCounted
var snapshot: Dictionary = {}
var selected_id: String = ""
var selected_class: int = 0
var selected_gender: int = 0
var busy: bool = false
var content: VBoxContainer
var _roster_actions: HBoxContainer
## Classes whose missing portrait this lobby already wrote to the log.
var _portrait_logged: Dictionary = {}
## The original lobby pack, opened once for this lobby.
var lobby_pack: RefCounted = preload("res://scripts/characters/lobby_pack_holder.gd").new()
var status: Label
var scroll: ScrollContainer
var name_input: LineEdit
var details: Label
var portrait: TextureRect
var source_presentation: Control
var source_animation_controls: VBoxContainer
var source_selection_revision: int = 0
var _pack_dialog: Window
var gender_row: HBoxContainer
var create_button: Button
var class_buttons: Dictionary = {}
var _touch_index: int = -1
var _touch_last: Vector2
var _loading_fx_scope: RefCounted
## The original 523 lobby screen (original_lobby_skin.gd) and the original
## UI pack it reads; tests may set the pack before _ready.
var original_ui_pack: RefCounted
var original_skin: Control
var _panel_margin: MarginContainer

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if store == null:
		_managed_profile = true
		store = load("res://scripts/characters/account_store.gd").new()
	if catalog == null:
		catalog = CATALOG.new()
		catalog.configure()
	theme = _roster_theme()
	add_child(STYLE.backdrop())
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	_panel_margin = margin
	resized.connect(_layout_panel.bind(margin))
	_layout_panel(margin)
	var panel: PanelContainer = STYLE.panel()
	margin.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	panel.add_child(column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 10)
	column.add_child(heading)
	var title := STYLE.label("캐릭터 선택", 22, STYLE.GOLD)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	# Developer tool (user 2026-12-10 "개발화면 다 정리해"): the pack installer
	# is not part of the original lobby; release builds never show it.
	if FLAGS.developer_ui():
		var install := _button("생성 연출 팩 설치", _open_pack_installer, "InstallLobbyPack")
		install.size_flags_horizontal = Control.SIZE_FILL
		install.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		install.clip_text = false
		install.custom_minimum_size.y = 42
		install.add_theme_font_size_override("font_size", 14)
		heading.add_child(install)
	scroll = ScrollContainer.new()
	scroll.name = "RosterScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.resized.connect(_layout_creation_preview)
	column.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",10)
	scroll.add_child(content)
	status = STYLE.label("",16,STYLE.GOLD)
	status.name = "LobbyStatus"
	column.add_child(status)
	_roster_actions = HBoxContainer.new()
	_roster_actions.name = "RosterActions"
	_roster_actions.add_theme_constant_override("separation", 10)
	column.add_child(_roster_actions)
	_setup_original_screen()
	_show_roster()

## Collects body reads that were stopped, as their workers end.
func _process(_delta: float) -> void:
	lobby_pack.freed()

## The original lobby screen when the original UI pack carries it; the
## lobby's own screen otherwise.
func _setup_original_screen() -> void:
	var pack: RefCounted = original_ui_pack if original_ui_pack != null else preload("res://scripts/characters/original_lobby_pack.gd").open()
	if pack == null: return
	var skin: Control = preload("res://scripts/characters/original_lobby_skin.gd").new()
	add_child(skin)
	if skin.setup(self, pack): original_skin = skin
	else: skin.queue_free()

func _original_ready() -> bool:
	return is_instance_valid(original_skin)

## The original screen shows (true) or the lobby's own screen returns.
func original_screen_changed(shown: bool) -> void:
	if is_instance_valid(_panel_margin): _panel_margin.visible = not shown
	# A failed original-window refresh can give the creation form back.
	# A roster transition clears the controls and changes the revision first.
	if not shown and is_instance_valid(portrait) and selected_gender > 0:
		_restore_portrait.call_deferred(source_selection_revision)
	if not shown: _show_row_portraits()

## The lobby's own roster rows show each character's original HUD portrait
## (ClassAssets of its class and gender). The original screen draws its own.
func _show_row_portraits() -> void:
	if not is_instance_valid(content): return
	for entry: Dictionary in snapshot.get("characters", []):
		var id: String = str(entry.get("id", ""))
		var class_id: int = int(entry.get("class_id", 0))
		var gender: int = int(entry.get("gender_id", 0))
		if gender > 0: _show_button_portrait("Character_" + id, class_id, gender)
		else:
			# An old character without a gender: each choice shows its own.
			for choice: int in [1, 2]: _show_button_portrait("LegacyGender_%s_%d" % [id, choice], class_id, choice)

func _show_button_portrait(button_name: String, class_id: int, gender: int) -> void:
	var button := content.get_node_or_null(button_name) as Button
	if button == null or button.icon != null: return
	button.icon = _class_portrait({"class_id":class_id,"gender_id":gender}).get("texture") as Texture2D
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", ROW_PORTRAIT_WIDTH)

func _restore_portrait(revision: int) -> void:
	if revision != source_selection_revision or not is_instance_valid(portrait) or not _panel_margin.visible: return
	_show_panel_portrait()
	if portrait.visible and not source_presentation.visible: _reveal_creation_preview(portrait, revision)

func _show_panel_portrait() -> void:
	var source: Dictionary = _source_portrait({"class_id":selected_class,"gender_id":selected_gender})
	portrait.texture = source.get("texture") as Texture2D
	portrait.visible = portrait.texture != null
	if FLAGS.developer_ui() and not portrait.visible:
		details.text += "\n원본 초상화 팩 미설치 · 대체 이미지는 표시하지 않습니다."

func _layout_panel(margin: MarginContainer) -> void:
	var inset := maxi(12, roundi((size.x - PANEL_WIDTH) * 0.5))
	margin.add_theme_constant_override("margin_left", inset)
	margin.add_theme_constant_override("margin_right", inset)

func _roster_theme() -> Theme:
	var value := Theme.new()
	var font := load("res://assets/fonts/NotoSansKR.ttf") as Font
	if font != null:
		var readable := FontVariation.new()
		readable.base_font = font
		readable.variation_opentype = {2003265652: 500.0} # OpenType wght
		value.default_font = readable
	var normal := STYLE.box(7, Color("262134"), Color("62566f"), 1)
	var hover := STYLE.box(7, Color("322a43"), STYLE.GOLD, 1)
	var selected := STYLE.box(7, Color("423448"), STYLE.GOLD)
	value.set_stylebox("normal", "Button", normal)
	value.set_stylebox("hover", "Button", hover)
	value.set_stylebox("pressed", "Button", selected)
	value.set_stylebox("hover_pressed", "Button", selected)
	value.set_stylebox("focus", "Button", STYLE.box(7, Color.TRANSPARENT, STYLE.TEXT))
	value.set_stylebox("disabled", "Button", STYLE.box(7, Color("1c1925"), Color("41394c"), 1))
	value.set_color("font_disabled_color", "Button", Color("a9a2b2"))
	value.set_type_variation(ENTER_STYLE, "Button")
	value.set_stylebox("normal", ENTER_STYLE, STYLE.box(7, Color("d1aa66"), STYLE.GOLD, 1))
	value.set_stylebox("hover", ENTER_STYLE, STYLE.box(7, STYLE.GOLD, STYLE.GOLD, 1))
	value.set_stylebox("pressed", ENTER_STYLE, STYLE.box(7, Color("b89251"), STYLE.GOLD, 1))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		value.set_color(state, ENTER_STYLE, Color("1b1208"))
	return value

func _clear() -> void:
	if _original_ready(): original_skin.release()
	source_selection_revision += 1
	if is_instance_valid(source_presentation): source_presentation.clear_selection()
	source_presentation = null
	source_animation_controls = null
	portrait = null
	details = null
	gender_row = null
	for container: Control in [content, _roster_actions]:
		for child: Node in container.get_children():
			container.remove_child(child)
			child.queue_free()
	class_buttons.clear()
	name_input = null
	create_button = null
	scroll.scroll_vertical = 0

func _button(text: String, action: Callable, identifier: String = "") -> ScrollButton:
	var button := ScrollButton.new()
	button.scroll_host = scroll
	button.text = text
	button.clip_text = true
	button.tooltip_text = text.replace("\n", " · ")
	if not identifier.is_empty(): button.name = identifier
	button.custom_minimum_size.y = 52
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size",18)
	button.pressed.connect(func() -> void:
		if not busy: action.call())
	return button

func _show_roster(preferred_id: String = "") -> void:
	if _original_ready() and original_skin.active(): original_skin.fall_back()
	_clear()
	selected_id = ""
	snapshot = {}
	_profile_problem = ""
	if _managed_profile:
		var resolved: Variant = profile_resolver.call() if profile_resolver.is_valid() else PROFILE.resolve_current()
		if not resolved is Dictionary or resolved.get("ok") != true or not resolved.get("path") is String or str(resolved.path).is_empty():
			_profile_problem = str(resolved.get("problem", "저장 위치를 확인하지 못했습니다. 기존 저장을 보존합니다.")) if resolved is Dictionary else "저장 위치를 확인하지 못했습니다. 기존 저장을 보존합니다."
			if _profile_problem.is_empty(): _profile_problem = "저장 위치를 확인하지 못했습니다. 기존 저장을 보존합니다."
			snapshot = {"ok": false, "problem": _profile_problem}
			status.text = _profile_problem
			content.add_child(_button("저장 위치 다시 확인", _show_roster, "RetryRoster"))
			return
		store.path = resolved.path
	snapshot = store.open()
	if not snapshot.get("ok",false):
		status.text = str(snapshot.get("problem","저장 데이터를 열지 못했습니다. 기존 파일을 보존합니다."))
		content.add_child(_button("다시 확인",_show_roster,"RetryRoster"))
		return
	status.text = ""
	if snapshot.get("legacy",false):
		content.add_child(STYLE.label("기존 캐릭터 저장을 발견했습니다. 원본을 SHA-256으로 검증한 백업을 남긴 뒤 첫 슬롯으로 이전합니다. 기존 진행과 자산은 유지됩니다.",18))
		content.add_child(_button("기존 저장 백업 후\n캐릭터 목록으로 이전",_migrate,"MigrateLegacy"))
		return
	if snapshot.get("upgrade", false):
		content.add_child(STYLE.label("기존 계정 저장을 발견했습니다. 원본을 백업한 뒤 계정 공유 정보와 각 캐릭터의 진행을 안전하게 정리합니다.", 18))
		content.add_child(_button("계정 저장 구조 업그레이드\n원본 백업 후 진행", _upgrade, "UpgradeAccount"))
		return
	var characters: Array = snapshot.get("characters",[])
	var selection := _roster_character(preferred_id)
	if selection.is_empty():
		selection = _roster_character(str(snapshot.get("selected", "")))
	selected_id = str(selection.get("id", ""))
	var selected_row: Button
	var count := STYLE.label("내 캐릭터 %d / 13" % characters.size(), 18, STYLE.GOLD)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	content.add_child(count)
	for entry: Dictionary in characters:
		var id: String = str(entry.get("id",""))
		var label: String = "%s\n%s" % [str(entry.get("name","캐릭터")),catalog.job_name(int(entry.get("class_id",0)))]
		var button := _button(label,func() -> void: _select(id),"Character_"+id)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_pressed = not selected_id.is_empty() and id == selected_id
		if button.button_pressed:
			selected_row = button
		content.add_child(button)
		if int(entry.get("gender_id",0))==0 and str(catalog.problem).is_empty():
			content.add_child(STYLE.label("%s · 기존 저장에 없던 성별을 한 번 선택하세요. 직업과 진행은 유지됩니다."%str(entry.name),14,STYLE.MUTED))
			for gender: int in [1,2]:
				if catalog.profile(int(entry.class_id),gender).is_empty(): continue
				content.add_child(_button("%s · %s 선택"%[str(entry.name),"남성" if gender==1 else "여성"],func() -> void: _complete_gender(id,gender),"LegacyGender_%s_%d"%[id,gender]))
	var enter := _button("접속",_enter,"EnterCharacter")
	enter.scroll_host = null
	enter.clip_text = false
	enter.theme_type_variation = ENTER_STYLE
	_update_entry(enter, selection)
	_roster_actions.add_child(enter)
	var create := _button("새 캐릭터",_show_creation,"NewCharacter")
	create.scroll_host = null
	create.clip_text = false
	create.disabled = characters.size() >= 13 or not str(catalog.problem).is_empty()
	_roster_actions.add_child(create)
	if not str(catalog.problem).is_empty(): content.add_child(STYLE.label(str(catalog.problem),16,STYLE.MUTED))
	if selected_row != null:
		_reveal_selected_row(selected_row, selected_id)
	# The original 캐릭터 선택 shows the plain roster; a character still
	# missing its gender keeps the lobby's own screen (its choice buttons).
	if _original_ready():
		var pending_gender: bool = false
		for entry: Dictionary in characters:
			if int(entry.get("gender_id", 0)) == 0 and str(catalog.problem).is_empty(): pending_gender = true
		if pending_gender: original_skin.fall_back()
		else:
			original_skin.show_roster()
			# The original 캐릭터 선택 always has a slot selected (the first
			# one when the account saved no selection).
			if selected_id.is_empty() and not characters.is_empty(): _select(str(characters[0].get("id", "")))
	if not _original_ready() or not original_skin.active(): _show_row_portraits()
	# Why the player is here again after 클래스 성별 변경.
	var farewell: String = preload("res://scripts/characters/gender_change523.gd").take_farewell()
	if not farewell.is_empty(): status.text = farewell.replace("\n", " ")

func _roster_ready() -> bool:
	return _profile_problem.is_empty() and snapshot.get("ok", false) == true and not snapshot.get("legacy", false) and not snapshot.get("upgrade", false)

func _roster_character(id: String) -> Dictionary:
	if not id.is_empty():
		for entry: Dictionary in snapshot.get("characters", []):
			if str(entry.get("id", "")) == id:
				return entry
	return {}

func _update_entry(enter: Button, entry: Dictionary) -> void:
	enter.disabled = entry.is_empty()
	var display_name := str(entry.get("name", "캐릭터"))
	status.text = "" if enter.disabled else "선택 · %s" % display_name
	enter.tooltip_text = "접속" if enter.disabled else "접속 · %s" % display_name

func _reveal_selected_row(row: Button, id: String) -> void:
	await get_tree().process_frame
	if is_instance_valid(row) and row.get_parent() == content and selected_id == id:
		scroll.ensure_control_visible(row)

func _select(id: String) -> void:
	if busy or not _roster_ready(): return
	var entry := _roster_character(id)
	if entry.is_empty(): return
	selected_id = id
	for node: Node in content.get_children():
		if node is Button and node.name.begins_with("Character_"): node.button_pressed = node.name == "Character_"+id
	var enter := _roster_actions.get_node_or_null("EnterCharacter") as Button
	if enter != null: _update_entry(enter, entry)
	if _original_ready() and original_skin.active(): original_skin.refresh()

func _complete_gender(id: String, gender: int) -> void:
	if busy or not _roster_ready(): return
	busy=true
	var result: Dictionary=store.complete_legacy_gender(id,gender,catalog)
	busy=false
	if result.get("ok",false): _show_roster(selected_id)
	else: status.text=str(result.get("problem","성별 저장 실패"))

func _upgrade() -> void:
	if busy or not _profile_problem.is_empty() or not snapshot.get("ok", false) or not snapshot.get("upgrade", false): return
	busy = true
	var result: Dictionary = store.upgrade_account()
	busy = false
	if result.get("ok", false):
		_show_roster()
		var unresolved: int = int(result.get("unresolved_timers", 0))
		if unresolved > 0: status.text = "계정 저장을 정리했습니다. %d명의 추가 성물 소환 시간은 확인할 수 없어, 해당 캐릭터에서 소환 주문서를 다시 사용해야 합니다." % unresolved
	else: status.text = str(result.get("problem", "계정 저장 업그레이드 실패 · 기존 파일을 보존합니다."))

func _migrate() -> void:
	if busy or not _profile_problem.is_empty() or not snapshot.get("ok", false) or not snapshot.get("legacy", false) or snapshot.get("upgrade", false): return
	busy = true
	var result: Dictionary = store.migrate_legacy()
	busy = false
	if result.get("ok",false): _show_roster()
	else: status.text = str(result.get("problem","이전 실패 · 원본 저장을 유지합니다."))

func _show_creation() -> void:
	if busy or not _roster_ready() or snapshot.get("characters", []).size() >= 13 or not str(catalog.problem).is_empty(): return
	_clear()
	selected_class = 0
	selected_gender = 0
	content.add_child(STYLE.label("새 캐릭터 · 직업과 성별을 선택하세요",20,STYLE.GOLD))
	name_input = preload("res://scripts/ui/native_touch_line_edit.gd").new()
	name_input.name = "CharacterName"
	name_input.placeholder_text = "이름 2~12자 · 계정 내 중복 불가"
	name_input.max_length = 12
	name_input.custom_minimum_size.y = 52
	name_input.text_changed.connect(func(_value: String) -> void: _refresh_create())
	var flow := HFlowContainer.new()
	flow.name = "ClassChoices"
	content.add_child(flow)
	for row: Dictionary in catalog.classes:
		var id: int = int(row.id)
		var button := _button(str(row.name),func() -> void: _choose_class(id),"Class_%d" % id)
		button.custom_minimum_size.x = 125
		button.toggle_mode = true
		flow.add_child(button)
		class_buttons[id] = button
	gender_row = HBoxContainer.new()
	gender_row.name = "GenderChoices"
	content.add_child(gender_row)
	portrait = TextureRect.new()
	portrait.name = "SourcePortrait"
	portrait.custom_minimum_size.y = PORTRAIT_HEIGHT
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.hide()
	content.add_child(portrait)
	source_presentation = PRESENTATION.new()
	source_presentation.name = "SourceLobbyPresentation"
	source_presentation.custom_minimum_size.y = PREVIEW_HEIGHT
	source_presentation.load_body_in_background = true
	source_presentation.pack_holder = lobby_pack
	source_presentation.autoplay_layers = not FLAGS.developer_ui()
	source_presentation.layers_changed.connect(_layers_changed)
	source_presentation.hide()
	content.add_child(source_presentation)
	source_animation_controls = VBoxContainer.new()
	source_animation_controls.name = "SourceAnimationControls"
	content.add_child(source_animation_controls)
	details = STYLE.label("원본 Class 초기 능력치와 ClassAssets 성별 연결을 사용합니다." if FLAGS.developer_ui() else "",16)
	content.add_child(details)
	# The name sits right above the button it unlocks: on a phone the class
	# grid pushes a top field off screen and the button looks dead.
	content.add_child(name_input)
	create_button = _button("캐릭터 생성",_create,"CreateCharacter")
	content.add_child(create_button)
	content.add_child(_button("취소 · 목록으로",func() -> void: _show_roster(selected_id),"CancelCreation"))
	status.text = "생성 가능한 직업 수와 계정의 13개 슬롯은 별개입니다." if FLAGS.developer_ui() else ""
	_layout_creation_preview()
	_refresh_create()
	if _original_ready(): original_skin.show_creation()

func _layout_creation_preview() -> void:
	if not is_instance_valid(source_presentation) or scroll.size.y <= 0.0: return
	var height: float = floorf(scroll.size.y)
	portrait.custom_minimum_size.y = minf(PORTRAIT_HEIGHT,height)
	source_presentation.custom_minimum_size.y = minf(PREVIEW_HEIGHT,height)

func _reveal_creation_preview(preview: Control, revision: int) -> void:
	await get_tree().process_frame
	if revision == source_selection_revision and is_instance_valid(preview) and preview.is_visible_in_tree() and scroll.is_ancestor_of(preview):
		scroll.ensure_control_visible(preview)

func _choose_class(id: int) -> void:
	if busy or not is_instance_valid(portrait) or not is_instance_valid(name_input): return
	source_selection_revision += 1
	if is_instance_valid(source_presentation):
		source_presentation.clear_selection()
		source_presentation.hide()
	_clear_source_controls()
	portrait.texture = null
	portrait.hide()
	details.text = "성별을 선택하세요."
	selected_class = id
	selected_gender = 0
	for key: int in class_buttons: class_buttons[key].button_pressed = key == id
	for child: Node in gender_row.get_children():
		gender_row.remove_child(child)
		child.queue_free()
	for row: Dictionary in catalog.classes:
		if int(row.id) != id: continue
		for gender: int in row.genders:
			var button := _button("남성" if gender == 1 else "여성",func() -> void: _choose_gender(gender),"Gender_%d" % gender)
			button.toggle_mode = true
			gender_row.add_child(button)
		if row.genders.size() == 1: _choose_gender(int(row.genders[0]))
	_refresh_create()

func _choose_gender(gender: int) -> void:
	if busy or not is_instance_valid(portrait) or not is_instance_valid(name_input): return
	source_selection_revision += 1
	var profile: Dictionary = catalog.profile(selected_class,gender)
	if profile.is_empty(): return
	selected_gender = gender
	for node: Node in gender_row.get_children(): node.button_pressed = node.name == "Gender_%d" % gender
	var stats: Dictionary = profile.stats
	# A second tap on the gender whose body is being read keeps that read.
	var presented: Dictionary = source_presentation.presentation_status() if source_presentation.loading_body(selected_class,gender) else source_presentation.select_profile(selected_class,gender)
	# With a lobby pack the body's place is taken from the tap until the next
	# class, whatever becomes of the body: the form must not move or scroll
	# under the finger seconds later. Without a pack there is no such place.
	var options: Dictionary = lobby_pack.SELECTION.selected_options()
	source_presentation.visible = presented.get("has_layers",false) or (options.get("ok",false) and options.get("selected",false))
	_source_controls(presented)
	details.text = "%s · STR %d / DEX %d / CON %d / INT %d / WIS %d / CHA %d" % [profile.name,stats.str,stats.dex,stats.con,stats.int,stats.wis,stats.cha]
	# Pack / presentation notes are verification text: developer builds only.
	if FLAGS.developer_ui():
		details.text += "\n" + _source_note(presented)
		details.tooltip_text = _source_note(presented)
	# CharacterCreateLayout borrows the class presentation, not the
	# fallback portrait: a hidden portrait is not read.
	if _panel_margin.visible: _show_panel_portrait()
	_update_picture_notice()
	if source_presentation.visible or portrait.visible:
		var preview: Control = source_presentation if source_presentation.visible else portrait
		_reveal_creation_preview(preview,source_selection_revision)
	_refresh_create()

## A layer of the background presentation is there, or says why not.
func _layers_changed(state: Dictionary) -> void:
	if not is_instance_valid(source_presentation) or selected_gender == 0: return
	if state.get("has_layers",false): source_presentation.show()
	if FLAGS.developer_ui():
		_source_controls(state)
		details.tooltip_text = _source_note(state)
	_update_picture_notice()

## The own form says so when neither the portrait nor the body can be shown.
func _update_picture_notice() -> void:
	details.text = details.text.trim_suffix("\n" + PICTURE_MISSING)
	if _panel_margin.visible and not portrait.visible and not source_presentation.body_mounted() and not source_presentation.loading_body(selected_class,selected_gender):
		details.text += "\n" + PICTURE_MISSING

func _source_portrait(context: Dictionary) -> Dictionary:
	return _class_portrait(context)

func _class_portrait(context: Dictionary) -> Dictionary:
	# The picture is one verified file; the general image owner would open the
	# whole image index for it. That owner answers only when it is already
	# loaded with an explicit programmatic selection.
	var found: Dictionary
	if CLASS_PORTRAIT.root().is_empty() and ResourceLoader.has_cached(IMAGE_OWNER_PATH):
		found = (load(PORTRAIT_PATH) as Script).resolve(context)
	else:
		found = CLASS_PORTRAIT.resolve(catalog.profile(int(context.class_id),int(context.gender_id)).get("class_assets",{}))
	var key: String = "%s/%s" % [context.class_id,context.gender_id]
	if found.get("texture") == null and not _portrait_logged.has(key):
		_portrait_logged[key] = true
		BOOT_LOG.mark("lobby_portrait_missing",{"class":context.class_id,"gender":context.gender_id,"reason":str(found.get("reason",""))})
	return found

func _clear_source_controls() -> void:
	if not is_instance_valid(source_animation_controls): return
	for child: Node in source_animation_controls.get_children():
		source_animation_controls.remove_child(child)
		child.queue_free()

func _source_note(state: Dictionary) -> String:
	var body: Dictionary = state.get("layers",{}).get("spine",{})
	if body.get("status") == "missing_runtime": return "원본 Spine 재생기 미설치 · 사용 가능한 전후 효과만 미리보기합니다."
	if body.get("status") == "loading": return "원본 캐릭터를 불러오는 중입니다."
	if state.get("has_layers",false): return "원본 연출 미리보기 · 아래 클립을 선택해 재생할 수 있습니다."
	if not state.get("ok",false): return "원본 로비 연결을 확인하지 못했습니다. 캐릭터 생성은 가능합니다."
	return "원본 로비 연출 파일이 준비되지 않았습니다. 캐릭터 생성은 가능합니다."

func _source_controls(state: Dictionary) -> void:
	_clear_source_controls()
	# Release builds: no per-clip play buttons (a verification tool); the
	# original presentation loops its idle clip on its own instead.
	if not FLAGS.developer_ui():
		if is_instance_valid(source_presentation): source_presentation.play_idle()
		return
	for role: String in ["back_effect","spine","front_effect"]:
		var layer: Dictionary = state.get("layers",{}).get(role,{})
		if not layer.get("mounted",false): continue
		for source_clip: String in layer.get("clips",[]):
			var clip: String = source_clip
			var source_role: String = role
			var ticket: int = source_selection_revision
			var preview: Control = source_presentation
			var label: String = {"back_effect":"뒤 효과","spine":"캐릭터","front_effect":"앞 효과"}[role]
			var button: Button = _button("%s · %s · 1회 재생" % [label,clip],func() -> void:
				if ticket != source_selection_revision or not is_instance_valid(preview) or source_presentation != preview: return
				var played: Dictionary = source_presentation.play_layer(source_role,clip,false)
				if not played.get("ok",false): status.text = "원본 연출을 재생하지 못했습니다.")
			source_animation_controls.add_child(button)

func _refresh_create() -> void:
	if create_button == null: return
	var length: int = name_input.text.strip_edges().length()
	create_button.disabled = length < 2 or length > 12 or catalog.profile(selected_class,selected_gender).is_empty()
	create_button.text = "캐릭터 생성" if length >= 2 else "캐릭터 생성 · 이름을 입력하세요 (2~12자)"
	if _original_ready() and original_skin.active(): original_skin.refresh()

func _create() -> void:
	if busy or not _roster_ready() or create_button == null or create_button.disabled: return
	busy = true
	create_button.disabled = true
	var result: Dictionary = store.create_character(name_input.text,selected_class,selected_gender,catalog)
	busy = false
	if result.get("ok",false):
		var created_id := str(result.get("id", ""))
		_show_roster(created_id)
		if not created_id.is_empty() and selected_id == created_id:
			status.text = "생성 완료 · %s" % str(_roster_character(created_id).get("name", "캐릭터"))
	else:
		_refresh_create()
		status.text = str(result.get("problem","캐릭터를 저장하지 못했습니다."))

func _enter() -> void:
	if busy or not _roster_ready(): return
	var entry := _roster_character(selected_id)
	if entry.is_empty(): return
	if int(entry.get("gender_id",0))==0 and str(catalog.problem).is_empty():
		status.text="기존 캐릭터의 성별을 먼저 선택하세요. 직업과 진행은 바뀌지 않습니다."
		return
	busy = true
	var result: Dictionary = store.select_character(selected_id)
	if not result.get("ok",false):
		busy = false
		status.text = str(result.get("problem","선택을 저장하지 못했습니다."))
		return
	status.text = "세계를 불러오는 중…"
	_enter_main.call_deferred()

func use_loading_fx_scope(scope: RefCounted) -> void:
	_loading_fx_scope = scope

func _enter_main() -> void:
	# The world loads behind the progress overlay (no title a second time); the
	# Main scene itself was already loaded by the first loading.
	if _original_ready(): original_skin.drop_roster_character()
	var loader: Script = load(LOADING_SCREEN) as Script if preload("res://scripts/resources/retired_assets.gd").usable(LOADING_SCREEN) else null
	if loader != null and loader.call("open", get_tree(), MAIN, false, _loading_fx_scope) != null:
		_loading_fx_scope = null
		return
	var result: Error = get_tree().change_scene_to_file(MAIN)
	if result != OK:
		busy = false
		status.text = "게임 장면을 열지 못했습니다. 저장은 유지됩니다. 다시 접속해 주세요."

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed and scroll.get_global_rect().has_point(event.position):
			_touch_index = event.index
			_touch_last = event.position
		elif event.index == _touch_index: _touch_index = -1
	elif event is InputEventScreenDrag and event.index == _touch_index:
		scroll.scroll_vertical -= int(event.position.y - _touch_last.y)
		_touch_last = event.position

## Back and Escape: the open box answers by itself, the creation page returns
## to the list, the list asks whether to quit.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		lobby_pack.close()
		return
	BACK_KEY.notified(self,what)

func _unhandled_key_input(event: InputEvent) -> void:
	if not BACK_KEY.is_press(event) or BACK_KEY.booting(self): return
	get_viewport().set_input_as_handled()
	if busy or is_instance_valid(_pack_dialog): return
	if is_instance_valid(name_input): _show_roster(selected_id)
	else: BACK_KEY.plain_quit_prompt(self)

func _open_pack_installer() -> void:
	if busy: return
	if is_instance_valid(_pack_dialog):
		_pack_dialog.grab_focus()
		return
	_pack_dialog = load("res://scripts/characters/lobby_pack_install_dialog.gd").new()
	add_child(_pack_dialog)
	_pack_dialog.installed.connect(func(_result: Dictionary) -> void:
		if selected_class > 0 and selected_gender > 0 and is_instance_valid(name_input):
			_choose_gender(selected_gender)
	)
	_pack_dialog.popup_centered()
