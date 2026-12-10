extends SceneTree
## User 2026-12-10 "개발화면 다 정리해" (phone 523.1565: the character screen
## showed "생성 연출 팩 설치", "… · 1회 재생" clip buttons and "…슬롯은
## 별개입니다"). release_screens_developer_text_main_test only reads Main; the
## screens before it (loading, character select / creation) are read here in
## the release preview (build_flags.release_screens_preview): every visible
## Label, Button, RichTextLabel, LineEdit placeholder, tooltip, OptionButton
## item, ItemList row and Window title must be free of developer wording.
const FLAGS := preload("res://scripts/boot/build_flags.gd")
const CATALOG = preload("res://scripts/characters/class_catalog.gd")
const LOBBY = preload("res://scripts/characters/character_lobby.gd")
const LOADING = preload("res://scripts/boot/loading_screen.gd")
## Developer wording: tags, provenance, tools, files and hashes.
const BANNED: Array[String] = ["TWILIGHT ", "추정", "근사", "원본#", "@@@", "1회 재생", "팩 설치", "별개입니다", "SHA", "sha256",
	".csb", ".json", ".zip", "res://", "user://", "검수", "개발", "디버그", "진단", "작업 수 기준", "원본 표", "초상화 팩", "연출 파일", "ClassAssets"]
var checks: int = 0
var failures: Array[String] = []
var leaks: Dictionary = {}

class MemoryStore extends RefCounted:
	var characters: Array[Dictionary] = []
	func open() -> Dictionary: return {"ok":true,"characters":characters,"selected":"","legacy":false,"upgrade":false}
	func create_character(name: String, id: int, gender: int, _catalog: RefCounted) -> Dictionary:
		characters.append({"id":"c%d" % characters.size(),"name":name,"class_id":id,"gender_id":gender})
		return {"ok":true,"id":"c%d" % (characters.size() - 1)}
	func select_character(_id: String) -> Dictionary: return {"ok":true}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RELEASE_BOOT_SCREENS_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

## Synthetic relations (as character_lobby_test): no original resources needed.
func catalog() -> RefCounted:
	var classes: Array = []
	var assets: Array = []
	for id: int in CATALOG.JOB_NAMES:
		var row: Dictionary = {"ID":id,"Name":"fixture","CanCreateClient":true,"MaleSpriteID":101,"FemaleSpriteID":102}
		for field: String in CATALOG.STAT_FIELDS.values(): row[field] = 1
		classes.append(row)
		assets.append({"ClassID":id,"GenderID":1,"LobbySpineID":100})
		if id != 142: assets.append({"ClassID":id,"GenderID":2,"LobbySpineID":101})
	var value = CATALOG.new()
	value._configure_rows({"Class":classes,"ClassAssets":assets,"Gender":[{"ID":1},{"ID":2}],"AccountSlot":[{"ID":1,"AccountSlotTypeID":1,"Value":13}],
		"BuffCardDeck":[{"ID":1,"CharacterBased":false},{"ID":2,"CharacterBased":false},{"ID":98,"CharacterBased":false},{"ID":41,"CharacterBased":true}]})
	return value

## The game name alone ("TWILIGHT" or "TWILIGHT 1.2.3") is allowed.
func audit(screen: String, node: Node) -> void:
	var texts: Array = []
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree(): return
	if node is Label: texts.append((node as Label).text)
	if node is RichTextLabel: texts.append((node as RichTextLabel).get_parsed_text())
	if node is Button: texts.append((node as Button).text)
	if node is LineEdit: texts.append_array([(node as LineEdit).text, (node as LineEdit).placeholder_text])
	if node is Control: texts.append((node as Control).tooltip_text)
	if node is OptionButton:
		for i: int in (node as OptionButton).item_count: texts.append((node as OptionButton).get_item_text(i))
	if node is ItemList:
		for i: int in (node as ItemList).item_count: texts.append((node as ItemList).get_item_text(i))
	if node is Window: texts.append((node as Window).title)
	for raw: Variant in texts:
		var text: String = str(raw)
		if text.is_empty() or RegEx.create_from_string("^TWILIGHT( [0-9][0-9A-Za-z.+_-]*)?$").search(text) != null: continue
		for word: String in BANNED:
			if text.contains(word):
				var key: String = "%s | %s" % [word, text.left(80)]
				leaks[key] = {"screen":screen, "node":str(node.get_path()).right(60)}
	for child: Node in node.get_children(): audit(screen, child)

func run() -> void:
	FLAGS.release_screens_preview = true
	check(not FLAGS.developer_ui(), "release preview has no developer UI")
	# Loading screen as built (the boot itself starts deferred).
	var loading: Control = LOADING.new()
	loading.destination = "res://scenes/boot/Characters.tscn"
	root.add_child(loading)
	audit("loading", loading)
	loading.queue_free()
	await process_frame
	# Character select and creation.
	var lobby = LOBBY.new()
	lobby.catalog = catalog()
	var store := MemoryStore.new()
	store.characters.append({"id":"c0","name":"기존캐릭터","class_id":1,"gender_id":1})
	lobby.store = store
	lobby.profile_resolver = func() -> Dictionary: return {"ok": false, "problem": "fixture store"}
	root.add_child(lobby)
	await process_frame
	check(lobby.find_child("InstallLobbyPack", true, false) == null, "no pack installer button in the release lobby")
	audit("character_select", lobby)
	lobby._show_creation()
	await process_frame
	audit("character_create", lobby)
	for id: int in [1, 2, 3]:
		lobby._choose_class(id)
		lobby._choose_gender(2 if id != 142 else 1)
		await process_frame
		check(lobby.source_animation_controls.get_child_count() == 0, "no per-clip play buttons in the release lobby (class %d)" % id)
		audit("character_create_class_%d" % id, lobby)
	lobby.queue_free()
	await process_frame
	FLAGS.release_screens_preview = false
	check(leaks.is_empty(), "release boot screens show no developer wording " + JSON.stringify(leaks))
	print("RELEASE_BOOT_SCREENS_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "leaks":leaks}))
	quit(0 if failures.is_empty() else 1)
