extends SceneTree
## 사용자 확인(원본 플레이 관찰, 2026-12-10): holding a weapon the equipped
## original transform does not allow (PolymorphEntityWeaponLimit has no row
## for it) keeps the weapon, keeps attacks blocked, and draws the form with its
## bare-hand (no weapon) actions instead of nothing (137 bow pairs drew no
## body before). Without arguments: the world helpers exist and an unequipped
## transform keeps the held weapon. With --source523-pack=<root>: actual Main,
## elf with a bow.
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("TRANSFORM_FORBIDDEN_WEAPON_FAIL ", label)

func _initialize() -> void: run.call_deferred()

func pack_given() -> bool:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): return true
	return false

func run() -> void:
	var ran: bool = await actual_main()
	print("TRANSFORM_FORBIDDEN_WEAPON_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, ran, "original transforms with a held bow on actual Main")))
	quit(0 if failures.is_empty() else 1)

func actual_main() -> bool:
	root.size = Vector2i(1280, 720)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	if not QA.enter_game(world, "요정"): return false
	for frame: int in 10: await process_frame
	check(world.has_method("_transform_visual_weapon_type") and world.has_method("_transform_source_visual_context"), "the world gives transforms their own visual weapon")
	world.equipped_catalog["변신"] = {}
	check(world._transform_visual_weapon_type() == world._current_weapon_type(), "without a transform the held weapon is the visual weapon")
	if not pack_given():
		world.queue_free()
		return false
	var bow: Dictionary = {}
	for item: Variant in world.catalog_db.get("아이템", []):
		if item is Dictionary and str(item.get("type", "")) == "활":
			bow = (item as Dictionary).duplicate(true)
			break
	check(not bow.is_empty(), "a bow is in the item catalog")
	world.equipped_items["weapon"] = bow
	world.equipped_catalog["변신"] = {}
	check(world._transform_visual_weapon_type() == "활", "without a transform the held bow is the visual weapon")
	var cards: Dictionary = {}
	for value: Variant in world.catalog_db.get("변신", []):
		if value is Dictionary: cards[str(value.get("sourceId", ""))] = value
	# 군터 (bow not in its PolymorphEntityWeaponLimit rows) and 달의 질리언
	# (no limit rows, own WalkBow 20).
	var gunter: Dictionary = {}
	for value: Variant in world.catalog_db.get("변신", []):
		if value is Dictionary and str(value.get("name", "")) == "군터": gunter = value
	check(not gunter.is_empty() and cards.has("m508:1:10551"), "군터 and 달의 질리언 are in the catalog")
	if gunter.is_empty() or not cards.has("m508:1:10551"):
		world.queue_free()
		return true
	for case: Array in [[gunter, true, 0, 0], [cards["m508:1:10551"], false, 3, 20]]:
		var record: Dictionary = case[0]
		world.equipped_catalog["변신"] = record
		world._apply_transform_visual(record)
		world._refresh_speed_modifiers()
		for frame: int in 5: await process_frame
		var preview: Node = world.player.original_source_preview
		var blocked: bool = not world.POLYMORPH_WEAPON_LIMIT.attack_reason(world).is_empty()
		var name: String = str(record.get("name", ""))
		evidence[name] = {"blocked": blocked, "drawn": preview.installed(), "visual_weapon": world.player.source_visual_context.get("source_weapon_type"), "walk": preview._playback_tracks.get("walk", {}).get("source_action_id")}
		check(world._current_weapon_type() == "활", "%s: the bow stays held" % name)
		check(blocked == bool(case[1]), "%s: attacks blocked exactly by the original weapon limit (%s)" % [name, str(blocked)])
		check(preview.installed() and world.player.transform_active, "%s: the form is drawn" % name)
		check(int(world.player.source_visual_context.get("source_weapon_type", -1)) == int(case[2]) and preview._playback_tracks.get("walk", {}).get("source_action_id") == case[3], "%s: walks with weapon type %d action %d %s" % [name, int(case[2]), int(case[3]), str(evidence[name])])
	world.equipped_catalog["변신"] = {}
	world._apply_transform_visual({})
	world._refresh_speed_modifiers()
	check(int(world.player.source_visual_context.get("source_weapon_type", -1)) == 3, "after the transform the class body uses the held bow again")
	world.queue_free()
	return true
