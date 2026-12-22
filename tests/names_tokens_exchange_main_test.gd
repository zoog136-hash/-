extends SceneTree
## Actual Main at 2000x897 with the original pack, by touch:
## - 변신 파견: the 10-다이아 luck buff could never be paid, because the window had
##   no way to get the expedition's own 로컬다이아 (documented 아데나 exchange)
## - 오림의 증표 from kills stayed a second stack beside the original item
## - the NPC shop listed 다이아 as a nameless cell, and a merchant without goods
##   opened an empty window in silence
## - one character name with 한자 or an emoji removed the original 캐릭터 선택
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const LOBBY = preload("res://scripts/characters/character_lobby.gd")
const STORE = preload("res://scripts/ui/original_ui/source_main_store_window.gd")
const UI_PACK = preload("res://scripts/ui/original_ui/source_pack.gd")
const SCOPE = preload("res://scripts/ui/original_ui/source_lobby_scope.gd")
const SPOT := 274
const LUCK := 84
const TOKEN := "TWILIGHT · 오림의 증표"
var world: Node
var hud: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

class MemoryStore extends RefCounted:
	var names: Array = []
	func open() -> Dictionary:
		var characters: Array[Dictionary] = []
		for index: int in names.size(): characters.append({"id":"c%d" % index, "name":names[index], "class_id":1, "gender_id":1, "level":5})
		return {"ok":true, "characters":characters, "selected":"c0", "legacy":false, "upgrade":false}
	func select_character(_id: String) -> Dictionary: return {"ok":true}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("NAMES_TOKENS_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	var rows: Array = STORE.rows_of({"철":3, "아데나":9, "다이아":500000, "수호석":2}, {})
	check(rows.size() == 1 and str(rows[0]).contains("철"), "the shop's bag lists items, not wallets: " + str(rows))
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		hud = world.hud
		await frames(6)
		if check(QA.enter_game(world), "character ready") and is_instance_valid(hud.original_main_ui_controller):
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			pack_ran = true
			await dispatch()
			await tokens()
			await empty_shop()
		world.queue_free()
		await frames()
		await lobby()
	print("NAMES_TOKENS_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "파견 exchange, 오림의 증표, the empty shop and the lobby names on actual Main")))
	quit(0 if failures.is_empty() else 1)

func buttons(node: Node, method: String, argument: String, out: Array) -> Array:
	if node is CanvasItem and not node.is_visible_in_tree(): return out
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == method and (argument.is_empty() or argument in str(source._activation.get_bound_arguments())) and source._input_available():
			out.append(source._input_area.get_global_transform_with_canvas() * (source._input_area.size * 0.5))
	for child: Node in node.get_children(): buttons(child, method, argument, out)
	return out

func press(method: String, argument: String = "") -> bool:
	var found: Array = buttons(hud, method, argument, [])
	if not check(not found.is_empty(), "%s %s is on the screen (%s)" % [method, argument, hud.message_label.text]): return false
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = found[-1]
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(8)
	return true

func dispatch() -> void:
	world.gold = 1000000000
	world.inventory["다이아"] = 500000
	for id: String in ["source:m508:1:85", "source:m508:1:86", "source:m508:1:18172", "source:m508:1:22364"]:
		world.card_draw_fusion.owned["변신"][id] = true
		world.skill_awakening.progress.cards[id] = {"spell_id":64274, "level":5, "experience":"0"}
	world.mark_ownership_changed()
	hud._navigate("card_fusion")
	await frames(20)
	if not await press("_tab_requested", "dispatch") or not await press("_spot_pressed", str(SPOT)) or not await press("_auto_party") or not await press("_buff_pressed", str(LUCK)): return
	var runtime: Object = world.expedition_local
	var gold: int = world.gold
	if not await press("_start"): return
	check(runtime.diamond_balance() == 0 and world.gold == gold, "nothing is exchanged before the confirmation")
	if not await press("_accept"): return
	evidence["exchange"] = [gold - world.gold, runtime.diamond_balance(), hud.message_label.text]
	check(runtime.diamond_balance() == 10 and gold - world.gold == 10 * int(runtime.rules_view().local_diamond_adena_price), "the confirmation buys the 10 it needs: " + str(evidence.exchange))
	gold = world.gold
	if not await press("_start") or not await press("_accept"): return
	evidence["started"] = [runtime.state.jobs.size(), runtime.diamond_balance(), gold - world.gold, hud.message_label.text]
	check(runtime.state.jobs.size() == 1 and runtime.diamond_balance() == 0 and runtime.state.jobs[0].get("buff_ids") == [LUCK] and world.inventory["다이아"] == 500000, "파견 starts with the luck buff, 다이아 untouched: " + str(evidence.started))
	runtime.state.jobs[0].status = "dead"
	runtime.state.jobs[0].sim.hp = 0
	check(runtime.resurrection_preview(int(runtime.state.jobs[0].id)).get("diamonds_needed") == 50, "파견 부활 names the 50 it lacks: " + str(runtime.resurrection_preview(int(runtime.state.jobs[0].id))))
	runtime.state.jobs.clear()
	hud._close_workspace()
	await frames(4)

func tokens() -> void:
	var service: Object = world.dungeon_play
	service.install_items()
	world.inventory[TOKEN] = 54
	var rewards: Array = service.rules.stage("orim", 2).get("normal_rewards", []).filter(func(reward: Dictionary) -> bool: return int(reward.row.RewardClassID) == 226862)
	if not check(rewards.size() == 1, "the stage rewards 오림의 증표"): return
	var plan: Dictionary = service.reward_plan_original(rewards)
	var amount: int = int(rewards[0].row.Amount)
	var original: Array = plan.inventory.keys().filter(func(name: String) -> bool: return name.contains("오림의 증표") and name != TOKEN)
	evidence["tokens"] = [amount, original, plan.granted]
	if not check(original.size() == 1 and int(plan.inventory[original[0]]) == amount + 54 and not plan.inventory.has(TOKEN), "the drops join the original stack: " + str(evidence.tokens)): return
	plan.erase("ok"); plan.erase("granted"); plan.erase("withheld")
	check(service.commit(service.state.duplicate(true), plan).get("ok", false), "it is saved")
	world._load_game(true)
	check(int(world.inventory.get(original[0], 0)) == amount + 54 and not world.inventory.has(TOKEN), "and it loads")

func empty_shop() -> void:
	hud._close_workspace()
	hud.message_label.text = ""
	hud.open_npc_shop("m523npc:39818")
	await frames(12)
	var store: Object = hud.original_main_ui_controller._store_window
	if check(store != null and store.is_open(), "펌프킨's shop opens"):
		check(store._goods.is_empty() and hud.message_label.text == "판매 중인 상품이 없습니다.", "it says that nothing is sold: %d, %s" % [store._goods.size(), hud.message_label.text])
	hud._close_workspace()
	await frames(4)

## The lobby opens the small scoped cache the world wrote from the full pack.
func lobby_pack() -> bool:
	var dir: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--pack="): dir = argument.trim_prefix("--pack=")
	var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("receipt.json"))) if not dir.is_empty() else null
	if not receipt is Dictionary: return false
	var sha: String = str(receipt.manifest_sha256)
	OS.set_environment("TWILIGHT_SOURCE_UI", dir)
	OS.set_environment("TWILIGHT_SOURCE_UI_SHA256", sha)
	var full := UI_PACK.new()
	return full.open(dir, sha).get("ok", false) and SCOPE.rebuild_from(full).get("ok", false)

func lobby() -> void:
	if not check(lobby_pack(), "the original UI pack (--pack) and its lobby scope open"): return
	for names: Array in [["기사하나"], ["기사하나", "龍王★뷁", "é😀별"]]:
		var shown: Control = LOBBY.new()
		var store := MemoryStore.new()
		store.names = names
		shown.store = store
		root.add_child(shown)
		await frames(6)
		var skin: Variant = shown.original_skin
		check(is_instance_valid(skin) and skin.active() and skin.mode == "roster", "the original 캐릭터 선택 shows " + str(names))
		var drawn: Array = drawn_texts(shown, [])
		evidence["lobby%d" % names.size()] = drawn.filter(func(text: String) -> bool: return text.contains("별") or text.contains("龍") or text == "기사하나")
		if names.size() > 1: check("龍王★뷁" in drawn and "é?별" in drawn, "with their names: " + str(drawn))
		shown.queue_free()
		await frames()

func drawn_texts(node: Node, out: Array) -> Array:
	if node.has_meta("source_text") and is_instance_valid(node.get_meta("source_text")): out.append(str(node.get_meta("source_text").original_options.get("text", "")))
	for child: Node in node.get_children(): drawn_texts(child, out)
	return out
