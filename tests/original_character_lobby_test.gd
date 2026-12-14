extends SceneTree
## The original 523 lobby (UI/CharacterSelectScene.csb, ui51) over the
## account lobby (character_lobby.gd, original_lobby_skin.gd):
##   godot --headless --path . --script res://tests/original_character_lobby_test.gd -- --pack=<pack>/source523/ui
## - without a pack, or with a pack that lacks CharacterSelectScene (ui50 and
##   older), the lobby keeps its own screen;
## - with ui51: the original 캐릭터 선택 lists the roster (+ one 캐릭터 생성
##   slot), a tap selects, 캐릭터 생성 opens the original 캐릭터 생성, a class
##   and gender box choose, the lobby's own NativeTouchLineEdit (the phone
##   keyboard path, #1583) takes the name on the original screen, 확 인
##   saves through the lobby's store and returns to the roster; 이전 returns
##   without leaving a lent field behind; a legacy character without a
##   gender keeps the lobby's own screen.
const PACK := preload("res://scripts/ui/original_ui/source_pack.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
const CATALOG := preload("res://scripts/characters/class_catalog.gd")
const LOBBY := preload("res://scripts/characters/character_lobby.gd")
const SKIN := preload("res://scripts/characters/original_lobby_skin.gd")
const FIELD := preload("res://scripts/ui/native_touch_line_edit.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

class TracedLobby extends "res://scripts/characters/character_lobby.gd":
	var portrait_requests: Array[Dictionary] = []
	func _source_portrait(context: Dictionary) -> Dictionary:
		portrait_requests.append(context)
		return super._source_portrait(context)

class MemoryStore extends RefCounted:
	var characters: Array[Dictionary] = []
	func open() -> Dictionary: return {"ok": true, "characters": characters.duplicate(true), "selected": "", "legacy": false, "upgrade": false}
	func create_character(name: String, id: int, gender: int, _catalog: RefCounted) -> Dictionary:
		characters.append({"id": "c%d" % characters.size(), "name": name, "class_id": id, "gender_id": gender, "level": 1})
		return {"ok": true, "id": "c%d" % (characters.size() - 1)}
	func select_character(_id: String) -> Dictionary: return {"ok": true}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_CHARACTER_LOBBY_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

## Synthetic class rows (as character_lobby_test): every original class box.
func catalog() -> RefCounted:
	var classes: Array = []
	var assets: Array = []
	for id: int in CATALOG.JOB_NAMES:
		var row: Dictionary = {"ID": id, "Name": "fixture", "CanCreateClient": true, "MaleSpriteID": 101, "FemaleSpriteID": 102}
		for field: String in CATALOG.STAT_FIELDS.values(): row[field] = 10 + id % 7
		classes.append(row)
		assets.append({"ClassID": id, "GenderID": 1, "LobbySpineID": 100})
		if id != 142: assets.append({"ClassID": id, "GenderID": 2, "LobbySpineID": 101})
	var value = CATALOG.new()
	value._configure_rows({"Class": classes, "ClassAssets": assets, "Gender": [{"ID": 1}, {"ID": 2}], "AccountSlot": [{"ID": 1, "AccountSlotTypeID": 1, "Value": 13}],
		"BuffCardDeck": [{"ID": 1, "CharacterBased": false}, {"ID": 2, "CharacterBased": false}, {"ID": 98, "CharacterBased": false}, {"ID": 41, "CharacterBased": true}]})
	return value

func open_pack() -> RefCounted:
	var dir: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--pack="): dir = argument.trim_prefix("--pack=")
	if dir.is_empty() or not FileAccess.file_exists(dir.path_join("receipt.json")): return null
	var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("receipt.json")))
	if not receipt is Dictionary: return null
	var pack = PACK.new()
	var opened: Dictionary = pack.open(dir, str(receipt.get("manifest_sha256", "")))
	evidence["pack_open"] = opened.get("ok", false)
	return pack if opened.get("ok", false) else null

func lobby_with(store: MemoryStore, pack: RefCounted) -> Control:
	var lobby = TracedLobby.new()
	lobby.catalog = catalog()
	lobby.store = store
	lobby.original_ui_pack = pack
	root.add_child(lobby)
	await process_frame
	await process_frame
	return lobby

func run() -> void:
	root.size = Vector2i(1200, 675)
	# No pack: the lobby's own screen and no original node.
	var plain_store := MemoryStore.new()
	plain_store.characters.append({"id": "c0", "name": "기사하나", "class_id": 1, "gender_id": 1, "level": 3})
	var plain: Control = await lobby_with(plain_store, null)
	check(plain.original_skin == null and plain.find_child("OriginalCharacterLobby", true, false) == null and plain._panel_margin.visible, "without the original UI pack the lobby keeps its own screen")
	check(SKIN.supports(null) == false, "no pack is not supported")
	plain._show_creation()
	plain._choose_class(4)
	plain._choose_gender(2)
	check(plain.portrait_requests==[{"class_id":4,"gender_id":2}],"fallback resolves the selected portrait")
	plain.portrait_requests.clear()
	plain.original_screen_changed(true)
	plain._choose_gender(1)
	check(plain.portrait_requests.is_empty(),"hidden panel skips the image index")
	plain.original_screen_changed(false)
	await process_frame
	check(plain.portrait_requests==[{"class_id":4,"gender_id":1}],"return to the form restores the current portrait")
	plain.original_screen_changed(true)
	plain._choose_gender(2)
	plain.original_screen_changed(false)
	plain._show_roster()
	await process_frame
	check(plain.portrait_requests.size()==1,"return to the roster cancels a pending portrait")
	plain.queue_free()
	await process_frame
	var pack: RefCounted = open_pack()
	var has_scenes: bool = pack != null and SKIN.supports(pack)
	evidence["character_select_scenes"] = has_scenes
	if pack != null and not has_scenes:
		# An installed pack older than ui51: the lobby's own screen.
		var old: Control = await lobby_with(plain_store, pack)
		check(old.original_skin == null and old._panel_margin.visible, "a pack without CharacterSelectScene keeps the lobby's own screen")
		old.queue_free()
	if has_scenes: await original(pack)
	print("ORIGINAL_CHARACTER_LOBBY_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, has_scenes, "the original 523 lobby screens from the ui51 pack")))
	quit(0 if failures.is_empty() else 1)

func original(pack: RefCounted) -> void:
	var store := MemoryStore.new()
	store.characters.append({"id": "c0", "name": "기사하나", "class_id": 1, "gender_id": 1, "level": 12})
	store.characters.append({"id": "c1", "name": "요정둘", "class_id": 2, "gender_id": 2, "level": 3})
	var lobby: Control = await lobby_with(store, pack)
	var skin: Control = lobby.original_skin
	if not check(skin != null and skin.active() and skin.mode == "roster", "the original 캐릭터 선택 opens: " + str(skin.last_result if skin != null else {})): return
	check(not lobby._panel_margin.visible, "the lobby's own panel is hidden under the original screen")
	var select = skin._select
	var filled: Dictionary = skin.last_result.get("filled", {})
	check(int(filled.get("rows", 0)) == 3, "two characters and one 캐릭터 생성 slot (%d rows)" % int(filled.get("rows", 0)))
	check(lobby.status.get_parent() == skin._overlay, "the lobby's status line shows on the original screen")
	check(lobby.selected_id == "c0" and select.selected_id == "c0", "with no saved selection the first slot is selected")
	# A tap on the second slot selects it through the lobby.
	select._select_requested("c1")
	await process_frame
	check(lobby.selected_id == "c1" and select.selected_id == "c1", "a slot tap selects through the lobby")
	check(select.on_enter.is_valid(), "입장 하기 enters through the lobby")
	# 캐릭터 생성.
	select._create_requested()
	await process_frame
	check(skin.mode == "creation" and skin._create.is_open(), "the 캐릭터 생성 slot opens the original 캐릭터 생성")
	var field: Variant = lobby.name_input
	check(field is LineEdit and field.get_script() == FIELD and field.get_parent() == skin._overlay and field.is_visible_in_tree(), "the name is typed in the lobby's NativeTouchLineEdit on the original screen (phone keyboard path)")
	check(not skin._create.ready_to_create, "확 인 waits for a class, a gender and a name")
	var presentation: Variant = lobby.source_presentation
	check(presentation is Control and presentation.get_parent() != null and presentation.get_parent().name == "Nd_Char_Appear", "the class presentation sits in the original Nd_Char_Appear slot (under the original texts and buttons)")
	skin._create._class_requested(true, 4)
	await process_frame
	check(lobby.selected_class == 4 and skin._create.selected_class == 4, "a class box chooses the class (다크엘프)")
	skin._create._gender_requested(true, 2)
	await process_frame
	check(lobby.selected_gender == 2 and skin._create.selected_gender == 2, "a gender box chooses the gender")
	check(lobby.portrait_requests.is_empty(),"original creation never resolves a hidden portrait")
	check(is_instance_valid(presentation) and presentation.get_parent().name == "Nd_Char_Appear" and str(presentation.presentation_status().get("status")) != "cleared", "the presentation keeps its selection across the rebuilt original screen (not cleared): " + str(presentation.presentation_status().get("status")))
	field.text = "어둠요정"
	field.text_changed.emit(field.text)
	await process_frame
	check(skin._create.ready_to_create, "with a name 확 인 can create")
	skin._create._create_requested()
	await process_frame
	await process_frame
	check(store.characters.size() == 3 and str(store.characters[2].name) == "어둠요정" and int(store.characters[2].class_id) == 4 and int(store.characters[2].gender_id) == 2, "확 인 saves through the lobby's store")
	check(skin.mode == "roster" and lobby.selected_id == "c2", "after creating, the original roster shows the new character selected")
	check(skin._overlay.get_children().all(func(child: Node) -> bool: return child == lobby.status), "no name field is left on the roster")
	# 이전 from creation.
	select._create_requested()
	await process_frame
	skin._create._back_requested()
	await process_frame
	check(skin.mode == "roster" and not is_instance_valid(lobby.name_input), "이전 returns to the original roster")
	check(skin.find_children("SourceLobbyPresentation", "", true, false).is_empty(), "no lent presentation is left on the original screen")
	check(lobby.content.find_children("*", "LineEdit", true, false).is_empty(), "the lent name field does not come back into the lobby's own panel")
	lobby.queue_free()
	await process_frame
	# A legacy character without a gender: the lobby's own screen.
	var legacy := MemoryStore.new()
	legacy.characters.append({"id": "c0", "name": "옛캐릭터", "class_id": 1, "gender_id": 0, "level": 30})
	var old: Control = await lobby_with(legacy, pack)
	check(old.original_skin != null and not old.original_skin.active() and old._panel_margin.visible, "a character missing its gender keeps the lobby's own screen")
	check(old.status.get_parent() != old.original_skin._overlay, "the status line is the lobby's own there")
	old.queue_free()
	await process_frame
