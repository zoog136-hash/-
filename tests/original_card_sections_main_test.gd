extends SceneTree
## Cards are original 523 BuffCard records only (user decision 2026-12-09).
## On the actual Main after boot: 변신/마법인형/성물 hold only original
## (lineagem_base508 / lineagem_patch523) records from decks 1/2/98, never a
## catalog_v19 Inven row; the old game_db card sections are not kept; the
## Inven option index has no card category; and a legacy equipped Inven card
## record (an old save) resolves to nothing, so it grants no stats.
const QA := preload("res://tests/qa_class_selection.gd")
const CARD_CATEGORIES := ["변신", "마법인형", "성물"]
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_CARD_SECTIONS_FAIL: ", label)
	return ok

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	check(QA.enter_game(world), "actual Main entry")
	for i: int in 3: await process_frame
	var native_cards: int = 0
	for category: String in CARD_CATEGORIES:
		var rows: Variant = world.catalog_db.get(category, [])
		check(rows is Array, "%s is a section of the world catalog" % category)
		var inven: int = 0
		for row: Variant in (rows if rows is Array else []):
			if not row is Dictionary: continue
			if str(row.get("source", "")) == "inven": inven += 1
			elif world.BASE508.native(row): native_cards += 1
			else: check(false, "%s holds a non-original card %s" % [category, str(row.get("name", ""))])
		check(inven == 0, "%s holds no catalog_v19 Inven card (%d)" % [category, inven])
		check(not world.game_db.has(category), "the old game_db %s section is not kept" % category)
		check(world.get("inven_record_index") == null, "no Inven option index for %s (removed)" % category)
	var legacy: Dictionary = {"name": "에티", "grade": "일반", "type": "공통", "source": "inven", "sourceId": "26",
		"desc": "경험치 보너스 3% · 무게 보너스 +300 · AC -3 · 축복 소모 감소 1%", "def": 3, "xp": 3}
	check(world._verified_catalog_record("마법인형", legacy).is_empty(), "a legacy equipped Inven doll resolves to nothing")
	var def_before: int = int(world._catalog_stat_sum("def"))
	world.equipped_catalog["마법인형"] = legacy
	world._invalidate_equipment_static()
	check(int(world._catalog_stat_sum("def")) == def_before, "the legacy Inven doll grants no AC")
	world.equipped_catalog.erase("마법인형")
	world._invalidate_equipment_static()
	if world.BASE508.cards().is_empty():
		check(native_cards == 0, "without the 523 pack the card sections are empty (%d)" % native_cards)
		print("VALIDATION_SCOPE 523 pack not installed: card sections are empty; original deck contents need the pack")
	else:
		check(native_cards > 0, "with the 523 pack the card sections hold original cards (%d)" % native_cards)
		# GradeID 0 ("None") rows are original unused/test cards and are excluded;
		# every other card is a draw grade or the original event grade (71).
		var draw_grades: Array = preload("res://scripts/card_draw_fusion.gd").GRADES
		for category: String in CARD_CATEGORIES:
			for row: Variant in world.catalog_db.get(category, []):
				if not row is Dictionary or not world.BASE508.native(row): continue
				var grade_id: int = int(row.get("source_grade_id", -1))
				check(grade_id != 0, "%s %s: a GradeID 0 unused/test card is excluded" % [category, str(row.get("name", ""))])
				check(draw_grades.has(str(row.get("grade", ""))) or grade_id == 71, "%s %s: grade %s is a draw grade or the event grade" % [category, str(row.get("name", "")), str(row.get("grade", ""))])
	world.queue_free()
	for i: int in 2: await process_frame
	print("ORIGINAL_CARD_SECTIONS_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "native_cards": native_cards}))
	quit(0 if failures.is_empty() else 1)
