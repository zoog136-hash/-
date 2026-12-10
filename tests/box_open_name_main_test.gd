extends "res://tests/native_complex_card_boxes_main_test.gd"
## User 2026-12-08 (phone, OTA 523.1335): "상자 열 때 이름 표기가 아예
## 없어짐". Opening "종합 최상급 카드 뽑기팩 선택 상자(기간)" and choosing
## "최상급 변신 뽑기팩" drew the name on the window's own 선택한 보상 line
## (Nd_Amount/Label_Num) and again as the HUD notice (MessBoxHUDBot), which
## lay over the window's 취소 / 보상 받기 buttons; and an opened box (normal
## or selection) only said "상자 보상을 지급했습니다" without naming what it
## gave.
## Real Main with the original 523 pack, real bag touches, a real row touch
## and the real 보상 받기 touch:
##  - the chosen name is on the visible Nd_Amount/Label_Num and no visible
##    HUD notice overlaps 취소 / 보상 받기 while the window is open;
##  - the claimed selection box and an opened normal box name their reward in
##    the original acquisition notice (UITextData_Korean 16771/16781), drawn
##    by the visible original system-message text.
## Needs:  -- --source523-pack=<dir>  [--shot=<dir>]  (SKIPPED without it)
## The reported box #361142 ("[BM][선택상자][260624] 종합 최상급 카드 뽑기팩
## 선택 상자(기간) - 27/02/24 삭제" in the original ItemClass.Name) is a deleted
## event item: removed_items523 (deleted_event group, 사용자 결정 2026-12-08,
## docs/ITEMS523_REMOVAL.md) refuses every grant ("사용할 수 없는 물품입니다."),
## so it can no longer be issued (CI run 48417219584: "issue exact physical
## stack #361142"). #181083 "[BM][시즌패스][210331] 최상급 카드 뽑기팩 선택 상자"
## is the same original kind and still in the game: ItemCategory 10381
## (SelectReward), ItemBonus SelectRewardClassID -> Reward 147443 ->
## SelectReward 1603 (SelectMaxCount 1) whose SelectRewardEntity rows give
## 181043 "최상급 변신 뽑기팩(기간)" and 181063 "최상급 마법인형 뽑기팩(기간)",
## the same "(기간)" pack names #361142 offered. Its DeleteTime bonus
## (2021052605) has passed, so it opens under the game's default offline
## rotation of ended dates (patch523_monster_drops.rotate_ended_dates = true).
const SELECT_BOX := 181083
const SELECT_NAME := "최상급 카드 뽑기팩 선택 상자"
const CHOICE := "최상급 변신 뽑기팩"
## Its row: SelectRewardEntity of SelectReward 1603 -> Reward RewardClassID
## 181043 (IdentifiedDescID text "최상급 변신 뽑기팩(기간)").
const CHOICE_ID := 181043
## 룸티스의 붉은빛 귀걸이 상자: a guaranteed bag (the earring and 8 scrolls).
const NORMAL_BOX := 2351
const NORMAL_REWARD := "룸티스의 붉은빛 귀걸이"
const MARKER := "BOX_OPEN_NAME_RESULT"
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
var shot: String = ""
var evidence: Dictionary = {}

func run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shot="): shot = a.trim_prefix("--shot=")
	if not SRC.identity().get("source_sha256") == SRC.SOURCE_SHA or not IMG.selection_status().get("ready", false):
		print(MARKER, " ", JSON.stringify(PRESENCE.skipped({"checks": 0, "failures": []}, false, "private 523 definitions and image pack not configured")))
		quit(0)
		return
	if ck(not FileAccess.file_exists("user://twilight_v20_save.json"), "disposable Main profile"):
		root.size = Vector2i(2048, 919)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		world.set_process(false)
		world.save_timer = -100000
		if ck(QA.enter_game(world, "기사"), "real Main enters normally with the original pack"):
			world.field_population.set_process(false)
			world.player.set_physics_process(false)
			world._clear_monsters()
			world._clear_drops()
			world.level = 85
			await process_frame
			DROP.rotate_ended_dates = true
			await _selection_case()
			await _normal_case()
		world.queue_free()
		await process_frame
		await process_frame
	print(MARKER, " ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence}))
	quit(0 if failures.is_empty() else 1)

func _controller() -> Object:
	return world.hud.original_main_ui_controller

## The visible original system-message text: {text, rect (canvas)} or {}.
func _notice() -> Dictionary:
	var scene: Variant = _controller()._system_message_scene
	if not is_instance_valid(scene) or not (scene as CanvasItem).is_visible_in_tree(): return {}
	var found: Array = []
	_texts(scene, found)
	for node: Node2D in found:
		var lines: PackedStringArray = node.source_lines
		if "".join(lines).strip_edges().is_empty(): continue
		return {"text": "\n".join(lines), "rect": _text_rect(node)}
	return {}

func _texts(node: Node, out: Array) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible: return
	if node.get("original_options") is Dictionary and node.get("original_font") != null: out.append(node)
	for child: Node in node.get_children(): _texts(child, out)

## Where a source_text node draws its lines (its _draw layout), in canvas space.
func _text_rect(node: Node2D) -> Rect2:
	var options: Dictionary = node.original_options
	var font: FontFile = node.original_font
	var size: int = int(options.fontSize)
	var box: Vector2 = node.original_size
	var width: float = 0.0
	for line: String in node.source_lines: width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var height: float = font.get_height(size) * node.source_lines.size()
	var x: float = (box.x - width) / 2.0 if int(options.hAlignment) == 1 else (box.x - width if int(options.hAlignment) == 2 else 0.0)
	var y: float = -box.y + ((box.y - height) / 2.0 if int(options.vAlignment) == 1 else (box.y - height if int(options.vAlignment) == 2 else 0.0))
	return node.get_global_transform_with_canvas() * Rect2(x, y, width, height)

func _control_rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func _label_num(model: RefCounted, member: String = "Nd_Amount/Label_Num") -> Node2D:
	var found: Dictionary = model._locate(model.input_scene(), model._out, model.P + member)
	var base: Node = found.player.source_nodes.get(found.offset) if found.get("ok", false) else null
	if not is_instance_valid(base): return null
	var texts: Array = []
	_texts(base, texts)
	return texts[0] if texts.size() == 1 else null

func _save_shot(name: String) -> void:
	if shot.is_empty(): return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(shot)
	root.get_texture().get_image().save_png(shot.path_join(name))

func _selection_case() -> void:
	var record: Dictionary = world.source_item_definition(SELECT_BOX).get("native_record", {})
	if not ck(str(record.get("name", "")).contains(SELECT_NAME), "pack ItemClass #%d is %s: %s" % [SELECT_BOX, SELECT_NAME, record.get("name", "")]): return
	if not _issue(SELECT_BOX, 1): return
	var dialog: Control = await _open(SELECT_BOX)
	if dialog == null: return
	var model: RefCounted = _model()
	var index: int = -1
	for i: int in range(model._rows.size()):
		if int(model._rows[i].get("item_class_id", 0)) == CHOICE_ID: index = i; break
	if not ck(index >= 0, "the box offers %s: %s" % [CHOICE, str(model._rows.map(func(row: Dictionary) -> String: return str(row.get("name", ""))))]): return
	# Whatever the bag touch left in the notice is gone before the row touch.
	world.hud.show_message("")
	await process_frame
	if not _pick(int(model._rows[index].entity_id)): return
	for i: int in range(4): await process_frame
	var name: String = model.reward_name(model._rows[index])
	var original: String = IDENTITY.original_name(int(model._rows[index].get("item_class_id", 0)))
	ck(original.begins_with(CHOICE), "the chosen row is ItemClass %s: %s" % [CHOICE, original])
	var label: Node2D = _label_num(model)
	ck(is_instance_valid(label) and label.is_visible_in_tree() and str(label.original_options.get("text", "")) == name,
		"the original Nd_Amount/Label_Num shows the chosen %s" % name)
	# The original window's own title (Bg/Label_Title) names the opened box.
	var title: Node2D = _label_num(model, "Bg/Label_Title")
	var title_text: String = str(title.original_options.get("text", "")) if is_instance_valid(title) else ""
	evidence["title"] = title_text
	ck(is_instance_valid(title) and title.is_visible_in_tree() and title_text.contains(SELECT_NAME),
		"the original Bg/Label_Title names the opened box: %s" % title_text)
	var notice: Dictionary = _notice()
	var overlaps: Array = []
	for button: String in ["Btn_Cancel", "Btn_OK"]:
		var control: Control = native_btn(model, button)
		if not ck(is_instance_valid(control), "original %s touch control" % button): continue
		if not notice.is_empty() and (notice.rect as Rect2).intersects(_control_rect(control)): overlaps.append(button)
	evidence["chosen"] = {"name": name, "notice": notice.get("text", ""), "notice_rect": str(notice.get("rect", "")), "overlaps": overlaps}
	ck(overlaps.is_empty(), "no HUD notice lies over 취소 / 보상 받기 while the window is open: %s over %s" % [notice.get("text", ""), overlaps])
	await _save_shot("select_chosen.png")
	await _press("Btn_OK")
	for i: int in range(4): await process_frame
	ck(not model.is_open() and _amount(SELECT_BOX) == 0, "the real 보상 받기 touch claims the chosen reward and closes the window")
	_expect_named("획득하였습니다.", CHOICE, "selection box claim")
	# The granted original name "최상급 변신 뽑기팩(기간)" takes 을 (뽑기팩), not 를 (")").
	var text: String = world.hud.message_label.text
	ck(text.begins_with(CHOICE) and text.ends_with("을 획득하였습니다."), "the acquisition particle follows 뽑기팩: %s" % text)
	await _save_shot("select_claimed.png")

func _normal_case() -> void:
	var record: Dictionary = world.source_item_definition(NORMAL_BOX).get("native_record", {})
	if not ck(str(record.get("name", "")).contains(NORMAL_REWARD + " 상자"), "pack ItemClass #%d is %s 상자: %s" % [NORMAL_BOX, NORMAL_REWARD, record.get("name", "")]): return
	if not _issue(NORMAL_BOX, 1): return
	world.hud.show_message("")
	# The bag lays out the issued slot (and the claimed pack) first.
	world.hud.refresh_inventory(world.inventory)
	for i: int in range(4): await process_frame
	await _bag_action(NORMAL_BOX)
	for i: int in range(4): await process_frame
	ck(_amount(NORMAL_BOX) == 0, "the real bag touch opens the normal box")
	_expect_named(NORMAL_REWARD, NORMAL_REWARD, "normal box open")
	await _save_shot("normal_opened.png")

## The HUD notice text names `name` and the visible original system-message
## text draws it.
func _expect_named(expected: String, name: String, label: String) -> void:
	var text: String = world.hud.message_label.text
	var notice: Dictionary = _notice()
	evidence[label] = {"message": text, "notice": notice.get("text", "")}
	ck(text.contains(expected) and text.contains(name), "%s names its reward in the notice: %s" % [label, text])
	ck(str(notice.get("text", "")).contains(name), "%s: the visible original system message draws %s: %s" % [label, name, notice.get("text", "")])
