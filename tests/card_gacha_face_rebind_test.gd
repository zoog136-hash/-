extends "res://tests/box_open_name_main_test.gd"
## 카드 뽑기 결과: a result cell must show its card front once its reel stops
## (user 523.1728: "판도라의 카드 선택 상자" 뽑기 결과 kept one empty black frame
## after the reel had stopped). The portrait (Nd_Character/CardSample of the
## award face) is bound when the window is built; when it was not drawn then,
## source_main_card_gacha_window binds it again as the reel settles and the
## phone heartbeat names it ("card_face").
## Always (no original files): the heartbeat field format.
## With the 523 pack and original UI (-- --source523-pack=<dir> --pack=<ui>):
## actual Main, a single-card 뽑기 결과 whose portrait slot is emptied before
## the tap (as a build whose picture was not ready leaves it); after the reel
## stops the card front is drawn inside the card frame.
const MARK := "CARD_GACHA_FACE_REBIND_RESULT"
const PROBE = preload("res://scripts/boot/frame_hitch_probe.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const NOTE = preload("res://scripts/ui/card_reveal_fallback_note.gd")
var face_evidence: Dictionary = {}

func run() -> void:
	_field_format()
	var installed: bool = SRC.identity().get("source_sha256") == SRC.SOURCE_SHA and IMG.selection_status().get("ready", false)
	if installed: await _main()
	print(MARK, " ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": face_evidence}, installed, "single-card 뽑기 결과 on actual Main with the original UI")))
	quit(0 if failures.is_empty() else 1)

func _field_format() -> void:
	ck(str(PROBE.alive_fields("").get("card_face", "")) == "-", "no empty card front yet: card_face is -")
	NOTE.note_face("Nd_CardSet_One/Card_00", true, "rebound")
	var field: String = str(PROBE.alive_fields("").get("card_face", ""))
	ck(field == "1/1.Card_00.rebound", "a re-bound card front is reported: " + field)
	ck(BOOT_LOG.parse_line("ev=alive t=1 card_face=" + field).get("card_face") == field, "the field survives the heartbeat line format")
	NOTE.face = {"empty": 0, "rebound": 0, "last": ""}

## The award face's portrait node in `cell` (the window's own tree).
func _portrait(window: RefCounted, cell: String) -> Node2D:
	var panel: Node2D = window._locate(window._scene, window._out, cell + "/Panel").get("player", null)
	var located: Dictionary = window._locate(window._scene, window._out, cell + "/Panel")
	if not located.get("ok", false): return null
	var node: Node = located.player.source_nodes.get(located.offset)
	if node == null: return null
	var face: Node = node.get_node_or_null("SourceAwardFace")
	if face == null: return null
	for found: Node in face.find_children("CardSample", "", true, false):
		if found is Node2D and found.has_meta("source_sprite"): return found
	return null

func _drawn(node: Node2D) -> bool:
	if node == null or not node.visible: return false
	var sprite: Variant = node.get_meta("source_sprite")
	return sprite is Sprite2D and (sprite as Sprite2D).texture != null and (sprite as Sprite2D).visible

func _main() -> void:
	root.size = Vector2i(2048, 919)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	if not ck(QA.enter_game(world, "기사"), "real Main enters with the original pack"): return
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._clear_monsters()
	await process_frame
	var hud: Node = world.hud
	var record: Dictionary = {}
	for raw: Variant in hud.catalog_data.get("변신", []):
		if raw is Dictionary and str(raw.get("grade", "")) == "영웅": record = raw; break
	if not ck(not record.is_empty(), "an original 영웅 변신 card"): return
	hud.present_card_reveal("변신", {"ok": true, "results": [record.duplicate(true)], "title": "판도라의 카드 선택 상자"}, false)
	var window: RefCounted = hud.original_main_ui_controller.feature_window("card_gacha_result")
	for i: int in range(90): await process_frame
	if not ck(window != null and window.is_open() and str(window._card_set()[0]) == "Nd_CardSet_One", "the original single-card 뽑기 결과 opens"): return
	var cell: String = "Nd_CardSet_One/Card_00"
	var portrait: Node2D = _portrait(window, cell)
	if not ck(portrait != null and _drawn(portrait), "the built face holds the card's portrait"): return
	# As a build whose original picture was not ready: the slot stays empty.
	(portrait.get_meta("source_sprite") as Sprite2D).texture = null
	window.open_card(0)
	for i: int in range(600):
		await process_frame
		if not window._pending_faces.has(cell): break
	for i: int in range(10): await process_frame
	ck(not window._pending_faces.has(cell), "the reel stopped and the cell settled")
	portrait = _portrait(window, cell)
	face_evidence["drawn"] = _drawn(portrait)
	face_evidence["card_face"] = str(PROBE.alive_fields("").get("card_face", ""))
	ck(_drawn(portrait), "after the reel stops the card front is drawn inside the frame")
	ck(str(face_evidence.card_face).begins_with("1/1."), "the re-bind is in the heartbeat: " + str(face_evidence.card_face))
	window.close()
	world.queue_free()
	await process_frame
