extends SceneTree
## TWILIGHT AI 유저 · 원본식 PvP · 적대 (docs/ai_users.md).
##   godot --headless --path <repo> --script res://tests/ai_users_test.gd
## Part 1: pure rules (alignment, purple name, PK, grudges, clan war, save).
## Part 2: the actual Main world on an open test field: spawning, hunting
## rewards that never reach the player, player -> AI PvP, AI -> player PvP
## (experience loss only, no equipment loss), safe zones, auto-hunt exclusion.
const STATE = preload("res://scripts/ai_users/ai_user_state.gd")
## Not a global class_name: a new global class changes the OTA compat key
## (.godot/global_script_class_cache.cfg) and would force a new APK.
const TwilightAiUser = preload("res://scripts/ai_users/ai_user_actor.gd")
const SERVICE = preload("res://scripts/ai_users/ai_user_service.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []

class OpenField extends PlayableField:
	var town: Rect2 = Rect2(0, 0, 400, 400)
	func _init() -> void:
		bounds = Rect2(0, 0, 4000, 4000)
		data = {"map_id":"ai_users_test","map_name":"AI 테스트 필드"}
	func walkable(p: Vector2) -> bool: return bounds.has_point(p)
	func point_clear(_p: Vector2, _padding: float = 24.0) -> bool: return true
	func is_safe(p: Vector2) -> bool: return town.has_point(p)
	func line_clear(_from: Vector2, _to: Vector2) -> bool: return true
	func path(_from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([to])
	func region_at(p: Vector2) -> Dictionary: return {"id":"town" if town.has_point(p) else "field","type":"safe" if town.has_point(p) else "combat"}

class VillageField extends Current523AdenSourceField:
	var safe_points: Array[Vector2] = []
	var full_village := false
	var blocked_point := Vector2.INF
	var obstructed_point := Vector2.INF
	var terrain: Array[Vector2] = []
	func is_safe(point: Vector2) -> bool: return full_village or safe_points.has(point)
	func walkable(point: Vector2) -> bool:
		terrain.append(point)
		return point != blocked_point
	func point_clear(p: Vector2, _padding: float = 24.0) -> bool: return p != obstructed_point

class PlacementHost extends Node:
	var rng := RandomNumberGenerator.new()
	var field_map := VillageField.new()

func village_placement() -> void:
	var host := PlacementHost.new()
	var service := SERVICE.new()
	service.configure(host)
	var comparison := RandomNumberGenerator.new()
	comparison.seed = 1794
	host.rng.seed = 1794
	var points: Array[Vector2] = []
	for sample_index: int in 4:
		points.append(Vector2.from_angle(comparison.randf_range(0.0, TAU)) * comparison.randf_range(260.0, 1100.0))
	var field := host.field_map
	field.safe_points.append(points[0])
	field.blocked_point = points[1]
	field.obstructed_point = points[2]
	check(service.field_point(Vector2.ZERO, 260.0, 1100.0) == points[3], "same first valid non-village position")
	check(host.rng.state == comparison.state, "same placement draw order")
	check(field.terrain == points.slice(1), "safe cell skips collision while blocked and obstructed samples are rejected")
	field.full_village = true
	field.terrain.clear()
	for sample_index: int in 40:
		comparison.randf_range(0.0, TAU)
		comparison.randf_range(260.0, 1100.0)
	check(service.field_point(Vector2.ZERO, 260.0, 1100.0) == Vector2.INF, "no AI landing inside the village")
	check(host.rng.state == comparison.state and field.terrain.is_empty(), "all 40 samples consumed without a terrain read")
	host.free()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("AI_USERS_FAIL: " + label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	pure_rules()
	village_placement()
	await main_world()
	print("AI_USERS_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func pure_rules() -> void:
	var rules: Dictionary = STATE.rules()
	check(not rules.is_empty() and int(rules.get("schema",0)) == 1, "rules data loads")
	var s = STATE.new()
	s.now_override = 1000
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	s.ensure_roster(10, 40, rng)
	check(s.state.roster.size() == 10, "roster is filled to the requested size")
	var names: Dictionary = {}
	for entry: Dictionary in s.state.roster.values():
		names[entry.name] = true
		check(absi(int(entry.level) - 40) <= int(STATE.rule("population","level_spread",6)), "levels follow the player level: " + str(entry.level))
	check(names.size() == 10, "AI names are unique")
	# Fixed members for deterministic relations.
	s.state.roster = {
		"a":{"id":"a","name":"가","class_id":"knight","level":40,"exp":0,"alignment":1000,"clan":"wind","personality":"defender","gear":1.0,"pk":0,"kills":0,"deaths":0,"potions":30},
		"b":{"id":"b","name":"나","class_id":"elf","level":40,"exp":0,"alignment":0,"clan":"shadow","personality":"pker","gear":1.0,"pk":0,"kills":0,"deaths":0,"potions":30},
		"c":{"id":"c","name":"다","class_id":"wizard","level":40,"exp":0,"alignment":2000,"clan":"silver","personality":"justice","gear":1.0,"pk":0,"kills":0,"deaths":0,"potions":30},
		"d":{"id":"d","name":"라","class_id":"knight","level":40,"exp":0,"alignment":0,"clan":"crimson","personality":"defender","gear":1.0,"pk":0,"kills":0,"deaths":0,"potions":30},
		"e":{"id":"e","name":"마","class_id":"knight","level":40,"exp":0,"alignment":0,"clan":"","personality":"defender","gear":1.0,"pk":0,"kills":0,"deaths":0,"potions":30}}
	check(s.name_state("a") == "lawful" and s.name_state("e") == "neutral", "lawful and neutral name colours")
	check(s.relation("a","e",40) == "neutral", "a defender ignores a neutral stranger")
	check(s.relation("b","e",40) == "hostile", "a PKer hunts a stranger of its level")
	check(s.relation("b","player",30) == "hostile" and s.relation("b","player",60) == "neutral", "a PKer only preys on a player at or under its level+3")
	check(s.relation("d","player",40) == "hostile", "the clan hostile to the player attacks on sight")
	check(s.relation("d","c",40) == "hostile" and s.relation("c","d",40) == "hostile", "configured clan war crimson vs silver")
	check(s.relation("c","e",40) == "neutral", "a justice AI ignores the innocent")
	# Purple name and PK.
	check(s.on_attack("player","e") and s.is_purple("player") and s.name_state("player") == "purple", "attacking an innocent turns the attacker purple")
	check(s.has_grudge("e","player") and s.relation("e","player",40) == "hostile", "the victim holds a grudge and fights back")
	check(s.relation("c","player",40) == "hostile", "a justice AI attacks a purple player")
	check(not s.innocent("e","player"), "a purple attacker is not innocent")
	var killed: Dictionary = s.on_kill("player","e",40)
	check(killed.innocent and int(killed.penalty) == 1000 + 40 * 50, "killing an innocent costs alignment")
	check(s.is_chaotic("player") and int(s.state.player.pk) == 1 and s.name_state("player") == "purple", "the killer becomes chaotic with one PK (purple shows while active)")
	s.tick(31.0)
	check(not s.is_purple("player") and s.name_state("player") == "chaotic", "purple wears off and the red name remains")
	check(s.has_grudge("e","player") and not s.has_grudge("player","e"), "the dead remembers the killer")
	# Killing a chaotic target is not a PK.
	var justice: Dictionary = s.on_kill("c","player",40)
	check(not justice.innocent and int(s.member("c").pk) == 0, "killing a chaotic player is not a PK")
	# Clan revenge after killing a clan member, and declared war.
	var before_alignment: int = s.alignment("player")
	var war_kill: Dictionary = s.on_kill("player","b",40)
	check(int(s.state.clan_grudges.get("shadow",0)) > 1000 and s.at_war("player","b"), "killing a clan member turns that clan against the player")
	check(not war_kill.innocent or s.alignment("player") < before_alignment, "alignment bookkeeping stays consistent")
	check(s.declare_war("wind", true) and s.at_war("player","a") and s.relation("a","player",40) == "hostile", "the player can declare war on an AI clan")
	check(s.declare_war("wind", false) and not s.at_war("player","a"), "and withdraw it")
	check(not s.declare_war("nonexistent", true), "unknown clans are refused")
	s.now_override = 1000 + 100000
	check(not s.at_war("player","b") and not s.has_grudge("e","player"), "grudges and clan revenge expire")
	s.now_override = 1000
	# Monster alignment recovery.
	s.set_alignment("player", -600)
	check(s.on_monster_kill("player", -10) == 10 and s.alignment("player") == -590, "a monster with negative source alignment restores alignment")
	check(s.on_monster_kill("player", 5) == 0, "a positive-alignment monster restores nothing")
	# Growth and AI death penalty (experience only).
	check(s.add_exp("a", STATE.exp_need(40)) == 1 and int(s.member("a").level) == 41, "AI users level up")
	s.state.roster.a.exp = 10000
	check(s.apply_death_exp_loss("a") == int(STATE.exp_need(41) * 0.05) and int(s.member("a").level) == 41, "an AI death costs experience only")
	s.state.roster.a.exp = 10000
	check(s.apply_death_exp_loss("a", 0.9) == int(STATE.exp_need(41) * 0.05) + int(STATE.exp_need(41) * 0.009 + 0.000001), "a killer's 죽음 9 adds 0.9 points of the level's experience")
	s.state.roster.a.exp = 3
	check(s.apply_death_exp_loss("a", 5.0) == 3 and int(s.member("a").exp) == 0, "never more than it has")
	# Save round trip, legacy save and damaged data.
	s.declare_war("crimson", true)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(s.export_state()))
	var t = STATE.new(); t.now_override = 1000
	t.import_state(saved)
	check(t.state.roster.size() == 5 and t.alignment("player") == s.alignment("player") and int(t.state.player.pk) == int(s.state.player.pk), "roster, alignment and PK count survive a save")
	check(t.declared("crimson") and t.has_grudge("c","player") == s.has_grudge("c","player"), "declarations and grudges survive a save")
	check(t.purple.is_empty(), "the purple timer is runtime only")
	var legacy = STATE.new()
	legacy.import_state(null)
	check(legacy.state.roster.is_empty() and legacy.alignment("player") == 0, "an older save without AI users starts fresh")
	legacy.import_state({"roster":{"x":{"name":"엑스","level":999,"alignment":999999},"bad":"text"},"player":{"alignment":-99999}})
	check(legacy.state.roster.size() == 1 and int(legacy.member("x").level) == 99 and legacy.alignment("x") == 32767 and legacy.alignment("player") == -32768, "damaged values are clamped, broken entries dropped")

## Original PvP-only numbers (user decision 2026-12-07): PvP rows never change
## monster combat; they apply only between the player and AI users.
func pvp_only_numbers(world: Node, service) -> void:
	world.hp = world._effective_max_hp()
	var pve_before: int = world._pve_damage_after_item_buffs(1000, 0.0, "melee", false)
	var pvp_before: int = world._pve_damage_after_item_buffs(1000, 0.0, "melee", true)
	var outgoing_before: int = world._pvp_outgoing_bonus("melee")
	world.active_item_buffs["pvp_only_fixture"] = {"remaining":60.0,"pvp_damage_reduction":50,"pvp_damage_reduction_pct":20,"pvp_melee_damage":40,"pvp_reduction_ignore":1000}
	check(int(world._pvp_stat("pvp_damage_reduction")) >= 50 and int(world._pvp_stat("pvp_reduction_ignore")) >= 1000, "PvP rows are read under pvp_* keys")
	check(world._pve_damage_after_item_buffs(1000, 0.0, "melee", false) == pve_before, "PvP reduction does not change monster hits")
	check(world._pve_damage_after_item_buffs(1000, 0.0, "melee", true) < pvp_before, "PvP reduction lowers an AI user's hit")
	check(world._pvp_outgoing_bonus("melee") == outgoing_before + 40, "PvP melee damage is the outgoing PvP addition")
	service.clear_actors()
	service.state.reset()
	service.on_map_changed()
	world.player.global_position = Vector2(1600, 1600)
	var target: TwilightAiUser = service.actors.values()[0]
	target.global_position = world.player.global_position + Vector2(30, 0)
	target.max_hp = 1000000; target.hp = 1000000; target.damage_reduction = 0; target.pvp_reduction = 300
	target.take_damage(1000)
	var pierced: int = 1000000 - target.hp
	world.active_item_buffs.erase("pvp_only_fixture")
	target.hp = 1000000
	target.take_damage(1000)
	var unpierced: int = 1000000 - target.hp
	check(pierced == 1000 and unpierced == 700, "PvP reduction ignore pierces only the AI's PvP reduction: %d / %d" % [pierced, unpierced])
	check(world._pve_damage_after_item_buffs(1000, 0.0, "melee", false) == pve_before, "protection and every PvP source stay off monster hits")
	# 사용자 지시 2026-12-08 "몬스터들 대미지 2배": monsters only, not AI users.
	var plain: TwilightMonster = (load("res://scenes/Monster.tscn") as PackedScene).instantiate()
	check(is_equal_approx(world.monster_damage_multiplier(plain), 1.0) and is_equal_approx(world.monster_damage_multiplier(target), 1.0), "no local multiplier on the damage of a monster or an AI user (2026-12-24)")
	plain.free()
	var catalog: String = FileAccess.get_file_as_string("res://data/titles/local_policy523.json")
	# The PvE switch is removed (original meaning, 2026-12-10): no policy can
	# move title PvP numbers into monster combat.
	check(not catalog.contains("pvp_bonus_in_pve"), "title PvP bonuses stay PvP-only (no PvE switch)")

## Budgeted original art: only the nearest few AI users may hold an original
## 523 body; without the installed bank every AI keeps the procedural figure.
func source_bodies(world: Node, service) -> void:
	service.clear_actors()
	service.state.reset()
	service.on_map_changed()
	world.player.global_position = Vector2(1600, 1600)
	for actor: TwilightAiUser in service.actors.values():
		actor.global_position = world.player.global_position + Vector2(40, 0)
		var class_known: bool = int(actor.body_context.get("class_id",0)) > 0 or preload("res://scripts/lineagem_base508.gd").cards().is_empty()
		check(class_known and int(actor.body_context.get("gender_id",0)) in [1,2] and int(actor.body_context.get("source_weapon_type",-1)) > 0, "original class context for " + actor.monster_name)
	for i: int in 40: service.refresh_source_bodies()
	var limit: int = int(STATE.rule("visual","source_bodies_max",4))
	check(service.source_body_count() <= limit, "original bodies stay within the budget")
	var any_available: bool = false
	for actor: TwilightAiUser in service.actors.values():
		if preload("res://scripts/ai_users/ai_user_source_body.gd").available(actor.body_context): any_available = true
	if not any_available:
		check(service.source_body_count() == 0, "without the 523 bank no original body is claimed")
		for actor: TwilightAiUser in service.actors.values():
			check(not actor.visual.figure_hidden, "without the bank no original body owns the slot")
	else:
		check(service.source_body_count() == mini(limit, service.actors.size()), "the nearest AI users get original bodies: %d %s" % [service.source_body_count(), str(service._body_unavailable)])
		for actor: TwilightAiUser in service.actors.values():
			if actor.source_body == null: continue
			for f: int in 3: actor.source_body.advance(0.2, actor.motion, true)
			check(actor.source_body.preview.has_drawable_pose() and actor.visual.figure_hidden, "the original 523 body draws for " + actor.monster_name)
	# Original 523 only (user rule 2026-12-08): no procedural figure is drawn.
	var visual_source: String = FileAccess.get_file_as_string("res://scripts/ai_users/ai_user_visual.gd")
	var draw_body: String = visual_source.substr(visual_source.find("func _draw() -> void:"))
	check(not draw_body.contains("draw_rect") and not draw_body.contains("draw_circle") and not draw_body.contains("draw_line"), "the AI user draws no procedural figure or shadow")
	var far: TwilightAiUser = service.actors.values()[0]
	far.global_position = world.player.global_position + Vector2(5000, 0)
	service.refresh_source_bodies()
	check(far.source_body == null and not far.visual.figure_hidden, "a far AI user releases its original body")

## 플레이어 캐릭터 이름 출력: the player's and AI users' names use the original
## overhead name card text (source_name_card) in the ColorTable name colours,
## and the option row hides and shows them all.
func name_cards(world: TwilightWorld, actors: Array) -> void:
	const NAME_CARD = preload("res://scripts/ui/original_ui/source_name_card.gd")
	check(STATE.name_color("chaotic") == Color("ff0000") and STATE.name_color("lawful") == Color("078bff") and STATE.name_color("purple") == Color("e263ef"), "name colours are the original ColorTable alignment rows")
	var card: Label = world.player_name_card
	check(is_instance_valid(card) and card.get_parent() == world.player and card.visible, "the player has an overhead name card")
	if not is_instance_valid(card): return
	check(card.text.ends_with(world.character_display_name) and not world.character_display_name.is_empty(), "the card shows the character name: " + card.text)
	check(card.get_theme_font_size("font_size") == NAME_CARD.font_size() and card.get_theme_constant("outline_size") == NAME_CARD.outline_size() and card.get_theme_color("font_outline_color") == NAME_CARD.OUTLINE_COLOR, "the player's card uses the name card text")
	# The original UI font can arrive after the card was made (with the pack);
	# the next full HUD publish restyles the card (and the AI user service
	# does each second in play). World processing is off in this test.
	world._update_hud()
	var font: FontFile = world.hud.original_world_name_font()
	check(font == null or card.get_theme_font("font") == font, "the player's card uses the original world name font")
	var ai: Label = (actors[0] as TwilightAiUser).name_label
	check(ai.get_theme_font_size("font_size") == NAME_CARD.font_size() and ai.get_theme_constant("outline_size") == NAME_CARD.outline_size(), "an AI user's name uses the same card text")
	check(ai.text.contains("Lv."), "an AI user's card keeps its level")
	world.set_character_names_visible(false)
	check(not card.visible and actors.all(func(a: TwilightAiUser) -> bool: return a.name_label.modulate.a == 0.0), "Off hides the player's and AI users' names")
	world.set_character_names_visible(true)
	check(card.visible and actors.all(func(a: TwilightAiUser) -> bool: return a.name_label.modulate.a == 1.0), "On shows them again")
	var window: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_option_window.gd")
	check(window.contains("Prefs.CHARACTER_NAMES_KEY") and window.contains("set_character_names_visible"), "the option row is applied to the world")

func main_world() -> void:
	var world: TwilightWorld = (load("res://Main.tscn") as PackedScene).instantiate() as TwilightWorld
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world), "actual Main class confirmation")
	# With the original pack Main opens the 523 field deferred after entry;
	# a fixture field swapped in first made that open fail (pack run
	# 48417219584: "복귀할 지도와 캐릭터를 확인하지 못했습니다") and its population
	# read the fixture. Let it finish before replacing the field.
	await QA.wait_for_aden_source(self, world)
	# These checks drive AI users on a fixture field: close the 523 session
	# that just opened so the fixture is the only field.
	if world.current523_aden_play_active: world.close_current523_aden_play(false)
	# The PvP death below writes the death ledger through the real save. Leave
	# no save behind for a later check that shares this profile.
	var save_file: String = world.save_path()
	var save_existed: bool = FileAccess.file_exists(save_file)
	var save_bytes: PackedByteArray = FileAccess.get_file_as_bytes(save_file) if save_existed else PackedByteArray()
	world.player.set_physics_process(false)
	check(world.ai_users != null and world.ai_users.world == world, "Main owns a configured AI user service")
	var service = world.ai_users
	var field := OpenField.new()
	world.field_map = field
	world.player.global_position = Vector2(1600, 1600)
	world.rng.seed = 4242
	service.state.reset()
	service.on_map_changed()
	var wanted: int = int(STATE.rule("population","per_field",5))
	check(service.actors.size() == wanted, "a hunting field gets %d AI users (got %d)" % [wanted, service.actors.size()])
	var actors: Array = service.actors.values()
	for actor: TwilightAiUser in actors:
		check(actor.get_parent() == world.monsters_root and not actor.dead and actor.hp == actor.max_hp, "spawned in the field: " + actor.monster_name)
		check(not field.is_safe(actor.global_position), "never spawned inside the safe zone")
		check(not actor.permits_auto_selection(), "auto hunting never selects an AI user")
		check(bool(actor.get_meta("is_player_combatant",false)), "an AI user is a PvP combatant")
	await process_frame
	await physics_frame
	name_cards(world, actors)
	# Settle relations deterministically: one neutral stranger, one enemy.
	var neutral: TwilightAiUser = actors[0]
	var enemy: TwilightAiUser = actors[1]
	for actor: TwilightAiUser in actors:
		var entry: Dictionary = service.state.state.roster[actor.user_id]
		entry.clan = ""; entry.personality = "peaceful"; entry.alignment = 0
		actor.clan_id = ""; actor.personality = "peaceful"
	service.state.state.roster[enemy.user_id].clan = "crimson"
	enemy.clan_id = "crimson"
	check(service.relation(neutral.user_id, "player") == "neutral" and service.relation(enemy.user_id, "player") == "hostile", "relations are applied")
	check(service.excluded_from_nearest(neutral) and not service.excluded_from_nearest(enemy), "the attack button skips neutral users but may pick enemies")
	# Hunting: an AI killing blow rewards the AI, never the player.
	var monster: TwilightMonster = (load("res://scenes/Monster.tscn") as PackedScene).instantiate()
	monster.position = neutral.global_position + Vector2(40, 0)
	world.monsters_root.add_child(monster)
	monster.world_controller = world; monster.target_player = world.player
	monster.max_hp = 60; monster.hp = 60; monster.monster_level = 1; monster.exp_reward = 77; monster.monster_name = "시험 몬스터"
	monster.died.connect(world._on_monster_died)
	var player_exp: int = int(world.experience)
	var player_gold: int = int(world.gold)
	var ai_exp: int = int(service.state.member(neutral.user_id).exp)
	var ai_level: int = int(service.state.member(neutral.user_id).level)
	var guard: int = 0
	while not monster.dead and guard < 200:
		guard += 1
		service._strike_monster(neutral, monster)
	check(monster.dead, "an AI user can kill a monster")
	check(int(world.experience) == player_exp and int(world.gold) == player_gold, "the player gains nothing from an AI kill")
	var after: Dictionary = service.state.member(neutral.user_id)
	check(int(after.exp) > ai_exp or int(after.level) > ai_level, "the AI user gains the monster's experience")
	check(not monster.has_meta("ai_user_killing_blow") and monster.ai_user_foe == null, "kill credit is consumed")
	check(monster.get_parent() != world.monsters_root, "the corpse leaves the live monster list")
	_main = world; _users = service
	var dice: int = world.rng.state
	bosses(neutral)
	world.rng.state = dice # The live hunt below meets the same draws as before.
	# Monster retaliation reaches the AI user, not the player.
	var biter: TwilightMonster = (load("res://scenes/Monster.tscn") as PackedScene).instantiate()
	biter.position = neutral.global_position + Vector2(20, 0)
	world.monsters_root.add_child(biter)
	biter.world_controller = world; biter.target_player = world.player
	biter.max_hp = 999; biter.hp = 999; biter.attack_power = 9
	var player_hp: int = int(world.hp)
	var neutral_hp: int = neutral.hp
	for _i: int in range(20): service.monster_hits_ai(biter, neutral)
	check(neutral.hp < neutral_hp and int(world.hp) == player_hp, "monster retaliation damages the AI user only")
	neutral.hp = neutral.max_hp
	world.monsters_root.remove_child(biter); biter.queue_free()
	# Player -> neutral AI: PvP damage with the AI's PvP reduction, purple name.
	var hp_before: int = neutral.hp
	neutral.max_hp = 100000; neutral.hp = 100000; hp_before = neutral.hp
	world._deal_successful_player_hit(neutral, 200, false, "melee")
	check(neutral.hp < hp_before, "the player's normal hit damages an AI user")
	check(hp_before - neutral.hp <= 200 * 4, "damage stays in a sane range: %d" % (hp_before - neutral.hp))
	check(service.state.is_purple(STATE.PLAYER), "hitting an innocent AI user turns the player purple")
	world.refresh_player_name_card()
	check(world.player_name_card.get_theme_color("font_color") == Color("e263ef"), "the player's name card turns purple (ColorTable AlignmentPurple)")
	check(neutral.foe == world.player and neutral.foe_kind == "player", "the AI user fights back")
	# Safe zone: no PvP.
	var safe_hp: int = neutral.hp
	var field_position: Vector2 = neutral.global_position
	neutral.global_position = Vector2(200, 200)
	world._deal_successful_player_hit(neutral, 200, false, "melee")
	check(neutral.hp == safe_hp, "no PvP damage inside a safe zone")
	neutral.global_position = field_position
	# Killing the innocent AI: PK, chaotic, clan revenge bookkeeping.
	var pk_before: int = int(service.state.state.player.pk)
	guard = 0
	while not neutral.dead and guard < 200:
		guard += 1
		world._deal_successful_player_hit(neutral, 5000, false, "melee")
	check(neutral.dead, "the player can kill an AI user")
	check(int(world.experience) == player_exp, "killing an AI user gives no monster experience")
	check(int(service.state.state.player.pk) == pk_before + 1 and service.state.is_chaotic(STATE.PLAYER), "killing the innocent AI it attacked first is a PK (red name)")
	check(service.state.has_grudge(neutral.user_id, STATE.PLAYER), "the killed AI remembers the player")
	# AI -> player PvP death: experience only.
	world.death_recovery.state = world.death_recovery.fresh()
	world.hp = 1
	var inventory_before: Dictionary = world.inventory.duplicate(true)
	var instances_before: int = world.item_instances.size()
	enemy.global_position = world.player.global_position + Vector2(30, 0)
	guard = 0
	while int(world.hp) > 0 and guard < 400:
		guard += 1
		service._strike_player(enemy, "melee")
	check(int(world.hp) <= 0, "a hostile AI user can kill the player")
	check(world.death_recovery.pvp_killer.is_empty(), "the PvP marker is cleared after the strike")
	var records: Array = world.death_recovery.state.get("records", [])
	var last: Dictionary = records[-1] if not records.is_empty() else {}
	check(bool(last.get("pvp",false)) and str(last.get("pvp_killer","")) == enemy.monster_name, "the death is recorded as PvP")
	check((last.get("item",{}) as Dictionary).is_empty() and bool(last.get("item_claimed",false)), "a PvP death never loses equipment")
	check(world.inventory == inventory_before and world.item_instances.size() == instances_before, "inventory and physical items are untouched")
	check(int(service.state.state.player.pvp_deaths) >= 1, "PvP death statistics")
	# Live loop: real physics frames drive the AI brain, motion strikes and
	# monster retaliation (no direct strike calls).
	world.hp = world._effective_max_hp()
	world.death_recovery.state = world.death_recovery.fresh()
	world.death_recovery.pending.clear()
	world.player.set_physics_process(false)
	service.clear_actors()
	service.state.reset()
	service.on_map_changed()
	var hunter: TwilightAiUser = service.actors.values()[0]
	for actor: TwilightAiUser in service.actors.values():
		var entry: Dictionary = service.state.state.roster[actor.user_id]
		entry.clan = ""; entry.personality = "peaceful"; entry.alignment = 0
		actor.clan_id = ""; actor.personality = "peaceful"
		if actor != hunter: actor.global_position = Vector2(3600, 3600)
	hunter.global_position = Vector2(2400, 2400)
	var prey: TwilightMonster = (load("res://scenes/Monster.tscn") as PackedScene).instantiate()
	prey.position = Vector2(2600, 2400)
	world.monsters_root.add_child(prey)
	prey.world_controller = world; prey.target_player = world.player
	prey.max_hp = 300; prey.hp = 300; prey.attack_power = 3; prey.exp_reward = 50; prey.monster_name = "사냥감"
	prey.ai = {"aggressive":false,"aggro_radius":10.0}
	prey.home_position = prey.position
	prey.died.connect(world._on_monster_died)
	var start: Vector2 = hunter.global_position
	var live_exp: int = int(service.state.member(hunter.user_id).exp) + int(service.state.member(hunter.user_id).level) * 1000000
	for _frame: int in range(60 * 12):
		await physics_frame
		if prey.dead: break
	check(hunter.global_position.distance_to(start) > 20.0, "the AI user walks to its prey on its own")
	check(prey.dead or prey.hp < 300, "the AI user attacks through its own motion strikes")
	check(prey.ai_user_foe == hunter or prey.dead, "the monster turns on the AI user")
	var live_after: int = int(service.state.member(hunter.user_id).exp) + int(service.state.member(hunter.user_id).level) * 1000000
	check(not prey.dead or live_after > live_exp, "a live kill rewards the AI user")
	# A hostile AI user walks up and attacks the player in the live loop.
	var raider: TwilightAiUser = service.actors.values()[1]
	service.state.state.roster[raider.user_id].clan = "crimson"
	raider.clan_id = "crimson"
	raider.global_position = world.player.global_position + Vector2(260, 0)
	world.hp = 100000
	var player_hp_live: int = int(world.hp)
	for _frame: int in range(60 * 8):
		await physics_frame
		if int(world.hp) < player_hp_live: break
	check(raider.foe == world.player and raider.foe_kind == "player", "a hostile AI user targets the player on sight")
	check(int(world.hp) < player_hp_live or raider.global_position.distance_to(world.player.global_position) < 255.0, "and closes in / lands a PvP hit")
	# The player inside the town is left alone.
	world.player.global_position = Vector2(200, 200)
	raider.foe = null
	raider.global_position = Vector2(600, 200)
	for _frame: int in range(30): await physics_frame
	check(raider.foe != world.player, "no PvP target inside the safe zone")
	# Menu window: the AI 유저 tile opens the panel; war buttons work.
	var hud: Node = world.hud
	hud.call("_navigate", "ai_users")
	await process_frame
	var panel: Node = hud.workspace.find_child("AiUserPanel", true, false)
	check(panel != null and str(hud.active_section) == "ai_users", "the menu opens the AI user window")
	var pvp_stats: Label = hud.workspace.find_child("AiUserPvpStats", true, false) as Label if panel != null else null
	check(pvp_stats != null and pvp_stats.text.contains("PvP 전용"), "the window shows the player's PvP-only numbers")
	var war_button: Button = hud.workspace.find_child("AiClanWar_wind", true, false) as Button if panel != null else null
	check(war_button != null, "AI clans list a war button")
	if war_button != null:
		war_button.pressed.emit()
		await process_frame
		var question: Control = hud.get_node_or_null("Root/TwilightConfirmation")
		check(question != null and not service.state.declared("wind"), "the button asks before the war")
		if question != null: question.call("_accept")
		await process_frame
		check(service.state.declared("wind"), "the button declares war on the clan")
		var undo: Button = hud.workspace.find_child("AiClanWar_wind", true, false) as Button
		if undo != null: undo.pressed.emit()
		await process_frame
		check(not service.state.declared("wind"), "and withdraws it")
	# Settings window ON/OFF (user request 2026-12-07: turn off when lagging).
	hud.open_settings_info(false, false)
	await process_frame
	var on_off: CheckButton = hud.workspace.find_child("AiUsersEnabled", true, false) as CheckButton
	var bodies_toggle: CheckButton = hud.workspace.find_child("AiUsersOriginalBodies", true, false) as CheckButton
	check(on_off != null and bodies_toggle != null and on_off.button_pressed, "the settings window has the AI user ON/OFF toggles")
	if on_off != null and bodies_toggle != null:
		on_off.button_pressed = false
		check(not service.enabled() and service.actors.is_empty() and bodies_toggle.disabled, "settings OFF removes every AI user")
		on_off.button_pressed = true
		check(service.enabled() and not service.actors.is_empty() and not bodies_toggle.disabled, "settings ON brings AI users back")
		bodies_toggle.button_pressed = false
		check(not service.original_bodies_enabled() and service.source_body_count() == 0, "original look OFF keeps only the light figure")
		bodies_toggle.button_pressed = true
		check(service.original_bodies_enabled() and world.ui_preferences.get(service.SETTING_ENABLED) == true, "the toggles are stored in the saved preferences")
	# Save integration: the Main save carries the AI state.
	# The PVP 랭킹 has 100 AI users; the field, clans and sieges still see 24.
	check(service.state.state.roster.size() == 24 and service.state.rank_users.users.size() == 76, "24 AI users play, 76 more are only in the ranking")
	check(service.actors.size() == wanted and not service.actors.keys().any(func(id: String) -> bool: return service.state.rank_users.users.has(id)), "the field keeps its number and never shows a ranking-only user")
	var saved: Dictionary = service.export_state()
	check(saved.has("roster") and saved.roster.size() >= wanted and saved.has("grudges"), "the Main save exports the AI state")
	pvp_only_numbers(world, service)
	source_bodies(world, service)
	world.ai_users.clear_actors()
	check(service.actors.is_empty(), "AI users are removed when the map changes")
	world.field_map = null
	service.on_map_changed()
	check(service.actors.is_empty(), "no AI users without a hunting field")
	# A new game enters its field before the field can take actors and no map
	# change follows (seen in play 2026-12-07: roster 0, actors 0 all session):
	# the service populates once the field is ready, from its own tick.
	world.field_map = field
	world.player.global_position = Vector2(1600, 1600)
	service.tick(0.1)
	check(service.actors.size() == wanted, "a field that becomes ready later is populated by tick (got %d)" % service.actors.size())
	# Users left far behind are brought back near the player, out of view.
	for actor: TwilightAiUser in service.actors.values(): actor.global_position = Vector2(600, 600)
	world.player.global_position = Vector2(3700, 3700)
	service._name_refresh_clock = 0.0
	service.tick(0.1)
	var near_count: int = 0
	for actor: TwilightAiUser in service.actors.values():
		var d: float = actor.global_position.distance_to(world.player.global_position)
		if d >= service.RELOCATE_MIN * 0.5 and d <= service.RELOCATE_MAX * 1.5: near_count += 1
	check(near_count == service.actors.size(), "far AI users return near the player (%d/%d)" % [near_count, service.actors.size()])
	world.ai_users.clear_actors()
	world.queue_free()
	await process_frame
	if save_existed:
		var restore := FileAccess.open(save_file, FileAccess.WRITE)
		if restore != null: restore.store_buffer(save_bytes); restore.close()
	elif FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file) if save_file.begins_with("user://") else save_file)
	check(FileAccess.file_exists(save_file) == save_existed, "the test leaves the save profile as it found it")

## 사용자 결정 2026-12-25: an AI user may strike a field boss, but the boss loses
## what a player of its strength deals, not a share of its HP.
var _main: Node
var _users: Object
func bosses(actor: TwilightAiUser) -> void:
	var stats: Dictionary = _users.stats_for(_users.state.member(actor.user_id))
	check(is_equal_approx(actor.boss_dps, float(stats.boss_dps)) or actor.boss_dps > 0.0, "an AI user on the field knows its damage a second")
	var even: Dictionary = {"id":"even", "class_id":"knight", "gear":1.0, "level":int(_main.level)}
	check(is_equal_approx(float(_users.stats_for(even).boss_dps), _users.player_basic_dps()), "same level, plain gear: the player's own basic damage a second")
	var strong: Dictionary = even.duplicate()
	strong.gear = 1.25
	check(is_equal_approx(float(_users.stats_for(strong).boss_dps), _users.player_basic_dps() * 1.25), "better gear strikes harder by that much")
	# The player's own rolls agree with the average it is built on.
	var foe: TwilightMonster = target_monster(1000000000)
	foe.set_meta("size_class", "large")
	foe.critical_resistance = 1000000
	var kind: String = _main._current_attack_kind()
	var rolled: float = 0.0
	for _i: int in range(2000):
		var roll: Dictionary = _main._normal_hit_damage_roll(foe, kind, {}, 0)
		rolled += float(roll.damage)
	var own: float = rolled / 2000.0 / _main._normal_attack_interval()
	check(absf(_users.player_basic_dps() / own - 1.0) < 0.1, "the average is that of the player's own hits: %.1f, rolled %.1f" % [_users.player_basic_dps(), own])
	remove(foe)
	var accuracy: int = actor.melee_accuracy
	actor.melee_accuracy = 1000000
	var blow: float = actor.boss_dps * actor.attack_interval
	# 10 % of the strikes are criticals of 1.5: 1.05 on average.
	for hp: int in [100000, 10000000]:
		var boss: TwilightMonster = target_monster(hp)
		boss.field_boss_presentation = true
		var lost: float = average(actor, boss)
		check(absf(lost / (blow * 1.05) - 1.0) < 0.06, "a boss of %d HP loses the same: %.1f of %.1f a strike" % [hp, lost, blow])
		remove(boss)
	var hits: float = float(_users.STATE.rule("combat","monster_hits_to_kill_base",6.0)) * clampf(1.0 + float(1 - actor.monster_level) * 0.08, 0.5, 3.0) / maxf(0.3, actor.gear * float(actor.class_record.get("damage_scale",1.0)))
	var plain: TwilightMonster = target_monster(100000)
	check(absf(average(actor, plain) / (100000.0 / maxf(1.0, hits) * 1.05) - 1.0) < 0.06, "an ordinary monster is hunted as before")
	remove(plain)
	var raid: TwilightMonster = target_monster(9000000)
	raid.is_boss = true
	raid.set_meta("clan523_raid", 1)
	var share: float = 9000000.0 / float(_users.SOCIETY.society_rule("raid_member_hits_to_kill", 900.0)) * maxf(0.3, actor.gear * float(actor.class_record.get("damage_scale",1.0)))
	check(absf(average(actor, raid) / (share * 1.05) - 1.0) < 0.06, "a clan raid boss as before")
	remove(raid)
	var weak: TwilightMonster = target_monster(60)
	weak.field_boss_presentation = true
	check(average(actor, weak) <= 60.0 / maxf(1.0, hits) * 1.05 * 1.1 + 1.0, "a weak boss falls no faster than before")
	remove(weak)
	actor.melee_accuracy = accuracy

func target_monster(hp: int) -> TwilightMonster:
	var monster: TwilightMonster = (load("res://scenes/Monster.tscn") as PackedScene).instantiate()
	monster.position = Vector2(-5000, -5000)
	_main.monsters_root.add_child(monster)
	monster.set_physics_process(false)
	monster.world_controller = _main; monster.target_player = _main.player
	monster.max_hp = hp; monster.hp = hp; monster.monster_level = 1; monster.monster_name = "시험 대상"
	return monster

func remove(monster: TwilightMonster) -> void:
	_main.monsters_root.remove_child(monster)
	monster.queue_free()

## HP a strike takes on average, with the HP full before each.
func average(actor: TwilightAiUser, monster: TwilightMonster) -> float:
	var lost: int = 0
	for _i: int in range(1500):
		monster.hp = monster.max_hp
		_users._strike_monster(actor, monster)
		lost += monster.max_hp - monster.hp
	return lost / 1500.0
