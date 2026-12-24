extends SceneTree
## The phone showed owners' internal reasons in notices and the chat log:
## dropping a stack said "물리 개체 3개를 바닥으로 이동했습니다". On release
## screens a notice keeps its sentence without the internal nouns and without
## the parts that only talk about proofs or wiring, and dropping an original
## stack says the same as dropping any other item. Actual Main with the
## release screens previewed; the drop itself needs the original pack.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const FLAGS = preload("res://scripts/boot/build_flags.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const TOWER_VILLAGE: int = 46952
const EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const INTERNAL: Array[String] = ["물리", "개체", "영수증", "증명", "소유자", "장부", "미연결", "연결 대기", "TWILIGHT", "원본 ", "receipt"]
## written by an owner -> what the player reads
const LINES := {
	"가방에서 선택한 원본 해금 개체를 확인하세요 · 아이템 보존": "가방에서 선택한 해금 아이템을 확인하세요",
	"%레벨 이상부터 사용할 수 있습니다 · 주문서 보존": "%레벨 이상부터 사용할 수 있습니다",
	"원본 보상 보관 중 · 장착 기능 연결 대기": "보상 보관 중",
	"연금 결과의 실제 개체를 선택하세요": "연금 결과의 아이템을 선택하세요",
	"원본 각성 아이템은 개체를 선택해 한 개씩 이동하세요": "각성 아이템은 하나를 선택해 한 개씩 이동하세요",
	"오늘 기부 5/5회 완료 (MaxDonateCount)": "오늘 기부 5/5회 완료",
	"원본 매입 대상이 아닙니다 · 원본 매입 목록(BuyList)에 없는 아이템은 판매할 수 없습니다": "판매할 수 없는 아이템입니다.",
	"미해석 구매 제한 · 유형 12": "지금은 구매할 수 없는 상품입니다.",
	"원작 메인 화면(UI): 설치됨 (1a2b3c4d)": "원작 메인 화면(UI): 설치됨",
	"이전 아이템 3종을 같은 이름의 523 원본으로 교체 · 같은 이름의 원본이 없는 2종 삭제(백업 보존) · 0종 보류": "이전 아이템 3종을 같은 이름의 새 아이템으로 교체 · 같은 이름이 없는 2종 삭제(백업 보존) · 0종 보류",
	"옛 지도 저장을 523 기란 마을로 옮겼습니다 (원본 백업 보존)": "옛 지도의 캐릭터를 기란 마을로 옮겼습니다.",
	"이전 아이템 523 교체 보류 · 저장 실패 · 기존 아이템 보존": "이전 아이템을 바꾸지 못했습니다. 기존 아이템은 그대로입니다.",
	"원작 리니지M의 리소스를 사용한 오프라인 RPG입니다": "원작 리니지M의 리소스를 사용한 오프라인 RPG입니다",
	"아데나가 부족합니다.": "아데나가 부족합니다.",
	"장검 · 원본#702 1개를 획득했습니다": "장검 1개를 획득했습니다",
	"체력 회복제 3개 획득 · 경험치 +120": "체력 회복제 3개 획득 · 경험치 +120",
}
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PLAYER_NOTICE_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	root.size = Vector2i(2000, 897)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await frames(6)
	world.save_timer = -100000
	world.set_process(false)
	world.field_population.set_process(false)
	var hud: Node = world.hud
	var pack_ran: bool = false
	if check(QA.enter_game(world), "character ready"):
		FLAGS.release_screens_preview = true
		for written: String in LINES:
			hud.show_message(written)
			check(str(hud.message_label.text) == LINES[written], "notice \"%s\" reads \"%s\"" % [written, hud.message_label.text])
			hud.append_log(written)
			check(str(hud.log_history.back()) == LINES[written], "chat \"%s\" reads \"%s\"" % [written, hud.log_history.back()])
		hud.show_message("원본 물리 재료 영수증 증명 불일치")
		check(not str(hud.message_label.text).is_empty() and not INTERNAL.any(func(word: String) -> bool: return str(hud.message_label.text).contains(word)), "a purely internal reason becomes the original notice: " + str(hud.message_label.text))
		if PRESENCE.definitions():
			pack_ran = true
			await drop(world)
			names(world)
		FLAGS.release_screens_preview = false
	print("PLAYER_NOTICE_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures}, pack_ran, "dropping part of an original stack")))
	world.queue_free()
	await frames()
	quit(0 if failures.is_empty() else 1)

func drop(world: Node) -> void:
	var potion: Dictionary = world.source_item_definition(233).get("native_record", {})
	if world._catalog_item_from_source_id(str(potion.get("sourceId", ""))).is_empty():
		world.catalog_db["아이템"].append(potion)
		world._index_catalog_item_sources()
	if not check(SUPPLY.commit(world, [{"item_class_id":233, "amount":10, "bless_raw":1, "enchant":0}], {"kind":"player_notice_test"}), "original potions are held: " + str(world.hud.message_label.text)): return
	var name: String = str(potion.name)
	var id: String = ""
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") == name: id = uid
	var before: int = int(world.inventory[name])
	check(world._drop_inventory_reference(name + "@@@" + id, world.player.global_position, 3) and int(world.inventory[name]) == before - 3, "three of them are dropped")
	var shown: String = str(world.hud.message_label.text)
	check(shown.contains("3개를 바닥에 내려놓았습니다") and shown.contains(name.get_slice(" · 원본#", 0).get_slice(" (", 0)) and not INTERNAL.any(func(word: String) -> bool: return shown.contains(word)), "the drop names the item in player words: " + shown)

func names(world: Node) -> void:
	if not check(SUPPLY.commit(world, [{"item_class_id":146452, "amount":2, "bless_raw":1, "enchant":0}], {"kind":"player_notice_test"}), "the 합성 포인트 주문서 is held"): return
	for uid: String in world.item_instances:
		var entry: Dictionary = world.item_instances[uid]
		if int(entry.get("record", {}).get("source_item_class_id", 0)) != 146452: continue
		var shown: String = world.hud.lineage_inventory_ui._enhanced_display_name(entry.record, str(entry.name) + "@@@" + uid)
		check(shown.contains("변신 카드 합성 포인트 주문서") and not shown.contains("\n"), "the bag shows its name, not its description: " + shown)
	var travel: Object = world.growth.travel
	var point: Vector2 = world.player.global_position
	check(str(travel.destination({"map_id":world.active_map_id, "layout_key":"another", "position":[point.x, point.y]})).contains("다른 지역에서 기억한"), "a place remembered elsewhere says so")
	var buff: Dictionary = world.dungeon_play.buy_buff(71672)
	check(not buff.ok and str(buff.reason) == "준비 강화는 오림 던전에 들어간 뒤 구매할 수 있습니다", "오림 준비 강화 says when it is sold: " + str(buff.reason))
	world.portal_cooldown = 0.0
	# The tower's scrolls work in its village and inside it (user decision
	# 2026-12-23): refused in player words elsewhere, named at the village.
	world.level = maxi(world.level, 70)
	var refused: Dictionary = EFFECTS.prepare(world, world.source_item_definition(19352).get("native_record", {}), "teleport_location")
	check(not refused.get("ok", true) and str(refused.reason).contains("오만과 신념의 탑 입구나 탑 안에서") and not INTERNAL.any(func(word: String) -> bool: return str(refused.reason).contains(word)), "away from the tower the 이동 주문서 says where it works: " + str(refused.get("reason", "")))
	if not check(world.content523_enter_land(TOWER_VILLAGE, [32787, 32715, 32787, 32715], world.MAP523_ARRIVAL_WAIVE + world.DUNGEON523_ENTRY_WAIVE).get("ok", false), "to the tower's village"): return
	world.portal_cooldown = 0.0
	var moving: Dictionary = EFFECTS.prepare(world, world.source_item_definition(19352).get("native_record", {}), "teleport_location")
	check(str(moving.get("message", "")).contains("오만의 탑 2층") and not str(moving.get("message", "")).contains("[오만의 탑 리뉴얼]"), "the 이동 주문서 names the place without its tag: " + str(moving))
