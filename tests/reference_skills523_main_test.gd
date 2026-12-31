extends SceneTree

const QA := preload("res://tests/qa_class_selection.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const PROFILES := preload("res://scripts/skills/reference_profiles523.gd")
const RULES := preload("res://scripts/skill_rules.gd")
const NATIVE := preload("res://scripts/skills/player_skills523.gd")
var checks: int = 0
var failures: Array[String] = []
var world: TwilightWorld
var service: TwilightOriginalSkillService
var metrics: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("REFERENCE_SKILLS523_FAIL ", note)
	return ok

func audit_catalog() -> void:
	var profiles: Dictionary = PROFILES.profiles()
	var catalog := service.catalog
	var bindings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NATIVE.BINDINGS_PATH)).skills
	var verified_source: bool = catalog.source523.source_identity.get("source_sha256") == NATIVE.SOURCE_SHA
	var has_source: bool = not catalog.source523.profiles.is_empty()
	# The map entry prepares the learned options' pictures; without the pack there are none.
	var pictures: Array = preload("res://scripts/animation/effect_prewarm523.gd").option_selections(world)
	check(has_source or pictures.is_empty() and service.invokes.learned_pictures().options.is_empty(), "no option is prepared without the original pack: %d" % pictures.size())
	if "--require-native-source" in OS.get_cmdline_user_args():
		check(verified_source and has_source, "the SHA-pinned original archive is mounted")
	var direct_player_only := 0
	for id: String in PROFILES.OTHER_PLAYER_REFERENCE523:
		var spell_id: int = PROFILES.OTHER_PLAYER_REFERENCE523[id]
		direct_player_only += int(profiles.has(id))
		check(int(bindings.get(id, {}).get("spell_id", 0)) == spell_id, "reviewed native binding " + id)
		if verified_source:
			var row: Dictionary = NATIVE.SOURCE_ROWS.row("SpellClass", spell_id)
			check(int(row.get("TargetKindID", 0)) == 52, "verified player-only target " + id)
	check(profiles.size() == 332 and direct_player_only == 19 and PROFILES.OTHER_PLAYER_REFERENCE523.size() == 20,
		"all public candidates and the earlier bound upgrade base are counted")
	var mode_counts: Dictionary = {}
	var classes: Dictionary = {}
	var fallbacks := 0
	var bound_fallbacks := 0
	var affected := 0
	var retained_native := 0
	var other_holds := 0
	var admitted_pvp := 0
	for id: String in profiles:
		var row: Dictionary = catalog.record_for(id)
		var profile: Dictionary = profiles[id]
		if not check(not row.is_empty() and row.name == profile.name, "stable ID and canonical name " + id): continue
		var required: String = str(profile.get("requires", ""))
		var excluded: bool = PROFILES._other_player_target(id, catalog.source523.profiles.get(id, {}))
		if profile.runtime.mode == "upgrade" and not required.is_empty():
			excluded = excluded or PROFILES._other_player_target(required, catalog.source523.profiles.get(required, {}))
		if excluded:
			affected += 1
			# 2026-12-06 "미구현 스킬 구현" + user decision 2026-11-16 (PvP effects
			# apply to monsters): a formerly held public profile now runs on NPCs.
			if PROFILES.OFFLINE_PLAYER_TARGET_TO_NPC and row.get("reference_pvp_to_npc523", false):
				admitted_pvp += 1
				check(not row.runtime_blocked and not row.has("reference_offline_hold523") and row.get("reference_approx523", false)
					and row.reference_visual523.has("shape") and str(row.desc).contains("몬스터에게 적용"), "player-only profile admitted against monsters " + id)
				if row.activation == "active":
					check(service.CAST_MODES.has(str(row.mode)) and float(row.cooldown) > 0, "reachable cast mode " + str(row.name))
				continue
			check(not row.has("reference_approx523") and not row.has("reference_visual523"), "no new fallback execution or preview for " + id)
			if row.runtime_blocked:
				check(row.has("reference_offline_hold523") and not catalog.owned(row) and not service.ready(row), "held effect cannot execute " + id)
			else:
				retained_native += 1
				check(has_source and (row.has("source_approx523_active") or row.has("source_direct523") or row.has("estimated523")), "only an existing native path remains " + id)
			continue
		if row.get("runtime_blocked", false):
			other_holds += 1
			continue
		check(row.reference_visual523.has("shape") and row.reference_visual523.has("color"), "bounded visual registered " + str(row.name))
		mode_counts[row.mode] = int(mode_counts.get(row.mode, 0)) + 1
		classes[row["class"]] = true
		if not row.get("reference_approx523", false): continue
		fallbacks += 1
		bound_fallbacks += int(bindings.has(id))
		check(int(row.minimum_level) > 0 and not str(row.book_name).is_empty(), "learnable role and book " + str(row.name))
		if row.activation == "active":
			# The original switch rows of 멀티 샷 (17314, 105551), 체인소드 마스터리
			# (임팩트) (123332, 123462) and 도펠겡어 킹 (67191,
			# on until pressed again) have no reuse time, and 카운터 리벤지 34862 is an
			# original passive (reference_always_on): on without a press.
			check(service.CAST_MODES.has(str(row.mode)) and (float(row.cooldown) > 0 or row.has("reference_always_on") or bool(row.get("remove_on_retry", false)) or (str(row.mode) == "toggle_proc" and row.has("switch523"))), "reachable cast mode " + str(row.name))
		else:
			check(not RULES.can_auto_cast(row), "passive excluded from quickslot auto " + str(row.name))
		if row.mode == "upgrade":
			var seen: Dictionary = {id:true}
			var base: String = str(catalog.relations[id].get("upgrades_from", ""))
			check(not catalog.record_for(base).is_empty() and not catalog.relations[id].patch.is_empty(), "real ancestor and patch " + str(row.name))
			while not base.is_empty() and not seen.has(base):
				seen[base] = true
				base = str(catalog.relations.get(base, {}).get("upgrades_from", ""))
			check(base.is_empty(), "acyclic ancestry " + str(row.name))
	metrics["classes"] = classes.size()
	metrics["modes"] = mode_counts
	metrics["fallbacks"] = fallbacks
	metrics["bound_fallbacks"] = bound_fallbacks
	metrics["public_only_fallbacks"] = fallbacks - bound_fallbacks
	metrics["runnable_candidates"] = profiles.size() - (affected - retained_native - admitted_pvp) - other_holds
	metrics["admitted_pvp_to_npc"] = admitted_pvp
	if PROFILES.OFFLINE_PLAYER_TARGET_TO_NPC:
		check(admitted_pvp + retained_native == affected and (has_source or admitted_pvp >= 23), "every player-only profile runs against monsters or keeps its native route")
	metrics["other_player_scope"] = affected
	metrics["retained_preexisting_native"] = retained_native
	metrics["other_holds"] = other_holds
	metrics["verified_source"] = verified_source
	check(affected >= 24, "upgrades of player-only effects follow the same hold")
	if not has_source:
		# User rule 2026-12-08: the public-only approximations (no original 523
		# SpellClass binding) are blocked; only the bound ones run (276, and
		# 컨트롤 오라 and 임페리얼 디펜스 since 2026-12-23).
		check(classes.size() == 13 and fallbacks == 278 and bound_fallbacks == 278 and affected == 24,
			"without the pack 278 bound local profiles remain and no public-only approximation runs")

func audit_offline_admission() -> void:
	var catalog := service.catalog
	var id := "lmref_40b6a0c2b8afe497"
	var entry: Dictionary = PROFILES.profiles()[id]
	var saved_native: Dictionary = catalog.source523.profiles.get(id, {})
	catalog.source523.profiles[id] = {"row":{"TargetKindID":52}, "target_kind":{"Name":"PCButMe"}}
	var held := {"id":id, "runtime_blocked":true}
	PROFILES.install(held, entry, catalog)
	if PROFILES.OFFLINE_PLAYER_TARGET_TO_NPC:
		# A test-spell row still refuses (no verified cost); a playable one is admitted against monsters.
		check(held.runtime_blocked and not held.has("reference_approx523"), "unverified native player-only row stays unexecuted")
		catalog.source523.profiles[id] = {"row":{"TargetKindID":52, "TestSpell":false}, "target_kind":{"Name":"PCButMe"}}
		var admitted := {"id":id, "name":"검사 고정값", "class":"마법사", "runtime_blocked":true}
		PROFILES.install(admitted, entry, catalog)
		check(not admitted.runtime_blocked and not admitted.has("reference_offline_hold523") and admitted.get("reference_pvp_to_npc523", false)
			and admitted.get("reference_approx523", false), "present native player-only classification runs its fallback against monsters")
	else:
		check(held.runtime_blocked and held.has("reference_offline_hold523"), "present native classification keeps an otherwise missing fallback held")
	var prior := {"id":id, "runtime_blocked":false, "source_approx523_active":{"pvp_only_to_npc":true}}
	var before: Dictionary = prior.duplicate(true)
	PROFILES.install(prior, entry, catalog)
	check(prior == before, "already admitted PC-to-NPC execution keeps its original route")
	check(PROFILES._other_player_target("unlisted_fixture",catalog.source523.profiles[id]), "a verified player-only row also holds a profile missing from the static list")
	if saved_native.is_empty(): catalog.source523.profiles.erase(id)
	else: catalog.source523.profiles[id] = saved_native

	var blocked: Dictionary = catalog.record_for(id)
	if not blocked.has("reference_offline_hold523"): return
	var saved: Dictionary = catalog.export_state()
	var with_held: Dictionary = saved.duplicate(true)
	with_held.learned[id] = 1
	var name: String = str(blocked.name)
	var buff := {"skill_id":id,"remaining":20.0,"skill_stats":{"mr":99}}
	world.active_skill_buffs[name] = buff.duplicate(true)
	catalog.import_state({"original_skill_state":with_held})
	var resources := [world.hp,world.mp,world.gold,world.inventory.duplicate(true)]
	check(not world._cast_job_skill(id) and resources == [world.hp,world.mp,world.gold,world.inventory],
		"saved ownership of a held skill neither casts nor pays")
	check(int(catalog.export_state().learned.get(id,0)) == 1 and not world.active_skill_buffs.has(name)
		and catalog.export_state().archived.get("offline_reference_buff523:" + name) == buff,
		"the save keeps ownership and archives the inactive effect")
	catalog.import_state({"original_skill_state":saved})

func setup_grid() -> Vector2:
	if not bool(service.catalog.record_for("고스트 아머").get("reference_approx523", false)):
		# With the original 523 pack the field is the source map, whose line of
		# sight a synthetic AStar grid does not replace: use real combat ground.
		var ground: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(world.tile_size * 2, 0), Vector2(world.tile_size * 2, world.tile_size * 2)])
		if ground.is_finite():
			world.player.global_position = ground
			return ground
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-17, -17, 38, 38)
	grid.cell_size = Vector2.ONE * world.tile_size
	grid.update()
	world.astar = grid
	var origin: Vector2 = Vector2.ONE * world.tile_size * 0.5
	world.player.global_position = origin
	return origin

func spawn(point: Vector2, label: String) -> TwilightMonster:
	var actor: TwilightMonster = MONSTER.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":label,"hp":12000,"lv":1,"mr":0,"ac":0},world.player,world,null)
	actor.set_physics_process(false)
	actor.global_position = point
	return actor

func learn(skill_name: String) -> Dictionary:
	var catalog := service.catalog
	var record: Dictionary = catalog.record_for(skill_name)
	if bool(record.get("reference_original_book523", false)):
		# 사용자 결정 2026-12-08 (B, bb5149d5): a skill an original 523 skill
		# book teaches (skill merchant contract) is learned only from that
		# book; the TWILIGHT 교본 purchase refuses it. The merchant's original
		# book goes into the bag and is used through the book owner.
		var books = preload("res://scripts/shop/source523_skill_books.gd")
		var book: String = ""
		var contracts: Dictionary = books._contracts()
		for key: String in contracts:
			if str(contracts[key].skill_id) == str(record.id): book = str(contracts[key].name)
		check(not book.is_empty() and books.registered(world, book, str(record.id)) and not catalog.buy_book(str(record.id)),
			"buy " + skill_name + " only as the original merchant book " + book)
		if not book.is_empty():
			world.inventory[book] = int(world.inventory.get(book, 0)) + 1
			books.try_use(world, book)
		check(catalog.owned(record) and int(world.inventory.get(book, 0)) == 0, "learn " + skill_name + " from " + book)
		return record
	check(catalog.buy_book(str(record.id)), "buy " + skill_name)
	check(catalog.learn(str(record.id)) and catalog.owned(record), "learn " + skill_name)
	return record

func clear_cooldowns() -> void:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0

func release() -> void:
	var id: int = int(world.pending_attack.get("id", -1))
	world._release_player_attack(id)
	world._release_player_attack(id)
	for frame: int in 12: world.combat_flights._physics_process(1.0 / 30.0)

func reaper(origin: Vector2) -> void:
	var catalog := service.catalog
	var target := spawn(origin + Vector2(world.tile_size * 2, 0), "reference_stun_target")
	var nearby := spawn(target.global_position + Vector2(0, world.tile_size * 2), "reference_aoe_target")
	var distant := spawn(origin + Vector2(0, -world.tile_size * 8), "reference_far_target")
	var counter_book: Dictionary = catalog.record_for("고스트 카운터")
	var armor_class_before: int = world._effective_ac()
	check(not catalog.buy_book(str(counter_book.id)), "Ghost Counter respects the Ghost Armor learning prerequisite")
	var gold_before: int = world.gold
	world.source_save_blocked = true
	var armor_book: Dictionary = catalog.record_for("고스트 아머")
	check(not catalog.buy_book(str(armor_book.id)) and world.gold == gold_before and not world.inventory.has(str(armor_book.book_name)),
		"unwritable save does not debit a new book or grant an item")
	world.source_save_blocked = false
	# With the original 523 pack these official rows run on their native route
	# (original BuffBonus values) instead of the public TWILIGHT approximation.
	var native: bool = not bool(armor_book.get("reference_approx523", false))
	learn("고스트 아머")
	if native: check(world._effective_ac() == armor_class_before - 5, "Ghost Armor native passive applies its original AC")
	else: check(world._effective_ac() == armor_class_before - 5 and service.stat("stunResistance") >= 9, "Ghost Armor is a real passive")
	var stun_resistance_base: float = service.stat("stunResistance")
	learn("고스트 아머(레퀴엠)")
	if native: check(world._effective_ac() <= armor_class_before - 5 and service.stat("stunResistance") > stun_resistance_base, "Ghost Armor Requiem native upgrade adds its original stun resistance")
	else: check(world._effective_ac() == armor_class_before - 8 and service.stat("stunResistance") >= 15, "Ghost Armor upgrade replaces its base strength")
	learn("데스 크리티컬")
	var critical: float = service.stat("meleeCrit")
	learn("데스 크리티컬(레퀴엠)")
	check(service.stat("meleeCrit") > critical, "Death Critical Requiem boosts the existing stable base")
	var stun := learn("데스 스턴")
	var key := "영혼석"
	var hp0: int = world.hp
	var mp0: int = world.mp
	world.selected_monster = target
	# User decision 2026-12-08 (B): the self-made reagents are removed. With the
	# original row the original material (영혼석 15 per cast) is the cost;
	# without it the approximation casts without a reagent cost.
	var stun_cost: Dictionary = catalog.resolve(stun).get("items", {})
	if native:
		check(not world._cast_job_skill(str(stun.id)) and world.mp == mp0 and world.hp == hp0, "missing original soul stones refuse the cast before payment")
		world.inventory[key] = 150
	else:
		check(not stun_cost.has("영혼석") and not PROFILES.buy_reagents(catalog,stun) and PROFILES.local_reagent_quote(stun).items.is_empty(), "no self-made reagent cost or reagent shop remains")
		world.inventory[key] = 150
	world.selected_monster = distant
	check(not world._cast_job_skill(str(stun.id)) and world.mp == mp0 and int(world.inventory[key]) == 150, "out of range preserves the bag and MP")
	world.selected_monster = target
	clear_cooldowns()
	if native:
		# The original row's CastRange (melee reach) replaces the approximation's
		# two-tile range: step the target inside it as a player would.
		target.global_position = origin + Vector2(minf(world.tile_size * 2, float(catalog.resolve(stun).get("range", world.tile_size * 2)) * 0.6), 0)
	check(world._cast_job_skill(str(stun.id)) and world.mp == mp0 - world.STAT_EFFECTS523.skill_mp(world, catalog.resolve(stun)) and int(world.inventory[key]) == (135 if native else 150), "actual Main cast reserves Death Stun and consumes exactly the original material (none without the original row)")
	release()
	for attempt: int in 8:
		if target.stun_remaining > 0: break
		clear_cooldowns()
		if world._cast_job_skill(str(stun.id)): release()
	check(target.stun_remaining >= 2.0 and target.stun_remaining <= 5.0, "Death Stun applies its documented duration through the combat marker")
	check(service.status.modifier(target,"healing_taken") == -1, "Death Stun attaches healing reversal to the target life")
	var hp_before: int = target.hp
	# BuffClass 66254 HPHealDecreasePercent 1150000: 15 % of the heal is left as
	# damage. Without the original row the whole heal is.
	check(service.reference_npc_healing(target, 20) == 0 and target.hp == hp_before - (3 if native else 20), "Death Stun reverses an actual NPC recovery amount")
	var counter := learn("고스트 카운터")
	clear_cooldowns()
	mp0 = world.mp
	hp0 = world.hp
	check(world._cast_job_skill(str(counter.id)) and world.mp == mp0 - world.STAT_EFFECTS523.skill_mp(world, {"mp":15}) and world.hp == hp0 - 50, "actual Counter cast spends documented MP and HP")
	var evaded := false
	for attempt: int in 40:
		if service.incoming_damage(target,"melee",25) == 0 and service.last_evaded:
			evaded = true
			break
	# Evade_Spell 8844 (70%) → 62774 → BuffClass 65874 PoisonDamageDice 55d1, 3 s.
	# Without the original rows the skill keeps its own bleeding.
	for attempt: int in 40:
		if target.is_poisoned(): break
		if native: service.on_evaded(target)
	var wraith: bool = target.poison_remaining > 0 and target.poison_tick_damage == 55 if native else target.bleed_remaining > 0 and target.bleed_tick_damage > 0
	check(evaded and wraith, "Ghost Counter evades and applies the wraith's damage over time")
	var cyclic := learn("데스 블로우")
	var attacks: Dictionary = service.attack_context("melee",false,true)
	# Original InvokeOption 8984: the tenth attack itself deals three times its
	# damage (decision 2026-12-22), before the target's reduction.
	service.begin_pass()
	check(range(9).all(func(_i: int) -> bool: return service.original_procs.multiplier(attacks,false) == 1.0), "Death Blow waits for ten landed normal attacks")
	check(service.original_procs.multiplier(service.attack_context("magic",true,true),false) == 1.0, "Spell hits do not advance Death Blow")
	check(service.original_procs.multiplier(attacks,false) == 3.0 and not str(cyclic.id).is_empty(), "Tenth landed normal attack resolves Death Blow")
	var genocide := learn("제노사이드")
	clear_cooldowns()
	world.selected_monster = target
	var resolved: Dictionary = catalog.resolve(genocide)
	if native: nearby.global_position = target.global_position + Vector2(0, minf(world.tile_size * 2, float(resolved.get("radius", world.tile_size * 2)) * 0.6))
	check(service.targets(resolved,target).has(nearby) and not service.targets(resolved,target).has(distant), "targeted explosion centers on chosen enemy and filters range")
	var had_fx: int = 0
	if is_instance_valid(service.vfx.reference_effects): had_fx = service.vfx.reference_effects.live.size()
	if not service.vfx._source_only(): check(had_fx > 0, "combat publishes procedural art when no verified effect pack is installed")
	check(world._save_game(true) == OK, "save actual learned references")
	var before: Dictionary = catalog.export_state()
	catalog.learned.erase(str(stun.id))
	world._load_game(true)
	check(catalog.learned.size() == before.learned.size() and before.learned.keys().all(
		func(id: String) -> bool: return int(catalog.learned.get(id, 0)) == int(before.learned[id])),
		"save/load preserves learned and existing skill IDs")

func skill_ui() -> void:
	world._update_hud()
	world.hud.open_skills()
	var view: Node = world.hud.skills_view
	view.type_filter.select(3)
	view.search.text = "데스 스턴"
	view.refresh()
	var index: int = view.filtered.find_custom(func(row: Dictionary) -> bool: return row.name == "데스 스턴")
	if not check(index >= 0, "skill window finds the newly playable Death Stun"): return
	var id: String = str(view.filtered[index].id)
	world.hud.open_skills_workspace(id)
	view = world.hud.skills_view
	check(view.use_button.is_visible_in_tree() and not view.use_button.disabled, "actual skill detail opens manual cast")
	check(view.quick_button.is_visible_in_tree() and not view.quick_button.disabled, "actual skill detail opens quickslot")
	var approx: bool = bool(view.selected.get("reference_approx523", false))
	# User decision 2026-12-08 (B): the self-made reagent shop is removed.
	check(not view.reagent_button.is_visible_in_tree(), "skill window offers no self-made reagent purchase")
	metrics["skill_window"] = {"use_disabled":view.use_button.disabled,"quick_disabled":view.quick_button.disabled,
		"reagent_visible":view.reagent_button.visible,"reagent_in_tree":view.reagent_button.is_visible_in_tree(),
		"owned":service.catalog.owned(view.selected),"class":world.job_class,"level":world.level}
	if approx: check(view.selection_sheet.category.text.contains("TWILIGHT 추정") and not view.selection_sheet.category.text.contains("실행 보류"),
		"playable approximation is labeled in the skill details")
	else: check(not view.selection_sheet.category.text.contains("실행 보류"), "native Death Stun details carry no execution hold")
	if service.vfx._source_only():
		# A verified original effect pack replaces the procedural preview art.
		world.hud.workspace.visible = false
		return
	var player_state: Array = [world.hp, world.mp, world.gold, world.inventory.duplicate(true)]
	view.preview_button.pressed.emit()
	check(is_instance_valid(view.preview_vfx.reference_effects) and view.preview_vfx.reference_effects.live.size() == 2,
		"skill preview uses the authored local cast and impact")
	check(player_state == [world.hp,world.mp,world.gold,world.inventory], "preview has no cost or gameplay side effect")
	world.hud.workspace.visible = false

func mobile_cap() -> void:
	if service.vfx._source_only(): return  # procedural art is off with a verified effect pack
	service.vfx.clear()
	service.vfx.set_detail("low", true)
	for effect: int in 24:
		service.vfx.emit_reference_effect(str(effect), {"shape":"wraith","color":"#ac9cf8"}, "impact", Vector2(effect*12,0))
	var canvas: Node2D = service.vfx.reference_effects
	check(canvas.live.size() == 14, "low-effect mode caps the new animation pool")
	canvas._process(0.8)
	check(canvas.live.is_empty() and not canvas.is_processing(), "quiescent renderer stops processing")

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world, "사신"), "actual Main player selection")
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world.field_population.set_process(false)
	world.save_timer = -100000.0
	world._clear_monsters()
	world.level = 90
	world.gold = 10000000
	world.hp = 1000
	world.max_hp = 1600
	world.mp = 1000
	world.max_mp = 1800
	world.equipped_items = {"weapon":{"name":"검증 사이드","type":"사이드","slot":"weapon"}}
	world.rng.seed = 11523
	service = world.original_skills
	audit_catalog()
	audit_offline_admission()
	if not "--offline-scope-only" in OS.get_cmdline_user_args():
		reaper(setup_grid())
		skill_ui()
		mobile_cap()
	world.queue_free()
	await process_frame
	print("REFERENCE_SKILLS523_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"metrics":metrics}))
	quit(0 if failures.is_empty() else 1)
