extends SceneTree

const QA := preload("res://tests/qa_class_selection.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const OPTIONS := preload("res://scripts/maps/current523_aden_play_options.gd")
const PROFILE := preload("res://tests/pack_profile.gd")

const FIELD_FIXTURE = preload("res://tests/current523_aden_source_field_test.gd")

class Village extends FIELD_FIXTURE.MemoryField:
	func _villages() -> Array[Rect2i]:
		return [Rect2i(coordinates.origin + Vector2i(20,20),Vector2i.ONE)]

class QuoteProbe extends TwilightOriginalSkillService:
	var quotes := 0
	var refuse := false
	var chance := 1.0
	var roll_depths: Array[int] = []

	func _roll_skill_damage(skill: Dictionary, target: TwilightMonster) -> Dictionary:
		roll_depths.append(world._stat_memo_depth)
		return super._roll_skill_damage(skill, target)

	func material_plan(skill: Dictionary) -> Dictionary:
		quotes += 1
		if refuse: return {"reason":"fixture missing material"}
		return super.material_plan(skill)

	# The fixture checks marker, target and payment order, not hit rolls. With
	# the original 523 pack Meteor Strike reads the original hit chance (0.95)
	# and the seeded roll misses the second actor, so a hit is fixed here.
	func hit_chance(_skill: Dictionary, _target: TwilightMonster) -> float:
		return chance

	func source_reference_hits(skill: Dictionary) -> int:
		# Re-reading an effect's original count used to multiply every flight.
		if skill.get("id") == "four_flights": return 4
		return super.source_reference_hits(skill)

class CombatWorld extends "res://scripts/potion_feedback_world.gd":
	var accuracy_reads := 0
	var chance_reads := 0
	var protection_inventory_reads := 0

	func _monster_accuracy_for_attack_type(attacker: TwilightMonster, kind: String) -> int:
		accuracy_reads += 1
		return super._monster_accuracy_for_attack_type(attacker, kind)

	func _monster_chance_for_accuracy(attacker: TwilightMonster, kind: String, accuracy: int) -> float:
		chance_reads += 1
		return super._monster_chance_for_accuracy(attacker, kind, accuracy)

	func _patch523_protection_effects() -> Dictionary:
		protection_inventory_reads += 1
		return super._patch523_protection_effects()

	func _load_data() -> void:
		original_skills = QuoteProbe.new()
		original_skills.configure(self)
		super._load_data()

var checks: int = 0
var failures: Array[String] = []
var marker_effects: Array[Vector2] = []
var aside: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SKILL_AREA_COMBAT_MAIN_FAIL ", label)
	return ok

func spawn(world: TwilightWorld, point: Vector2) -> TwilightMonster:
	var target: TwilightMonster = MONSTER.instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"skill_area_fixture","hp":900000,"lv":1,"mr":0,"ac":0}, world.player, world, null)
	target.set_physics_process(false)
	target.global_position = point
	return target

func clear_cooldown(world: TwilightWorld) -> void:
	world.player.cancel_attack()
	world.skill_global_cooldown = 0.0
	world.skill_cooldowns.clear()

func marker(world: TwilightWorld) -> void:
	var id: int = int(world.pending_attack.get("id", -1))
	world._release_player_attack(id)
	world._release_player_attack(id) # A repeated marker cannot apply a second hit.

func run() -> void:
	# The fixture needs no installed map. With --source523-pack the autoload
	# selected the pack's map this launch: Main boots with exactly that
	# selection moved aside (restored byte-identical); the rest of the pack stays.
	aside = PROFILE.set_aside([OPTIONS.PATH])
	var node: Node = load("res://Main.tscn").instantiate()
	node.set_script(CombatWorld)
	var world := node as CombatWorld
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world), "enter the actual Main scene")
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world.field_population.set_process(false)
	world._clear_monsters()
	if not check(world.field_map == null, "this combat fixture runs without an installed map"):
		world.queue_free()
		finish({})
		return
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-16, -16, 48, 48)
	grid.cell_size = Vector2.ONE * world.tile_size
	grid.update()
	grid.set_point_solid(Vector2i(2, 0))
	world.astar = grid
	var unit: float = float(world.tile_size)
	var origin: Vector2 = Vector2.ONE * unit * 0.5
	world.player.global_position = origin
	var primary: TwilightMonster = spawn(world, origin + Vector2(0, unit))
	var second: TwilightMonster = spawn(world, origin + Vector2(-unit, unit * 2))
	var blocked: TwilightMonster = spawn(world, origin + Vector2(unit * 3, 0))
	var far: TwilightMonster = spawn(world, origin + Vector2(0, unit * 6))
	var concealed: TwilightMonster = spawn(world, origin + Vector2(0, -unit))
	concealed.concealed523 = true
	check(world._has_line_of_sight_world(origin,primary.global_position) and world._has_line_of_sight_world(origin,second.global_position)
		and not world._has_line_of_sight_world(origin,blocked.global_position), "Game collision rejects the blocked target")

	world.job_class = "마법사"
	world.level = 85
	world.max_mp = 1000
	world.mp = 1000
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	world.rng.seed = 282026
	var service: QuoteProbe = world.original_skills
	var base: Dictionary = service.catalog.record_for("미티어 스트라이크")
	if not check(not base.is_empty(), "the installed game catalog contains Meteor Strike"):
		world.queue_free()
		finish({})
		return
	service.catalog.learned[str(base.id)] = 1
	service.catalog.revision += 1
	var skill: Dictionary = service.catalog.resolve(base)
	check(TwilightOriginalSkillService.is_area_cast(skill) and service.targets(skill, null) == [primary, second],
		"area radius from the caster admits only the two visible enemies")
	var spell_visual: String = TwilightOriginalSkillService.presentation_id(skill)
	service.vfx.phase_started.connect(func(id: String, phase: String, at: Vector2) -> void:
		if id == spell_visual and phase == "impact": marker_effects.append(at))
	world.quickslots = [{"kind":"skill","id":str(base.id),"auto":false}]
	world.selected_monster = null
	check(not world._run_auto_area_quickslots() and world.mp == 1000, "an OFF slot leaves MP alone")
	world.quickslots[0].auto = true
	check_village_casts(world, service, primary, base)
	world.auto_attack_timer = 90.0
	world.auto_target_next_search_ms = Time.get_ticks_msec() + 30000
	world.auto_target_failed_search_actor_count = world.monsters_root.get_child_count()
	world.selected_monster = far
	var rng_before: int = world.rng.state
	check(not world._run_auto_combat_quickslots() and world.mp == 1000,
		"the per-frame targeted slot loop leaves the area slot alone")
	var second_inside: Vector2 = second.global_position
	second.global_position += Vector2(0, unit * 7)
	world.player.set_auto_enabled(true)
	world.auto_heal_sweep_elapsed = 0.0
	var path_checks: int = world.auto_target_path_checks
	var full_hud: int = int(world.hud_publish_counts.full)
	world._process_frame(0.24)
	check(world.pending_attack.is_empty() and world.mp == 1000 and rng_before == world.rng.state,
		"area slot waits for the next scheduler pulse")
	world.pending_attack = {"fixture_attack":true}
	world._process_frame(0.27)
	check(world.pending_attack.has("fixture_attack") and world.mp == 1000,
		"area pulse does not replace a pending attack")
	world.pending_attack.clear()
	world._process_frame(0.01)
	if check(world.pending_attack.has("area_skill") and not world.pending_attack.has("target"),
		"scheduled AUTO starts the spell without a selected target or a flight target"):
		check(world.auto_target_path_checks == path_checks and int(world.hud_publish_counts.full) == full_hud,
			"area cast bypasses hunt pathfinding and the full HUD rebuild")
		check(world.mp == 1000 - int(skill.mp) and world.skill_global_cooldown > 0,
			"the real area spell pays once and begins its cooldown")
		check(primary.damage_hit_count == 0 and second.damage_hit_count == 0, "windup does not damage either target")
		world.selected_monster = null
		second.global_position = second_inside
		marker(world)
		check(world.combat_flights.flights.is_empty(), "target-free marker launches no tracked projectile")
		check(primary.damage_hit_count == 1 and second.damage_hit_count == 1 and blocked.damage_hit_count == 0 and far.damage_hit_count == 0,
			"the marker hits the two in-range actors once and leaves blocked or far actors alone")
		check(concealed.damage_hit_count == 0 and marker_effects == [origin],
			"concealment is preserved and the area effect fires once at the caster")
	world.player.set_auto_enabled(false)

	clear_cooldown(world)
	primary.global_position += Vector2(0, unit * 7)
	second.global_position += Vector2(0, unit * 7)
	var before_mp: int = world.mp
	var before_quotes: int = service.quotes
	check(not world._run_auto_area_quickslots() and world.mp == before_mp and service.quotes == before_quotes,
		"AUTO prepares no material debit when the area has only a wall, hidden actor and far actors")
	var outside: Vector2 = primary.global_position
	primary.global_position = origin + Vector2(0, unit)
	service.refuse = true
	check(not world._run_auto_area_quickslots() and service.quotes == before_quotes + 1
		and world.pending_attack.is_empty() and world.mp == before_mp and world.skill_global_cooldown == 0.0,
		"a reachable actor requires a valid material quote before motion, MP or cooldown")
	primary.global_position = outside
	service.refuse = false
	world._on_quickslot_pressed(0)
	if check(world.pending_attack.has("area_skill") and not world.pending_attack.has("target"),
		"manual quickslot press casts into an empty area without selecting an actor"):
		marker(world)
		check(world.mp == before_mp - int(skill.mp) and marker_effects == [origin, origin]
			and primary.damage_hit_count == 1 and second.damage_hit_count == 1,
			"manual empty cast pays once and creates one effect with no victims")

	clear_cooldown(world)
	world._on_quickslot_pressed(0)
	var cancelled_id: int = int(world.pending_attack.get("id", -1))
	world.player.cancel_attack()
	world._release_player_attack(cancelled_id)
	check(cancelled_id >= 0 and world.pending_attack.is_empty() and marker_effects.size() == 2,
		"cancelled area windup cannot produce an impact")

	for name: String in ["파이어 볼", "파이어스톰"]:
		clear_cooldown(world)
		var row: Dictionary = service.catalog.record_for(name)
		service.catalog.learned[str(row.id)] = 1
		service.catalog.revision += 1
		world.selected_monster = null
		check(world._cast_job_skill(str(row.id)) and world.pending_attack.has("area_skill") and not world.pending_attack.has("target"),
			name + " uses the same target-free registration")

	clear_cooldown(world)
	var single: Dictionary = service.catalog.record_for("에너지 볼트")
	service.catalog.learned[str(single.id)] = 1
	service.catalog.revision += 1
	world.selected_monster = far
	far.global_position += Vector2(0, unit * 14)
	before_mp = world.mp
	check(not world._cast_job_skill(str(single.id)) and world.mp == before_mp, "out-of-range single-target skill still refuses")
	primary.global_position = origin + Vector2(0, unit)
	world.selected_monster = primary
	world._update_hud()
	world._refresh_equipment_effects()
	var before_single: int = int(world.hud_publish_counts.stat_snapshots)
	check(world._cast_job_skill(str(single.id)) and world.pending_attack.has("target") and not world.pending_attack.has("area_skill"),
		"single-target quickslot retains the original tracked motion")
	check(world.hud.character_state.mp == world.mp and int(world.hud_publish_counts.stat_snapshots) == before_single,
		"single MP-only cast publishes vitals without rebuilding equipment")
	var proof: Dictionary = {"hits":[primary.damage_hit_count,second.damage_hit_count,blocked.damage_hit_count,far.damage_hit_count],
		"hp":[primary.hp,second.hp,blocked.hp,far.hp],"rng_state":str(world.rng.state),"mp":world.mp,
		"area_effects":marker_effects.size(),"hunt_searches":world.auto_target_path_checks - path_checks}
	clear_cooldown(world)
	world.quickslots[0] = {"kind":"skill", "id":str(single.id), "auto":true}
	var auto_mp: int = world.mp
	# This spell can reach, but normal melee cannot. Exercise the full hunt
	# owner rather than just the skill helper, including a due area pulse.
	# #1846 made every class walk into weapon range before an AUTO spell; since
	# the user's decision of 2026-12-24 that is the rule of all but a 마법사
	# (mage_range below), so this part hunts as a 기사.
	world.job_class="기사"
	var previous_pos:=primary.global_position
	var inventory_before:=world.inventory.duplicate(true)
	var quotes_before:=service.quotes
	var prior_weapon: Variant=world.equipped_items.get("weapon")
	world.equipped_items["weapon"]={"name":"reach_fixture","type":"한손검","attackRangeCells":1}
	primary.global_position=origin+Vector2(0,unit*3)
	world.world_interactions.select_monster(primary)
	world._auto_area_sweep_due=true
	world.quickslots.append({"kind":"skill","id":str(base.id),"auto":true})
	world._run_auto_hunt()
	check(not world.player.click_path.is_empty() and world.mp==auto_mp and world.inventory==inventory_before and world.pending_attack.is_empty() and quotes_before==service.quotes and world.skill_global_cooldown==0,"step toward a visible out-of-reach enemy without an offensive quote or debit")
	var old_interval:=world.auto_attack_timer
	primary.global_position=previous_pos
	world.auto_attack_timer=0.0
	world._run_auto_hunt()
	check(world.pending_attack.get("normal",false) and world._auto_area_sweep_due and world.mp==auto_mp and world.inventory==inventory_before and service.quotes==quotes_before,"approach finishes in a normal strike before an overdue area slot")
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.auto_attack_timer=old_interval
	world.job_class="마법사"
	mage_range(world,service,primary,origin,unit,single,base)
	primary.global_position=origin+Vector2(0,unit*3)
	world.equipped_items["weapon"]={"name":"range_fixture","type":"활","attackRangeCells":6}
	check(world._current_attack_kind()=="ranged" and world._target_in_current_weapon_range(primary),"ranged approach keeps the equipped range")
	if prior_weapon==null:world.equipped_items.erase("weapon")
	else:world.equipped_items["weapon"]=prior_weapon
	world._auto_area_sweep_due=false
	world.quickslots.pop_back()
	world.world_interactions.clear_selection()
	world.player.clear_click_path()
	primary.global_position=previous_pos
	world.selected_monster=primary
	world.halphas_star.combat.charge = {"fixture_in_progress":true}
	check(not world._run_auto_combat_quickslots() and world.mp == auto_mp and world.pending_attack.is_empty(),
		"targeted original AUTO does not cast or pay while its separate charge is in progress")
	world.halphas_star.combat.charge.clear()
	world.stat_hud_refresh_pending = true
	check(world._run_auto_combat_quickslots() and world.pending_attack.has("target") and world.mp == auto_mp - int(service.catalog.resolve(single).mp),
		"targeted original AUTO keeps its single cast, selected target and exact MP debit")
	check(not world.stat_hud_refresh_pending and int(world.hud_publish_counts.stat_snapshots) > before_single and world.hud.character_state.mp == world.mp,
		"pending stat changes force a full update on the next targeted AUTO cast")
	clear_cooldown(world)
	check_lethal_impact(world, base, origin, unit)
	check_material_hud(world)
	check_bound_hits(world, service, origin, unit)
	check_recovery(world, service)
	check_incoming(world, origin)
	world.queue_free()
	await process_frame
	finish(proof)

func check_lethal_impact(world: TwilightWorld, base: Dictionary, origin: Vector2, unit: float) -> void:
	clear_cooldown(world)
	world._clear_monsters()
	world.exp_need = 1000000000
	world.mp = 1000
	world.rng.seed = 282026
	var first: TwilightMonster = spawn(world, origin + Vector2(0, unit))
	var second: TwilightMonster = spawn(world, origin + Vector2(-unit, unit * 2))
	var order: Array[TwilightMonster] = []
	for mob: TwilightMonster in [first, second]:
		mob.hp = 1
		mob.exp_reward = 10
		mob.gold_reward = 10
		mob.died.connect(world._on_monster_died)
		mob.died.connect(func(dead: TwilightMonster) -> void: order.append(dead))
	var gold: int = world.gold
	var experience: int = world.experience
	world.selected_monster = null
	world.quickslots = [{"kind":"skill", "id":str(base.id), "auto":false}]
	world._on_quickslot_pressed(0)
	if not check(world.pending_attack.has("area_skill"), "lethal test registers Meteor through the quickslot"): return
	var before_vitals: int = int(world.hud_publish_counts.vitals)
	marker(world)
	check(order == [first, second] and first.damage_hit_count == 1 and second.damage_hit_count == 1,
		"lethal area pays each monster life in the same target order and does not repeat a marker")
	check(world.gold > gold and world.experience > experience and world.hud.character_state.gold == world.gold
		and world.hud.v20_ain_state.get("blessing") == world.ain_service.snapshot().get("blessing"),
		"both reward transactions complete and the HUD shows final gold and blessing")
	check(int(world.hud_publish_counts.vitals)-before_vitals == 1,
		"one lethal area refreshes the vitals once after all hits")

func check_material_hud(world: TwilightWorld) -> void:
	world.inventory["영혼석"] = 10
	world._update_hud()
	world._refresh_equipment_effects()
	var previous: Dictionary = world.hud.character_state.duplicate()
	var snapshots: int = int(world.hud_publish_counts.stat_snapshots)
	var full: int = int(world.hud_publish_counts.full)
	world.inventory["영혼석"] = 7 # The payment owner already completed its transaction.
	world.mp -= 3
	check(world._try_publish_skill_material_hud(), "a material-only debit can reuse current stats")
	var state: Dictionary = world.hud.character_state
	check(state.mp == world.mp and state.inventory_weight == world._inventory_total_weight()
		and state.inventory_weight <= previous.inventory_weight and world.hud.lineage_inventory_ui.inventory.get("영혼석") == 7,
		"material HUD immediately displays committed MP, weight, and bag counts")
	check(state.attack == previous.attack and state.ac == previous.ac and state.max_mp == previous.max_mp
		and int(world.hud_publish_counts.stat_snapshots) == snapshots and int(world.hud_publish_counts.full) == full,
		"a material-only debit does not recompute or replace unrelated stats")
	# The ordinary shot between two spell casts must not leave the sheet
	# showing the previous count just because neither spell rebuilt it.
	state.weapon_ammo = "fixture-arrow"
	state.weapon_ammo_count = 3
	world.inventory["fixture-arrow"] = 2
	world._refresh_ammo_counters()
	check(world.hud.character_state.weapon_ammo_count == 2 and int(world.hud_publish_counts.stat_snapshots) == snapshots,
		"ordinary shots update the displayed stack without a full stat publish")
	world.inventory.erase("fixture-arrow")
	world._refresh_ammo_counters()
	check(world.hud.character_state.weapon_ammo_count == 0, "an exhausted stack clears the shown count")
	check_shot_bag_digest(world)
	world.stat_hud_refresh_pending = true
	check(not world._try_publish_skill_material_hud(), "a pending stats change still requires the full publish")
	world.stat_hud_refresh_pending = false
	var settled_speed: float = world._speed_encumbrance
	world._speed_encumbrance = 0.0
	check(not world._try_publish_skill_material_hud(), "an encumbrance threshold change keeps the full speed refresh")
	world._speed_encumbrance = settled_speed
	world.combinations.progress.selected_id = 1
	check(not world._try_publish_skill_material_hud(), "an inventory-dependent combination keeps its full evaluation")

## A repeat-skill arrow keeps the published bag digest; any other ownership
## edit since that publish takes it again, with the same answer.
func check_shot_bag_digest(world: TwilightWorld) -> void:
	const DIGEST := preload("res://scripts/loot/bag_digest.gd")
	var bag: Object = world.hud.lineage_inventory_ui
	var kept_items: Dictionary = world.item_instances
	world.item_instances = kept_items.duplicate(true)
	world.item_instances["digest-a"] = {"name":"시험 장비", "level":1, "receipt":{"rows":[1]}, "record":{"name":"시험 장비"}}
	check(world._try_publish_skill_material_hud(), "the bag publishes the changed instances")
	check(bag._published_ownership_revision == world.ownership_revision and bag._bag_digest == DIGEST.of(world.item_instances), "the digest is of the published instances")
	var shown: int = bag.inventory_fingerprint
	for shot: int in 3:
		var before: int = world.ownership_revision
		world.mark_ownership_changed()
		world.inventory["영혼석"] -= 1
		bag.hold_bag_digest(before)
		check(bag._bag_digest_held, "a counted debit right after a publish keeps the digest")
		check(world._try_publish_skill_material_hud(), "the shot publishes")
		bag.release_bag_digest()
		check(bag.inventory_fingerprint == shown and bag._bag_digest == DIGEST.of(world.item_instances) and bag.inventory.get("영혼석") == world.inventory["영혼석"],
			"the kept digest equals a new one and the count is shown")
	# An edit in place between two shots: its mark moves the revision.
	world.item_instances["digest-a"].receipt.rows[0] = 2
	world.mark_ownership_changed()
	bag.hold_bag_digest(world.ownership_revision)
	check(not bag._bag_digest_held, "an edited item is digested again")
	check(world._try_publish_skill_material_hud() and bag.inventory_fingerprint != shown and bag._bag_digest == DIGEST.of(world.item_instances), "the bag sees the edit")
	# Replaced instances never match, even with a matching revision.
	world.item_instances = world.item_instances.duplicate(true)
	bag._published_ownership_revision = world.ownership_revision
	bag.hold_bag_digest(world.ownership_revision)
	check(not bag._bag_digest_held, "a replaced table is digested again")
	bag.release_bag_digest()
	world.item_instances = kept_items
	world.inventory["영혼석"] = 7
	check(world._try_publish_skill_material_hud(), "the original instances are published again")

func check_bound_hits(world: TwilightWorld, service: QuoteProbe, origin: Vector2, unit: float) -> void:
	clear_cooldown(world)
	world._clear_monsters()
	world.selected_monster = null
	var target: TwilightMonster = spawn(world, origin + Vector2(0, unit))
	var hit := {"id":"control_hit", "name":"control hit", "mode":"status", "shape":"single",
		"attack_type":"melee", "power":124, "source_damage_dice":{"number":3,"sides":10},
		"status":"stun", "status_chance":1.0, "duration":2.0}
	target.status_immunities = ["stun"]
	service.impact(hit, target, target.life_id)
	check(target.damage_hit_count == 1 and not target.is_stunned(), "stun immunity only blocks the status on a damage spell")
	target.status_immunities = []
	target.stun_resistance = 0
	service.chance = 0.0
	var rolls_before := service.roll_depths.size()
	service.impact(hit, target, target.life_id)
	check(service.roll_depths.size() == rolls_before and world._stat_memo_depth == 0, "miss skips damage rolls and closes stat reads")
	check(target.damage_hit_count == 1 and not target.is_stunned(), "a missed hit cannot apply control")
	service.chance = 1.0
	service.impact(hit, target, target.life_id + 1)
	check(target.damage_hit_count == 1 and not target.is_stunned(), "stale actor lives are rejected before damage and control")
	service.impact(hit, target, target.life_id)
	check(target.damage_hit_count == 2 and target.is_stunned(), "the same contact deals damage and applies control")
	check(service.roll_depths.size() == rolls_before + 1 and service.roll_depths.back() == 1 and world._stat_memo_depth == 0,
		"successful contact shares the accuracy read only through the damage roll")
	target.stun_remaining = 0.0
	var pure := hit.duplicate()
	pure.erase("source_damage_dice")
	service.impact(pure, target)
	check(target.damage_hit_count == 2 and target.is_stunned(), "a status with only a host power field never deals a default hit")
	var replaced := hit.duplicate()
	replaced["approx_extra_child"] = {"effect":"damage", "base":30}
	service.impact(replaced, target)
	check(target.damage_hit_count == 3, "a transformed damage child replaces the base hit exactly once")
	var combo := hit.duplicate()
	combo["reference_approx523"] = true
	combo["reference_mana_gain"] = 7
	world.mp = 0
	target.mp = 30
	service.impact(combo, target)
	check(target.mp == 23 and world.mp == 7, "applying the status does not run the hit's MP drain a second time")
	var volley := {"id":"four_flights", "name":"volley", "mode":"attack", "shape":"single",
		"attack_type":"melee", "reference_approx523":true, "power":12, "hits":4}
	var before: int = target.damage_hit_count
	service.launch_at_marker({"kind":"melee", "generation":world.combat_generation, "target":weakref(target),
		"target_life_id":target.life_id, "original_skill":volley, "original_target_life_id":target.life_id}, target)
	check(world.combat_flights.flights.size() == 4, "four timed hits are scheduled")
	world.combat_flights._physics_process(0.5)
	check(target.damage_hit_count == before + 4 and world.combat_flights.flights.is_empty(), "four flights land four hits in total")
	var second: TwilightMonster = spawn(world, origin + Vector2(-unit, unit))
	var area := {"id":"area_combo", "name":"area combo", "mode":"attack", "shape":"self_circle",
		"attack_type":"magic", "power":12, "radius":unit * 2, "targets":2, "hits":3}
	before = target.damage_hit_count
	second.hp = 1
	service.impact(area, null, -1, Vector2.ZERO, true)
	check(target.damage_hit_count == before + 3 and second.damage_hit_count == 1, "area hits stop separately at each target's death")

	var history: Array = world.hud.get("log_history")
	check(history.any(func(line: String) -> bool: return line.begins_with("area combo · ") and line.contains(" 3/3타 ")),
		"an area sequence numbers each hit per target")
	check(not area.has(service.COMBAT_LOG_HIT), "numbering a sequence never changes the cast record")
	history.clear()
	service.status.set_modifiers(target, "reduction_probe", 4.0, {"reduction":10000})
	var hp_before: int = target.hp
	service.approx_cast_child("reduced_spell", {"effect":"damage", "base":300, "attack_type":"magic", "hits":2}, target)
	check(history.size() == 2 and str(history[0]).contains(" 1/2타 ") and str(history[1]).contains(" 2/2타 "),
		"number each linked spell hit exactly once")
	var first: int = hp_before - target.hp - target.last_damage_amount
	check(first > 0 and first < 300 and history.size() == 2 and str(history[0]).contains(" %d 피해" % first)
		and str(history[1]).contains(" %d 피해" % target.last_damage_amount),
		"the log matches the damage numbers after reduction on both hits")

func check_recovery(world: TwilightWorld, service: QuoteProbe) -> void:
	clear_cooldown(world)
	world.mp = 100
	world.hp = 1
	var remedy := {"id":"remedy_probe", "name":"remedy", "mode":"heal", "activation":"active",
		"class":world.job_class, "statuses":["poison","bleed"], "heal":0, "mp":20, "items":{}, "cooldown":1.0}
	service.catalog.learned[remedy.id] = 1
	service.catalog.revision += 1
	check(not service.auto_wants(remedy) and not service.cast(remedy, false) and world.mp == 100,
		"a cleanse-only skill does not spend MP just because HP is low")
	check(not service.cast(remedy, true) and world.mp == 100 and not world.skill_cooldowns.has(remedy.name),
		"manual use with nothing to cleanse also preserves MP and cooldown")
	world.hp = world._effective_max_hp()
	world.player.apply_poison(5.0, 70)
	world.player.apply_bleed(5.0, 60)
	check(service.auto_wants(remedy) and service.cast(remedy, false) and world.mp == 80,
		"AUTO cleanses a listed condition even at full HP and pays once")
	check(not world.player.is_poisoned() and not world.player.is_bleeding(), "both listed effects are removed")
	world.player.apply_poison(5.0, 3)
	world.player.apply_bleed(5.0, 2)
	check(world.player.poison_tick_damage == 3 and world.player.bleed_tick_damage == 2,
		"new damage-over-time effects do not inherit pre-cleanse damage")
	world.player.clear_status_effects()

func finish(proof: Dictionary) -> void:
	if PROFILE.moved(aside): check(PROFILE.restore(aside), "pack-written map selection restored byte-identical")
	print("SKILL_AREA_COMBAT_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"fixture":proof}))
	quit(0 if failures.is_empty() else 1)

func check_incoming(world: CombatWorld, origin: Vector2) -> void:
	world._clear_monsters()
	world.player.global_position = origin
	world.max_hp = 20000
	world.hp = world._effective_max_hp()
	world._update_hud()
	var attacker := spawn(world, origin + Vector2(16, 0))
	attacker.attack_power = 23
	attacker.melee_accuracy = 160
	attacker.ranged_accuracy = 160
	attacker.magic_accuracy = 160
	attacker.player_hit.connect(world._on_player_hit)
	world.rng.seed = 631745
	for channel: String in ["melee", "ranged", "magic"]:
		var before_roll := world.rng.state
		var chance := world._monster_hit_chance(attacker, channel)
		var hit := world._roll_monster_hit(attacker, channel)
		var after_roll := world.rng.state
		world.rng.state = before_roll
		check(world._roll_monster_hit(attacker, channel, chance) == hit and world.rng.state == after_roll,
			"standalone and precomputed chances use identical RNG for " + channel)
	world.accuracy_reads = 0
	world.chance_reads = 0
	world.protection_inventory_reads = 0
	var snapshots := int(world.hud_publish_counts.stat_snapshots)
	var damaged := 0
	world.active_skill_buffs["contact counter"] = {"remaining":1.0, "counter_chance":1.0, "counter_multiplier":0.5}
	var hp_before := attacker.hp
	for i in 96:
		var last_hp := world.hp
		var channel: String = ["melee", "ranged", "magic"][i % 3]
		attacker._resolve_attack(attacker.motion.sequence, channel, attacker.life_id)
		if world.hp < last_hp: damaged += 1
		check(world.hp == world.hud.character_state.hp and world._stat_memo_depth == 0, "each contact publishes live HP and ends its read")
	check(damaged > 0 and damaged < 96 and world.hp > 0, "live incoming rolls cover damage and missed or blocked hits")
	check(attacker.hp < hp_before, "the melee counter still resolves during the incoming hit")
	check(world.accuracy_reads == 96 and world.chance_reads == 96, "one accuracy and chance calculation per strike")
	check(world.protection_inventory_reads == 0, "NPC hits skip PC-only protection inventory")
	var before_dot := world.hp
	world._on_player_poison_tick(3)
	world._on_player_bleed_tick(2)
	check(world.hp < before_dot and world.hud.character_state.hp == world.hp, "damage over time updates HP without waiting for another hit")
	check(world.hud_publish_counts.stat_snapshots == snapshots, "vitals-only contacts do not rebuild the stat sheet")
	# A real stat-changing proc must still publish the new limit immediately.
	var limit := world._effective_max_hp()
	world.skills_db.append({"name":"contact proc","class":"공용","activation":"passive",
		"trigger":"on_damaged","proc_effect":"hpBuff","proc_chance":1.0,"hpFlat":55,"duration":1.0,"cooldown":2.0})
	world._try_trigger_passives("on_damaged", attacker)
	check(world.hud.hp_bar.max_value == limit + 55 and world.stat_hud_refresh_pending, "proc changes the limit immediately")
	world._tick_skill_buffs(1.1)
	check(world.hud.hp_bar.max_value == limit and world._effective_max_hp() == limit, "expiry restores the live limit")
	# Release an already scheduled summon hit at the same actor, then try
	# again with a stale life. No player weapon proc or repeated payment.
	var summons := world.original_skills.summons
	summons.actor = TwilightSkillSummonActor.new()
	world.add_child(summons.actor)
	summons.actor.global_position = origin
	summons.remaining = 1.0
	summons.skill = {"id":"contact summon","name":"contact summon","summon_power":30,
		"summon_sp_scale":0.5,"summon_accuracy":100,"summon_attack_range":96.0,"summon_recovery_time":0.1}
	var hits := attacker.damage_hit_count
	var mana := world.mp
	for i in 8:
		summons.pending_hit = {"generation":world.combat_generation,"target":weakref(attacker),"life":attacker.life_id}
		summons.release_hit()
	check(attacker.damage_hit_count > hits and world.mp == mana and world._stat_memo_depth == 0, "summon contacts use live power without extra cost")
	hits = attacker.damage_hit_count
	summons.pending_hit = {"generation":world.combat_generation,"target":weakref(attacker),"life":attacker.life_id + 1}
	summons.release_hit()
	check(attacker.damage_hit_count == hits, "stale summon release discarded")
	summons.clear()

## Use Main's actual HUD signals and the source field's coordinate test.
## Only the village row and terrain are in-memory fixtures.
func check_village_casts(world: TwilightWorld, service: QuoteProbe, target: TwilightMonster, base: Dictionary) -> void:
	var field := Village.new()
	field.prepare()
	var before: Vector2 = world.player.global_position
	var old_target: Vector2 = target.global_position
	world.field_map = field
	world.player.global_position = field.cell_to_world(Vector2i(20,20))
	target.global_position = field.cell_to_world(Vector2i(21,20))
	world.selected_monster = target
	check(field.is_safe(world.player.global_position) and not field.is_safe(target.global_position), "caster is just inside the village, target outside")
	var bag: Dictionary = world.inventory.duplicate()
	var mana: int = world.mp
	var quotes: int = service.quotes
	world.hud.job_skill_pressed.emit(str(base.id))
	check(world.mp == mana and world.pending_attack.is_empty(), "manual skill blocked before payment and registration in village")
	world.hud.quickslot_pressed.emit(0)
	world.hud.combat_skill_pressed.emit("magic")
	check(not world._run_auto_area_quickslots(), "automatic area skill blocked in village")
	check(world.mp == mana and world.inventory == bag and world.pending_attack.is_empty() and world.skill_global_cooldown == 0 and world.skill_cooldowns.is_empty() and service.quotes == quotes, "village manual, slot and automatic casts cannot quote, spend, start cooldown or queue a hit")
	world.field_map = null
	world.player.global_position = before
	target.global_position = old_target
	world.selected_monster = null
	field.close()

## A 마법사 with a staff opens from the range of the spell and casts it on the
## way in; whatever stops the spell, the hunter walks on.
func mage_range(world: Node, service: QuoteProbe, target: TwilightMonster, origin: Vector2, unit: float, single: Dictionary, area: Dictionary) -> void:
	var slots: Array=world.quickslots.duplicate(true)
	var had: Array=[world.mp,world.auto_attack_timer]
	var cost: int=int(service.catalog.resolve(single).mp)
	var name: String=str(service.catalog.resolve(single).name)
	var reach: float=world._auto_skill_range(single)
	world.equipped_items["weapon"]={"name":"staff_fixture","type":"지팡이","attackRangeCells":1}
	world.quickslots=[{"kind":"skill","id":str(single.id),"auto":true}]
	world._auto_area_sweep_due=false
	var go: Callable=func(away: float, mp: int, cooldown: float=0.0, own: float=0.0) -> Dictionary:
		world.player.cancel_attack()
		world.pending_attack.clear()
		world.player.global_position=origin
		world.player.clear_click_path()
		target.global_position=origin+Vector2(0,away)
		clear_cooldown(world)
		world.skill_global_cooldown=cooldown
		if own>0.0:world.skill_cooldowns[name]=own
		world.mp=mp
		world.auto_attack_timer=1.0
		world.world_interactions.clear_selection()
		world.world_interactions.select_monster(target)
		if away>unit*1.5:world._auto_cast_next_ms=0
		world._run_auto_hunt()
		return {"cast":not world.pending_attack.is_empty(),"walks":not world.player.click_path.is_empty(),"paid":mp-int(world.mp)}
	check(world._auto_caster() and reach>unit*4.0,"a staff 마법사 is a caster, spell range %.0f" % reach)
	var row: Dictionary=go.call(unit*3,1000)
	check(row.cast and not row.walks and row.paid==cost,"the spell goes out from its own range %s" % str(row))
	# After it a stretch of walking, though the spell is ready again.
	world.player.cancel_attack()
	world.pending_attack.clear()
	clear_cooldown(world)
	var mp: int=world.mp
	world._run_auto_hunt()
	check(world.pending_attack.is_empty() and world.mp==mp and not world.player.click_path.is_empty(),"then the hunter walks on")
	world.player.clear_click_path()
	world.auto_stuck_time=0.5
	world.auto_repath_timer=1.0
	world._run_auto_hunt()
	check(not world.pending_attack.is_empty(),"unless something holds it up: then it casts again")
	world.auto_stuck_time=0.0
	row=go.call(unit*3,1000,0.3)
	check(not row.cast and row.walks and row.paid==0,"a cooldown is walked through %s" % str(row))
	row=go.call(unit*3,cost-1)
	check(not row.cast and row.walks and row.paid==0,"without MP the hunter walks in %s" % str(row))
	# Around the edge of the range: in by a step, never back out.
	row=go.call(reach-world.AUTO_CAST_EDGE_PX-1.0,1000)
	var inside: bool=row.cast or not world._has_line_of_sight_world(origin,target.global_position)
	row=go.call(reach-world.AUTO_CAST_EDGE_PX+1.0,1000)
	check(inside and not row.cast and row.walks,"the first cast waits until a little inside the range %s" % str(row))
	# A wall between: closer, as before.
	world.world_interactions.clear_selection()
	var behind: Vector2=origin+Vector2(unit*3,0)
	if check(not world._has_line_of_sight_world(origin,behind),"a wall stands there"):
		target.global_position=behind
		check(world._auto_ranged_cast(target),"the wall alone is what stops this cast")
		row=go.call(unit*3,1000)
		world.player.cancel_attack()
		world.pending_attack.clear()
		clear_cooldown(world)
		target.global_position=behind
		world.mp=1000
		world._run_auto_hunt()
		check(world.pending_attack.is_empty() and world.mp==1000,"no spell is thrown at a wall")
	# Weapon range: the strike and the spells mix as before.
	row=go.call(unit,1000)
	check(row.cast and not row.walks and row.paid==cost,"next to the target the spell still goes out %s" % str(row))
	# The area slot fires at whoever stands in its circle.
	world.quickslots=[{"kind":"skill","id":str(area.id),"auto":true}]
	world._auto_area_sweep_due=true
	row=go.call(unit*3,1000)
	check(world.pending_attack.has("area_skill"),"an area spell reaches a target inside its circle %s" % str(row))
	# The same on the way in, with the next strike ready.
	row=go.call(unit*3,0)
	world.player.set_click_path(PackedVector2Array([target.global_position]),target.global_position)
	world.mp=1000
	world.auto_attack_timer=0.0
	world._auto_area_sweep_due=true
	world._run_auto_hunt()
	check(world.pending_attack.has("area_skill"),"and on the way there")
	# A spell that only weakens the target does not keep the hunter away.
	var drain: Dictionary=service.catalog.record_for("마나 드레인")
	if check(not drain.is_empty() and not service.deals_damage(drain) and service.deals_damage(single) and service.deals_damage(area),"마나 드레인 deals no damage"):
		service.catalog.learned[str(drain.id)]=1
		service.catalog.revision+=1
		world.quickslots=[{"kind":"skill","id":str(drain.id),"auto":true}]
		row=go.call(unit*2,1000)
		check(not row.cast and row.walks,"with 마나 드레인 alone the hunter walks in %s" % str(row))
	# Everybody else, and a 마법사 with a bow, hunts as before.
	world.quickslots=[{"kind":"skill","id":str(single.id),"auto":true}]
	for other: Array in [["기사","한손검"],["요정","한손검"],["마법사","활"]]:
		world.job_class=other[0]
		world.equipped_items["weapon"]={"name":"other_fixture","type":other[1],"attackRangeCells":1}
		check(not world._auto_caster(),"%s with %s is no caster" % other)
	world.job_class="기사"
	world.equipped_items["weapon"]={"name":"sword_fixture","type":"한손검","attackRangeCells":1}
	row=go.call(unit*3,1000)
	check(not row.cast and row.walks and row.paid==0,"a 기사 walks in first %s" % str(row))
	world.job_class="마법사"
	world.player.cancel_attack()
	world.pending_attack.clear()
	clear_cooldown(world)
	world.quickslots=slots
	world.mp=had[0]
	world.auto_attack_timer=had[1]
	world.world_interactions.clear_selection()
	world.player.clear_click_path()
	world._auto_area_sweep_due=false
