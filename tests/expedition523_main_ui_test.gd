extends SceneTree

const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
var failures: Array[String] = []
var checks: int = 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("EXPEDITION_UI_FAIL: ", label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene := load("res://Main.tscn") as PackedScene
	check(scene != null, "actual Main scene")
	if scene == null:
		quit(1)
		return
	var world := scene.instantiate() as TwilightWorld
	root.add_child(world)
	check(QA.enter_game(world), "actual class confirmation")
	world.process_mode = Node.PROCESS_MODE_DISABLED
	world.save_timer = -100000.0
	var identity := ""
	# Skill awakening definitions come only from the user's owned current523 ZIP.
	# Without it (CI), use a real source card without awakening progress; the
	# expedition checks below are unchanged.
	var awakening_definitions: bool = not DEFINITIONS.not_installed()
	for card: Dictionary in world.catalog_db.get("마법인형", []):
		var id := world.CARD_DRAW_FUSION.card_id(card)
		var candidates: Array = world.skill_awakening.core.candidates(id)
		if card.get("source") == "lineagem_base508" and card.get("grade") == "희귀" and (not awakening_definitions or not candidates.is_empty()):
			identity = id
			world.card_draw_fusion.owned["마법인형"][id] = true
			if awakening_definitions:
				world.skill_awakening.progress.cards[id] = {"spell_id": int(candidates[0].spell_id), "level": 5, "experience": "0"}
			break
	if awakening_definitions:
		check(not identity.is_empty(), "real source card and skill save identity")
	else:
		# Current cards come only from the owned ZIP; absence must stay empty
		# rather than substituting another card registry. Not counted as a pass.
		print("VALIDATION_SCOPE current523 definitions not installed: no source card identity; card-dependent expedition paths need the owned ZIP")
		check(world.catalog_db.get("마법인형", []).is_empty() and identity.is_empty(), "absent current523 install exposes no substitute card identity")
	world.gold = 200000
	check(world._save_game(true) == OK, "baseline save through production writer")
	var path := world.save_path()
	var baseline := FileAccess.get_sha256(path)
	var before := JSON.stringify([world.gold, world.inventory, world.item_instances, world.equipped_catalog, world.card_draw_fusion.export_state(), world.skill_awakening.export_state(), world.equipment_collections.export_state(), world.rng.state])
	var expected_source := false
	var capture := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--expedition523-pack="): expected_source = true
		if argument.begins_with("--expedition523-capture="): capture = argument.trim_prefix("--expedition523-capture=")
	# Without an explicit --expedition523-pack the catalog reads the installed
	# original 523 definitions (--source523-pack): that is a present source too.
	if awakening_definitions: expected_source = true
	var catalog: RefCounted = world.get_expedition_catalog()
	check(catalog.ready() == expected_source, "explicit private pack presence")
	if expected_source:
		var original_equipped: Dictionary = world.equipped_catalog.duplicate(true)
		for candidate: Dictionary in world.catalog_db.get("마법인형", []):
			if world.CARD_DRAW_FUSION.card_id(candidate) == identity:
				world.equipped_catalog["마법인형"] = candidate.duplicate(true)
		check(not world.expedition_local.prepare(1, [identity]).ok, "source help rejects currently summoned primary card")
		world.equipped_catalog = original_equipped
		var secondary_field := "native_subslot_identity"
		var had_secondary: bool = world.option_awakening.progress.has(secondary_field)
		var old_secondary: Variant = world.option_awakening.progress.get(secondary_field)
		world.option_awakening.progress[secondary_field] = identity
		check(not world.expedition_local.prepare(1, [identity]).ok, "current additional summon also prevents departure")
		if had_secondary: world.option_awakening.progress[secondary_field] = old_secondary
		else: world.option_awakening.progress.erase(secondary_field)
	await process_frame
	await process_frame
	world.hud.toggle_menu()
	var tile: Button = world.hud.workspace.find_child("MenuTile_expedition", true, false)
	var controller: Node = world.hud.original_main_ui_controller
	var ui_ready: bool = is_instance_valid(controller) and controller.feature_window_available("doll_explore")
	world.hud.message_label.text = ""
	if is_instance_valid(controller):
		# Original menu: no tile; 마법인형 > 탐험 opens it (renewal_hud.ORIGINAL_ROUTE_TILES).
		check(tile == null, "the original menu has no 인형 탐험 tile beside 마법인형 > 탐험")
		world.hud._navigate("마법인형")
		var explore: Variant = controller._change_window._scene.source_nodes.get(preload("res://scripts/ui/original_ui/source_main_change_window.gd").EXPLORE_OFF) if controller.change_window_is_open() else null
		check(explore != null, "the 마법인형 window shows its 탐험 tab")
		if explore != null:
			explore.get_meta("source_button")._dispatch_activation()
	else:
		check(tile != null and tile.is_visible_in_tree(), "actual menu contains expedition tile")
		if tile != null:
			tile.pressed.emit()
	if ui_ready and catalog.ready():
		check(world.hud.active_section == "doll_explore" and controller.feature_window_is_open("doll_explore"), "menu opens the real original doll exploration window")
	else:
		var expected_refusal: String = "마법인형 탐험 원본 데이터가 없습니다." if ui_ready else "마법인형 탐험 원본 화면 리소스가 없습니다."
		var kept: bool = (world.hud.active_section == "menu" and world.hud.workspace.visible) or (is_instance_valid(controller) and world.hud.active_section == "마법인형" and controller.change_window_is_open())
		check(kept and world.hud.message_label.text == expected_refusal, "missing original explains why and keeps the screen it was opened from")
	check(world.hud.workspace.find_child("ExpeditionSourceView", true, false) == null, "doll menu never substitutes the combined expedition view")
	# The existing combined view still owns card dispatch's fallback route.
	# Reach it explicitly to retain all eligibility, cost and persistence checks
	# below; it is deliberately not the doll exploration menu's destination.
	world.hud.open_expedition()
	check(world.hud.active_section == "expedition", "explicit combined expedition route opens its own workspace")
	var view: Control = world.hud.workspace.find_child("ExpeditionSourceView", true, false)
	check(view != null and view.is_visible_in_tree(), "combined expedition view mounted for its existing owner checks")
	if view != null and expected_source:
		check(view.spot_picker.item_count == 29, "all original523 locations selectable")
		check(view.group_picker.item_count == 10, "reward groups displayed independently")
		check(view.start_button.disabled, "UI blocks unconfirmed execution")
		var selected := -1
		for index in range(view.card_picker.item_count):
			if view.card_picker.get_item_metadata(index).identity == identity: selected = index
		check(selected >= 0, "actual owned source card shown")
		if selected >= 0:
			view.card_picker.select(selected)
			view.card_picker.multi_selected.emit(selected, true)
			check(view.state_label.text.contains("정적 조건: 충족"), "selection updates eligibility result")
		check(view.details.text.contains("완주 상자") and view.details.text.contains("이벤트 보상 후보"), "UI separates completion from event rewards")
		var previous: String = view.details.text
		view.group_picker.select(1)
		view.group_picker.item_selected.emit(1)
		check(view.details.text != previous, "changing reward group updates displayed rows")
		view.spot_picker.select(view.spot_picker.get_item_index(223))
		view.spot_picker.item_selected.emit(view.spot_picker.selected)
		check(view.details.text.contains("이벤트 보상 풀이 없습니다"), "mythical-only location preserves missing low-grade pool")
		check(not world.inspect_expedition(223, [identity]).static_conditions_met, "actual Main minimum-grade gate")
		view.spot_picker.select(0)
		view.spot_picker.item_selected.emit(0)
		if not capture.is_empty():
			for size in [Vector2i(1280, 720), Vector2i(960, 540)]:
				root.size = size
				world.hud._fit_hud()
				await process_frame
				await process_frame
				await RenderingServer.frame_post_draw
				check(view.start_button.is_visible_in_tree() and view.start_button.get_global_rect().end.y <= root.size.y, "visible controls at " + str(size))
				preload("res://scripts/ui/screen_capture.gd").save_screen(root, capture+"-%dx%d.png" % [size.x, size.y])
	check(JSON.stringify([world.gold, world.inventory, world.item_instances, world.equipped_catalog, world.card_draw_fusion.export_state(), world.skill_awakening.export_state(), world.equipment_collections.export_state(), world.rng.state]) == before, "UI and requests preserve progression currencies cards and RNG")
	check(FileAccess.get_sha256(path) == baseline, "original saved bytes unchanged")
	if expected_source:
		world.equipment_collections.save_blocked = true
		check(not world.request_expedition_start(1, [identity]).ok, "failed production save rejects start")
		check(world.gold == 200000 and world.expedition_local.state.jobs.is_empty(), "failed start preserves gold jobs and attempts")
		world.equipment_collections.save_blocked = false
		var selected := -1
		for index in range(view.card_picker.item_count):
			if view.card_picker.get_item_metadata(index).identity == identity: selected = index
		view.card_picker.select(selected)
		view.card_picker.multi_selected.emit(selected, true)
		check(not view.start_button.disabled, "supported source card can actually depart")
		view.start_button.pressed.emit()
		var confirmation: Control = world.hud.get_node("Root").get_node_or_null("TwilightConfirmation")
		check(confirmation != null and confirmation.is_visible_in_tree(), "real cost and settlement limitation confirmation")
		if confirmation != null:
			if confirmation.get_script() == preload("res://scripts/ui/original_ui/source_main_awakening_review.gd"):
				# This fixture freezes the entire world. Drive each original
				# page, including the same final callback as the touch path.
				var pages: int = confirmation._pages.size()
				for page: int in pages:
					check(confirmation._page == page and confirmation.confirm_button.is_visible_in_tree(), "original confirmation page")
					check(world.gold == 200000 and world.expedition_local.state.jobs.is_empty(), "no charge before final page")
					check(confirmation._accept().ok, "advance original confirmation")
			else:
				(confirmation.find_child("ConfirmTransaction", true, false) as Button).pressed.emit()
		check(world.gold == 190000 and world.expedition_local.state.jobs.size() == 1, "UI departure debits exact source10000 and persists one job")
		var equip_before: String = JSON.stringify(world.equipped_catalog)
		for candidate: Dictionary in world.catalog_db.get("마법인형", []):
			if world.CARD_DRAW_FUSION.card_id(candidate) == identity: world._equip_catalog("마법인형", candidate)
		check(JSON.stringify(world.equipped_catalog) == equip_before, "reserved expedition card cannot be summoned again")
		var subslot_before: String = JSON.stringify(world.option_awakening.progress)
		world._on_secondary_doll_requested(identity)
		check(JSON.stringify(world.option_awakening.progress) == subslot_before, "reserved expedition card cannot enter additional slot")
		check(FileAccess.get_sha256(path+".pre-expedition523-"+baseline) == baseline, "first departure preserves original bytes in SHA backup")
		var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		check(saved.gold == 190000 and saved.expedition523_local.jobs[0].remaining == 28800, "cost and source8hour state saved atomically")
		if not capture.is_empty():
			view._render()
			await process_frame
			await RenderingServer.frame_post_draw
			preload("res://scripts/ui/screen_capture.gd").save_screen(root, capture+"-started.png")
		check(not world.request_expedition_start(1, [identity]).ok and world.gold == 190000, "duplicate departure cannot debit twice")
		# Deterministic test policy exercises completion; production defaults stay intact.
		for event_type in world.expedition_local.state.jobs[0].sim.policy.normal_event_weights:
			world.expedition_local.state.jobs[0].sim.policy.normal_event_weights[event_type] = 1 if event_type == "71" else 0
		var loot_before: String = JSON.stringify([world.inventory, world.item_instances, world.rng.state])
		world.expedition_local.advance(120)
		check(world.expedition_local.state.jobs[0].remaining == 28680, "local connected-time counter advances")
		check(world._save_game(true) == OK, "progress checkpoint saves")
		world._load_game(true)
		world.process_mode = Node.PROCESS_MODE_DISABLED
		check(not world.expedition_local.save_blocked, "paid expedition checkpoint validates on real JSON reload: " + world.expedition_local.validate(JSON.parse_string(FileAccess.get_file_as_string(path)).expedition523_local))
		check(world.expedition_local.state.jobs[0].remaining == 28680 and world.gold == 190000, "actual reload preserves job time and paid gold")
		# Main reload also rebuilds actors; isolate the expedition counter's own
		# inventory/RNG effects from that unrelated production load path.
		loot_before = JSON.stringify([world.inventory, world.item_instances, world.rng.state])
		world.expedition_local.advance(28800)
		check(world.expedition_local.state.jobs[0].status == "completed" and world.expedition_local.state.jobs[0].remaining == 0, "surviving local estimate reaches actual completion")
		check(JSON.stringify([world.inventory, world.item_instances, world.rng.state]) == loot_before, "completion alone does not grant items or change combat RNG")
		check(world._save_game(true) == OK, "pending settlement persists")
		var settlement_before: String = JSON.stringify([world.expedition_local.export_state(), world.inventory, world.item_instances, world.gold, world.rng.state])
		var settlement_hash: String = FileAccess.get_sha256(path)
		var job_id: int = int(world.expedition_local.state.jobs[0].id)
		var contract: Dictionary = world.expedition_local.settlement_view(job_id)
		check(contract.ok and contract.claimable and int(contract.reward.ID) == 136194 and int(contract.item.ID) == 166594, "completed job binds its exact original completion box")
		var original_reward: Variant = world.expedition_local.state.jobs[0].completion_reward_id
		world.expedition_local.state.jobs[0].completion_reward_id = int(original_reward)+1
		check(not world.expedition_local.settlement_view(job_id).ok, "forged completion reference rejected")
		world.expedition_local.state.jobs[0].completion_reward_id = original_reward
		view._refresh_jobs()
		(view.find_child("ExpeditionSettlementInspect", true, false) as Button).pressed.emit()
		check(view.details.text.contains("탐험 기록") and view.details.text.contains("개봉") and view.details.text.contains("AbleMultiple"), "actual UI shows pending settlement route and opening boundary")
		world.expedition_local.settlement_view(job_id)
		check(JSON.stringify([world.expedition_local.export_state(), world.inventory, world.item_instances, world.gold, world.rng.state]) == settlement_before and FileAccess.get_sha256(path) == settlement_hash, "repeated settlement inspection cannot duplicate rewards or advance RNG/save")
		if not capture.is_empty():
			view._show_settlement()
			await process_frame
			await RenderingServer.frame_post_draw
			preload("res://scripts/ui/screen_capture.gd").save_screen(root, capture+"-completed.png")
		var good_bytes := FileAccess.get_file_as_bytes(path)
		var corrupt: Dictionary = JSON.parse_string(good_bytes.get_string_from_utf8())
		corrupt.expedition523_local.jobs[0].remaining = -1
		check(preload("res://scripts/skills/save_writer.gd").write(path, corrupt) == OK, "malformed-state fixture uses atomic writer")
		var corrupt_hash := FileAccess.get_sha256(path)
		world.gold = 123
		world._load_game(true)
		check(world.expedition_local.save_blocked and world.gold == 123, "malformed expedition rejects before player mutation")
		check(world._save_game(true) != OK and FileAccess.get_sha256(path) == corrupt_hash, "malformed source save remains protected")
		var restore_file := FileAccess.open(path, FileAccess.WRITE)
		restore_file.store_buffer(good_bytes)
		restore_file.close()
		world._load_game(true)
		check(not world.expedition_local.save_blocked and world.gold == 190000, "valid restore clears protection without losing paid progress")
		baseline = FileAccess.get_sha256(path)
	else:
		check(not world.request_expedition_start(1, [identity]).ok, "missing pack cannot depart")
	world._load_game(true)
	check(FileAccess.get_sha256(path) == baseline, "reload preserves saved bytes")
	print("EXPEDITION523_MAIN_UI_RESULT " + JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "source_installed": catalog.ready(), "capture_requested": not capture.is_empty()}, awakening_definitions, "card-dependent expedition paths with a real source card")))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
