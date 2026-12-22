extends "res://tests/quickslot_register523_main_test.gd"
## --actual-source: original definitions/UI installed in an isolated profile.
## The target provides geometry only and stands with the player on real open
## ground: a cast is refused in a village (2026-12-12, 8191b97e) and a player on
## a blocked cell is returned to one. No test data is used for
## the spell-to-ammo relationship or the player's attack/quickslot path.
const SKILLS = preload("res://scripts/skills/player_skills523.gd")
const SELECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const ADMITTED := "lmref_e7daaee0ed794006"
const AMMO := 277633
const SCYTHE := 185774

func _link(kind: String, unit: String, value: int, level: int = 0) -> Dictionary:
	return {"link":{"MinSpellLevel":level}, "type":{"Name":kind}, "unit":{"Name":unit},
		"bonus":{"Value":value,"BonusApplicationTypeID":0,"BonusApplicationTargetID":0}}

func _unit_checks() -> void:
	var base: Dictionary = _link("AmmoClassID", "ItemClassID", 321)
	check(SKILLS.visual_ammo_id({"bonuses":[base]}) == 321, "sole direct ItemClass reference follows the original profile")
	check(SKILLS.visual_ammo_id({}) == 0 and SKILLS.visual_ammo_id({"bonuses":[base,base]}) == 0, "absent and ambiguous references are not rendered")
	check(SKILLS.visual_ammo_id({"bonuses":[_link("AmmoClassID", "SpriteID", 321)]}) == 0
		and SKILLS.visual_ammo_id({"bonuses":[_link("AmmoClassID", "ItemClassID", 321, 1)]}) == 0,
		"a different unit and a rank-dependent entry are not base ammunition")
	for kind: String in ["FirstOfAllAmmoClassID","ChangeAttackChangeAmmoClassID"]:
		check(SKILLS.visual_ammo_id({"bonuses":[base,_link(kind, "ItemClassID", 654)]}) == 0, "the existing owner retains conditional " + kind)
	check(not SELECT.spell_ammo(321, {"current523_source_bank":{}}).get("ok",true), "a missing bank stays unconfigured")

func run() -> void:
	_unit_checks()
	if "--actual-source" in OS.get_cmdline_user_args():
		await _original_cast()
	print("SOURCE_SPELL_AMMO_MAIN_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, "--actual-source" in OS.get_cmdline_user_args(), "original spell ammo cast on actual Main", "-- --actual-source")))
	quit(0 if failures.is_empty() else 1)

func _original_cast() -> void:
	if not check(not OS.get_environment("XDG_DATA_HOME").is_empty() and not FileAccess.file_exists("user://twilight_v20_save.json"), "a fresh isolated profile"): return
	root.size = Vector2i(1280, 574)
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	world.set_physics_process(false)
	world.save_timer = -100000.0
	if check(QA.enter_game(world, "사신") and SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA, "original class and verified definitions on Main"):
		await frames(25)
		await _use_quickslot(world)
	SELECT.cooked_domain_index = {}
	world.queue_free()
	await frames()

## The raw bank has no source_action_domains, so without the cooked pack every
## effect action is refused (docs/RESOURCE_INTEGRITY_POLICY.md, 2026-11-16).
## Supply the cooked pack's domain of the arrow, whose sole original action is 0
## (bank/action-outcomes.jsonl.gz), when that pack is not installed.
func _use_cooked_domains(arrow: Dictionary) -> void:
	var sha: String = str(arrow.options.get("manifest_sha256", "")).to_lower()
	if STORE.effect_index(sha).is_empty():
		check(SELECT._action(arrow.options, arrow.flight, 0).get("reason") == "current523_effect_original_action_domain_required",
			"the raw bank alone refuses for its documented missing domains")
		var key: String = "sprite:%d" % arrow.flight
		SELECT.cooked_domain_index = {"format":STORE.EFFECT_INDEX_FORMAT,"manifest_sha256":sha,"domain_basis":STORE.EFFECT_DOMAIN_BASIS,
			"domains":{key:PackedInt32Array([0])},"compiled":{key:PackedInt32Array([0])},"excluded":{}}
	check(SELECT._action(arrow.options, arrow.flight, 0).get("ok", false), "the arrow's original action is admitted")

## Puts the player on a hunting ground of the loaded original map, with a clear
## line to a second walkable point three tiles away.
func _open_ground(world: TwilightWorld) -> Dictionary:
	var field: PlayableField = world.field_map
	for slot: Dictionary in world.field_population.slots:
		if not slot.region.get("source_rect") is Rect2i: continue
		var middle: Vector2 = field.coordinates.to_world(Vector2(slot.region.source_rect.get_center()))
		if not field.walkable(middle) or field.is_safe(middle): continue
		var offer: Dictionary = field.nearest_clear_point(middle, 4, func(at: Vector2) -> bool: return not field.is_safe(at))
		if not offer.get("ok", false): continue
		for step: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			var target: Vector2 = offer.position + step * world.tile_size * 3
			if field.walkable(target) and not field.is_safe(target) and world._has_line_of_sight_world(offer.position, target):
				world.player.global_position = offer.position
				world.player.clear_click_path()
				return {"player":offer.position, "target":target}
	return {}

func _use_quickslot(world: TwilightWorld) -> void:
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world.field_population.set_process(false)
	world._clear_monsters()
	var ground: Dictionary = _open_ground(world)
	if not check(not ground.is_empty() and not world._skill_zone_blocked(), "real open ground outside a village"): return
	world.level = 80
	world.hp = 500
	world.mp = 500
	var weapon: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % SCYTHE)
	if not check(not weapon.is_empty() and SUPPLY.commit(world,[{"item_class_id":SCYTHE,"amount":1,"bless_raw":1,"enchant":0}],
			{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}), "the real supplier grants an eligible original scythe"): return
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") != weapon.name: continue
		world._on_inventory_item_activated(str(weapon.name)+"@@@"+uid)
		break
	if not check(world._equipped_weapon_record().get("source_item_class_id") == SCYTHE, "existing equipment path equips the required scythe"): return
	world.inventory["영혼석"] = 5
	var service: TwilightOriginalSkillService = world.original_skills
	var profile: Dictionary = service.catalog.source523.profiles.get(ADMITTED, {})
	if not check(profile.get("row",{}).get("ID") == 92923 and SKILLS.visual_ammo_id(profile) == AMMO, "admitted 데스 레이븐 follows SpellBonus to original ammunition #277633"): return
	var context: Dictionary = world.player.original_source_preview._reference_request_context
	var real_bank: bool = SELECT.SOURCE.options(context).get("ok",false)
	if not real_bank:
		# Verify the selection with the installed definitions even on a host
		# without the private sprite bank. Configuration alone cannot draw it.
		context={"current523_source_bank":{"enabled":true,"schema":1,"source_snapshot":"patch523",
			"tables_zip":OS.get_environment("TWILIGHT_PATCH523_CONTENT"),
			"manifest_path":"user://missing-sprite-bank.json","manifest_sha256":"a".repeat(64)}}
		world.player.original_source_preview._reference_request_context = context
	var arrow: Dictionary = SELECT.spell_ammo(AMMO,context)
	check(arrow.get("flight") == 26079 and arrow.get("explosion") == 0, "the exact arrow selects original sprite #26079")
	if real_bank: _use_cooked_domains(arrow)
	var thunder: Dictionary = SELECT.spell_ammo(221851,context)
	check(thunder.get("flight") == 23322 and thunder.get("explosion") == 27844, "the Thunder Bolt ItemClass has distinct flight and impact sprites")
	var empty_visual: Dictionary = SELECT.spell_ammo(349714,context)
	check(empty_visual.get("flight") == 0 and empty_visual.get("explosion") == 0, "an explicit zero does not invent a projectile")
	check(not SELECT.spell_ammo(233,context).get("ok",true), "a potion cannot serve as spell ammunition")
	for bow_id: int in [853,5331]:
		var intrinsic: Dictionary = SELECT.ammo_sprite(SOURCE.row("ItemClass",bow_id),[SOURCE.row("ItemClass",337)],"flight",context)
		check(intrinsic.get("sprite_id") == 2349 and intrinsic.get("source_reference",{}).get("ammo_item_class_id") == 2712,
			"bow #%d follows the original intrinsic arrow instead of an owned silver arrow" % bow_id)
	var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(monster)
	monster.setup({"name":"과녁","hp":100000,"lv":1,"ac":0,"mr":0},world.player,world,null)
	monster.global_position = ground.target
	monster.set_physics_process(false)
	world.selected_monster = monster
	service.catalog.learned[ADMITTED] = 1
	service.catalog.revision += 1
	var index: int = world.hud.quickslot_index(0)
	world._on_quickslot_assignment_requested(index,"skill",ADMITTED)
	var view: Control = slot_control(world.hud,0)
	if not check(root.get_visible_rect().has_point(center(view)), "original quickslot is visible"): return
	var amount: int = int(world.inventory.get("영혼석",0))
	var resolved: int = world.combat_flights.resolved_count
	await tap(center(view))
	check(world.player.global_position.distance_to(ground.player) < world.tile_size, "the map keeps the player on the chosen ground")
	if not check(not world.pending_attack.is_empty() and world.pending_attack.get("kind") == "magic",
			"touching the original quickslot queues the existing moving cast: " + str(world.hud.message_label.text)): return
	var action_id: int = int(world.pending_attack.id)
	world._release_player_attack(action_id)
	world._release_player_attack(action_id)
	var flights: Array[Dictionary] = world.combat_flights.flights
	check(flights.size() == 1 and flights[0].get("source_spell_ammo_id") == AMMO, "the real release marker selects the arrow and queues one flight")
	var pixels_ready: bool = not world.combat_flights.get_children().is_empty()
	if real_bank:
		check(pixels_ready, "the installed sprite bank configures the moving overlay")
		check(pixels_ready and world.combat_flights.get_child(0).reference_bank_status.get("source_actor_id") == arrow.get("flight"),
			"the moving overlay plays the original arrow sprite")
	for frame: int in range(100):
		await physics_frame
		if world.combat_flights.flights.is_empty(): break
	check(world.combat_flights.resolved_count == resolved + 1 and world.combat_flights.flights.is_empty(), "the shot resolves once even without a sprite bank")
	check(int(world.inventory.get("영혼석",0)) == amount - 1 and world._catalog_item_from_source_id("m523:item:%d" % AMMO).is_empty(),
		"the existing soul-stone cost is paid once and the internal projectile stays out of bag stock")
	evidence = {"spell":92923,"ammo":AMMO,"flight_sprite":arrow.get("flight"),"original_sprite_configured":pixels_ready}
