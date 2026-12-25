extends SceneTree
## User report 2026-11-22: a 뽑기팩 used from the bag showed the 뽑기 결과 grid
## already face up, under the bag (still open) and the grant toast. As the
## original 523 client, on the actual Main:
## - the bag (two taps on the slot: 사용) closes when the original 카드 뽑기
##   window (BMShop/BM_Gacha) opens over it;
## - the cards are dealt face down: the category's card back
##   (Change_Fusion_Card Fx_Start_Change / _Doll / _HolyStuff, the client's
##   Img_Card_Back_*), the face (Panel) hidden;
## - a tap on a card turns it (Card_Back off, face and name shown), 영웅 이상
##   with the original grade light; 모두 확인 turns the rest; then the
##   full-screen tap closes;
## - no toast lies over the window while it is open (the line stays in the
##   log);
## - every 변신 / 마법인형 / 성물 draw pack and the shop draw reveal take the
##   same window.
## Without the original files: the window's open/turn rules and the HUD's
## toast hold on the actual Main HUD. user:// is put back at the end.
## Captures with -- --capture-dir=<dir> (rendering run).
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_card_gacha_window.gd")
const GRADE_FX = preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const SLOTS = preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var capture_dir: String = ""

class OverlayProbe extends Node:
	var key: String
	var args: Array
	var bag_open: bool = true

	func feature_window_available(_key: String) -> bool:
		return true

	func inventory_is_open() -> bool:
		return bag_open

	func close_inventory() -> void:
		bag_open = false

	func try_open_overlay_window(window: String, values: Array) -> Dictionary:
		key = window
		args = values
		return {"handled": true}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("CARD_GACHA_FLIP_FAIL: ",label)
	return condition

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="): capture_dir = arg.trim_prefix("--capture-dir=")
	call_deferred("run")

func frames(count: int = 6) -> void:
	for frame: int in range(count): await process_frame

# Hitch samples rotate every frame. Accumulate only the synchronous
# deltas of real input, before tap() advances the presentation frames.
var reveal_totals := {"card.ticket_reveal_setup":0, "card.skill_reveal_setup":0}

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	var previous := {}
	for span: String in reveal_totals: previous[span] = _frame_calls(span)
	root.push_input(event,true)
	for span: String in reveal_totals:
		reveal_totals[span] += _frame_calls(span) - int(previous[span])

func tap(at: Vector2) -> void:
	touch(at,true); await process_frame
	touch(at,false); await frames(6)

func capture(label: String) -> void:
	if capture_dir.is_empty(): return
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(capture_dir)
	root.get_texture().get_image().save_png(capture_dir.path_join(label+".png"))

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full,FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

static func cards(count: int, grade: String = "희귀") -> Array:
	var rows: Array = []
	for index: int in count: rows.append({"name":"카드 %d" % index,"grade":grade})
	return rows

static func constant(name: String, fallback: Variant = null) -> Variant:
	var script: Script = WINDOW
	return script.get_script_constant_map().get(name,fallback)

## Window rules without the original files.
func rules() -> void:
	var window = WINDOW.new()
	if not check(window.has_method("open_card") and window.has_method("page_open"), "the window opens cards one by one"): return
	window.results = cards(12)
	window.opened.resize(12)
	check(not window.page_open() and window.pages() == 2, "the cards start closed")
	check(window.open_card(3).get("opened",false) and window.is_opened(3) and not window.is_opened(2), "a tap opens only that card")
	check(not window.open_card(3).get("opened",true), "an open card stays open")
	check(not window.open_card(11).get("ok",true), "a card of another page is not opened")
	var closed: Array = []
	window.on_closed = func() -> void: closed.append(true)
	window._next()
	check(window.page == 0 and window.page_open(), "the full-screen tap opens the closed cards of the page first")
	window._next()
	check(window.page == 1 and not window.page_open(), "then turns the page (its cards closed)")
	var shared: Dictionary=window._reel_data
	check(int(window.open_all().get("opened",0)) == 2 and window.page_open(), "모두 확인 opens the rest of the page")
	check(not shared.has("portraits") and not shared.has("skill_icons"),"the reveal releases candidate portraits and skill icons before the next frame")
	window._next()
	check(closed == [true], "the last tap closes and releases the reveal")
	check(window.has_method("back_clip") and window.call("back_clip","변신") == "Fx_Start_Change" and window.call("back_clip","마법인형") == "Fx_Start_Doll" and window.call("back_clip","성물") == "Fx_Start_HolyStuff", "the card back clip of each category")
	check(constant("DEAL") == {"Nd_CardSet_One":"CardSet_One","Nd_CardSet_Five":"CardSet_Five","Nd_CardSet":"Fx_Start","Nd_SkillCardSet_One":"SkillCardSet_One","Nd_SkillCardSet_Five":"SkillCardSet_Five","Nd_SkillCardSet":"Skill_Fx_Start"}, "each set's own dealing clip")
	check(int(constant("Z",0)) > 160 and int(constant("Z",0)) < 180, "the window lies over the bag and shop windows, under the system message")
	var spec_window = WINDOW.new()
	spec_window.results = cards(1,"전설")
	spec_window.opened.resize(1)
	var spec: Dictionary = spec_window._spec()
	check(spec.get("Nd_ButtonSet/Btn_Open",{}).get("visible",false), "모두 확인 is shown while a card is closed")
	check(not spec.has("Nd_CardSet_One/Card_00/Fx_Glow") and spec.get("Nd_CardSet_One/Card_00/Fx_Outline_Front",{}).get("exclude",false), "a closed card keeps its card back and no outline")
	spec_window.opened[0] = true
	spec = spec_window._spec()
	check(spec.get("Nd_ButtonSet/Btn_Open",{}).get("exclude",false), "모두 확인 is left out once all are open")
	# User 523.1260 "뽑기팩은 보너스 포함 11장": ten cards plus the bonus card,
	# dealt into the ten-card set's own bonus cell Card_10 with its 보너스 mark.
	var bonus_window = WINDOW.new()
	bonus_window.results = cards(10)
	bonus_window.results.append({"name":"보너스 카드","grade":"희귀","bonus":true})
	bonus_window.opened.resize(11)
	if check(bonus_window.has_method("page_cells") and bonus_window.has_method("has_bonus"), "the window knows the bonus cell"):
		check(bonus_window.has_bonus() and bonus_window.pages() == 1 and bonus_window.page_cells().size() == 11 and bonus_window.page_cells().back() == [10,10], "ten cards + bonus fit one page, the bonus in Card_10")
		var bonus_spec: Dictionary = bonus_window._spec()
		check(bonus_spec.get("Nd_CardSet",{}).get("visible",false) and bonus_spec.get("Nd_CardSet/Nd_Bonus",{}).get("visible",false) and not bonus_spec.has("Nd_CardSet/Card_10") and bonus_spec.has("Nd_CardSet/Card_10/Btn_Card"), "the ten-card set shows its bonus cell and 보너스 mark")
		check(int(bonus_window.open_all().get("opened",0)) == 11 and bonus_window.page_open(), "모두 확인 opens the bonus card too")
		var plain_window = WINDOW.new()
		plain_window.results = cards(10)
		plain_window.opened.resize(10)
		var plain_spec: Dictionary = plain_window._spec()
		check(not plain_window.has_bonus() and plain_spec.get("Nd_CardSet/Nd_Bonus",{}).get("exclude",false) and plain_spec.get("Nd_CardSet/Card_10",{}).get("exclude",false), "ten plain cards: no bonus cell or mark")
		var long_bonus = WINDOW.new()
		long_bonus.results = cards(20)
		long_bonus.results.append({"name":"보너스 카드","grade":"희귀","bonus":true})
		long_bonus.opened.resize(21)
		check(long_bonus.pages() == 2 and long_bonus.page_cells().size() == 10, "the bonus card waits for the last page")
		long_bonus.page = 1
		check(long_bonus.page_cells().size() == 11 and long_bonus.page_cells().back() == [20,10], "the last page shows the bonus cell")
	check(CASH.pack_bonus_draws("최상급 변신 뽑기팩","변신",10) == 1 and CASH.pack_bonus_draws("신비한 변신 뽑기팩","마법인형",10) == 1, "a ten-card 뽑기팩 draws one bonus card")
	check(CASH.pack_bonus_draws("변신 뽑기팩","변신",5) == 0 and CASH.pack_bonus_draws("변신 카드 뽑기권","변신",10) == 0 and CASH.pack_bonus_draws("스킬 뽑기팩","스킬",10) == 0, "half packs, tickets and skill packs keep their count")

## 2026-12-10 (probe on the original pack): a second 스킬 카드 뽑기팩 used
## while the first result was still open stayed in the bag with no message:
## the refusal went through show_message, which the open window holds like a
## grant line. A use refused because a result is open is now shown over the
## window and logged (hud.show_reveal_refusal), and a draw pack opened then is
## kept (a card pack used to be debited and credited with no result window).
## The pack below is a test-only definition (no original id or row): it
## checks the routing only; the original packs run in
## tests/gotcha_pack_open_probe_test.gd with the pack.
const TEST_PACK_ID: int = -523176972
func reveal_pending_refusal(world: Node) -> void:
	var hud: Node = world.hud
	check(hud.has_method("show_reveal_refusal"), "the HUD has the reveal refusal line")
	if not hud.has_method("show_reveal_refusal"): return
	hud.show_reveal_refusal(CASH.REVEAL_PENDING_SKILL)
	check(reveal_open(hud) and hud.message_label.text == CASH.REVEAL_PENDING_SKILL, "a use refused while the result is open is shown over it (%s)" % hud.message_label.text)
	hud.message_label.text = ""
	var name: String = "시험 카드 뽑기팩 · 검증"
	var record: Dictionary = {"name":name, "type":"상자", "slot":"consumable", "stackable":true, "weight":0, "source":CASH.TAG,
		"source_item_class_id":TEST_PACK_ID, "sourceId":"cash523-test:%d" % TEST_PACK_ID}
	world.catalog_db["아이템"].append(record)
	var entry: Dictionary = {"entity_id":0, "card_id":1, "probability":1, "amount":1, "item_class_id":0}
	CASH._definitions[TEST_PACK_ID] = {"kind":"gotcha", "item_class_id":TEST_PACK_ID, "market_purchase_id":0,
		"draws":[{"gotcha_class_id":0, "count":1, "total":1, "entries":[entry]}], "entries":[entry]}
	world.inventory[name] = 1
	var found: bool = world._find_catalog_item_record(name).get("source") == CASH.TAG
	check(found, "the test pack is found as a cash draw pack")
	if found:
		world._on_inventory_item_activated(name)
		await frames(4)
		check(int(world.inventory.get(name, 0)) == 1, "a draw pack used while a result is open is kept")
		check(hud.message_label.text == CASH.REVEAL_PENDING_CARD, "its refusal is shown over the open window (%s)" % hud.message_label.text)
	world.inventory.erase(name)
	CASH._definitions.erase(TEST_PACK_ID)
	world.catalog_db["아이템"].erase(record)
	hud.message_label.text = ""

static func reveal_open(hud: Node) -> bool:
	return hud.has_method("original_gacha_reveal_open") and hud.call("original_gacha_reveal_open")

func finish(world: Node) -> void:
	if is_instance_valid(world): world.queue_free()
	await frames(4)
	restore_user("user://")
	print("CARD_GACHA_FLIP_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, evidence.get("mode") != "no_original_pack", "original card_gacha_result window flips")))
	quit(1 if not failures.is_empty() else 0)

func run() -> void:
	snapshot_user("user://")
	rules()
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world._clear_monsters()
	await frames(30)
	var hud: Node = world.hud
	# Toast hold on the actual HUD: while the original window's guard holds
	# the reveal, a grant line does not reach the screen.
	var guard := Control.new()
	guard.set_meta("original_gacha_reveal",true)
	hud.add_child(guard)
	var previous: Variant = hud.card_reveal_stage
	hud.card_reveal_stage = guard
	hud.message_label.text = ""
	hud.show_message("신비한 변신 뽑기팩 개봉 · 시험")
	check(reveal_open(hud) and hud.message_label.text.is_empty(), "no toast over the open card draw window")
	await reveal_pending_refusal(world)
	hud.card_reveal_stage = previous
	guard.queue_free()
	hud.show_message("시험 문구")
	check(hud.message_label.text == "시험 문구", "toasts return once it is closed")
	hud.message_label.text = ""
	hud_native_handoff(hud)
	if DEF.not_installed() or not is_instance_valid(hud.get("original_main_ui_controller")) or not hud.original_main_ui_controller.feature_window_available("card_gacha_result"):
		evidence["mode"] = "no_original_pack"
		await finish(world); return
	evidence["mode"] = "original_pack"
	var packs: Dictionary = draw_packs(world)
	evidence["packs"] = packs.duplicate()
	check(packs.has("변신") and packs.has("마법인형") and packs.has("성물"), "a draw pack of each category: %s" % str(packs))
	var order: Array = ["변신","마법인형","성물"]
	for category: String in order:
		if packs.has(category): await bag_use(world,str(packs[category]),category)
	await shop_reveal(world)
	await skill_pack_from_bag(world)
	# Also exercise the RGB8 award (SpellClass 37841 on A2) uploaded as RGBA8.
	CASH.rng.seed=1785
	await skill_pack_from_bag(world)
	await finish(world)

func reveal_calls(span: String) -> int:
	return int(reveal_totals[span])

func _frame_calls(span: String) -> int:
	var calls: Array = preload("res://scripts/boot/frame_hitch_log.gd")._details.get(span,[0,0])
	return int(calls[1])

func skill_pack_from_bag(world: Node) -> void:
	var class_id: int=CASH.current_class(world)
	var pack_name: String=""
	for record: Dictionary in world.catalog_db.get("아이템",[]):
		if record.get("source")!=CASH.TAG: continue
		var spec: Dictionary=CASH.definition(int(record.get("source_item_class_id",0)))
		if spec.get("kind")!="gotcha":continue
		if spec.entries.all(func(entry: Dictionary) -> bool:
			return CASH.skill_draw_allows_class(DEF.row("BuffCard",int(entry.get("spell_card_id",0))),class_id)):
			pack_name=str(record.name)
			var rolls: int=0
			for draw: Dictionary in spec.draws:rolls+=int(draw.count)
			if rolls>10:break
	if not check(not pack_name.is_empty(),"source skill draw package for current class"):return
	var hud: Node=world.hud
	world.inventory[pack_name]=2
	world._update_hud();hud.refresh_inventory(world.inventory)
	if not hud.original_inventory_is_open():hud.toggle_inventory()
	await frames(30)
	var point: Vector2=await slot_point(hud,reference_of(world,pack_name))
	if not check(point.is_finite(),"skill draw package is reachable in the real bag"):return
	await tap(point)
	var before_setup := reveal_calls("card.skill_reveal_setup")
	await tap(point)
	check(reveal_calls("card.skill_reveal_setup")==before_setup+1,"one cash skill reveal sample")
	var window: RefCounted=hud.original_main_ui_controller.feature_window("card_gacha_result")
	if not check(window!=null and window.is_open() and window.category==WINDOW.SKILL_CATEGORY,"using the skill pack opens the original skill draw layout"):return
	check(str(window.last_result.filled.set).begins_with("Nd_SkillCardSet") and hud.original_inventory_is_open() and window._scene.z_index > int(hud.original_main_ui_controller._inventory_view.presentation().scene.z_index),"skill sets dealt above the bag, which stays open below (closes only by its X)")
	check(int(world.inventory.get(pack_name,0))==1,"the real pack debits once")
	await create_timer(3.4).timeout
	var set_name: String=window.last_result.filled.set
	var cell: String=set_name+"/Card_00"
	var back: CanvasItem=node_of(window,cell+"/Fx_Glow/Card_Back")
	if not check(back!=null and back.is_visible_in_tree(),"sealed skill result uses its own card back"):return
	await capture("skill_1_closed")
	var opened_at: Vector2=window_point(window,cell+"/Btn_Card")
	if not check(opened_at.is_finite(),"the real skill card button accepts input"):return
	var initial_bag: Dictionary=world.inventory.duplicate()
	await tap(opened_at)
	# The candidate reel spins first (two Fx_Roultte_Start runs, Fx_Stop_Tornado), then the face.
	await create_timer(2.6).timeout
	var player: Node2D=GRADE_FX.project(window,window._scene,window._out,cell)
	var face: Node2D=player.find_child("SkillCardResultFace",true,false) if player!=null else null
	check(window.is_opened(0) and face!=null and face.is_visible_in_tree(),"the tapped card reveals the spell slot")
	check(window.results.size()==1 or not window.is_opened(1),"a skill card tap leaves its neighbor sealed")
	var award: Dictionary=window.results[0]
	var icon: Dictionary=WINDOW.SkillCard.spell_icon(int(award.spell_class_id))
	check(award.name==world.skill_cards523.card_name(int(award.source_buff_card_id)) and icon.get("texture") is Texture2D,"result label and picture use the BuffCard and SpellClass")
	if face!=null and icon.get("texture") is Texture2D:
		# The source icon has straight alpha, but the actual PNG slot uploads
		# Cocos premultiplied RGBA. Compute expected bytes independently.
		var expected: Image=icon.texture.get_image().duplicate()
		if expected.is_compressed() and not check(expected.decompress()==OK,"read awarded icon"):return
		var png: bool=icon.get("provenance",{}).get("member",{}).get("format","")=="PNG"
		if png:expected.convert(Image.FORMAT_RGBA8)
		var pixels:=expected.get_data()
		if png and not icon.texture.get_meta("cocos_premultiplied",false):
			for offset: int in range(0,pixels.size(),4):
				var factor:=int(pixels[offset+3])+1
				for component: int in 3:
					pixels[offset+component]=(int(pixels[offset+component])*factor)>>8
		var painted: bool=face.find_children("*","Sprite2D",true,false).any(func(sprite: Sprite2D) -> bool:
			if sprite.texture==null or not sprite.is_visible_in_tree():return false
			var actual: Image=sprite.texture.get_image()
			return actual!=null and actual.get_format()==expected.get_format() and actual.get_size()==expected.get_size() and actual.get_data()==pixels)
		check(painted,"the visible slot uses the pixels of the awarded spell icon")
	check(world.inventory==initial_bag,"revealing a skill card cannot debit or draw again")
	await capture("skill_2_first_open")
	if window.pages()>1:
		await settle(window)
		window._next()
		check(window.page==1 and not window.is_opened(WINDOW.PER_PAGE),"second page keeps the remaining results sealed")
	evidence["skill"]={"count":window.results.size(),"pages":window.pages(),"skill_face":face!=null}
	var records: Array=window.results.duplicate()
	window.close()
	await frames()
	if records.size()>=WINDOW.PER_PAGE:
		hud.present_skill_card_draw(records.slice(0,WINDOW.PER_PAGE)+[records[0]])
		check(window.is_open() and window.pages()==2 and window.last_result.filled.shown==10,"ten skill slots fit on the first page")
		await settle(window)
		window._next()
		check(window.page==1 and not window.is_opened(WINDOW.PER_PAGE),"an eleventh skill result opens sealed on its own page")
		window.close()
		await frames()

func hud_native_handoff(hud: Node) -> void:
	var original: Node = hud.original_main_ui_controller
	var probe := OverlayProbe.new()
	hud.original_main_ui_controller = probe
	var result := {"id":"test_card", "name":"검증", "grade":"영웅"}
	hud.present_card_reveal("변신", {"ok":true, "results":[result]}, false)
	check(probe.key == "card_gacha_result" and probe.args.size() == 6 and probe.args[4].is_valid() and probe.args[5] is Dictionary, "Main HUD supplies the old reel to the native draw window")
	if probe.args.size() == 6 and probe.args[4].is_valid():
		var bound: Array = probe.args[4].get_bound_arguments()
		check(not bound.is_empty() and is_same(bound.back(), probe.args[5]), "the native window and the reel share one result-local dictionary")
	check(hud.original_gacha_reveal_open() and probe.bag_open, "native draw retains the guard and keeps the bag open below it (the bag closes only by its X)")
	if probe.args.size() >= 4: probe.args[3].call()
	hud.present_card_reveal("성물", {"ok":true, "result":result, "success":true}, true)
	check(probe.key == "fusion_result" and probe.args.size() == 5 and probe.args[4].is_valid() and probe.args[2], "Main HUD supplies the old reel and preserves fusion success")
	if probe.args.size() >= 4: probe.args[3].call()
	check(hud.card_reveal_stage == null, "native close releases the Main HUD")
	hud.original_main_ui_controller = original
	probe.free()

## {category: item name} of one original draw pack (gotcha) per category.
func draw_packs(world: Node) -> Dictionary:
	var found: Dictionary = {}
	var named: Dictionary = {}
	for record: Dictionary in world.catalog_db.get("아이템",[]):
		if record.get("source") != CASH.TAG: continue
		var spec: Dictionary = CASH.definition(int(record.get("source_item_class_id",0)))
		if spec.get("kind") != "gotcha": continue
		var card_id: int = 0
		for entry: Dictionary in spec.entries:
			if int(entry.get("card_id",0)) > 0: card_id = int(entry.card_id); break
		if card_id <= 0: continue
		var category: String = str(CASH._card_target(world,card_id).get("category",""))
		if category.is_empty(): continue
		var name: String = str(record.name)
		# The user's pack first, then any 뽑기팩, then any draw pack.
		var rank: int = 0 if name == "신비한 변신 뽑기팩" else (1 if name.contains("뽑기팩") else 2)
		if not found.has(category) or rank < int(named[category]):
			found[category] = name
			named[category] = rank
	return found

func reference_of(world: Node, needle: String) -> String:
	for reference: String in world.hud.lineage_inventory_ui.sorted_references:
		if reference.get_slice("@@@",0) == needle: return reference
	return ""

func slot_point(hud: Node, reference: String) -> Vector2:
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	for attempt: int in range(40):
		if view._hits.has(reference):
			var control: Control = view._hits[reference].control
			var point: Vector2 = control.get_global_transform_with_canvas()*(control.size*0.5)
			if str(hud.original_inventory_hit_at(point).get("reference","")) == reference: return point
		var step := InputEventScreenDrag.new()
		step.index = 0; step.relative = Vector2(0,-60)
		view._forward_scroll_input(step)
		await process_frame
	return Vector2.INF

## Screen center of the input area of the window node at `suffix`.
func window_point(window: RefCounted, suffix: String) -> Vector2:
	var located: Dictionary = window._locate(window._scene,window._out,suffix)
	if not located.get("ok",false): return Vector2.INF
	var node: Variant = located.player.source_nodes.get(located.offset)
	var button: Variant = node.get_meta("source_button") if node is Node and node.has_meta("source_button") else null
	var area: Variant = button.get("_input_area") if is_instance_valid(button) else null
	if not area is Control or not (area as Control).is_visible_in_tree(): return Vector2.INF
	var rect: Rect2 = (area as Control).get_global_rect()
	return rect.get_center()

func node_of(window: RefCounted, suffix: String) -> CanvasItem:
	var located: Dictionary = window._locate(window._scene,window._out,suffix)
	if not located.get("ok",false): return null
	var node: Variant = located.player.source_nodes.get(located.offset)
	return node as CanvasItem

func back_shown(window: RefCounted, cell: String) -> bool:
	var back: CanvasItem = node_of(window,cell+"/Fx_Glow/Card_Back")
	var face: CanvasItem = node_of(window,cell+"/Panel")
	return back != null and back.visible and face != null and not face.visible

func face_shown(window: RefCounted, cell: String) -> bool:
	var back: CanvasItem = node_of(window,cell+"/Fx_Glow/Card_Back")
	var face: CanvasItem = node_of(window,cell+"/Panel")
	return (back == null or not back.visible) and face != null and face.visible

## Every card of the page open, as after a double tap.
func settle(window: RefCounted) -> void:
	await frames(3)
	window.open_all()
	for i: int in range(120):
		if not window.skippable():return
		window.skip_presentation()
		await process_frame

func wait_for_faces(window: RefCounted, set_name: String, count: int) -> bool:
	var deadline: SceneTreeTimer=create_timer(10.0)
	while window.is_open():
		var settled: bool=true
		for index: int in range(count):
			if not face_shown(window,"%s/Card_%02d" % [set_name,index]):settled=false;break
		if settled:return true
		if deadline.time_left<=0.0:return false
		await process_frame
	return false

func has_grade_light(window: RefCounted, cell: String, grade: String) -> bool:
	var host: CanvasItem=node_of(window,cell)
	if host==null or not GRADE_FX.ACTIVE.has(grade):return false
	var member: String=GRADE_FX.ACTIVE[grade]
	return host.get_children().any(func(effect: Node) -> bool:
		return effect.get("source_member")==member and effect.playback_status().clip==GRADE_FX.CLIP)

## Grants one pack, uses it from the bag with two taps, then turns the cards.
func bag_use(world: Node, name: String, category: String) -> void:
	var hud: Node = world.hud
	var controller: Node = hud.original_main_ui_controller
	world.inventory[name] = int(world.inventory.get(name,0)) + 1
	world._update_hud(); hud.refresh_inventory(world.inventory)
	if not hud.original_inventory_is_open(): hud.toggle_inventory()
	await frames(30)
	if not check(hud.original_inventory_is_open(), "%s: the original bag opens" % category): return
	var reference: String = reference_of(world,name)
	var point: Vector2 = await slot_point(hud,reference)
	if not check(point.is_finite(), "%s: the pack has a bag slot (%s)" % [category,name]): return
	await tap(point)
	await tap(point)
	await frames(20)
	var window: RefCounted = controller.feature_window("card_gacha_result")
	var label: String = "%s %s" % [category,name]
	if not check(window != null and window.is_open(), "%s: the bag's 사용 opens the original card draw window" % label): return
	check(reveal_open(hud), "%s: the HUD holds the reveal for it" % label)
	check(hud.original_inventory_is_open() and not controller.item_tooltip_is_open(), "%s: the bag stays open below the window (closes only by its X) and its item popup closes" % label)
	check(hud.message_label.text.is_empty(), "%s: no toast over the window (%s)" % [label,hud.message_label.text])
	check(window._scene.z_index == int(constant("Z",-1)), "%s: the window lies over the other windows" % label)
	var filled: Dictionary = window.last_result.get("filled",{})
	check(int(filled.get("backs",-1)) == int(filled.get("shown",-2)) and bool(filled.get("dealing",false)), "%s: every card is dealt face down by the set clip (%s)" % [label,str(filled)])
	evidence[category] = {"name":name,"filled":filled.duplicate(),"title":window.title}
	var pack_spec: Dictionary = CASH.definition(int(world._find_catalog_item_record(name).get("source_item_class_id",0)))
	if CASH.gotcha_bonus_draws(pack_spec) > 0:
		check(window.results.size() == 11 and bool(window.results.back().get("bonus",false)) and bool(filled.get("bonus",false)) and int(filled.get("shown",0)) == 11, "%s: ten cards + the bonus card (%d)" % [label,window.results.size()])
		var bonus_mark: CanvasItem = node_of(window,"Nd_CardSet/Nd_Bonus")
		check(bonus_mark != null and bonus_mark.is_visible_in_tree() and node_of(window,"Nd_CardSet/Card_10") != null, "%s: the bonus card in Card_10 under its 보너스 mark" % label)
		evidence[category]["bonus"] = true
	if not window.has_method("open_card"):
		await capture("%s_0_before_fix" % category)
		window.close()
		await frames(4)
		return
	await create_timer(3.4).timeout
	await frames(3)
	check(not bool(window._scene.playback_status().get("playing",true)), "%s: the deal ends" % label)
	var set_name: String = str(filled.get("set",""))
	var shown: int = int(filled.get("shown",0))
	var backs_ok: bool = true
	for index: int in range(shown):
		if not back_shown(window,"%s/Card_%02d" % [set_name,index]): backs_ok = false
	check(backs_ok, "%s: each card shows its card back, the face hidden" % label)
	var dealt: Array = []
	for index: int in range(shown):
		var cell_player: Node2D = GRADE_FX.project(window,window._scene,window._out,"%s/Card_%02d" % [set_name,index])
		for clip: Dictionary in cell_player.source_tree.get("animationList",[]) if cell_player != null else []:
			if clip.has("twilight_alias_of") and not dealt.has(clip.twilight_alias_of): dealt.append(clip.twilight_alias_of)
	check(dealt == [WINDOW.back_clip(category)], "%s: the backs are this category's own (%s)" % [label,str(dealt)])
	var back_texture: String = ""
	var back: CanvasItem = node_of(window,"%s/Card_00/Fx_Glow/Card_Back" % set_name)
	if back != null and back.has_meta("source_sprite"):
		var sprite: Sprite2D = back.get_meta("source_sprite")
		back_texture = str(sprite.texture.resource_name if sprite.texture != null else "")
	evidence[category]["back_texture"] = back_texture
	await capture("%s_1_backs" % category)
	# Tap the first card.
	var card_point: Vector2 = window_point(window,"%s/Card_00/Btn_Card" % set_name)
	if check(card_point.is_finite(), "%s: the first card takes a tap" % label):
		await tap(card_point)
		var first_face: bool=await wait_for_faces(window,set_name,1)
		check(window.is_opened(0) and first_face, "%s: a tap turns the card face up after its reel" % label)
		if shown > 1: check(back_shown(window,"%s/Card_01" % set_name), "%s: the other cards stay closed" % label)
		await create_timer(1.2).timeout
		await capture("%s_2_one_open" % category)
	var lit_expected: int = 0
	for index: int in range(shown):
		if GRADE_FX.available(window,str(window.results[index].get("grade",""))): lit_expected += 1
	evidence[category]["grades"] = window.results.map(func(card: Dictionary) -> String: return str(card.get("grade","")))
	if shown > 1 and not window.page_open():
		var open_point: Vector2 = window_point(window,"Nd_ButtonSet/Btn_Open")
		if check(open_point.is_finite(), "%s: 모두 확인 is on the screen" % label):
			await tap(open_point)
	var all_open: bool = await wait_for_faces(window,set_name,shown)
	check(window.page_open() and all_open, "%s: 모두 확인 turns every card" % label)
	check(window_point(window,"Nd_ButtonSet/Btn_Open") == Vector2.INF, "%s: 모두 확인 goes once all are open" % label)
	var lights: int = 0
	for index: int in range(shown):
		var cell: String="%s/Card_%02d" % [set_name,index]
		if has_grade_light(window,cell,str(window.results[index].get("grade",""))):lights+=1
	check(lights==lit_expected,"%s: the revealed cards mount their exact grade lights" % label)
	evidence[category]["lit_expected"] = lit_expected
	await create_timer(1.5).timeout
	await capture("%s_3_all_open" % category)
	# The full-screen tap closes (one page) and releases the reveal.
	while window.is_open() and window.page + 1 < window.pages():
		window._next(); await frames(4); window.open_all(); await frames(4)
	var close_point: Vector2 = window_point(window,"Btn_Close")
	if check(close_point.is_finite(), "%s: the full-screen tap area" % label):
		await tap(close_point)
		await frames(10)
	check(not window.is_open() and not reveal_open(hud) and not hud.is_card_reveal_busy(), "%s: the last tap closes the window" % label)
	check(int(world.inventory.get(name,0)) == 0, "%s: one pack used" % label)

## The shop's draw reveal (source523_inventory_tickets.market_draw_presented
## → present_card_reveal) takes the same window over the open store window.
func shop_reveal(world: Node) -> void:
	var hud: Node = world.hud
	var controller: Node = hud.original_main_ui_controller
	# 영웅 이상 light up when turned (CardSet_Five, real taps).
	var mixed: Array = []
	var wanted: Array = ["영웅","전설","희귀","고급","영웅"]
	for grade: String in wanted.duplicate():
		for record: Dictionary in world.catalog_db.get("변신",[]):
			if str(record.get("grade","")) != grade or mixed.any(func(row: Dictionary) -> bool: return row.name == str(record.get("name",""))): continue
			mixed.append({"id":preload("res://scripts/card_draw_fusion.gd").card_id(record),"name":str(record.get("name","")),"grade":grade})
			break
	if check(mixed.size() == 5, "five original 변신 cards with 영웅/전설: %d" % mixed.size()):
		hud.present_card_reveal("변신",{"ok":true,"category":"변신","results":mixed,"count":5,"message":"상점 뽑기"},false)
		await frames(10)
		var five: RefCounted = controller.feature_window("card_gacha_result")
		check(five.is_open() and str(five.last_result.get("filled",{}).get("set","")) == "Nd_CardSet_Five" and int(five.last_result.filled.get("backs",0)) == 5, "five cards: Nd_CardSet_Five face down")
		await create_timer(2.6).timeout
		var hero_point: Vector2 = window_point(five,"Nd_CardSet_Five/Card_00/Btn_Card")
		var hero_cell: String="Nd_CardSet_Five/Card_00"
		check(not has_grade_light(five,hero_cell,"영웅"),"the sealed hero card has no active grade effect")
		if check(hero_point.is_finite(), "the 영웅 card takes a tap"):
			await tap(hero_point)
			var settled: bool=await wait_for_faces(five,"Nd_CardSet_Five",1)
			check(settled,"the shop grade reel settles before inspecting the result")
			check(five.is_opened(0) and has_grade_light(five,hero_cell,"영웅"),"a turned 영웅 card plays its exact grade effect")
		var rest: Dictionary = five.open_all()
		check(int(rest.get("lit",-1)) == 2 and int(rest.get("opened",0)) == 4, "모두 확인 lights the other 영웅 이상 only: %s" % str(rest))
		check(await wait_for_faces(five,"Nd_CardSet_Five",5),"all five shop cards settle")
		await capture("shop_0_five_lit")
		five._next(); await frames(6)
		check(not five.is_open(), "five cards close")
	var rows: Array = []
	for record: Dictionary in world.catalog_db.get("성물",[]):
		rows.append({"id":preload("res://scripts/card_draw_fusion.gd").card_id(record),"name":str(record.get("name","")),"grade":str(record.get("grade",""))})
		if rows.size() >= 11: break
	if not check(rows.size() == 11, "eleven original 성물 cards for a shop draw"): return
	hud.present_card_reveal("성물",{"ok":true,"category":"성물","results":rows,"count":rows.size(),"message":"상점 뽑기"},false)
	hud.show_message("구매 완료 · 상점 뽑기")
	await frames(10)
	var window: RefCounted = controller.feature_window("card_gacha_result")
	check(window != null and window.is_open() and window.pages() == 2 and int(window.last_result.get("filled",{}).get("backs",0)) == 10, "the shop draw: the same face-down window, ten a page")
	check(hud.message_label.text.is_empty(), "the shop draw: the purchase line does not lie over it")
	await capture("shop_1_backs")
	window._next(); await frames(10)
	check(window.page == 0 and window.page_open(), "the shop draw: the full-screen tap turns the page's cards")
	window._next(); await frames(3)
	check(window.page == 0, "the shop draw: no tap leaves cards whose reels still turn")
	check(await wait_for_faces(window,"Nd_CardSet",10), "the shop draw: ten cards settle")
	window._next(); await frames(10)
	check(window.page == 1 and not window.page_open(), "the shop draw: the next page is dealt face down")
	window.open_all()
	check(await wait_for_faces(window,str(window._card_set()[0]),1), "the shop draw: the last card settles")
	window._next(); await frames(10)
	check(not window.is_open() and not hud.is_card_reveal_busy(), "the shop draw: closes after the last page")
