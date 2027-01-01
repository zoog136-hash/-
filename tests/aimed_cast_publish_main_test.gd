extends SceneTree
## An attack skill registered on a target (single, or the area around it:
## 프로즌 클라우드, 미티어 스트라이크) pays vitals and materials; its impact comes
## later and publishes itself. Only the plain single ones kept the shown stats:
## AUTO built the whole HUD again on every cast of the others. Actual Main,
## every such skill of the catalog and the edge cases: what is shown after the
## cast must be what a full publish shows.
const QA = preload("res://tests/qa_class_selection.gd")
const MONSTER = preload("res://scenes/Monster.tscn")
const SERVICE = preload("res://scripts/skills/skill_service.gd")
const MODES: Array[String] = ["attack", "status", "turn_undead"]
var checks: int = 0
var failures: Array[String] = []
var light: Array[String] = []
var heavy: Array[String] = []
var refused: Array[String] = []
var world: Node
var skills: Object
var target: Node

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("AIMED_CAST_PUBLISH_FAIL: ", label)
	return ok

func shown() -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in world.hud.character_state: out["state." + str(key)] = JSON.stringify(world.hud.character_state[key], "", true, true)
	if world.hud.get("hp_bar") != null: out["hp_bar"] = [world.hud.hp_bar.value, world.hud.hp_bar.max_value]
	out["player"] = JSON.stringify(world.hud.get("_player_values"))
	var nodes: Array = [world.hud]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		nodes.append_array(node.get_children())
		if node is Label or node is Button or node is RichTextLabel: out[str(world.hud.get_path_to(node))] = [node.text, node.visible]
	return out

func settle() -> void:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.hp = int(world._effective_max_hp() * 0.8)
	world.mp = int(world._effective_max_mp() * 0.9)
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	target.hp = target.max_hp
	world._update_hud()
	world._refresh_equipment_effects()

## Casts and compares; 1 = the full publish was skipped, 0 = it ran, -1 = refused.
func cast(skill: Dictionary, label: String) -> int:
	settle()
	var full: int = world.hud_publish_counts.full
	if not skills._commit_cast(skill, str(skill.mode), target, false, Vector2.INF, Vector2.INF): return -1
	var skipped: bool = world.hud_publish_counts.full == full
	check(not world.pending_attack.is_empty(), label + ": the motion is registered")
	var first: Dictionary = shown()
	world._update_hud()
	var last: Dictionary = shown()
	var different: Array = first.keys().filter(func(key: String) -> bool: return first[key] != last.get(key))
	check(different.is_empty() and first.size() == last.size(), "%s: same as a full publish (differs: %s)" % [label, str(different.slice(0, 6))])
	check(int(world.hud.character_state.hp) == world.hp and int(world.hud.character_state.mp) == world.mp, label + ": the new HP and MP are shown")
	return 1 if skipped else 0

func around(changes: Dictionary = {}) -> Dictionary:
	var skill: Dictionary = {"id":"test_aimed", "name":"시험 폭풍", "class":"공용", "mode":"attack", "attack_type":"magic", "shape":"target_circle", "aimed523":true,
		"radius":120.0, "range":400.0, "mp":3, "hp":0, "items":{}, "power":10, "stats":{}, "statuses":[], "cooldown":0.0, "duration":5.0, "cast_time":0.4}
	skill.merge(changes, true)
	return skill

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for index: int in 3: await process_frame
	if not check(QA.enter_game(world), "the class confirmation enters the game"): return finish()
	world.set_process(false)
	world.save_timer = -100000.0
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world._clear_monsters()
	world.max_hp = 9000
	world.max_mp = 9000
	target = MONSTER.instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"aimed_cast_fixture", "hp":900000, "lv":1, "mr":0, "ac":0}, world.player, world, null)
	target.set_physics_process(false)
	target.global_position = world.player.global_position + Vector2(0, 40)
	world.selected_monster = target
	skills = world.original_skills
	var aimed: int = 0
	for record: Dictionary in skills.catalog.records:
		if str(record.get("mode", "")) not in MODES: continue
		var skill: Dictionary = skills.catalog.resolve(record)
		if SERVICE.is_area_cast(skill) and not SERVICE._targeted_area(skill): continue
		if not skill.has("cast_time") or not skill.has("range"): continue # not usable without its original row
		for item: String in skill.get("items", {}): world.inventory[item] = 50
		var label: String = str(skill.get("name"))
		match cast(skill, label):
			1: light.append(label)
			0: heavy.append(label)
			_: refused.append(label)
		if SERVICE._targeted_area(skill): aimed += 1
		world.active_skill_buffs.clear()
		skills.stacks.clear()
	check(aimed > 0, "the catalog has attacks around a target")
	var storm: Dictionary = around()
	check(SERVICE._targeted_area(storm) and cast(storm, "an attack around its target") == 1, "an attack around its target keeps the shown stats")
	check(cast(storm, "again") == 1, "and the next one")
	check(cast(around({"shape":"single"}), "a single attack") == 1, "a single attack still does")
	check(cast(around({"mode":"status", "shape":"single"}), "a status") == 1, "a status attack does too")
	check(cast(around({"hp":7}), "an HP cost") == 1, "an HP cost is a vital")
	# The caster's own changes keep the full publish.
	check(cast(around({"reference_approx523":true, "reference_self_buff":{"duration":5.0, "stats":{"atk":7}}}), "a buff of its own") == 0, "a cast that buffs its caster publishes in full")
	world.active_skill_buffs.clear()
	check(cast(around({"source_next523":{"effect":"heal", "heal":5}}), "a follow-up") == 1, "a follow-up that gives no stat publishes its vitals")
	world.inventory["시험 촉매"] = 5
	check(cast(around({"items":{"시험 촉매":1}}), "an unreceipted material") == 0, "a material without a receipt publishes in full")
	var worn: Dictionary = {"remaining":30.0, "skill_id":"x", "skill_stats":{"atk":9}}
	for flag: String in ["break_on_cast", "break_on_attack", "stealth"]:
		world.active_skill_buffs["시험 버프"] = worn.merged({flag:true})
		check(cast(storm, "a buff with " + flag) == 0, "%s: a buff the cast ends publishes in full" % flag)
		world.active_skill_buffs.clear()
	world.active_skill_buffs["시험 버프"] = worn.duplicate()
	check(cast(storm, "a lasting buff") == 1 and world.active_skill_buffs.has("시험 버프"), "a buff that stays does not")
	world.active_skill_buffs.clear()
	settle()
	world.stat_hud_refresh_pending = true
	var full: int = world.hud_publish_counts.full
	skills._commit_cast(storm, "attack", target, false, Vector2.INF, Vector2.INF)
	check(world.hud_publish_counts.full == full + 1 and not world.stat_hud_refresh_pending, "a pending stat refresh publishes in full")
	finish()

func finish() -> void:
	print("AIMED_CAST_PUBLISH_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "light":light.size(), "full":heavy, "refused":refused.size()}))
	if world != null: world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
