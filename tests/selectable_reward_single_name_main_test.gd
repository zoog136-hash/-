extends "res://tests/native_complex_card_boxes_main_test.gd"
## User 2026-12-08 (phone, OTA 523.1316): opening "종합 최상급 카드 뽑기팩
## 선택 상자(기간)" and choosing a reward showed the chosen name
## ("최상급 변신 뽑기팩 ×1") twice in the original 선택 보상 window
## (RewardSelectBoxScene / Common_Reward_SelectBox): once above the slot row
## and once on the 선택한 보상 line. The original names the chosen reward only
## on its own Nd_Amount/Label_Num node, so the window must show it once.
## Real Main with the original 523 pack, the real bag touch and a real row
## touch. Needs:  -- --source523-pack=<dir>  [--shot=<png>]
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
const BOX_ID := 181083
const BOX_NAME := "최상급 카드 뽑기팩 선택 상자"
const MARKER := "SELECTABLE_REWARD_SINGLE_NAME_RESULT"
var shot: String = ""
var shown: Dictionary = {}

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
			await _case()
		world.queue_free()
		await process_frame
		await process_frame
	print(MARKER, " ", JSON.stringify({"checks": checks, "failures": failures, "shown": shown}))
	quit(0 if failures.is_empty() else 1)

## Every drawn original text node of the open window showing `text`.
func _drawn(node: Node, text: String, out: Array) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible: return
	if node.get("original_options") is Dictionary and node.get("original_font") != null:
		if str(node.original_options.get("text", "")) == text: out.append(str(node.get_path()) if node.is_inside_tree() else str(node.name))
	for child: Node in node.get_children(): _drawn(child, text, out)

func _case() -> void:
	var record: Dictionary = world.source_item_definition(BOX_ID).get("native_record", {})
	if not ck(str(record.get("name", "")).contains(BOX_NAME), "pack ItemClass #%d is %s: %s" % [BOX_ID, BOX_NAME, record.get("name", "")]): return
	DROP.rotate_ended_dates = true
	if not _issue(BOX_ID, 1): return
	var dialog: Control = await _open(BOX_ID)
	if dialog == null: return
	var model: RefCounted = _model()
	var index: int = -1
	for i: int in range(model._rows.size()):
		# SelectReward 1603 row of 181043 "최상급 변신 뽑기팩(기간)".
		if int(model._rows[i].get("item_class_id", 0)) == 181043: index = i; break
	if index < 0: index = 0
	if not _pick(int(model._rows[index].entity_id)): return
	await process_frame
	await process_frame
	var name: String = model.reward_name(model._rows[index])
	var drawn: Array = []
	_drawn(model.input_scene(), name, drawn)
	shown = {"name": name, "nodes": drawn}
	ck(drawn.size() == 1, "chosen reward name %s drawn exactly once in the window (%d): %s" % [name, drawn.size(), drawn])
	ck(drawn.size() == 1 and str(drawn[0]).contains("/Nd_Amount/SourceContentOrigin/Label_Num/"), "the original Nd_Amount/Label_Num names the chosen reward")
	if not shot.is_empty():
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(shot.get_base_dir())
		root.get_texture().get_image().save_png(shot)
	await _press("Btn_Cancel")
