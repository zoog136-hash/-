extends "res://tests/quickslot_register523_main_test.gd"
## The blessing (축복 부여) enchant window with a name-only scroll (테스트 지급
## 이름 수량, an older save): consumable_service hands the window the scroll's
## name as its reference (no "@@@" receipt ID). String.get_slice returns the
## whole text when the delimiter is absent, so the name was read as a receipt
## ID: the scroll showed 0 owned and the reference became "name@@@name". Same
## cause as the warehouse name rows (#1087). Actual Main HUD, no pack needed.
const FORGE = preload("res://scripts/ui/renewal_forge.gd")
func run() -> void:
	snapshot_user("user://")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	check("이름".get_slice("@@@", 1) == "이름", "engine: get_slice returns the whole text without the delimiter")
	if QA.enter_game(world, "기사"):
		for frame: int in 4: await process_frame
		var scroll: String = "QA 축복 부여 주문서"
		world.hud.lineage_inventory_ui.inventory[scroll] = 3
		var row: Dictionary = FORGE.selected_scroll(world.hud, scroll, scroll)
		check(str(row.get("reference", "")) == scroll and int(row.get("count", -1)) == 3 and not row.has("instance_id"), "a name-only scroll keeps its name reference and owned count " + str(row))
		var receipt: Dictionary = FORGE.selected_scroll(world.hud, scroll, scroll + "@@@qa-missing")
		check(str(receipt.get("instance_id", "")) == "qa-missing" and int(receipt.get("count", -1)) == 0, "a receipt reference still names its receipt " + str(receipt))
		world.hud.lineage_inventory_ui.inventory.erase(scroll)
	else: check(false, "Main entry")
	world.queue_free()
	for frame: int in 3: await process_frame
	restore_user("user://")
	print("FORGE_NAME_SCROLL_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
