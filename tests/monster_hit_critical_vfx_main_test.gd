extends SceneTree
## Actual Main outgoing hits: original overlay only, no invented fallback.
const CLASS_QA = preload("res://tests/qa_class_selection.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const CURRENT_VIEW = preload("res://scripts/monsters/current523_source_bank_view.gd")
var checks: int = 0
var failures: Array[String] = []

## An installed original body whose declared hit overlay is or is not drawable.
class FakeBodyPreview extends PREVIEW:
	var reason: String = "current523_item_effect_cooked_overlay_missing"
	var requests: int = 0
	var drawable: bool = false
	func installed() -> bool: return true
	func notify_current_source_damage_effect(_body: int, _target: Vector2, _attacker: Vector2, _facing: int) -> bool:
		requests += 1
		source_effect_status = {"ok":drawable,"reason":reason}
		return drawable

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
	world.player.original_source_preview._current523_source_only = true
	await process_frame
	check(world.SOURCE_ONLY_HOST_FX.active(world.player), "original-only presentation active")
	var mob: TwilightMonster = spawn(world, Vector2(48, 0))
	clear_vfx(world)
	world._deal_successful_player_hit(mob, 10, false, "melee", true, false, {}, true)
	check(world.last_monster_hit_feedback.get("hit") == "no_source_body", "source body absent")
	check(entries(world, "impact").is_empty() and critical_number(world, mob).is_empty(), "no invented impact or critical")

	var declared: TwilightMonster = spawn(world, Vector2(-48, 0))
	var preview: FakeBodyPreview = attach_body(declared, "current523_item_effect_cooked_overlay_missing")
	clear_vfx(world)
	world._deal_successful_player_hit(declared, 10, true, "melee", true, false, {"critical_weapon_type":1}, true)
	check(preview.requests == 1 and world.last_monster_hit_feedback.get("hit") == "unavailable", "asks for the original even when the pack track is missing")
	check(entries(world, "impact").is_empty(), "missing original track cannot draw substitute art")
	check(not critical_number(world, declared).is_empty() and bool(world.last_monster_hit_feedback.get("critical", false)), "critical damage information stays available")
	preview.drawable = true
	clear_vfx(world)
	world._deal_successful_player_hit(declared, 10, false, "melee", true, false, {}, true)
	check(preview.requests == 2 and world.last_monster_hit_feedback.get("hit") == "shown", "a missing installed track can recover without a restart")
	check(entries(world, "impact").is_empty(), "original renderer handling the effect does not also draw a fallback")

	var undeclared: TwilightMonster = spawn(world, Vector2(0, 48))
	var absent: FakeBodyPreview = attach_body(undeclared, "current523_damage_effect_not_declared")
	clear_vfx(world)
	world._deal_successful_player_hit(undeclared, 10, false, "melee", true, false, {}, true)
	world._deal_successful_player_hit(undeclared, 10, false, "melee", true, false, {}, true)
	check(world.last_monster_hit_feedback.get("hit") == "none" and absent.requests == 1, "undeclared overlay stays absent and is cached")
	check(entries(world, "impact").is_empty(), "no hit effect is invented for an undeclared body")
	# Every critical asks for an original critical effect: skill/proc criticals
	# (no weapon type of their own) use the worn weapon's WeaponType, and
	# unarmed criticals still reach the original shared Critical request.
	world.equipped_items.weapon = {"name":"Critical routing sword","slot":"weapon","type":"한손검","atk":1}
	world._invalidate_equipment_static()
	check(world._critical_effect_weapon_type() == 1, "worn one-hand sword resolves original WeaponType 1")
	clear_vfx(world)
	world._deal_successful_player_hit(mob, 10, true, "magic", true, true, {}, false)
	check(bool(world.last_monster_hit_feedback.get("critical", false)) and int(world.last_monster_hit_feedback.get("critical_weapon_type", 0)) == 1, "a skill critical requests the worn weapon's original critical")
	world.equipped_items.weapon = {"name":"Critical routing scythe","slot":"weapon","type":"사이드","atk":1}
	world._invalidate_equipment_static()
	check(world._critical_effect_weapon_type() == 84, "worn scythe resolves original WeaponType 84")
	world.equipped_items.weapon = {}
	world._invalidate_equipment_static()
	check(world._critical_effect_weapon_type() == 0, "unarmed has no weapon critical of its own")
	# A re-selected player body (weapon swap, class card, polymorph) keeps the
	# world-anchored combat feedback of an already resolved hit playing.
	var player_preview: Node2D = world.player.original_source_preview
	var feedback := PREVIEW.new()
	world.player.add_child(feedback)
	feedback.set_as_top_level(true)
	feedback._reference_overlay_parent = {"consumer":"weapon_critical"}
	var pose := PREVIEW.new()
	world.player.add_child(pose)
	pose._reference_overlay_parent = {"consumer":"spell_effect"}
	player_preview._overlay_nodes.append(feedback)
	player_preview._overlay_nodes.append(pose)
	player_preview.clear()
	check(is_instance_valid(feedback) and player_preview._overlay_nodes.has(feedback), "player body reset keeps an in-flight critical effect")
	check(not is_instance_valid(pose), "player body reset still frees its own attached overlays")
	player_preview.clear_current523_combat_feedback()
	check(not player_preview._overlay_nodes.has(feedback), "combat cleanup still retires the critical effect")
	world.player.original_source_preview._current523_source_only = false
	print("MONSTER_HIT_CRITICAL_VFX_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	world.queue_free()
	await process_frame
	quit(1 if not failures.is_empty() else 0)
