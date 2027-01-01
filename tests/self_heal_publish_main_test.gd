extends SceneTree
## A self heal (AUTO casts one whenever HP falls), an MP conversion and a
## cleanse pay vitals and materials. Unless the cast also changed a buff, a
## stack or the player's NPC effects, the HUD keeps the stats of its last full
## publish. Actual Main, every such skill of the catalog and the edge cases:
## what is shown after the cast must be what a full publish shows.
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var light: Array[String] = []
var world: Node
var skills: Object

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SELF_HEAL_PUBLISH_FAIL: ", label)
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
	world.hp = maxi(2, int(world._effective_max_hp() * 0.4))
	world.mp = int(world._effective_max_mp() * 0.6)
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	world._update_hud()
	world._refresh_equipment_effects()

## Casts and compares; returns whether the full publish was skipped.
func cast(skill: Dictionary, label: String) -> bool:
	settle()
	var full: int = world.hud_publish_counts.full
	var before: Array = [world.hp, world.mp]
	if not skills._commit_cast(skill, str(skill.mode), null, false, Vector2.INF, Vector2.INF): return false
	var skipped: bool = world.hud_publish_counts.full == full
	var first: Dictionary = shown()
	world._update_hud()
	var last: Dictionary = shown()
	var different: Array = first.keys().filter(func(key: String) -> bool: return first[key] != last.get(key))
	check(different.is_empty() and first.size() == last.size(), "%s: same as a full publish (differs: %s)" % [label, str(different.slice(0, 6))])
	check(int(world.hud.character_state.hp) == world.hp and int(world.hud.character_state.mp) == world.mp, label + ": the new HP and MP are shown")
	if skipped: light.append("%s %s>%s" % [label, str(before), str([world.hp, world.mp])])
	return skipped

func plain(base: Dictionary) -> Dictionary:
	var skill: Dictionary = base.duplicate(true)
	skill.merge({"id":"test_heal", "name":"시험 치유", "mode":"heal", "shape":"single", "mp":3, "hp":0, "items":{}, "heal":50, "stats":{}, "statuses":[], "cooldown":0.0, "duration":10.0}, true)
	for key: String in ["source_next523", "approx_self_child", "stealth_after", "show_recovery_buff", "local_design", "source523_block_reason", "runtime_blocked", "heal_percent", "heal_dice", "reference_heal_sp", "overflow_shield"]: skill.erase(key)
	return skill

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for index: int in 3: await process_frame
	if not check(QA.enter_game(world), "the class confirmation enters the game"): return finish()
	world.set_process(false)
	world.max_hp = 4000
	world.max_mp = 3000
	skills = world.original_skills
	var first: Dictionary = {}
	for record: Dictionary in skills.catalog.records:
		if str(record.get("mode", "")) not in ["heal", "convert", "cleanse"]: continue
		var skill: Dictionary = skills.catalog.resolve(record) if skills.catalog.has_method("resolve") else record.duplicate(true)
		for item: String in skill.get("items", {}): world.inventory[item] = 50
		if first.is_empty() and str(skill.get("mode")) == "heal": first = skill
		cast(skill, str(skill.get("name")))
	if not check(not first.is_empty(), "the catalog has a self heal"): return finish()
	# The last catalog skill may leave the player concealed.
	world.active_skill_buffs.clear()
	var heal: Dictionary = plain(first)
	check(cast(heal, "a plain heal"), "a plain heal keeps the shown stats")
	check(cast(heal, "again"), "and the next one")
	var icon: Dictionary = plain(first)
	icon.show_recovery_buff = true
	check(cast(icon, "a heal with its icon") and world.active_skill_buffs.has("시험 치유"), "the recovery icon alone moves no stat")
	world.active_skill_buffs.erase("시험 치유")
	var neutral: Dictionary = {"remaining":3.0, "skill_id":"x", "skill_stats":{}, "stealth":false, "break_on_damage":false, "break_on_attack":false, "drain_mp_percent":0.0, "speed":1.0}
	check(skills._icon_only_buff(neutral), "a neutral buff")
	for change: Array in [["skill_stats", {"atk":1}], ["stealth", true], ["speed", 1.2], ["drain_mp_percent", 2.0], ["break_on_damage", true], ["atk", 5], ["reference_pulse", {}]]:
		var other: Dictionary = neutral.duplicate()
		other[change[0]] = change[1]
		check(not skills._icon_only_buff(other), "%s counts" % change[0])
	var buffing: Dictionary = plain(first)
	buffing.stats = {"atk":7}
	check(not cast(buffing, "a heal with a stat buff"), "a heal that starts a buff publishes in full")
	check(cast(heal, "with that buff running"), "a heal under a running buff does not")
	world.active_skill_buffs.erase("시험 치유")
	var follow: Dictionary = plain(first)
	follow.approx_self_child = {"effect":"heal", "heal":5}
	check(cast(follow, "a heal with a follow-up"), "a follow-up effect that gives no stat publishes its vitals")
	var paid: Dictionary = plain(first)
	paid.items = {"시험 촉매":1}
	world.inventory["시험 촉매"] = 5
	check(not cast(paid, "an unreceipted material"), "a material without a receipt publishes in full")
	settle()
	world.stat_hud_refresh_pending = true
	var full: int = world.hud_publish_counts.full
	skills._commit_cast(heal, "heal", null, false, Vector2.INF, Vector2.INF)
	check(world.hud_publish_counts.full == full + 1, "a pending stat refresh publishes in full")
	finish()

func finish() -> void:
	print("SELF_HEAL_PUBLISH_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "light":light}))
	if world != null: world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
