extends SceneTree
## A critical hit on an AI user showed the number only; a monster also got the
## original critical picture. The picture belongs to the attacker: WeaponType and
## SpellClass hold it, spells that only target users included. Actual Main with
## the original pack: the same hit on an AI user and on a monster draws the
## same original picture, and the damage is unchanged.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const TwilightAiUser = preload("res://scripts/ai_users/ai_user_actor.gd")
const RAW := 1000
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

class OpenField extends PlayableField:
	func _init() -> void:
		bounds = Rect2(0, 0, 4000, 4000)
		data = {"map_id":"ai_critical_test", "map_name":"검증 필드"}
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
		printerr("AI_USER_CRITICAL_EFFECT_FAIL: ", label)
	return ok

func hit(target: TwilightMonster, critical: bool, weapon: int) -> Dictionary:
	world.last_monster_hit_feedback = {}
	var number: int = world.critical_effect_played
	var before: int = target.hp
	world._deal_successful_player_hit(target, RAW, critical, "melee", true, false, {"critical_weapon_type":weapon} if critical else {}, true)
	return {"lost":before - target.hp, "drawn":world.critical_effect_played - number, "original":world.last_monster_hit_feedback.get("critical_original", false), "sprite":world.last_monster_hit_feedback.get("critical_sprite", -1)}

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			pack_ran = true
			for spell: int in [39004, 65291]:
				check(int(SOURCE.row("SpellClass", spell).get("CriticalEffectSpriteID", 0)) > 0, "a spell that only targets users has its critical picture: %d" % spell)
			compare()
		world.queue_free()
		for i: int in 4: await process_frame
	print("AI_USER_CRITICAL_EFFECT_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "critical hits on actual Main")))
	quit(0 if failures.is_empty() else 1)

func compare() -> void:
	world.field_map = OpenField.new()
	world.player.global_position = Vector2(2000, 2000)
	world.ai_users.state.reset()
	world.ai_users.on_map_changed()
	var user: TwilightAiUser = world.ai_users.actors.values()[0]
	user.set_physics_process(false)
	user.global_position = Vector2(2060, 2000)
	user.max_hp = 100000000
	user.hp = user.max_hp
	user.pvp_reduction = 0
	user.damage_reduction = 0
	var monster: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(monster)
	monster.setup({"name":"검증 대상", "lv":1, "hp":100000000, "atk":0, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
	monster.set_physics_process(false)
	monster.global_position = Vector2(1940, 2000)
	for weapon: int in [1, 2, 3, 4, 6, 11]:
		var on_monster: Dictionary = hit(monster, true, weapon)
		var on_user: Dictionary = hit(user, true, weapon)
		evidence[weapon] = on_user
		check(on_monster.original and on_user.original and on_user.drawn == 1, "weapon %d draws the original critical once on both: %s, %s" % [weapon, on_monster, on_user])
		check(on_user.sprite > 0 and on_user.sprite == on_monster.sprite, "weapon %d: the same picture: %s, %s" % [weapon, on_user.sprite, on_monster.sprite])
		check(on_user.lost == hit(user, false, weapon).lost, "weapon %d: the damage does not change" % weapon)
	check(hit(user, false, 1).drawn == 0 and world.last_monster_hit_feedback.is_empty(), "a normal hit draws none")
