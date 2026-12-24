extends SceneTree
## What the original lobby screens say, over the real catalog and account
## store: 캐릭터 생성 shows its title on screen (CharacterCreateLayout Title's
## own end position), each class's original sentence (Class.SummaryDescID) and
## the one difficulty bar of its Class.DifficultyID; 캐릭터 선택 shows the clan
## name in that character's save.
##   -- --source523-pack=<pack> [--shots=<dir>]
const LOBBY := preload("res://scripts/characters/character_lobby.gd")
const CREATE := preload("res://scripts/characters/original_lobby_create_window.gd")
const STORE := preload("res://scripts/characters/account_store.gd")
const PACK := preload("res://scripts/ui/original_ui/source_pack.gd")
const SCOPE := preload("res://scripts/ui/original_ui/source_lobby_scope.gd")
const ROWS := preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
## Read from the pinned 523 tables for this check: class -> bar number.
const BARS := {1: 1, 2: 1, 3: 3, 4: 1, 5: 1, 7: 1, 8: 2, 34: 1, 52: 1, 81: 1, 94: 1, 111: 1, 142: 1}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var shots: String = ""

class ClanStore extends RefCounted:
	var clan: String = ""
	func open() -> Dictionary: return {"ok": true, "characters": [{"id": "a", "name": "가나", "class_id": 1, "gender_id": 1, "level": 1, "clan": clan}, {"id": "b", "name": "다라", "class_id": 2, "gender_id": 2, "level": 1}], "selected": "a", "legacy": false, "upgrade": false}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_LOBBY_TEXTS_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func frames(count: int) -> void:
	for index: int in count: await process_frame

func shot(name: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless": return
	await frames(10)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))

## The original node `name` of an open window.
func node_of(window: RefCounted, name: String) -> Node2D:
	var located: Dictionary = window._locate(window._scene, window._out, name)
	return located.player.source_nodes.get(located.offset) if located.get("ok", false) else null

func text_of(window: RefCounted, name: String) -> String:
	var node: Node2D = node_of(window, name)
	var label: Variant = node.get_meta("source_text") if node != null and node.has_meta("source_text") else null
	return str(label.original_options.get("text", "")) if label != null else "<none>"

func run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="): shots = argument.trim_prefix("--shots=")
	preload("res://scripts/boot/build_flags.gd").release_screens_preview = true
	store_checks()
	var ui: String = OS.get_environment("TWILIGHT_SOURCE_UI")
	var ran: bool = PRESENCE.definitions() and not ui.is_empty()
	if ran: await screens(ui, OS.get_environment("TWILIGHT_SOURCE_UI_SHA256"))
	print("ORIGINAL_LOBBY_TEXTS_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, ran, "the original lobby screens' texts")))
	quit(0 if failures.is_empty() else 1)

## The list the lobby gets: the clan name from the save, nothing else of it,
## and the file is not written.
func store_checks() -> void:
	var catalog: RefCounted = preload("res://scripts/characters/class_catalog.gd").new()
	var classes: Array = [{"ID": 1, "Name": "knight", "CanCreateClient": true, "MaleSpriteID": 1, "FemaleSpriteID": 2}]
	for field: String in catalog.STAT_FIELDS.values(): classes[0][field] = 10
	catalog._configure_rows({"Class": classes, "ClassAssets": [{"ClassID": 1, "GenderID": 1}, {"ClassID": 1, "GenderID": 2}], "Gender": [{"ID": 1}, {"ID": 2}],
		"AccountSlot": [{"ID": 1, "AccountSlotTypeID": 1, "Value": 13}], "BuffCardDeck": [{"ID": 1, "CharacterBased": false}, {"ID": 2, "CharacterBased": false}, {"ID": 98, "CharacterBased": false}, {"ID": 41, "CharacterBased": true}]})
	var store = STORE.new()
	store.path = "user://original_lobby_texts_test.json"
	store.open()
	check(store.create_character("혈맹원", 1, 1, catalog).get("ok", false) and store.create_character("무소속", 1, 2, catalog).get("ok", false), "two characters are saved")
	# The clan goes in through the account's own seal, as the game's save does:
	# the selected character's state is the root of the payload.
	var saved: Dictionary = store._loaded.duplicate(true)
	saved["clan523"] = {"name": "여명단"}
	for record: Dictionary in saved[STORE.KEY].characters:
		if record.id != saved[STORE.KEY].selected: record.state["clan523"] = {}
	check(store._write_sealed(saved).get("ok", false), "the clan is saved")
	var selected: String = saved[STORE.KEY].selected
	var before: String = FileAccess.get_sha256(store.path)
	var listed: Dictionary = store.open()
	if check(listed.get("ok", false) and listed.characters.size() == 2, "the list opens: " + str(listed.get("problem", ""))):
		for brief: Dictionary in listed.characters:
			check(brief.get("clan", "") == ("여명단" if brief.id == selected else ""), "the clan name of the save, none without a clan")
		check(not listed.characters[0].has("state"), "the list still carries no saved state")
	check(FileAccess.get_sha256(store.path) == before, "reading the list writes nothing")
	DirAccess.remove_absolute(store.path)

func screens(ui: String, sha: String) -> void:
	var full = PACK.new()
	if not check(full.open(ui, sha).get("ok", false) and SCOPE.rebuild_from(full).get("ok", false), "the lobby scope is present"): return
	full = null
	var lobby = LOBBY.new()
	lobby.store = ClanStore.new()
	lobby.store.clan = "여명단"
	root.add_child(lobby)
	await frames(4)
	var skin: Control = lobby.original_skin
	if not check(skin != null and skin.active(), "the original 캐릭터 선택 shows"): return
	check(text_of(skin._select, "TextPledge") == "여명단", "혈맹 명 is the saved clan name")
	await shot("select_clan")
	lobby._select("b")
	await frames(3)
	check(text_of(skin._select, "TextPledge") == "-", "a character without a clan shows -")
	lobby._show_creation()
	var create: RefCounted = skin._create
	# A class tapped before the sentences are read (no frame has passed): the
	# text comes later, into the same scene.
	lobby._choose_class(1)
	var scene: Node2D = create._scene
	check(skin._sentences.reading() and text_of(create, "Text_Explain") == "", "no sentence while it is being read")
	var started: int = Time.get_ticks_msec()
	while skin._sentences.reading() and Time.get_ticks_msec() - started < 120000: await process_frame
	evidence["sentences_after_ms"] = Time.get_ticks_msec() - started
	check(create._scene == scene and text_of(create, "Text_Explain") == "높은 체력과 공격력을 보유한 전투의 선봉장", "the sentence arrives in the open window: " + text_of(create, "Text_Explain"))
	await frames(2)
	var title: Node2D = node_of(create, "Title/Text_7")
	var label: Node2D = title.get_meta("source_text")
	var rect: Rect2 = label.get_global_transform_with_canvas() * (label.source_block() as Rect2)
	evidence["title_rect"] = str(rect)
	check(title.is_visible_in_tree() and root.get_visible_rect().encloses(rect) and text_of(create, "Title/Text_7") == "클래스를 선택해 주세요.", "the title is on the screen: " + str(rect))
	check(node_of(create, "Title").position == Vector2(90, -636), "at the end of its own track")
	await shot("create_title")
	check(skin._sentences.sentences.size() == 13 and not skin.is_processing(), "13 sentences are kept and nothing is polled any more")
	check(not ROWS._tables.has("DescData_Korean"), "without opening the whole table")
	await refusals()
	for row: Dictionary in lobby.catalog.classes:
		lobby._choose_class(int(row.id))
		await frames(2)
		var sentence: String = str(ROWS.row("DescData_Korean", int(row.source.SummaryDescID)).get("Description", "")).strip_edges()
		check(not sentence.is_empty() and text_of(create, "Text_Explain") == sentence, "%s: %s" % [row.name, text_of(create, "Text_Explain")])
		var shown: Array = []
		for bar: int in [1, 2, 3]:
			var node: Node2D = node_of(create, "StatBar_Difficulty_%d" % bar)
			if node != null and node.is_visible_in_tree(): shown.append(bar)
		check(shown == [BARS[int(row.id)]], "%s: difficulty bar %s" % [row.name, shown])
		check(node_of(create, "CharacterCGraph/Text_5").is_visible_in_tree(), "%s: 난이도 is written" % row.name)
		if int(row.id) in [3, 8]: await shot("create_%d" % row.id)
	lobby.queue_free()
	await frames(3)

## Too little memory or a different table: no sentence, no wrong one, and the
## next opening tries again.
func refusals() -> void:
	var sentences = preload("res://scripts/characters/lobby_class_sentences.gd").new()
	sentences.FACTORY.available_for_test = 100 * 1024 * 1024
	sentences.start()
	while not sentences.finished(): await process_frame
	check(sentences.sentences.is_empty() and sentences._problem.begins_with("low_memory"), "with 100 MB left the table is not read")
	sentences.FACTORY.available_for_test = -1
	sentences._read("user://no_such_archive.zip")
	check(sentences._found.is_empty() and sentences._problem == "archive_unreadable", "an unreadable archive gives no sentence")
	var started: int = Time.get_ticks_usec()
	sentences.start()
	evidence["start_call_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	while not sentences.finished(): await process_frame
	evidence["worker_read_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	check(sentences.sentences.size() == 13 and sentences._problem.is_empty(), "the next opening reads them")
