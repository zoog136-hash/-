extends SceneTree
## What the original lobby screens say, over the real catalog and account
## store: 캐릭터 생성 shows its title on screen (CharacterCreateLayout Title's
## own end position), each class's original sentence (Class.SummaryDescID) and
## the one difficulty bar of its Class.DifficultyID; 캐릭터 선택 shows the clan
## name and the alignment in that character's save.
##   -- --source523-pack=<pack> [--shots=<dir>]
const LOBBY := preload("res://scripts/characters/character_lobby.gd")
const CREATE := preload("res://scripts/characters/original_lobby_create_window.gd")
const STORE := preload("res://scripts/characters/account_store.gd")
const PACK := preload("res://scripts/ui/original_ui/source_pack.gd")
const SCOPE := preload("res://scripts/ui/original_ui/source_lobby_scope.gd")
const ROWS := preload("res://scripts/resources/current523_definition_rows.gd")
const SENTENCES := preload("res://scripts/characters/lobby_class_sentences.gd")
const AI_USERS := preload("res://scripts/ai_users/ai_user_state.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
## Read from the pinned 523 tables for this check: class -> bar number.
const BARS := {1: 1, 2: 1, 3: 3, 4: 1, 5: 1, 7: 1, 8: 2, 34: 1, 52: 1, 81: 1, 94: 1, 111: 1, 142: 1}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var shots: String = ""

class ClanStore extends RefCounted:
	var clan: String = ""
	var alignment: int = 0
	func open() -> Dictionary: return {"ok": true, "characters": [{"id": "a", "name": "가나", "class_id": 1, "gender_id": 1, "level": 1, "clan": clan, "alignment": alignment}, {"id": "b", "name": "다라", "class_id": 2, "gender_id": 2, "level": 1}], "selected": "a", "legacy": false, "upgrade": false}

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
	# 성향, written by the game's own state object: the list shows what the game
	# itself loads, also for a save from before it existed or with a broken value.
	for value: Variant in [25000, 600, 0, -1, -31000, 99999, null, "x"]:
		var payload: Dictionary = store._loaded.duplicate(true)
		var users = AI_USERS.new()
		if value is int: users.state.player.alignment = value
		payload[AI_USERS.SAVE_KEY] = users.export_state()
		if value == null: payload.erase(AI_USERS.SAVE_KEY)
		elif value is String: payload[AI_USERS.SAVE_KEY].player.alignment = [value]
		for record: Dictionary in payload[STORE.KEY].characters:
			if record.id != selected: record.state.erase(AI_USERS.SAVE_KEY)
		check(store._write_sealed(payload).get("ok", false), "alignment %s is saved" % str(value))
		before = FileAccess.get_sha256(store.path)
		listed = store.open()
		var expected: int = {25000: 25000, 600: 600, 0: 0, -1: -1, -31000: -31000, 99999: 32767}.get(value, 0)
		var game = AI_USERS.new()
		game.import_state(payload.get(AI_USERS.SAVE_KEY))
		check(game.alignment(AI_USERS.PLAYER) == expected, "the game loads %s as %d" % [str(value), expected])
		for brief: Dictionary in listed.get("characters", []):
			check(brief.get("alignment") == (expected if brief.id == selected else 0) and not brief.has("state"), "the list has that character's own alignment: %s of %s" % [str(brief.get("alignment")), str(value)])
		check(listed.get("characters", []).size() == 2 and FileAccess.get_sha256(store.path) == before, "listing %s writes nothing" % str(value))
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
	check(text_of(skin._select, "TextKarma") == "0", "a neutral character shows 0")
	await shot("select_clan")
	for value: int in [25000, -31000]:
		lobby.store.alignment = value
		lobby.snapshot.characters[0]["alignment"] = value
		lobby._select("b")
		lobby._select("a")
		await frames(3)
		check(text_of(skin._select, "TextKarma") == str(value), "성향 is the saved number: " + text_of(skin._select, "TextKarma"))
		await shot("select_alignment_%d" % value)
	lobby._select("b")
	await frames(3)
	check(text_of(skin._select, "TextPledge") == "-", "a character without a clan shows -")
	check(text_of(skin._select, "TextKarma") == "-", "a list without an alignment shows -")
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
	await streaming()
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

func read_with(archive: String, piece: int = 0) -> RefCounted:
	var reader = SENTENCES.new()
	if piece > 0: reader._piece = piece
	reader._read(archive)
	return reader

## The streamed read against ZIPReader's whole member, damaged archives, and
## leaving in the middle of a read.
func streaming() -> void:
	var path: String = ROWS.archive_path()
	var zip := ZIPReader.new()
	zip.open(path)
	var whole: PackedByteArray = zip.read_file(SENTENCES.MEMBER)
	zip.close()
	var expected: Dictionary = {}
	for index: int in range(0, SENTENCES.SPANS.size(), 2):
		var row: Dictionary = JSON.parse_string(whole.slice(SENTENCES.SPANS[index], SENTENCES.SPANS[index + 1]).get_string_from_utf8())
		expected[int(row.ID)] = str(row.Description).strip_edges()
	check(expected.size() == 13 and read_with(path)._found == expected, "the streamed 13 rows are ZIPReader's")
	# 100 pieces of 20431 bytes end at 2043100, inside the first row.
	check(SENTENCES.SPANS[0] < 2043100 and 2043100 < SENTENCES.SPANS[1] and read_with(path, 20431)._found == expected, "a row across a piece border is whole")
	var rows: Array[PackedByteArray] = []
	rows.resize(13)
	for at: int in range(SENTENCES.SPANS[0], SENTENCES.SPANS[3], 7): SENTENCES._keep(whole.slice(at, mini(at + 7, SENTENCES.SPANS[3])), at, rows)
	check(rows[0] == whole.slice(SENTENCES.SPANS[0], SENTENCES.SPANS[1]) and rows[1] == whole.slice(SENTENCES.SPANS[2], SENTENCES.SPANS[3]) and rows[2].is_empty(), "rows across many borders are whole")
	# Archives of that member alone: intact, one row changed, damaged, cut.
	var copy: String = "user://class_sentences_test.zip"
	pack_member(copy, whole)
	check(read_with(copy)._found == expected, "an intact copy is read")
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(copy)
	var other: PackedByteArray = whole.duplicate()
	other[40000000] = other[40000000] ^ 1
	pack_member(copy, other)
	await refused(copy, "table_differs", "one changed byte far from the rows")
	var damaged: PackedByteArray = bytes.duplicate()
	for at: int in range(3000000, 3000064): damaged[at] = 0xFF
	write(copy, damaged)
	# The engine reports a broken deflate stream itself ("ERROR:", which the
	# runner counts); only this one expected report is muted.
	var printed: bool = Engine.print_error_messages
	Engine.print_error_messages = false
	await refused(copy, "member_damaged", "a damaged member")
	# A stream that ends at once (a final empty block) with 5 MB left over. zlib
	# takes the next four bytes for its checksum: wrong here, right below.
	var file := FileAccess.open(copy, FileAccess.READ)
	SENTENCES._seek_member(file)
	var data_at: int = file.get_position()
	file.close()
	var ended: PackedByteArray = bytes.duplicate()
	for index: int in 9: ended[data_at + index] = [0x01, 0, 0, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF][index]
	write(copy, ended)
	await refused(copy, "member_damaged", "a stream that ends early")
	Engine.print_error_messages = printed
	for index: int in 4: ended[data_at + 5 + index] = [0, 0, 0, 1][index]
	write(copy, ended)
	await refused(copy, "member_damaged", "a stream that ends early with a right checksum")
	write(copy, bytes.slice(0, 3000000))
	await refused(copy, "member_missing", "a cut archive")
	DirAccess.remove_absolute(copy)
	await refused(copy, "archive_unreadable", "no archive")
	# Leaving at different moments of the read.
	var longest: float = 0.0
	var midway: int = 0
	for index: int in 24:
		var reader = SENTENCES.new()
		reader.start()
		OS.delay_msec(index * 8)
		var started: int = Time.get_ticks_usec()
		reader.close()
		longest = maxf(longest, (Time.get_ticks_usec() - started) / 1000.0)
		if reader._at > 0 and reader._at < SENTENCES.BYTES:
			midway += 1
			check(reader._problem == "cancelled" and reader._found.is_empty() and not reader.reading(), "a stopped read gives nothing")
	evidence["close_longest_ms"] = longest
	evidence["closed_midway"] = midway
	check(midway > 0, "reads were stopped in the middle: %d" % midway)
	var again = SENTENCES.new()
	again.start()
	again.close()
	var started: int = Time.get_ticks_usec()
	again.start()
	evidence["start_call_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	while not again.finished(): await process_frame
	evidence["worker_read_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	check(again.sentences == expected, "a read after a stopped one is complete")

func pack_member(path: String, bytes: PackedByteArray) -> void:
	var packer := ZIPPacker.new()
	packer.open(path)
	packer.start_file(SENTENCES.MEMBER)
	packer.write_file(bytes)
	packer.close_file()
	packer.close()

func write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

## No text at all, and finished(), which prints the one log line, says so once.
func refused(path: String, problem: String, label: String) -> void:
	var reader = SENTENCES.new()
	reader._task = WorkerThreadPool.add_task(reader._read.bind(path), true)
	# A read that never ends is stopped and fails the check instead of hanging.
	var started: int = Time.get_ticks_msec()
	var ended: bool = reader.finished()
	while not ended and Time.get_ticks_msec() - started < 20000:
		await process_frame
		ended = reader.finished()
	if not ended: reader.close()
	check(ended and reader.sentences.is_empty() and reader._problem == problem and not reader.finished(), label + " gives no text: " + reader._problem)
