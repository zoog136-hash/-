extends SceneTree
## Original skill materials from the 테스트 아이템 지급 tool and their spells
## (2026-11-30 sweep of the 50 material skills on the phone pack):
##   godot --headless --path <repo> --script res://tests/skill_material_native_grant_main_test.gd
## 1) The grant tool: 도감 아이템 search -> select -> 검수용 지급 도구 ->
##    "선택 아이템 100개 임시 지급" hands out 100 of a stackable material in one
##    press (정제석 3000, 인장석 500 skills); equipment keeps the small limit.
## 2) A reference-profile cost (위크니스, 인챈트 스테이터스, 디지즈 …) that names
##    an original material is paid from the physical original stack ("마력의
##    돌 (각인) · 원본#254", what the phone pack's grant and drops hand out):
##    the plan quotes it instead of "마력의 돌 1개 필요" (pack only).
## 3) Original target kinds: the enemy kinds with clan / alert / PC conditions
##    (다크스타 374, 골든 플레이트 352) hit a monster; siege and party kinds do
##    not. A TWILIGHT 근사 active aimed at oneself / the party (힐 올, Party)
##    heals with its original dice instead of damaging a monster.
## Everything written under user:// is put back at the end.
const QA := preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const SOURCE := preload("res://scripts/skills/player_skills523.gd")
var checks: int = 0
var failures: Array[String] = []
var metrics: Dictionary = {}
var user_files: Dictionary = {}
var world: Node

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_MATERIAL_NATIVE_GRANT_FAIL ", note)
	return ok

func frames(n: int = 2) -> void:
	for i: int in n: await process_frame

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

func owned(prefix: String) -> int:
	var total: int = 0
	for key: Variant in world.inventory:
		if str(key) == prefix or str(key).begins_with(prefix + " (각인)"): total += int(world.inventory[key])
	return total

## 도감 아이템 -> search -> the row -> 검수용 지급 도구 -> a grant button.
func grant(material: String, bulk: bool, native: bool) -> Dictionary:
	var hud: Node = world.hud
	hud.open_catalog("아이템")
	await frames(2)
	hud.catalog_search.text = material
	hud._refresh_catalog_list(material)
	await frames(1)
	var index: int = -1
	for i: int in hud.catalog_results.size():
		var name: String = str(hud.catalog_results[i].get("name",""))
		if (native and name.begins_with(material + " (각인) · 원본#")) or (not native and name == material + " (각인)"): index = i; break
	if index < 0:
		hud._close_workspace()
		return {"found":false}
	hud._select_catalog_index(index)
	await frames(1)
	hud.catalog_test_toggle.button_pressed = true
	await frames(1)
	var button: Button = hud.playtest_grant_bulk_button if bulk else hud.playtest_grant_button
	var before: int = owned(material)
	var shown: bool = button.visible and hud.catalog_test_tools.visible and not button.disabled
	if shown: button.pressed.emit()
	await frames(2)
	var result: Dictionary = {"found":true,"row":str(hud.catalog_results[index].get("name","")),"button":button.text,"shown":shown,"added":owned(material) - before,"message":str(hud.message_label.text)}
	hud._close_workspace()
	return result

func spawn(offset: Vector2) -> Node:
	var actor = MONSTER.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"grant_target","hp":60000,"lv":1,"mr":0,"ac":0},world.player,world,null)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + offset
	return actor

func rules() -> void:
	var monster = spawn(Vector2(20,0))
	for kind: String in ["AlertEnemyNCompanyButEnemyClan", "AlertPCEnemyNCompanyButEnemyClan", "EnemyNCompanyButEnemyClan", "Enemy", "AttackableNPC", "Npc"]:
		check(SOURCE.target_allowed({"source523":{"target_kind":kind}}, monster), "monster is a target of " + kind)
	for kind: String in ["SiegeEnemyClan", "Party", "Me", "PartyButMe", "BloodPledge"]:
		check(not SOURCE.target_allowed({"source523":{"target_kind":kind}}, monster), "monster is not a target of " + kind)
	monster.free()
	# 힐 올 shape: a friendly self-area spell whose only child is the dice.
	var owner = world.original_skills.catalog.source523
	var child: Dictionary = {"effect":"damage","base":30,"number":8,"sides":10,"spell_id":72,"name":"heal","ignored":[]}
	var spec: Dictionary = {"friendly":true,"spell_id":72,"child":child,"weapons":[],"minimum_level":42,"mp":45,"hp":0,"items":{"마력의 돌":1},"radius":384.0,"targets":8,"cooldown":0.5,"range":64.0,"pvp_only_to_npc":false,"required_card":0}
	var healed: Dictionary = {"id":"test_heal_all","name":"test"}
	owner._open_approx_active(healed, spec)
	check(healed.mode == "heal" and healed.heal_dice.number == 8 and healed.heal_dice.sides == 10 and healed.heal_dice.base == 30 and not healed.has("approx_child"), "a friendly dice spell heals " + str(healed.get("mode")))
	var hostile: Dictionary = {"id":"test_dark","name":"test"}
	spec.friendly = false
	owner._open_approx_active(hostile, spec)
	check(hostile.mode == "attack" and hostile.approx_child.effect == "damage", "an enemy dice spell still damages")
	# Heal mode with the dice restores HP on a cast.
	world.hp = int(world._effective_max_hp() * 0.5)
	var before: int = world.hp
	var skill: Dictionary = healed.duplicate(true)
	skill["shape"] = "self"
	world.original_skills.heal(skill, 30 + 8)
	check(world.hp > before, "the heal reaches the caster")
	world.hp = world._effective_max_hp()

func run() -> void:
	snapshot_user("user://")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "마법사"), "actual Main entry")
	await QA.wait_for_aden_source(self, world)
	await frames(10)
	world.set_process(false)
	world.player.set_physics_process(false)
	rules()
	var pack: bool = world.current523_aden_source_active()
	metrics["pack"] = pack
	# 1) grant tool
	var single: Dictionary = await grant("마력의 돌", false, pack)
	var bulk: Dictionary = await grant("마력의 돌", true, pack)
	metrics["single"] = single; metrics["bulk"] = bulk
	if not pack:
		# Original 523 items only (user rule 2026-12-08): without the pack the
		# self-made "(각인)" row is not listed, so nothing can be granted from it.
		check(not single.get("found",false) and not bulk.get("found",false), "without the 523 pack the 도감 lists no self-made material row " + str(single))
	elif check(single.get("found",false) and bulk.get("found",false), "the 도감 lists the original material " + str(single)):
		check(single.added == 1, "선택 아이템 1개 임시 지급 adds one " + str(single))
		check(bulk.shown and bulk.added == 100, "선택 아이템 100개 임시 지급 adds 100 in one press " + str(bulk))
	check(world._playtest_grant_limit({"slot":"weapon","type":"한손검"}) == 10 and world._playtest_grant_limit({"name":"마력의 돌"}) == 1000, "equipment keeps the small limit, stacks take up to 1000")
	# 2) physical original material pays a reference-profile cost (pack only).
	if pack:
		var c = world.original_skills.catalog
		var weak: Dictionary = {}
		for r: Dictionary in c.records:
			if str(r.name) == "위크니스" and (r.get("classes",[r.get("class","")]) as Array).has("마법사"): weak = r; break
		if check(not weak.is_empty(), "위크니스 record"):
			var resolved: Dictionary = c.resolve(weak)
			for key: Variant in world.inventory.keys():
				if str(key) in ["마력의 돌", "마력의 돌 (각인)"]: world.inventory.erase(key)
			var plan: Dictionary = world.original_skills.material_plan(resolved)
			metrics["weakness_plan"] = {"reason":plan.reason,"physical":plan.get("physical_materials",[]).size(),"applied":resolved.get("source523",{}).get("applied",[])}
			check(str(plan.reason).is_empty() and plan.get("physical_materials",[]).size() == 1, "위크니스 quotes the physical 마력의 돌 (각인) · 원본#254 stack " + str(metrics.weakness_plan))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	print("SKILL_MATERIAL_NATIVE_GRANT_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"metrics":metrics}, bool(metrics.get("pack", false)), "physical original material paying a skill cost")))
	quit(0 if failures.is_empty() else 1)
