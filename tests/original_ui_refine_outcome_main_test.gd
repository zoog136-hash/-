extends "res://tests/bless_refine523_test.gd"
## Run with the original pack: 질서의 연금 by touches, a refused save, a failure
## and a success with their whole original roulette, and a reload.
## The test supplies fixture inventory and deterministic rolls. Main owns all
## source button routing, transactions, animations and save writes.

const DOUBLE_TAP=preload("res://tests/support/double_tap.gd")
const REFINE := preload("res://scripts/ui/original_ui/source_main_refine_window.gd")
const NAMED := preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const IDENTITY := preload("res://scripts/ui/source523_item_identity.gd")
const IMAGES := preload("res://scripts/ui/source523_image_assets.gd")
const PMA := preload("res://scripts/ui/original_ui/cocos_premultiply_pixels.gd")
const OUTCOME := "UI/Refine/Refine_Roulette.csb"
const ALCHEMY := "Refine_All_Layout/Btn_Alchemy"
const ROULETTE_LABEL: int = 10592
const ROULETTE_CONFIRM: int = 9132

func run() -> void:
	if preload("res://tests/pack_presence.gd").absent(self,"REFINE_OUTCOME_MAIN_RESULT","original 질서의 연금 tables and window"): return
	var archive: String = OS.get_environment("TWILIGHT_REFINE_TEST_DEFINITIONS")
	if archive.is_empty(): archive = OS.get_environment("TWILIGHT_PATCH523_CONTENT")
	check(not archive.is_empty() and not FileAccess.file_exists("user://twilight_v20_save.json"), "owned archive and isolated profile")
	if failures.is_empty():
		root.size = Vector2i(1280,720)
		var world: Node = load("res://Main.tscn").instantiate()
		root.add_child(world)
		world.set_process(false)
		world.save_timer = -100000
		check(QA.enter_game(world, "기사"), "actual Main opens")
		if failures.is_empty():
			world.field_population.set_process(false)
			world.player.set_physics_process(false)
			await process_frame
			await exercise(world, archive)
		world.queue_free()
		await process_frame
	print("REFINE_OUTCOME_MAIN_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func tap(control: Control) -> void:
	for pressed: bool in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 14
		touch.pressed = pressed
		touch.position = control.get_global_transform_with_canvas() * (control.size * 0.5)
		root.push_input(touch, true)

func control_at(scene: Node2D, names: Dictionary, path: String) -> Control:
	var located: Dictionary = NAMED.locate(scene, names, path)
	if not located.get("ok",false): return null
	var node: Node2D = located.player.source_nodes[located.offset]
	return node.get_meta("source_button")._input_area if node.has_meta("source_button") else null

func current_outcome(window: RefCounted) -> Node2D:
	return window.outcome_input_scene() if window.has_method("outcome_input_scene") else null

## 연금 시작 asks with the client's sentence first; `accept` answers it.
func attempt(world: Node, window: RefCounted, accept: bool = true) -> void:
	var before: Array = [FileAccess.get_sha256(world.save_path()), world.gold, world.rng.state]
	await preload("res://tests/support/touch_calm.gd").wait(self)
	var button: Control = control_at(window._scene, window.node_keys(), ALCHEMY)
	check(button != null and button.is_visible_in_tree(), "authored alchemy button is tappable")
	if button != null: tap(button)
	await process_frame
	var dialog: Control = world.hud.get_node_or_null("Root/TwilightConfirmation")
	if not expect(is_instance_valid(dialog), "연금 시작 asks before anything is spent"): return
	check(dialog._pages.size() == 1 and dialog._pages[0] == "연금을 진행하시겠습니까?\n주의! 연금 성공 시 대상 아이템은 사라집니다.", "the client's question on one page: " + str(dialog._pages))
	check(before == [FileAccess.get_sha256(world.save_path()), world.gold, world.rng.state] and current_outcome(window) == null, "the question spends, rolls and saves nothing")
	tap(dialog.confirm_button if accept else dialog.cancel_button)
	await process_frame
	check(not is_instance_valid(world.hud.get_node_or_null("Root/TwilightConfirmation")), "the answer closes the question")
	if not accept: check(before == [FileAccess.get_sha256(world.save_path()), world.gold, world.rng.state] and current_outcome(window) == null, "취소 leaves everything as it was")

func expect(ok: bool, label: String) -> bool:
	check(ok,label)
	return ok

func confirm_outcome(world: Node, window: RefCounted, clip: String) -> void:
	var effect: Node2D = current_outcome(window)
	if not expect(effect != null and window._roulette != null, "committed " + clip + " mounts the authored roulette"): return
	var show: RefCounted = window._roulette
	check(show.phase() == "lead" and not effect.visible, "the material beam (Fx_Start) plays first")
	check(effect.playback_status().source == OUTCOME, "the roulette is the original scene")
	check(effect.get_meta("original_parent_project").offset == 2676, "the result uses the actual placement from Refine_All")
	var checkpoint: String = FileAccess.get_sha256(world.save_path())
	var rng: int = world.rng.state
	var old_scene: Node2D = window._scene
	var underneath: Control = control_at(window._scene, window.node_keys(), ALCHEMY)
	if underneath != null: tap(underneath)
	await process_frame
	check(window.refresh().get("ok",false) and window.open(old_scene.get_parent(), world).get("ok",false) and
		window._scene == old_scene and current_outcome(window) == effect and
		FileAccess.get_sha256(world.save_path()) == checkpoint and world.rng.state == rng, "touch through the result and live refresh cannot replay or drop the outcome")
	var seen: Array = []
	var see := func() -> void:
		var now: String = str(effect.playback_status().clip)
		if effect.visible and (seen.is_empty() or seen[-1] != now): seen.append(now)
	for frame: int in range(4000):
		see.call()
		if show.phase() == "spin": break
		await process_frame
	check(show.phase() == "spin" and effect.playback_status().loop and seen == ["Roulette_Start","Roulette_Loop"], "flash, then the reel turns until a touch: " + str(seen))
	check(underneath != null and not underneath.is_visible_in_tree(), "the previous alchemy button stays hidden below the roulette")
	if clip == "Roulette_Success":
		check(world.hud._notice_fifo.any(func(row: Dictionary) -> bool: return int(row.id) == int(window.last_result.refine.output_item_class_id)), "the acquired line waits for the reel")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	check(current_outcome(window) == effect and show.phase() == "spin", "the phone's back button leaves a playing result alone")
	await create_timer(1.0).timeout
	check(show.phase() == "spin", "it does not stop by itself")
	var icons: int = 0
	for index: int in 6:
		var item: Dictionary = NAMED.locate(effect, show.names, REFINE.ROULETTE_ITEMS+"Item_%d/Common_Slot/Sp_IconSample" % index)
		if item.get("ok",false) and item.player.source_nodes[item.offset].is_visible_in_tree(): icons += 1
	evidence[clip+"_reel_icons"] = icons
	var stopper: Control = control_at(effect, show.names, "Panel_Touch/Bt_Touch")
	if expect(stopper != null and stopper.is_visible_in_tree(), "화면을 터치하세요 takes the touch"): tap(stopper)
	await process_frame
	check(show.phase() == "stop" and effect.playback_status().clip == "Roulette_Stop", "a touch slows the reel down")
	for frame: int in range(8000):
		see.call()
		if show.settled(): break
		await process_frame
	check(show.settled() and seen == ["Roulette_Start","Roulette_Loop","Roulette_Stop",clip,clip+"_Loop"], "the authored clips play in order: " + str(seen))
	var settled_offset: int = 25312 if clip == "Roulette_Success" else 23128
	check(effect.source_nodes.has(settled_offset) and effect.source_nodes[settled_offset].is_visible_in_tree(), "the original result light is visible")
	var slot: Dictionary = effect.project_player([17808])
	var centered: bool = false
	if slot.get("ok",false) and slot.player.source_nodes.has(15012) and effect.source_nodes.has(17640):
		var icon: Node2D = slot.player.source_nodes[15012]
		centered = icon.global_position.distance_to(effect.source_nodes[17640].global_position) < 2.5
	check(centered, "original Item_5 sits in the settled result frame")
	if "--require-result-images" in OS.get_cmdline_user_args():
		check(window.last_result.get("outcome_item_icon",false), "the exact result item art is visible when supplied")
	var label: Node2D = effect.source_nodes[ROULETTE_LABEL].get_meta("source_text")
	var expected: String = REFINE._item_name(int(window.last_result.refine.output_item_class_id)) if clip == "Roulette_Success" else "연금술이 실패하였습니다."
	# The adapted source block is positioned inside the fixed authored
	# node. Assert the drawn line's centre, including its local pen offset.
	var lines: Array = label.line_placements()
	var metrics = preload("res://scripts/ui/original_ui/source_font_metrics.gd")
	var width: float = metrics.width(label.original_font,expected,int(label.original_options.fontSize))
	check(label.is_visible_in_tree() and label.modulate.a > 0.95 and label.original_options.text == expected and
		lines.size()==1 and lines[0].text==expected and width>0.0 and
		is_zero_approx(label.get_parent().position.x + label.position.x + float(lines[0].x) + width * 0.5),
		"the actual result is legible and centered at the authored anchor")
	var old_notice: Dictionary = NAMED.locate(window._scene, window.node_keys(), REFINE.P_ALL+"Label_Notice")
	var controller: Node = world.hud.original_main_ui_controller
	var banner: Variant = controller.get("_system_message_scene")
	check(old_notice.get("ok",false) and not old_notice.player.source_nodes[old_notice.offset].is_visible_in_tree() and
		not world.hud.message_label.visible and (not is_instance_valid(banner) or not banner.is_visible_in_tree()),
		"both the old local notice and the global HUD banner stay behind the modal")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var shown: Image = root.get_texture().get_image()
		effect.hide()
		await RenderingServer.frame_post_draw
		var hidden: Image = root.get_texture().get_image()
		effect.show()
		var changed: int = 0
		for y: int in range(120, min(620, shown.get_height()), 4):
			for x: int in range(290, min(990, shown.get_width()), 4):
				if shown.get_pixel(x,y) != hidden.get_pixel(x,y): changed += 1
		evidence[clip+"_changed_pixel_samples"] = changed
		check(changed > 100, "rendered source result changes real pixels")
	var confirm: Node2D = effect.source_nodes[ROULETTE_CONFIRM]
	check(confirm.is_visible_in_tree(), "the original confirm node becomes visible")
	if confirm.is_visible_in_tree(): tap(confirm.get_meta("source_button")._input_area)
	await process_frame
	var returned: Control = control_at(window._scene, window.node_keys(), ALCHEMY)
	check(current_outcome(window) == null and window.is_open() and returned != null and returned.is_visible_in_tree() and
		FileAccess.get_sha256(world.save_path()) == checkpoint and world.rng.state == rng,
		"original confirmation restores the controls and closes only the presentation")
	await preload("res://tests/support/touch_calm.gd").wait(self)
	# The same saved result once more, skipped by two quick taps where 확인 appears.
	var item: int = int(window.last_result.get("refine",{}).get("output_item_class_id",0))
	check(window._show_outcome(clip == "Roulette_Success",false,item,[item],expected) == clip, "the result shows again")
	effect = current_outcome(window)
	var area: Control = effect.source_nodes[ROULETTE_CONFIRM].get_meta("source_button")._input_area
	var skipped: Dictionary = await DOUBLE_TAP.skip(self,world,window,area.get_global_transform_with_canvas()*(area.size*0.5))
	check(DOUBLE_TAP.good(skipped) and current_outcome(window) == effect and effect.playback_status().clip == clip+"_Loop" and effect.source_nodes[settled_offset].is_visible_in_tree(), "two quick taps bring the settled result and do not press 확인: "+str(skipped))
	await preload("res://tests/support/touch_calm.gd").wait(self)
	tap(area)
	await process_frame
	check(current_outcome(window) == null, "확인 then closes it")

func select_target(window: RefCounted) -> void:
	await preload("res://tests/support/touch_calm.gd").wait(self)
	var button: Control = control_at(window._scene, window.node_keys(), REFINE.P_INV+"ScrollView/Inventory_Slot_Set/Nd_Slot/Slot_1/Btn")
	check(button != null and button.is_visible_in_tree(), "authored inventory slot is visible")
	if button != null: tap(button)
	await process_frame
	check(not window.selected().is_empty(), "authored slot selects the exact owned target")

func request_preview(window: RefCounted) -> void:
	await preload("res://tests/support/touch_calm.gd").wait(self)
	var button: Control = control_at(window._scene, window.node_keys(), REFINE.P_ITEM+"Btn_Material")
	check(button != null and button.is_visible_in_tree(), "the authored results list button is tappable")
	if button != null: tap(button)
	await process_frame

func preview_icon_count(preview: Node2D) -> int:
	var count: int = 0
	for icon: Node in preview.find_children("Sp_IconSample","Node2D",true,false):
		if icon.has_meta("source_sprite") and icon.get_meta("source_sprite").texture != null:
			count += 1
	return count

func exercise_preview(world: Node, window: RefCounted, output: Dictionary) -> void:
	var checkpoint: String = FileAccess.get_sha256(world.save_path())
	var rng: int = world.rng.state
	var balance: int = world.gold
	var powder: int = int(SERVICE.powder_owned(world).total)
	var target: String = window.selected()
	var input: Node2D = window._scene
	await request_preview(window)
	var preview: Node2D = window.modal_input_scene()
	var exact_popup: bool = preview != null and preview.source_member == REFINE.PREVIEW and current_outcome(window) == null
	check(exact_popup,"read-only authored preview is distinct from the committed roulette")
	if not exact_popup: return
	var text: Node2D = preview.source_nodes[3204].get_meta("source_text")
	if target.is_empty():
		check(text.original_options.text == "아이템을 선택해 주세요." and preview_icon_count(preview) == 0,
			"opening before any target shows the original prompt and no stale item")
		var key := InputEventKey.new()
		key.pressed = true
		key.keycode = KEY_ESCAPE
		root.push_input(key,true)
	else:
		var expected: String = "+%d %s %d개" % [int(output.Enchant),REFINE._item_name(int(output.ItemClassID)),int(output.Amount)]
		check(text.is_visible_in_tree() and text.original_options.text == expected,
			"result label uses the current source row's item, enchant and quantity")
		if "--require-result-images" in OS.get_cmdline_user_args():
			var icon: Texture2D = IMAGES.describe_item_class(int(output.ItemClassID)).get("texture")
			var exact_result: bool = false
			if icon != null:
				var source_pixels: Image = icon.get_image().duplicate()
				source_pixels.convert(Image.FORMAT_RGBA8)
				var expected_pixels: PackedByteArray = PMA.convert(source_pixels).get_data()
				for node: Node in preview.find_children("Sp_IconSample","Node2D",true,false):
					var sprite: Sprite2D = node.get_meta("source_sprite") if node.has_meta("source_sprite") else null
					if sprite != null and sprite.texture != null and sprite.texture.get_image().get_data() == expected_pixels:
						exact_result = true
			evidence["preview_original_icons"] = preview_icon_count(preview)
			check(exact_result and evidence.preview_original_icons == 2,
				"both original icons are mounted and the result uses the exact expected ItemClass pixels")
		var alchemy: Control = control_at(input,window.node_keys(),ALCHEMY)
		if alchemy != null: tap(alchemy)
		await process_frame
		check(window.refresh().get("ok",false) and window._scene == input and window.modal_input_scene() == preview,
			"the preview owns pointer routing and survives refresh without restaging the bag")
		tap(preview.source_nodes[692].get_meta("source_button")._input_area)
	await process_frame
	check(window.modal_input_scene() == null and window._scene == input and window.selected() == target and
		world.gold == balance and int(SERVICE.powder_owned(world).total) == powder and
		FileAccess.get_sha256(world.save_path()) == checkpoint and world.rng.state == rng,
		"cancel or confirm closes only the preview with no cost, roll or save")

func exercise(world: Node, archive: String) -> void:
	OS.set_environment("TWILIGHT_PATCH523_CONTENT", archive)
	SOURCE.reset()
	world.skill_awakening = world.SKILL_AWAKENING.new()
	world.skill_awakening.configure(world)
	var source_target: Dictionary = SOURCE.row("RefineItem", 6762)
	check(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA and not source_target.is_empty(), "exact current RefineItem #6762")
	if not failures.is_empty(): return
	var id: int = int(source_target.ItemClassID)
	var level: int = int(source_target.Enchant)
	var entry: Dictionary = RULES.refine_entry(id, level)
	check(entry.get("ok",false), "original RefineInput and RefineOutput resolve")
	if not failures.is_empty(): return
	var output_id: int = int(entry.outputs[0].ItemClassID)
	var powder_id: int = RULES.ADVANCED_BLESS_POWDER_ITEM
	for item_id: int in [id, output_id, powder_id]:
		var record: Dictionary = DROPS.variant_item(DROPS.definition_id(str(item_id)).get("native_record",{}), 1)
		check(not record.is_empty(), "source supplier has fixture ItemClass #%d" % item_id)
		if not record.is_empty(): world.catalog_db["아이템"].append(record)
	if not failures.is_empty(): return
	world._index_catalog_item_sources()
	world.presentation_settings["reduced_motion"] = false
	world.inventory = {}
	world.item_instances = {}
	world.equipped_items = {}
	world.gold = 3 * int(entry.cost) + 123
	var gold_start: int = world.gold
	var amount: int = int(entry.input.MinAmount)
	check(grant(world,[{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":level},
		{"item_class_id":powder_id,"amount":3*amount,"bless_raw":1,"enchant":0}]), "production supplier saves the owned equipment and powder")
	if not failures.is_empty(): return
	var hud: Node = world.hud
	hud.toggle_menu()
	await process_frame
	var tile: Button = hud.menu_page.find_child("MenuTile_refine523", true, false)
	check(tile != null, "the real menu lists 질서의 연금")
	if tile == null: return
	hud.menu_scroll_view.ensure_control_visible(tile)
	await process_frame
	tap(tile)
	await process_frame
	var controller: Node = hud.original_main_ui_controller
	check(is_instance_valid(controller) and controller.refine_window_is_open(), "menu opens the source refine window")
	if not is_instance_valid(controller) or not controller.refine_window_is_open(): return
	var window: RefCounted = controller.refine_window()
	if window.chaos!=null:
		var choice: Node2D=window.chaos.scene
		var order: Control=choice.source_nodes[3352].get_meta("source_button")._input_area
		check(order.is_visible_in_tree(),"order is available in the original alchemy choice")
		tap(order)
		await process_frame
		if window.chaos!=null:
			check(false,"order selection enters the original refine transaction")
			return
	var has_preview_scope: bool = not OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS").is_empty()
	if has_preview_scope: await exercise_preview(world,window,{})
	await select_target(window)
	var target: String = window.selected()
	if target.is_empty(): return
	if has_preview_scope:
		world.gold = 0
		window.refresh()
		check(not window.last_result.quote_ok, "the transaction is unavailable without its fee")
		var refused: Control = control_at(window._scene, window.node_keys(), ALCHEMY)
		if refused != null: tap(refused)
		await process_frame
		check(world.hud.get_node_or_null("Root/TwilightConfirmation") == null and window.last_result.notice_visible, "what cannot run is refused with its reason, not asked about: " + str(window.last_result.notice))
		await exercise_preview(world,window,entry.outputs[0])
		world.gold = gold_start
		window.refresh()
	else:
		var saved_sha: String = FileAccess.get_sha256(world.save_path())
		await request_preview(window)
		check(window.modal_input_scene() == null and str(window.last_result.notice).contains(REFINE._item_name(output_id)) and
			window.last_result.notice_visible and FileAccess.get_sha256(world.save_path()) == saved_sha,
			"older original UI uses its readable notice for the actual result and writes no save")

	var checkpoint: String = FileAccess.get_sha256(world.save_path())
	await attempt(world, window, false)
	# A number still being typed counts when 연금 시작 is tapped.
	window._amount_input()
	window._amount_editor.text = str(int(entry.input.MinAmount) + 1000)
	await process_frame
	await attempt(world, window, false)
	check(window.mode() == "amount:%d" % (int(entry.input.MinAmount) + 1000) and not window._amount_editor.has_focus(), "the typed amount is the one asked about: " + window.mode())
	window._set_mode("min")
	await process_frame
	world.rng.seed = seed_for(int(entry.input.MinProbability), true)
	var rng: int = world.rng.state
	world.equipment_collections.test_save_writer = func(_path: String, _payload: Dictionary) -> Error: return ERR_CANT_CREATE
	await attempt(world, window)
	world.equipment_collections.test_save_writer = Callable()
	check(not window.last_result.refine.get("ok",true) and current_outcome(window) == null and int(SERVICE.powder_owned(world).total) == 3*amount and
		FileAccess.get_sha256(world.save_path()) == checkpoint and world.rng.state == rng and world.gold == gold_start and world.item_instances.has(target),
		"refused write shows no outcome and preserves owned equipment, powder, fee, RNG and disk")

	world.rng.seed = seed_for(int(entry.input.MinProbability), false)
	hud.show_message("이전 안내")
	await attempt(world, window)
	check(window.last_result.refine.get("ok",false) and not window.last_result.refine.get("success",true) and
		world.gold == gold_start - int(entry.cost) and int(SERVICE.powder_owned(world).total) == 2*amount and world.item_instances.has(target),
		"committed failure returns equipment and charges one attempt")
	await confirm_outcome(world, window, "Roulette_Fail")
	world.rng.seed = seed_for(int(entry.input.MinProbability), true)
	await attempt(world, window)
	var outputs: Array = physical_of(world, output_id)
	check(window.last_result.refine.get("success",false) and outputs.size() == 1 and not world.item_instances.has(target) and
		world.gold == gold_start - 2*int(entry.cost) and int(SERVICE.powder_owned(world).total) == amount, "original success produces exactly the owned RefineOutput once")
	await confirm_outcome(world, window, "Roulette_Success")
	if has_preview_scope: await exercise_preview(world,window,{})
	world._load_game(true)
	check(physical_of(world,output_id) == outputs and world.gold == gold_start - 2*int(entry.cost) and int(SERVICE.powder_owned(world).total) == amount,
		"both outcomes and their two debits survive actual reload")

	# Simulate an older pack by hiding only the optional member in this test's
	# parsed manifest, without altering the installed files.
	check(grant(world,[{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":level}]), "third independent attempt has a fresh target")
	window.refresh()
	await select_target(window)
	if window.selected().is_empty(): return
	var held: Variant = window._pack.manifest.scenes.get(OUTCOME)
	window._pack.manifest.scenes.erase(OUTCOME)
	world.rng.seed = seed_for(int(entry.input.MinProbability), false)
	await attempt(world, window)
	window._pack.manifest.scenes[OUTCOME] = held
	var original_notice: Dictionary = NAMED.locate(window._scene, window.node_keys(), REFINE.P_ALL+"Label_Notice")
	check(current_outcome(window) == null and window.last_result.refine.get("ok",false) and
		window.last_result.notice.contains("실패") and world.gold == gold_start - 3*int(entry.cost) and SERVICE.powder_owned(world).total == 0,
		"missing optional effect leaves a usable window and commits only once")
	check(original_notice.get("ok",false) and original_notice.player.playback_status().clip == "Notice_On", "fallback drives the authored readable notice")
	if original_notice.get("ok",false) and original_notice.player.playback_status().clip == "Notice_On":
		original_notice.player.seek_frame(140.0)
		var notice: Node2D = original_notice.player.source_nodes[original_notice.offset].get_meta("source_text")
		check(notice.modulate.a > 0.95 and notice.original_options.text == window.last_result.notice, "actual fallback text reaches its authored opaque frame")
