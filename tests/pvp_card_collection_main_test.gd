extends SceneTree
## Card collections whose original reward is a PvP reduction ignore, a percent
## PvP reduction or a PvP evasion (ignore) stayed "현재 전투 효과 미지원" with
## every card owned (57 of the 1,793): the rows were renamed to their
## pvp_* codes on 2026-12-07 and the native rules' list was not. Actual Main
## with the original pack: register the last card, exchange real hits with an
## AI user, save, and open the save in a new Main.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const TwilightAiUser = preload("res://scripts/ai_users/ai_user_actor.gd")
const Cards = preload("res://scripts/card_draw_fusion.gd")
## code -> [number it changes, original rows]
const UNLOCKED: Dictionary = {
	"pvp_reduction_ignore:flat":["ignore", 30], "pvp_damage_reduction:percent":["reduction_pct", 8], "pvp_reduction_ignore:percent":["ignore_pct", 3],
	"pvp_melee_evasion:flat":["evasion_melee", 4], "pvp_ranged_evasion:flat":["evasion_ranged", 3],
	"pvp_melee_evasion_ignore:flat":["pierce_melee", 7], "pvp_ranged_evasion_ignore:flat":["pierce_ranged", 5]}
const RAW := 100000
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var npc: TwilightMonster
var pack_ran: bool = false

class OpenField extends PlayableField:
	func _init() -> void:
		bounds = Rect2(0, 0, 4000, 4000)
		data = {"map_id":"pvp_cards_test", "map_name":"검증 필드"}
	func walkable(p: Vector2) -> bool: return bounds.has_point(p)
	func point_clear(_p: Vector2, _padding: float = 24.0) -> bool: return true
	func is_safe(_p: Vector2) -> bool: return false
	func line_clear(_from: Vector2, _to: Vector2) -> bool: return true
	func path(_from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([to])
	func region_at(_p: Vector2) -> Dictionary: return {"id":"field", "type":"combat"}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PVP_CARD_COLLECTION_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func enter() -> bool:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await frames(6)
	if not check(QA.enter_game(world), "character ready"): return false
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	return check(world.card_collections.problem.is_empty(), "original collections are loaded")

func leave() -> void:
	world.queue_free()
	await frames(6)

func run() -> void:
	if PRESENCE.definitions():
		if await enter():
			pack_ran = true
			original_units()
			var collected: Variant = collect()
			var targets: Dictionary = collected if collected is Dictionary else {}
			await leave()
			if check(targets.size() == UNLOCKED.size(), "each reward was tried") and await enter(): reopened(targets)
		if is_instance_valid(world): await leave()
	print("PVP_CARD_COLLECTION_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "PvP card collections on actual Main")))
	quit(0 if failures.is_empty() else 1)

func code_of(effect: Dictionary) -> String:
	return str(effect.key) + ":" + str(effect.unit)

func bonus_type(effect: Dictionary) -> String:
	return str(effect.source_original.bonus_type.Name)

func blocked(id: String, code: String) -> bool:
	return world.card_collections.core.availability[id].has("effect_unsupported:" + code)

## Every row of the three codes is applied in its original unit; the PVP 대미지
## 증가 row has a code of its own (rules523_collect_main_test measures it).
func original_units() -> void:
	var counts: Dictionary = {}
	for row: Dictionary in world.card_collections.core.definitions:
		for effect: Dictionary in row.effects:
			var code: String = code_of(effect)
			var kind: String = bonus_type(effect)
			if kind == "PVPPierceDamageReductionPercent":
				counts["increase"] = int(counts.get("increase", 0)) + 1
				check(code == "pvp_damage_amplification:percent" and not blocked(str(row.id), code), "PVP 대미지 증가 has its own code: " + str(row.name))
			elif UNLOCKED.has(code):
				counts[code] = int(counts.get(code, 0)) + 1
				check(not blocked(str(row.id), code), "applied: " + str(row.name) + " " + code)
				var raw: Dictionary = effect.source_original
				var expected: float = float(raw.bonus.Value) / (float(raw.ui_unit.Denominator) if effect.unit == "percent" else 1.0)
				check(is_equal_approx(float(effect.value), expected) and float(effect.value) < 10.0, "original unit: " + str(effect.label))
	evidence["rows"] = counts
	for code: String in UNLOCKED: check(int(counts.get(code, 0)) == int(UNLOCKED[code][1]), "original rows of " + code + ": " + str(counts))

## One collection per code whose only obstacle was that code, not owned yet.
func pick(code: String) -> Dictionary:
	for row: Dictionary in world.card_collections.snapshot():
		if row.effects.size() != 1 or code_of(row.effects[0]) != code or bonus_type(row.effects[0]) == "PVPPierceDamageReductionPercent": continue
		if row.requirements.any(func(member: Dictionary) -> bool: return bool(member.get("awakened", false))): continue
		if row.problems.any(func(problem: String) -> bool: return not problem.begins_with("effect_unsupported:")) or row.conditions_met: continue
		return row
	return {}

func register(member: Dictionary) -> void:
	for record: Dictionary in world.catalog_db[str(member.category)]:
		if Cards.card_id(record) != str(member.id): continue
		var given: Dictionary = world.card_draw_fusion.receive_source_card(str(member.category), record, {"card_id":int(record.source_card_id)})
		check(given.get("ok", false), "registered " + str(member.name))
	world._update_hud()

func fighter() -> TwilightAiUser:
	if world.current523_aden_play_active: world.close_current523_aden_play(false)
	world.field_map = OpenField.new()
	world.player.global_position = Vector2(1600, 1600)
	world.ai_users.state.reset()
	world.ai_users.on_map_changed()
	var actor: TwilightAiUser = world.ai_users.actors.values()[0]
	actor.global_position = world.player.global_position + Vector2(30, 0)
	return actor

## HP an AI user with its own PvP reduction of 100 loses to one real hit.
func dealt(actor: TwilightAiUser) -> int:
	world.rng.seed = 20261207
	actor.max_hp = 100000000; actor.hp = actor.max_hp
	actor.damage_reduction = 0; actor.pvp_reduction = 100
	world._deal_successful_player_hit(actor, 1000, false, "melee")
	return actor.max_hp - actor.hp

## Outcomes of 300 real AI strikes, one RNG seed each (the seed fixes every draw
## up to the hit roll, so evasion can only turn a hit into a miss).
func strikes(actor: TwilightAiUser, kind: String) -> Array[bool]:
	var landed: Array[bool] = []
	aim(actor)
	actor.attack_power = 1000; actor.pvp_damage = 0
	for index: int in 300:
		world.rng.seed = 5000 + index
		world.hp = 1000000
		world.ai_users._strike_player(actor, kind)
		landed.append(int(world.hp) < 1000000)
	return landed

## Accuracy that leaves the hit chance below the 95% cap for the current AC.
func aim(attacker: TwilightMonster) -> void:
	attacker.melee_accuracy = -world._effective_ac() - 70
	attacker.ranged_accuracy = attacker.melee_accuracy

func monster() -> TwilightMonster:
	var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"검증 대상", "lv":1, "hp":100000000, "atk":1000, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
	actor.set_process(false)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + Vector2(-30, 0)
	return actor

## Chance (%) to be hit by the attacker and to hit it while it has DG/ER 30.
## The ordinary DG/ER share is added back: one card can complete a second
## collection that gives ordinary evasion.
func chances(actor: TwilightMonster) -> Dictionary:
	aim(actor)
	actor.armor_class = 0
	world.original_skills.status.set_modifiers(actor, "fixture", 60, {"dg":30, "er":30})
	var out: Dictionary = {}
	for kind: String in ["melee", "ranged"]:
		var ordinary: int = world._effective_er() if kind == "ranged" else world._effective_dg()
		out["in_" + kind] = snappedf(world._monster_hit_chance(actor, kind) * 100.0 + world.monster_hit_multiplier(actor) * ordinary, 0.001)
		out["out_" + kind] = snappedf(world.original_skills.physical_hit_chance(0, actor, kind) * 100.0, 0.001)
	world.original_skills.status.remove_modifiers(actor, "fixture")
	return out

## HP the player loses to one real strike of an AI user.
func suffered(actor: TwilightAiUser) -> int:
	world.rng.seed = 20261207
	world.hp = 1000000
	actor.attack_power = RAW; actor.pvp_damage = 0; actor.melee_accuracy = 100000
	world.ai_users._strike_player(actor, "melee")
	return 1000000 - int(world.hp)

func numbers(actor: TwilightAiUser) -> Dictionary:
	return {"ignore":world._pvp_stat("pvp_reduction_ignore"), "ignore_pct":world._pvp_stat("pvp_reduction_ignore_pct"),
		"reduction_pct":world._pvp_stat("pvp_damage_reduction_pct"), "dealt":dealt(actor), "suffered":suffered(actor),
		"evasion_melee":world.pvp_evasion_stat("melee"), "evasion_ranged":world.pvp_evasion_stat("ranged"),
		"pierce_melee":world.pvp_evasion_ignore_stat("melee"), "pierce_ranged":world.pvp_evasion_ignore_stat("ranged"),
		"ai":chances(actor), "npc":chances(npc),
		"monster":world._pve_damage_after_item_buffs(RAW, 0.0, "melee", false)}

func collect() -> Dictionary:
	var targets: Dictionary = {}
	var actor: TwilightAiUser = fighter()
	npc = monster()
	for code: String in UNLOCKED:
		var row: Dictionary = pick(code)
		if not check(not row.is_empty(), "a collection waits only for " + code): continue
		var id: String = str(row.id)
		var missing: Array = row.requirements.filter(func(member: Dictionary) -> bool: return not member.met)
		for member: Dictionary in missing.slice(0, -1): register(member)
		check(not world.card_collections._completed.has(id), "one card short: " + str(row.name))
		var attack_kind: String = "ranged" if code.contains("ranged") else "melee"
		var evasion: bool = code.contains("_evasion:")
		var before: Dictionary = numbers(actor)
		var landed: Array[bool] = []
		if evasion: landed = strikes(actor, attack_kind)
		var others: Dictionary = world.card_collections._completed.duplicate()
		register(missing[-1])
		evidence["also:" + code] = world.card_collections.snapshot().filter(func(entry: Dictionary) -> bool: return entry.completed and not others.has(str(entry.id)) and str(entry.id) != id).map(func(entry: Dictionary) -> String: return str(entry.name) + " " + str(entry.effects[0].label))
		var after: Dictionary = numbers(actor)
		evidence[code] = [str(row.name), row.effects[0].label, before, after]
		check(world.card_collections._completed.has(id), "the last card completes " + str(row.name))
		var done: Array[String] = [id]
		check(world.card_collections.completion_notices(done).any(func(notice: Dictionary) -> bool: return notice.lines.has(str(row.effects[0].label))), "its notice names the reward: " + str(row.effects[0].label))
		var gain: float = float(row.effects[0].value)
		var field: String = UNLOCKED[code][0]
		for other: Array in UNLOCKED.values():
			var name: String = other[0]
			check(is_equal_approx(float(after[name]) - float(before[name]), gain if name == field else 0.0), "%s changes %s by its own value: %s -> %s" % [code, name, before[name], after[name]])
		check(int(after.dealt) - int(before.dealt) == (int(gain) if field == "ignore" else 0), "a real hit on an AI user: %d -> %d" % [before.dealt, after.dealt])
		if field == "reduction_pct":
			check(int(before.suffered) > 1000 and absi(int(after.suffered) - int(round(float(before.suffered) * (100.0 - float(after[field])) / (100.0 - float(before[field]))))) <= 2, "a real AI strike is %s%% weaker: %d -> %d" % [gain, before.suffered, after.suffered])
		else: check(after.suffered == before.suffered, "the AI's strike is unchanged")
		check(after.monster == before.monster and after.npc == before.npc, "monster combat never reads it: %s -> %s" % [before.npc, after.npc])
		for side: String in before.ai:
			# 1 DG/ER is one point of the hit chance, and a strike on the player
			# has the existing ×3 (monster_hit_multiplier).
			var step: float = 0.0
			if evasion and side == "in_" + attack_kind: step = -3.0 * gain
			if code.contains("_evasion_ignore:") and side == "out_" + attack_kind: step = gain
			check(absf(float(after.ai[side]) - float(before.ai[side]) - step) < 0.01, "%s %s: %s -> %s" % [code, side, before.ai[side], after.ai[side]])
		if evasion:
			var now: Array[bool] = strikes(actor, attack_kind)
			var dodged: int = 0
			for index: int in landed.size():
				if landed[index] and not now[index]: dodged += 1
				check(landed[index] or not now[index], "evasion never turns a miss into a hit")
			evidence[code].append([landed.count(true), now.count(true)])
			check(dodged > 0 and landed.count(true) < landed.size(), "real AI strikes miss more often: %d -> %d of %d" % [landed.count(true), now.count(true), landed.size()])
		targets[id] = str(row.name)
	world.hp = world._effective_max_hp()
	world.hud._navigate("ai_users")
	var shown: Label = world.hud.workspace.find_child("AiUserPvpStats", true, false) as Label
	check(shown != null and shown.text.ends_with("회피 근%d/원%d · 회피 무시 근%d/원%d" % [world.pvp_evasion_stat("melee"), world.pvp_evasion_stat("ranged"), world.pvp_evasion_ignore_stat("melee"), world.pvp_evasion_ignore_stat("ranged")]), "the AI user window lists the evasion numbers: " + (shown.text if shown != null else ""))
	evidence["values"] = values()
	check(world._save_game(true) == OK, "saved")
	# The save holds only the owned cards, so one written while these
	# collections were blocked is the same file.
	check(not FileAccess.get_file_as_string(world.save_path()).contains(str(targets.keys()[0])), "no completion is stored in the save")
	return targets

func values() -> Array:
	return [world._pvp_stat("pvp_reduction_ignore"), world._pvp_stat("pvp_reduction_ignore_pct"), world._pvp_stat("pvp_damage_reduction_pct"),
		world.pvp_evasion_stat("melee"), world.pvp_evasion_stat("ranged"), world.pvp_evasion_ignore_stat("melee"), world.pvp_evasion_ignore_stat("ranged")]

func reopened(targets: Dictionary) -> void:
	for id: String in targets: check(world.card_collections._completed.has(id), "a save that already owns the cards completes on load: " + targets[id])
	check(evidence.values == values(), "the values survive the restart")
	check(world.card_collections.reconcile().is_empty(), "an old completion is not announced again")
