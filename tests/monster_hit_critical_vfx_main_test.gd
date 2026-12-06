extends SceneTree
## User report 2026-12-06 "몹타격 이펙트랑 크리티컬이펙트는 왜 계속 안나오지?".
## In the real Main scene every successful player hit on a monster must leave a
## visible hit effect, and a critical must leave a critical effect, through
## TwilightMonster.take_damage -> TwilightWorld.monster_combat_feedback:
## - the original SP2 overlay when it can be drawn (needs the private pack and,
##   on Android, its cooked track; not available here),
## - otherwise the screen-protection fallback: CombatVFX.fallback_impact and
##   the damage number's "Critical"/"결정타" text heading.
## The 523 original-only rule still holds: no TWILIGHT hit art on a body the
## original declares without a hit effect, or on a non-source body while the
## original-only presentation is active; the critical heading is text.
##   godot --headless --path <repo> --script res://tests/monster_hit_critical_vfx_main_test.gd
const CLASS_QA = preload("res://tests/qa_class_selection.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const CURRENT_VIEW = preload("res://scripts/monsters/current523_source_bank_view.gd")
var checks: int = 0
var failures: Array[String] = []

## An installed original body whose declared hit overlay is or is not drawable.
class FakeBodyPreview extends PREVIEW:
	var reason: String = "current523_item_effect_cooked_overlay_missing"
	var requests: int = 0
	func installed() -> bool: return true
	func notify_current_source_damage_effect(_body: int, _target: Vector2, _attacker: Vector2, _facing: int) -> bool:
		requests += 1
		source_effect_status = {"ok":false,"reason":reason}
		return false

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MONSTER_HIT_CRITICAL_VFX_FAIL: " + label)

func _initialize() -> void: _run.call_deferred()

func entries(world: TwilightWorld, kind: String) -> Array:
	return world.combat_vfx.active.filter(func(entry: Dictionary) -> bool: return str(entry.kind) == kind)

func clear_vfx(world: TwilightWorld) -> void:
	world.combat_vfx.clear()
	world.last_monster_hit_feedback = {}

func spawn(world: TwilightWorld, offset: Vector2) -> TwilightMonster:
	var mob: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(mob)
	mob.setup({"name":"hit_vfx_fixture","hp":1000000000,"lv":1,"atk":0},world.player,world,null)
	mob.hp = 1000000000
	mob.global_position = world.player.global_position + offset
	mob.set_physics_process(false)
	return mob

func attach_body(mob: TwilightMonster, reason: String) -> FakeBodyPreview:
	var view = CURRENT_VIEW.new()
	var preview := FakeBodyPreview.new()
	preview.reason = reason
	preview.source_selection_status = {"ok":true,"sprite_id":900000 + mob.get_instance_id() % 1000}
	view._preview = preview
	view.add_child(preview)
	mob.add_child(view)
	mob.source_m_view = view
	return preview

## The live fallback impact on `mob` with the expected critical flag.
func impact_on(world: TwilightWorld, mob: TwilightMonster, critical: bool) -> bool:
	for entry: Dictionary in entries(world, "impact"):
		if bool(entry.get("fallback",false)) and bool(entry.critical) == critical and (entry.point as Vector2).distance_to(mob.combat_hit_position()) < 0.5: return true
	return false

func critical_number(world: TwilightWorld, mob: TwilightMonster) -> Dictionary:
	for entry: Dictionary in entries(world, "number"):
		if bool(entry.critical) and (entry.point as Vector2).distance_to(mob.combat_caption_position()) < 0.5: return entry
	return {}

func _run() -> void:
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(CLASS_QA.enter_game(world), "gameplay entry")
	world.set_process(false)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world.save_timer = -100000
	for mob: TwilightMonster in world.monsters_root.get_children(): mob.set_physics_process(false)
	var vfx: TwilightCombatVFX = world.combat_vfx
	check(is_instance_valid(vfx) and vfx.is_inside_tree() and vfx.visible, "Main owns a visible CombatVFX in the world")
	check(vfx.host_art_suppressed(), "Main binds the original result renderer (old impact() path stays suppressed)")
	var source_only: bool = world.SOURCE_ONLY_HOST_FX.active(world.player)
	check(not source_only, "this container has no 523 pack: host presentation")
	var mob: TwilightMonster = spawn(world, Vector2(48, 0))

	# 1. Ordinary non-critical hit (the real damage path).
	clear_vfx(world)
	world._deal_successful_player_hit(mob, 10, false, "melee", true, false, {}, true)
	var feedback: Dictionary = world.last_monster_hit_feedback
	check(feedback.get("hit") == "no_source_body" and not bool(feedback.get("critical", true)), "normal hit reaches monster_combat_feedback without a critical flag")
	check(impact_on(world, mob, false), "normal hit draws a hit effect on the monster")
	check(critical_number(world, mob).is_empty(), "normal hit has no critical number")

	# 2. Ordinary critical hit with a resolved WeaponType (sword 1).
	clear_vfx(world)
	world._deal_successful_player_hit(mob, 10, true, "melee", true, false, {"critical_weapon_type":1}, true)
	feedback = world.last_monster_hit_feedback
	check(bool(feedback.get("critical", false)), "critical flag reaches monster_combat_feedback")
	check(impact_on(world, mob, true), "critical hit draws a critical-sized hit effect")
	var number: Dictionary = critical_number(world, mob)
	check(not number.is_empty(), "critical damage number is recorded with the critical style")
	check(not bool(feedback.get("critical_original", true)) and bool(feedback.get("critical_heading", false)), "no original Critical sprite here, so the text heading is shown")
	check(bool(number.get("caption", false)) and str(number.get("title", "")) == "Critical" and float(number.get("critical_width", 0.0)) > 0.0, "the critical number carries a drawable Critical heading")

	# 3. Skill critical (by_spell, not an ordinary attack: no weapon type).
	clear_vfx(world)
	world._deal_successful_player_hit(mob, 10, true, "magic", true, true)
	feedback = world.last_monster_hit_feedback
	check(bool(feedback.get("critical", false)) and bool(feedback.get("critical_heading", false)), "skill critical shows the critical heading")
	check(impact_on(world, mob, true), "skill critical draws a hit effect")

	# 4. Final blow keeps its existing presentation: a hit effect and the
	# critical-styled number, no title above the target.
	clear_vfx(world)
	mob.take_damage(10, true, "", 0, true)
	number = critical_number(world, mob)
	check(bool(world.last_monster_hit_feedback.get("final_blow", false)) and impact_on(world, mob, true), "final blow reaches the feedback and draws a hit effect")
	check(not number.is_empty() and not bool(number.get("caption", true)), "final blow adds no title above the target")

	# 5. Rapid multi-hit criticals: every number stays, one heading at a spot.
	clear_vfx(world)
	world._deal_successful_player_hit(mob, 10, true, "melee", true, false, {"critical_weapon_type":1}, true)
	world._deal_successful_player_hit(mob, 11, true, "melee", true, false, {"critical_weapon_type":1}, true)
	var headings: int = entries(world, "number").filter(func(entry: Dictionary) -> bool: return bool(entry.caption)).size()
	check(entries(world, "number").size() == 2 and headings == 1, "rapid criticals keep both numbers without stacking headings")

	# 6. The effects are actually drawn by the visible CombatVFX canvas item.
	clear_vfx(world)
	world._deal_successful_player_hit(mob, 10, true, "melee", true, false, {"critical_weapon_type":1}, true)
	vfx.impact_visual_limit = vfx.CAPACITY
	var drawn: bool = false
	for frame: int in range(3):
		await process_frame
		if vfx.impact_draws > 0: drawn = true
	check(drawn, "fallback impact is drawn by the CombatVFX canvas item")
	check(vfx.is_processing() and not entries(world, "impact").is_empty(), "fallback impact is live in the CombatVFX pool")

	# 7. 523 original-only presentation (the phone with the pack installed).
	world.player.original_source_preview._current523_source_only = true
	await process_frame
	check(world.SOURCE_ONLY_HOST_FX.active(world.player), "original-only presentation active")
	# 7a. Non-source body: no TWILIGHT hit art, the critical heading stays.
	clear_vfx(world)
	world._deal_successful_player_hit(mob, 10, true, "melee", true, false, {"critical_weapon_type":1}, true)
	check(not impact_on(world, mob, true) and not bool(world.last_monster_hit_feedback.get("fallback_impact", true)), "original-only: no TWILIGHT hit art on a non-source body")
	check(bool(critical_number(world, mob).get("caption", false)), "original-only: the critical heading (text) is still shown")
	# 7b. Original body that declares a hit effect the phone could not draw
	# (cooked pack without the combat_feedback track).
	var declared: TwilightMonster = spawn(world, Vector2(-48, 0))
	var declared_preview: FakeBodyPreview = attach_body(declared, "current523_item_effect_cooked_overlay_missing")
	clear_vfx(world)
	world._deal_successful_player_hit(declared, 10, false, "melee", true, false, {}, true)
	check(declared_preview.requests == 1 and world.last_monster_hit_feedback.get("hit") == "unavailable", "original body hit asks for its original overlay first")
	check(impact_on(world, declared, false), "original-only: an undrawable declared hit effect gets the fallback")
	clear_vfx(world)
	world._deal_successful_player_hit(declared, 10, true, "melee", true, false, {"critical_weapon_type":1}, true)
	check(impact_on(world, declared, true) and bool(critical_number(world, declared).get("caption", false)), "original-only: critical on that body shows effect and heading")
	# 7c. Original body the original declares without a hit effect (유카).
	var undeclared: TwilightMonster = spawn(world, Vector2(0, 48))
	var undeclared_preview: FakeBodyPreview = attach_body(undeclared, "current523_damage_effect_not_declared")
	clear_vfx(world)
	world._deal_successful_player_hit(undeclared, 10, false, "melee", true, false, {}, true)
	world._deal_successful_player_hit(undeclared, 10, false, "melee", true, false, {}, true)
	check(world.last_monster_hit_feedback.get("hit") == "none" and undeclared_preview.requests == 1, "undeclared body is looked up once and cached")
	check(entries(world, "impact").is_empty(), "original-only: no hit effect is invented for an undeclared body")
	world.player.original_source_preview._current523_source_only = false

	print("MONSTER_HIT_CRITICAL_VFX_RESULT " + JSON.stringify({"checks":checks,"failures":failures,"impact_drawn":drawn}))
	world.queue_free()
	await process_frame
	quit(1 if not failures.is_empty() else 0)
