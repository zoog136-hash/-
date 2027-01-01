extends RefCounted
## TWILIGHT AI 유저 관리(docs/ai_users.md).
##
## 1단계 사냥: 사냥 필드마다 AI 유저를 배치하고, 몬스터를 사냥·물약·귀환.
## 2단계 적대: 성향·보라색 이름·PK·원한·혈맹 전쟁(ai_user_state.gd).
## 3단계 PvP: AI→플레이어는 기존 몬스터 피격 경로(_on_player_hit)에 PvP
##   공격자(is_player_combatant)로 들어가 플레이어의 PvP 감소·회피 규칙이 적용
##   됩니다. 플레이어→AI는 기존 공격·스킬 경로 그대로이며 AI의 PvP 대미지
##   감소가 적용됩니다. 마을(안전 지역)에서는 PvP 불가.
## 4단계 사망: PvP로 죽으면 경험치만 잃습니다(death/runtime.gd pvp_killer).
## 5단계 저장·보복: 명단·성향·원한·적대 선포를 저장 키 ai_users 로 보존.
const STATE = preload("res://scripts/ai_users/ai_user_state.gd")
const DEATH_STATS = preload("res://scripts/progression/stat_effects523.gd")
const GIRTAS = preload("res://scripts/dungeons/girtas_raid523.gd")
const ALBINO_LAB = preload("res://scripts/dungeons/albino_lab523.gd")
const SUMMONED_BOSS = preload("res://scripts/dungeons/summoned_boss523.gd")
const DUNGEON_BOSS = preload("res://scripts/monsters/dungeon_boss_rules523.gd")
## Not a global class_name: a new global class changes the OTA compat key
## (.godot/global_script_class_cache.cfg) and would force a new APK.
const TwilightAiUser = preload("res://scripts/ai_users/ai_user_actor.gd")
const AI_SCENE = preload("res://scenes/AiUser.tscn")
const SP2_LOADER = preload("res://scripts/resources/sp2_background_loader.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const SOCIETY = preload("res://scripts/clan523/clan523_society.gd")
const RAID = preload("res://scripts/clan523/clan523_raid.gd")
const CLASSES = preload("res://scripts/characters/class_catalog.gd")
const PLAYER := "player"
const PLAYER_CLAN := STATE.PLAYER_CLAN
const SETTING_ENABLED := "ai_users_enabled"
## Settings toggle (user request 2026-12-07 "지연이 너무 생길시 끄고 킬수 있게"):
## false draws every AI user with the light procedural figure.
const SETTING_ORIGINAL_BODIES := "ai_users_original_bodies"

var world: Node = null
var state = STATE.new()
var actors: Dictionary = {} # user id -> TwilightAiUser
var respawn_clock: float = 0.0
var pending_respawns: int = 0
var events: Array[Dictionary] = [] # recent notable events for the panel/tests
var _name_refresh_clock: float = 0.0
var _populate_pending: bool = false
## True once on_map_changed placed users on the current field. A new game
## enters its first field before the field can take actors (no _set_map
## follows), so tick keeps retrying until one lands (seen 2026-12-07: roster
## 0, actors 0 for the whole session).
var _populated: bool = false
var _populate_retry: float = 0.0
## Users left this far behind (the player walked or teleported on) are moved
## back near the player, out of view, so the field keeps its users around.
const RELOCATE_DISTANCE: float = 2400.0
const RELOCATE_MIN: float = 760.0
const RELOCATE_MAX: float = 1200.0

func configure(host: Node) -> void:
	world = host
	# The original rank rows are read once here, behind the loading screen:
	# the first off-field step would read them in the middle of play.
	state.ranking.rows()
	state.exp_ranking.rows()
	messages.prepare()

func enabled() -> bool:
	if world == null: return false
	var prefs: Variant = world.get("ui_preferences")
	return not (prefs is Dictionary and (prefs as Dictionary).get(SETTING_ENABLED, true) == false)

func set_enabled(value: bool) -> void:
	if world == null or battle() != null or siege_running(): return
	world.ui_preferences[SETTING_ENABLED] = value
	if value: on_map_changed()
	else: clear_actors()
	if world.has_method("_request_deferred_save"): world._request_deferred_save()

func original_bodies_enabled() -> bool:
	if world == null: return false
	var prefs: Variant = world.get("ui_preferences")
	return not (prefs is Dictionary and (prefs as Dictionary).get(SETTING_ORIGINAL_BODIES, true) == false)

func set_original_bodies_enabled(value: bool) -> void:
	if world == null: return
	world.ui_preferences[SETTING_ORIGINAL_BODIES] = value
	refresh_source_bodies()
	if world.has_method("_request_deferred_save"): world._request_deferred_save()

func export_state() -> Dictionary:
	# An actor can be freed (despawn, map change) before its entry leaves
	# `actors`: a typed TwilightAiUser variable rejects a freed instance with
	# a script error before is_instance_valid runs, on every save (523 pack:
	# 992 errors in one skill window test). Hold it untyped and check first.
	for id: String in actors:
		var actor: Variant = actors[id]
		if is_instance_valid(actor) and state.state.roster.has(id): state.state.roster[id].potions = actor.potions
	var saved: Dictionary=state.export_state()
	var battle: Dictionary=siege.export_state()
	if not battle.is_empty():saved[siege.KEY]=battle
	for castle: RefCounted in wars:
		var held: Dictionary=castle.export_state()
		if not held.is_empty():saved[castle.key]=held
	return saved

## `level`: the loaded level of the player. The save is read while the game
## starts, before configure() gives this service the world.
func import_state(raw: Variant, level: int = 0) -> void:
	siege.import_state(raw.get(siege.KEY,{}) if raw is Dictionary else {})
	for castle: RefCounted in wars:castle.import_state(raw.get(castle.key,{}) if raw is Dictionary else {})
	clear_actors()
	state.player_level = level if level > 0 else player_level()
	state.import_state(raw)
	_populate_pending = true

func _note(kind: String, text: String) -> void:
	events.append({"kind":kind,"text":text,"at":state.now()})
	if events.size() > 40: events.pop_front()
	if world != null and world.get("hud") != null:
		world.hud.append_log(text)

func _message(text: String) -> void:
	if world != null and world.get("hud") != null: world.hud.show_message(text)

## 설정 > 출력 > 플레이어 캐릭터 이름 출력 for every AI user's name card.
func set_name_cards_shown(shown: bool) -> void:
	for actor: Variant in actors.values():
		if is_instance_valid(actor): actor.set_name_card_shown(shown)

func player_level() -> int:
	return int(world.level) if world != null else 1

func player_clan() -> String:
	var own_clan: Variant = world.get("clan523") if world != null else null
	return PLAYER_CLAN if own_clan != null and own_clan.has_clan() else ""

func relation(a: String, b: String) -> String:
	return state.relation(a, b, player_level(), player_clan())

## Name/colour shown for a roster clan id; the player's own clan uses the
## clan523 name.
func clan_display(clan_id: String) -> Dictionary:
	if clan_id == PLAYER_CLAN:
		var own_clan: Variant = world.get("clan523") if world != null else null
		var own: String = str(own_clan.state.get("name","")) if own_clan != null else ""
		return {"id":PLAYER_CLAN,"name":own,"color":"e0c060"}
	if clan_id == str(war.KEEPER.id): return war.KEEPER
	return STATE.clan_record(clan_id)

# ------------------------------------------------------------------ clan (혈맹원 · 외교)

func society() -> RefCounted:
	return SOCIETY.new(world.get("clan523") if world != null else null, state)

var _society_clock: float = 0.0
var raid: RefCounted = RAID.new(self)
var siege:=preload("res://scripts/ai_users/kent_siege.gd").new(self)
## 복수 이동 of the PVP북.
var revenge:=preload("res://scripts/ai_users/pvp_revenge.gd").new(self)
## The messages of a PvP kill and the 조롱.
var messages:=preload("res://scripts/ai_users/pvp_messages.gd").new(self)
## The Sunday sieges, one for each castle (scripts/siege523/castle_war.gd);
## `war` is 켄트 성's, `siege` is practice.
const CASTLE_WAR=preload("res://scripts/siege523/castle_war.gd")
var wars: Array=CASTLE_WAR.RULES.CASTLES.keys().map(func(id: int) -> RefCounted:return CASTLE_WAR.new(self,id))
var war: RefCounted=wars[0]

func castle_war(id: int) -> RefCounted:
	for castle: RefCounted in wars:if castle.castle==id:return castle
	return null

func siege_running() -> bool:return wars.any(func(castle: RefCounted) -> bool:return castle.running())

func on_siege_ground() -> bool:
	for castle: RefCounted in wars:if castle.on_siege_ground():return true
	return false

## Whether the player holds this castle (0: any).
func owns_castle(id: int=0) -> bool:
	for castle: RefCounted in wars:if (id==0 or castle.castle==id) and castle.owned():return true
	return false

func seal_value(bonus: String) -> int:
	var total: int=0
	for castle: RefCounted in wars:if castle.mounted:total+=castle.seal_value(bonus)
	return total

## The siege on the screen: first one whose crown is about to be lost.
func shown_war() -> RefCounted:
	var losing: RefCounted=null
	for castle: RefCounted in wars:
		if castle.away_left()>=0 and (losing==null or castle.away_left()<losing.away_left()):losing=castle
	return losing if losing!=null else siege_war()

## From the strip itself: a dead player's service stands still.
func show_sieges() -> void:
	for castle: RefCounted in wars:castle._show_strip()

## The siege that counts now: the one on this field, a running one, one
## that takes declarations, else 켄트 성's.
func siege_war() -> RefCounted:
	if wars.size()==1:return war
	for asked: String in ["active","attacking","running","preparing"]:
		for castle: RefCounted in wars:if castle.call(asked):return castle
	return war

## The siege whose people the AI users on this field are now, or null.
## The player fights AI users: a fight of the last seconds, or a siege (its
## fights are not counted by the state).
func player_in_pvp() -> bool:
	return state.player_in_pvp() or battle() != null

func battle() -> Object:
	return siege if siege.active() else (siege_war() if siege_war().active() else null)

## Brings up to `count` of the clan's AI members next to `near` for a clan
## raid (those already on the field included). Returns how many fight.
func call_raid_helpers(count: int, near: Vector2) -> int:
	if world == null or not enabled() or not hunting_field(): return 0
	var joined: int = 0
	for id: String in state.clan_members():
		if joined >= count: break
		var actor: Variant = actors.get(id)
		if not is_instance_valid(actor) or actor.dead:
			actor = spawn_member(id, near)
			if actor == null: continue
		elif actor.global_position.distance_to(near) > 900.0:
			var point: Vector2 = field_point(near, 120.0, 360.0)
			if point.is_finite():
				actor.global_position = point
				actor._prev_position = point
				actor.path = PackedVector2Array(); actor.path_index = 0
		actor.foe = null; actor.foe_kind = ""
		joined += 1
	return joined

## Places one roster member near `near` (raid helpers), or exactly at `at`.
func spawn_member(id: String, near: Vector2, at: Vector2 = Vector2.INF) -> Variant:
	if state.member(id).is_empty(): return null
	var position: Vector2 = at if at.is_finite() else field_point(near, 120.0, 360.0)
	if not position.is_finite(): return null
	var actor: TwilightAiUser = AI_SCENE.instantiate()
	actor.position = world.monsters_root.to_local(position)
	world.monsters_root.add_child(actor)
	actor.configure(self, world, state.member(id), stats_for(state.member(id)))
	actor.selected.connect(world._select_monster)
	actor.player_hit.connect(world._on_player_hit)
	actors[id] = actor
	return actor

## 복수 이동 (pvp_revenge.gd): roster member `id` stands at the clear point `at`.
## On a full field the user farthest from the player goes home for him, as in
## retreat(), so the number of users stays the same.
func bring(id: String, at: Vector2) -> void:
	if _populate_pending or not _populated: on_map_changed()
	var actor: Variant = actors.get(id)
	if is_instance_valid(actor):
		actor.global_position = at
		actor._prev_position = at
		return
	if actors.size() >= int(STATE.rule("population","per_field",5)):
		var last: Variant = null
		for other: Variant in actors.values():
			if is_instance_valid(other) and (last == null or other.global_position.distance_to(at) > last.global_position.distance_to(at)): last = other
		if last != null: _remove(last)
	spawn_member(id, at, at)
	_populated = true

## Wall-clock join requests from AI users (TWILIGHT AI behaviour; the limits
## are the original ClanPolicies inside clan523_society).
func _society_tick(delta: float) -> void:
	_society_clock -= delta
	if _society_clock > 0.0 or world == null or world.get("clan523") == null: return
	_society_clock = 1.0
	var s: RefCounted = society()
	s.reconcile()
	if not s.has_clan() or not SOCIETY.rules().get("ok", false): return
	var now: int = state.now()
	var next: int = int(state.state.get("next_request_at", 0))
	if next <= 0:
		state.state.next_request_at = now + int(SOCIETY.society_rule("first_request_seconds", 90))
		return
	if now < next: return
	state.state.next_request_at = now + int(SOCIETY.society_rule("request_interval_seconds", 420))
	var id: String = s.generate_applicant(player_level(), world.rng)
	if id.is_empty(): return
	var entry: Dictionary = state.member(id)
	_note("clan", "Lv.%d %s 님이 혈맹 가입을 신청했습니다" % [int(entry.get("level",1)), str(entry.get("name",""))])
	if world.has_method("_request_deferred_save"): world._request_deferred_save()

## Panel actions: accept / reject / expel / rank / enemy / withdraw / ally /
## break. Returns {"ok","reason"}.
func clan_action(kind: String, id: String, value: int = 0) -> Dictionary:
	var s: RefCounted = society()
	var result: Dictionary
	match kind:
		"accept": result = s.accept(id)
		"reject": result = s.reject(id)
		"expel": result = s.expel(id)
		"rank": result = s.set_rank(id, value)
		"enemy": result = s.declare_enemy(id)
		"withdraw": result = s.withdraw_enemy(id)
		"ally": result = s.propose_ally(id)
		"break": result = s.break_ally(id)
		_: result = {"ok":false,"reason":"알 수 없는 혈맹 명령"}
	if result.get("ok", false):
		_note("clan", str(result.reason))
		for actor: Variant in actors.values():
			if is_instance_valid(actor):
				actor.refresh_name()
				if kind in ["accept","expel","enemy","withdraw","ally","break"]: actor.foe = null; actor.foe_kind = ""
		if world.has_method("_request_deferred_save"): world._request_deferred_save()
	else:
		_message(str(result.get("reason","")))
	return result

# ------------------------------------------------------------------ population

## A hunting field: a playable field map that is not a dungeon instance. A 특수
## 던전 is an open Land whose hours run (dungeon_play_service.timed_land).
func hunting_field() -> bool:
	if world == null or world.field_map == null or GIRTAS.raid_ground(world.field_map) or ALBINO_LAB.ground(world.field_map): return false
	var dungeon: Variant = world.get("dungeon_play")
	if dungeon != null and dungeon.state.get("active",{}) is Dictionary and not (dungeon.state.active as Dictionary).is_empty() and str(dungeon.state.active.get("kind","")) != "special": return false
	return true

func clear_actors() -> void:
	for id: String in actors.keys():
		var actor: Variant = actors[id]
		if is_instance_valid(actor):
			if world != null and world.get("selected_monster") == actor: world.selected_monster = null
			if actor.get_parent() != null: actor.get_parent().remove_child(actor)
			actor.queue_free()
	actors.clear()
	pending_respawns = 0
	_populated = false

func on_map_changed() -> void:
	for castle: RefCounted in wars:castle.leave_map()
	if siege.active():
		siege.detach()
		clear_actors()
		return
	_populate_pending = false
	clear_actors()
	if not enabled() or not hunting_field(): return
	var count: int = int(STATE.rule("population","per_field",5))
	state.ensure_roster(int(STATE.rule("population","roster_size",24)), player_level(), world.rng)
	state.player_level = player_level()
	state.rank_users.ensure(state)
	for _i: int in range(count): spawn_one()
	_populated = not actors.is_empty()

func spawn_one() -> TwilightAiUser:
	if world == null or not hunting_field(): return null
	var candidates: Array = []
	for id: String in state.state.roster:
		if not actors.has(id): candidates.append(id)
	if candidates.is_empty(): return null
	var id: String = str(candidates[world.rng.randi_range(0, candidates.size()-1)])
	var position: Vector2 = _spawn_position()
	if not position.is_finite(): return null
	var actor: TwilightAiUser = AI_SCENE.instantiate()
	actor.position = world.monsters_root.to_local(position)
	world.monsters_root.add_child(actor)
	actor.configure(self, world, state.member(id), stats_for(state.member(id)))
	actor.selected.connect(world._select_monster)
	actor.player_hit.connect(world._on_player_hit)
	actors[id] = actor
	return actor

func _spawn_position() -> Vector2:
	return field_point(world.player.global_position, float(STATE.rule("population","spawn_min_distance",260.0)), float(STATE.rule("population","spawn_max_distance",1100.0)))

func wander_point(actor: TwilightAiUser) -> Vector2:
	if siege_war().active():
		var post: Vector2 = siege_war().post(actor)
		return field_point(post, 0.0, 160.0) if post.is_finite() else Vector2.INF
	return field_point(actor.global_position, 80.0, 460.0)

## A walkable, non-safe point of the current field between min and max
## distance of `near`: a bounded local sample first (cells near an AI user are
## already loaded), then the world's own landing picker. Source fields
## (OriginalPlayableField) only have a map-wide picker that almost never lands
## in a short window, so they never fall back to it (phone stalls 2026-12-08).
func field_point(near: Vector2, min_distance: float, max_distance: float) -> Vector2:
	var field: Object = world.field_map
	if field == null: return Vector2.INF
	# Village bounds in the 523 field come from TerritoriesVillage,
	# independent of the raw terrain. Reject a safe cell before fetching
	# collision for a point that can never be used. Preserve every draw.
	var village_first := field is Current523AdenSourceField
	for _attempt: int in range(40):
		var point: Vector2 = near + Vector2.from_angle(world.rng.randf_range(0.0, TAU)) * world.rng.randf_range(min_distance, max_distance)
		if village_first and field.is_safe(point): continue
		if field.walkable(point) and field.point_clear(point) and (village_first or not field.is_safe(point)): return point
	if field is OriginalPlayableField: return Vector2.INF
	for _attempt: int in range(4):
		var point: Vector2 = world._random_walkable_position(near, min_distance, max_distance)
		var distance: float = point.distance_to(near) if point.is_finite() else -1.0
		if point.is_finite() and field.walkable(point) and not field.is_safe(point) and distance >= min_distance * 0.5 and distance <= max_distance * 1.5:
			return point
	return Vector2.INF

## Combat numbers follow the player's own power so fights stay meaningful at
## every stage (TWILIGHT 근사, data/ai_users/ai_user_rules.json "combat").
func stats_for(entry: Dictionary) -> Dictionary:
	var cls: Dictionary = STATE.class_record(str(entry.get("class_id","knight")))
	var gear: float = float(entry.get("gear",1.0))
	var level_factor: float = clampf(1.0 + float(int(entry.get("level",1)) - player_level()) * 0.04, 0.6, 1.6)
	var player_hp: int = maxi(50, int(world._effective_max_hp()))
	var max_hp: int = maxi(30, int(player_hp * float(STATE.rule("combat","hp_per_player_hp",0.9)) * float(cls.get("hp_scale",1.0)) * gear * level_factor))
	var player_reduction: int = maxi(0, int(world._damage_reduction_stat()))
	var attack: int = maxi(1, int(float(player_hp) / float(STATE.rule("combat","attack_hits_to_kill_player",14.0)) * float(cls.get("damage_scale",1.0)) * gear * level_factor) + player_reduction)
	# Their power follows the player's gear, not the player's own alignment stage.
	var stages: Variant = world.get("alignment_buff")
	var player_ac: int = world._effective_ac() + (stages.buff_value("def") if stages is Object else 0)
	return {"max_hp":max_hp,"attack_power":attack,
		"boss_dps":player_basic_dps() * gear * level_factor * float(cls.get("damage_scale",1.0)),
		"armor_class":int(player_ac * gear),"magic_resistance":int(world._effective_mr() * gear),
		"accuracy":int(world._melee_accuracy_stat() * level_factor),
		"damage_reduction":int(player_reduction * gear * 0.5),
		"pvp_damage":pvp_damage_for(entry),
		# No AI user has a 죽음 value yet: they carry a gear factor, not items.
		"death_stat":int(cls.get("death_stat",0)),
		"pvp_reduction":pvp_reduction_for(entry),"pvp_weapon_critical":pvp_weapon_critical_for(entry),
		"move_speed":200.0 if str(cls.get("id","")) != "darkelf" else 215.0}

## What the player's own normal attacks deal in a second on average, without
## criticals, procs and skills (world.gd _normal_hit_damage_roll and
## _normal_attack_interval). Read when an AI user appears or gains a level.
func player_basic_dps() -> float:
	var kind: String = world._current_attack_kind()
	var hit: float = float(world._ranged_normal_damage_stat() if kind == "ranged" else world._spell_power_stat() if kind == "magic" else world._melee_damage_stat())
	var die: int = world.ITEM_OPTIONS.weapon_size_damage(world._equipped_weapon_record(), true)
	if die > 0: hit += (1.0 + die) / 2.0
	return maxf(1.0, hit) / world._normal_attack_interval()

## The gear part and the user's own 랭킹 bonus for its kind of attack.
func pvp_damage_for(entry: Dictionary) -> int:
	return int(round(float(STATE.rule("combat","pvp_damage_per_gear",6)) * float(entry.get("gear",1.0)))) + state.ranking.buff_value(str(entry.get("id","")), "pvp_%s_damage" % str(STATE.class_record(str(entry.get("class_id","knight"))).get("attack_type","melee")))

## The gear part and the user's own 랭커 버프.
func pvp_reduction_for(entry: Dictionary) -> int:
	return int(round(float(STATE.rule("combat","pvp_reduction_per_gear",4)) * float(entry.get("gear",1.0)))) + state.ranking.buff_value(str(entry.get("id","")), "pvp_damage_reduction")

## The user's own 랭커 버프 'PVP 무기 크리티컬 확률' in percent.
func pvp_weapon_critical_for(entry: Dictionary) -> int:
	return state.ranking.buff_value(str(entry.get("id","")), "pvp_weapon_critical")

func tick(delta: float) -> void:
	if world == null: return
	state.player_level = player_level()
	state.tick(delta)
	if state.ranking_changed: _on_rank_week()
	if state.exp_ranking_due: _on_rank_day()
	if siege.active():
		siege.tick()
		if siege.mounted:refresh_source_bodies()
		return
	for castle: RefCounted in wars:castle.tick(delta)
	if siege_war().active():
		refresh_source_bodies()
		return
	_society_tick(delta)
	raid.tick(delta)
	for id: String in actors.keys():
		if not is_instance_valid(actors[id]) or actors[id].get_parent() != world.monsters_root: actors.erase(id)
	if not enabled() or not hunting_field(): return
	if _populate_pending:
		on_map_changed()
		return
	if not _populated:
		_populate_retry -= delta
		if _populate_retry <= 0.0:
			_populate_retry = 1.0
			on_map_changed()
		return
	state.rank_users.tick(state, actors)
	var bodies_started: int = FRAME_HITCH.now()
	refresh_source_bodies()
	FRAME_HITCH.detail("ai.bodies", bodies_started)
	var wanted: int = int(STATE.rule("population","per_field",5))
	if actors.size() < wanted:
		respawn_clock += delta
		if respawn_clock >= float(STATE.rule("population","respawn_seconds",25.0)):
			respawn_clock = 0.0
			spawn_one()
	else:
		respawn_clock = 0.0
	_name_refresh_clock -= delta
	if _name_refresh_clock <= 0.0:
		_name_refresh_clock = 1.0
		var names_started: int = FRAME_HITCH.now()
		for actor: Variant in actors.values():
			if is_instance_valid(actor) and not actor.dead: actor.refresh_name()
		# The player's own name card follows its name state too.
		if world != null and world.has_method("refresh_player_name_card"): world.refresh_player_name_card()
		var shown: Variant = world.hud.get("original_main_ui_controller") if world != null and is_instance_valid(world.get("hud")) else null
		if is_instance_valid(shown) and shown.has_method("refresh_alignment"): shown.refresh_alignment()
		_relocate_far_users()
		FRAME_HITCH.detail("ai.names", names_started)

## A new ranking week: last week's ranks give (or stop giving) their buff,
## also to the AI users already on the field.
func _on_rank_week() -> void:
	state.ranking_changed = false
	_give_rank_bonuses()
	var effect: Dictionary = state.ranking.player_effect(state.now())
	if not effect.is_empty(): _note("pvp_rank", "%s 적용 · PVP 랭킹 %d위" % [str(effect.name), state.ranking.held_rank(PLAYER)])
	# The stats follow the player's band only: the same band in the next week
	# writes its new time into the effect row, no band writes nothing.
	if state.ranking.take_player_band_change():
		if world.has_method("_update_hud"): world._update_hud("ai_user_service._on_rank_week")
	elif not effect.is_empty() and world.has_method("_publish_player_quickslot_hud"): world._publish_player_quickslot_hud()
	if world.has_method("_request_deferred_save"): world._request_deferred_save()

## The ranks' PVP bonuses of the AI users already on the field.
func _give_rank_bonuses() -> void:
	for id: String in actors:
		var entry: Dictionary = state.member(id)
		if is_instance_valid(actors[id]) and not entry.is_empty():
			actors[id].pvp_damage = pvp_damage_for(entry)
			actors[id].pvp_reduction = pvp_reduction_for(entry)
			actors[id].pvp_weapon_critical = pvp_weapon_critical_for(entry)

## The daily 랭킹 refresh. The stats are published only when the player's own
## bonuses changed.
func _on_rank_day() -> void:
	var class_id: Variant = CLASSES.JOB_NAMES.find_key(str(world.get("job_class")))
	if not state.publish_exp_ranking(int(class_id) if class_id != null else 0, float(world.experience) / float(maxi(1, world.exp_need))): return
	_give_rank_bonuses()
	if state.exp_ranking_changed:
		# Max HP and the attributes can go down.
		world.hp = mini(world.hp, world._effective_max_hp())
		world.mp = mini(world.mp, world._effective_max_mp())
		for row: Dictionary in state.exp_ranking.player_rows().values(): _note("exp_rank", "%s 적용 · 랭킹 %d위" % [str(row.display_name), int(row.rank)])
		if world.has_method("_update_hud"): world._update_hud("ai_user_service._on_rank_day")
	if world.has_method("_request_deferred_save"): world._request_deferred_save()

## " · PVP점수 +10" for the player's part of a kill ("" without one).
static func _score_text(result: Dictionary) -> String:
	var gain: int = int(result.get("gains", {}).get(PLAYER, 0))
	return " · PVP점수 %+d" % gain if gain != 0 else ""

func _relocate_far_users() -> void:
	if world == null or world.get("player") == null: return
	var anchor: Vector2 = world.player.global_position
	for actor: Variant in actors.values():
		if not is_instance_valid(actor) or actor.dead or actor.retreating: continue
		if actor.foe_kind == "player": continue
		if actor.global_position.distance_to(anchor) <= RELOCATE_DISTANCE: continue
		var point: Vector2 = field_point(anchor, RELOCATE_MIN, RELOCATE_MAX)
		if point.is_finite(): _put(actor, point)

static func _put(actor: TwilightAiUser, point: Vector2) -> void:
	actor.global_position = point
	actor.foe = null; actor.foe_kind = ""
	actor.wander_goal = Vector2.INF
	actor.path = PackedVector2Array(); actor.path_index = 0
	actor.velocity = Vector2.ZERO
	actor._prev_position = point

## 지배 주문서: every AI user standing on this map goes to a point of `draw`.
func gather(draw: Callable) -> void:
	for actor: Variant in actors.values():
		if not is_instance_valid(actor) or actor.dead: continue
		var point: Vector2 = draw.call()
		if point.is_finite(): _put(actor, point)

# ------------------------------------------------------------------ targeting

func pvp_allowed(a: Vector2, b: Vector2) -> bool:
	return world.field_map != null and not world.field_map.is_safe(a) and not world.field_map.is_safe(b)

func _player_available(actor: TwilightAiUser) -> bool:
	return int(world.hp) > 0 and is_instance_valid(world.player) and not world.is_player_concealed() \
		and not world.death_recovery.blocked() and pvp_allowed(actor.global_position, world.player.global_position)

## The foe is untyped: an actor's foe (or a stale raid boss) can be freed while
## still referenced, and a typed Node parameter rejects a freed instance with
## a SCRIPT ERROR before the is_instance_valid check below runs.
func foe_valid(actor: TwilightAiUser, foe: Variant, kind: String) -> bool:
	if not is_instance_valid(foe) or not foe is Node: return false
	if battle()!=null:return battle().valid(actor,foe,kind)
	var leash: float = float(STATE.rule("combat","leash_radius",1400.0))
	match kind:
		"player":
			return _player_available(actor) and actor.global_position.distance_to(world.player.global_position) <= leash
		"ai":
			return not foe.dead and foe.get_parent() == world.monsters_root and pvp_allowed(actor.global_position, foe.global_position) \
				and actor.global_position.distance_to(foe.global_position) <= leash
		"monster":
			return not foe.dead and not foe.concealed523 and not DUNGEON_BOSS.spared_by_ai_users(foe) and foe.get_parent() == world.monsters_root \
				and actor.global_position.distance_to(foe.global_position) <= leash
	return false

## PvP enemies first (on sight), then the current fight, then the nearest
## monster nobody else (the player or another AI) is already fighting. The bosses
## of the world and master dungeons are the player's alone.
func choose_foe(actor: TwilightAiUser) -> Dictionary:
	if battle()!=null:return battle().foe(actor)
	var sight: float = float(STATE.rule("combat","sight_radius",520.0))
	if actor.foe_kind in ["player","ai"] and foe_valid(actor, actor.foe, actor.foe_kind):
		var other_id: String = PLAYER if actor.foe_kind == "player" else str(actor.foe.user_id)
		if relation(actor.user_id, other_id) == "hostile": return {"node":actor.foe,"kind":actor.foe_kind}
	if _player_available(actor) and actor.global_position.distance_to(world.player.global_position) <= sight \
			and relation(actor.user_id, PLAYER) == "hostile":
		return {"node":world.player,"kind":"player"}
	var best_ai: TwilightAiUser = null
	var best_distance: float = sight
	for other: Variant in actors.values():
		if not is_instance_valid(other) or other == actor or other.dead: continue
		var distance: float = actor.global_position.distance_to(other.global_position)
		if distance < best_distance and relation(actor.user_id, other.user_id) == "hostile" and pvp_allowed(actor.global_position, other.global_position):
			best_distance = distance
			best_ai = other
	if best_ai != null: return {"node":best_ai,"kind":"ai"}
	# 혈맹 레이드: the player's clan members fight the raid boss.
	var raid_boss: TwilightMonster = raid.target()
	if raid_boss != null and str(state.member(actor.user_id).get("clan","")) == PLAYER_CLAN and foe_valid(actor, raid_boss, "monster"):
		return {"node":raid_boss,"kind":"monster"}
	if actor.foe_kind == "monster" and foe_valid(actor, actor.foe, "monster"): return {"node":actor.foe,"kind":"monster"}
	var best_monster: TwilightMonster = null
	best_distance = sight
	for node: Node in world.monsters_root.get_children():
		if node is TwilightAiUser or not node is TwilightMonster: continue
		var monster: TwilightMonster = node
		if monster.dead or monster.concealed523 or monster == world.selected_monster or monster == world.auto_target or DUNGEON_BOSS.spared_by_ai_users(monster): continue
		if is_instance_valid(monster.ai_user_foe) and monster.ai_user_foe != actor: continue
		var distance: float = actor.global_position.distance_to(monster.global_position)
		if distance < best_distance:
			best_distance = distance
			best_monster = monster
	if best_monster != null: return {"node":best_monster,"kind":"monster"}
	return {}

# ------------------------------------------------------------------ combat

func _variance(value: float) -> int:
	return maxi(1, int(round(value * world.rng.randf_range(0.8, 1.2))))

func resolve_strike(actor: TwilightAiUser, foe: Node, kind: String, attack_kind: String) -> void:
	match kind:
		"monster": _strike_monster(actor, foe as TwilightMonster)
		"player": _strike_player(actor, attack_kind)
		"ai": _strike_ai(actor, foe as TwilightAiUser)
	if attack_kind != "melee" and is_instance_valid(foe): _tracer(actor, foe as Node2D, attack_kind)

func _tracer(actor: TwilightAiUser, foe: Node2D, attack_kind: String) -> void:
	var line := Line2D.new()
	line.width = 2.5 if attack_kind == "ranged" else 4.0
	line.default_color = Color(1.0, 0.92, 0.6, 0.9) if attack_kind == "ranged" else Color(0.6, 0.75, 1.0, 0.9)
	line.points = PackedVector2Array([actor.combat_hit_position(), foe.global_position + Vector2(0, -32)])
	line.z_index = 20
	world.add_child(line)
	var tween: Tween = line.create_tween()
	tween.tween_property(line, "modulate:a", 0.0, 0.25)
	tween.tween_callback(line.queue_free)

func _strike_monster(actor: TwilightAiUser, monster: TwilightMonster) -> void:
	if monster == null or monster.dead or DUNGEON_BOSS.spared_by_ai_users(monster): return
	var chance: float = world._physical_hit_chance(actor.melee_accuracy, monster.hit_armor_class(), 0)
	if world.rng.randf() >= chance:
		monster.show_miss()
		return
	var hits: float = float(STATE.rule("combat","monster_hits_to_kill_base",6.0)) * clampf(1.0 + float(monster.monster_level - actor.monster_level) * 0.08, 0.5, 3.0)
	if monster.has_meta("clan523_raid"):
		# A raid boss's HP is sized for a whole clan (clan523_raid.gd).
		hits = float(SOCIETY.society_rule("raid_member_hits_to_kill", 900.0))
	hits /= maxf(0.3, actor.gear * float(actor.class_record.get("damage_scale",1.0)))
	var blow: float = float(monster.max_hp) / maxf(1.0, hits)
	# A boss loses what a player of this strength deals in the same time, not a
	# share of its HP (user 2026-12-25): it takes as long as it takes a player.
	if monster.shows_boss_marker() and not monster.has_meta("clan523_raid"): blow = minf(blow, actor.boss_dps * actor.attack_interval)
	var critical: bool = world.rng.randf() < 0.1
	var damage: int = _variance(blow * (1.5 if critical else 1.0))
	monster.struck_by_ai_user(actor)
	# An AI hit must not pull the monster's pack onto the player.
	monster.social_alert_cooldown = maxf(monster.social_alert_cooldown, 5.0)
	monster.set_meta("ai_user_killing_blow", actor.user_id)
	monster.take_damage(damage, critical, "ai_user")
	if is_instance_valid(monster) and monster.has_meta("ai_user_killing_blow"): monster.remove_meta("ai_user_killing_blow")

func _strike_player(actor: TwilightAiUser, attack_kind: String) -> void:
	if not _player_available(actor): return
	if battle()==null and state.on_attack(actor.user_id, PLAYER): actor.refresh_name()
	var raw: int = _variance(float(actor.attack_power + actor.pvp_damage))
	var before_hp: int = int(world.hp)
	world.death_recovery.pvp_killer = actor.monster_name
	world.death_recovery.pvp_killer_clan = state.clan_of(actor.user_id)
	world.death_recovery.pvp_killer_death = actor.death_stat
	actor.player_hit.emit(actor, raw, attack_kind)
	world.death_recovery.pvp_killer = ""
	world.death_recovery.pvp_killer_clan = ""
	if battle()==null: state.add_damage(PLAYER, actor.user_id, before_hp - maxi(0, int(world.hp)))
	world.death_recovery.pvp_killer_death = 0
	if battle()==null and before_hp > 0 and int(world.hp) <= 0:
		var result: Dictionary = state.on_kill(actor.user_id, PLAYER, player_level(), _player_loss())
		actor.refresh_name()
		_note("pvp_death", "%s에게 PvP로 사망 · 경험치만 손실%s" % [actor.monster_name, " · %s 성향 하락(PK)" % actor.monster_name if result.innocent else ""] + _score_text(result))
		messages.on_death(actor.user_id)

## What the death just recorded took, in 0.1 % of the level's requirement; {}
## when it was not recorded (a failed save).
func _player_loss() -> Dictionary:
	var recovery: Variant = world.get("death_recovery")
	if recovery == null or not recovery.has_method("_entry") or not recovery.get("state") is Dictionary or world.get("exp_need") == null: return {}
	var entry: Dictionary = recovery._entry(str(recovery.state.get("dead_id", "")))
	if entry.is_empty(): return {}
	var loss: Dictionary = {"x":roundi(1000.0 * float(entry.get("exp", 0)) / maxf(1.0, float(world.exp_need)))}
	var stats: Variant = entry.get("death_stat_policy")
	if stats is Dictionary and float(stats.get("exp_extra", 0.0)) > 0.0: loss["e"] = roundi(10.0 * float(stats.exp_extra))
	return loss

func _strike_ai(actor: TwilightAiUser, other: TwilightAiUser) -> void:
	if other == null or other.dead: return
	if world.rng.randf() >= 0.8:
		other.show_miss()
		return
	if battle()==null and state.on_attack(actor.user_id, other.user_id): actor.refresh_name()
	var damage: int = maxi(1, _variance(float(actor.attack_power + actor.pvp_damage)) - other.pvp_reduction - other.damage_reduction)
	# A defender can damage the gate attacker but must not redirect an
	# already queued objective strike to an AI user behind the caller.
	if other.foe == null or (other.foe_kind == "monster" and battle()==null):
		other.foe = actor; other.foe_kind = "ai"
	other.receive_damage(damage, actor.user_id)

## Monster retaliation (monster.gd): same basic damage the monster would deal
## to the player, against the AI's own defence.
func monster_hits_ai(monster: TwilightMonster, actor: TwilightAiUser) -> void:
	if world.rng.randf() >= 0.75:
		actor.show_miss()
		return
	var damage: int = maxi(1, _variance(float(monster.ai_user_power())) - actor.damage_reduction)
	if actor.foe == null and not DUNGEON_BOSS.spared_by_ai_users(monster):
		actor.foe = monster; actor.foe_kind = "monster"
	actor.receive_damage(damage, "monster")

## The player hit an AI user through the normal combat paths. Returns false
## when PvP is not allowed there (safe zone) and the hit must not land.
func on_player_hits_ai(actor: TwilightAiUser) -> bool:
	if battle()!=null:return battle().mounted and not battle().waiting and actor.get_meta(siege.KEY,"")=="guard" and pvp_allowed(actor.global_position,world.player.global_position)
	if not pvp_allowed(actor.global_position, world.player.global_position):
		actor.show_status_text("안전 지역")
		return false
	if state.on_attack(PLAYER, actor.user_id):
		_message("무고한 유저를 공격해 보라색 이름이 되었습니다 (%d초)" % int(STATE.rule("purple","duration_seconds",30.0)))
		_note("purple", "보라색 이름: %s 선공" % actor.monster_name)
	if actor.foe_kind != "player" and not actor.retreating:
		actor.foe = world.player; actor.foe_kind = "player"
	return true

func on_ai_died(actor: TwilightAiUser, killer_id: String) -> void:
	if battle()!=null and actor.has_meta(siege.KEY):return
	# The player's own 죽음 raises the loss of the one it kills, as a killer's
	# raises the player's (death/runtime.gd).
	var recovery: Variant = world.get("death_recovery") if killer_id == PLAYER else null
	var lost: int = state.apply_death_exp_loss(actor.user_id, DEATH_STATS.killer_exp_percent(int(recovery.death_stats().value)) if recovery is RefCounted else 0.0)
	if killer_id == PLAYER or (killer_id != "monster" and state.state.roster.has(killer_id)):
		var stages: Variant = world.get("alignment_buff") if killer_id == PLAYER else null
		var stage: int = stages.stage() if stages != null else 0
		var weapon: int = stages.weapon_damage() if stages != null else 0
		var need: int = STATE.exp_need(int(state.member(actor.user_id).get("level", actor.monster_level)))
		var result: Dictionary = state.on_kill(killer_id, actor.user_id, actor.monster_level, {"x":roundi(1000.0 * lost / maxi(1, need))})
		if killer_id == PLAYER:
			# A new alignment stage changes AC: publish the stats once. A chaotic
			# weapon's new step inside the stage publishes its damage only.
			if stages != null:
				if stages.stage() == stage: stages.publish_weapon_step(weapon)
				elif world.has_method("_update_hud"): world._update_hud("ai_user_service.on_ai_died")
			if world.get("original_skills") != null: world.original_skills.original_procs.on_player_kill(actor)
			var text: String = "%s 처치(PvP)" % actor.monster_name
			if result.innocent:
				text += " · PK! 성향 -%d → %s" % [int(result.penalty), STATE.alignment_label(state.alignment(PLAYER))]
				_message("PK: 성향이 떨어졌습니다 (%s)" % STATE.alignment_label(state.alignment(PLAYER)))
			_note("pvp_kill", text + _score_text(result))
			messages.on_kill(actor, actor.user_id)
			if world.has_method("_request_deferred_save"): world._request_deferred_save()
		else:
			var killer: Variant = actors.get(killer_id)
			if is_instance_valid(killer): killer.refresh_name()
	elif lost > 0:
		events.append({"kind":"ai_death","text":"%s 몬스터에게 사망" % actor.monster_name,"at":state.now()})
	state.clear_damage(actor.user_id)
	if world.get("selected_monster") == actor: world.selected_monster = null

## Budgeted original art (ai_user_rules.json "visual"): only the nearest
## source_bodies_max living AI users within source_body_radius of the player get
## the original 523 class body; at most source_loads_per_tick are built per
## tick. A context the bank cannot draw (no pack) is remembered and skipped.
var _body_unavailable: Dictionary = {}
func refresh_source_bodies() -> void:
	var limit: int = int(STATE.rule("visual","source_bodies_max",4)) if original_bodies_enabled() else 0
	var radius: float = float(STATE.rule("visual","source_body_radius",900.0))
	var loads: int = int(STATE.rule("visual","source_loads_per_tick",1))
	var fps: float = float(STATE.rule("visual","source_body_fps",12.0))
	if not is_instance_valid(world.player): return
	var origin: Vector2 = world.player.global_position
	var ranked: Array = []
	for actor: Variant in actors.values():
		if is_instance_valid(actor) and not actor.dead and actor.global_position.distance_to(origin) <= radius:
			ranked.append(actor)
	ranked.sort_custom(func(a: TwilightAiUser, b: TwilightAiUser) -> bool: return a.global_position.distance_squared_to(origin) < b.global_position.distance_squared_to(origin))
	var chosen: Array = ranked.slice(0, maxi(0, limit))
	for actor: Variant in actors.values():
		if is_instance_valid(actor) and actor.source_body != null and not chosen.has(actor): actor.detach_source_body()
	for actor: TwilightAiUser in chosen:
		if actor.source_body != null or loads <= 0: continue
		var key: String = JSON.stringify(actor.body_context)
		if _body_unavailable.has(key): continue
		if not actor.source_body_wait.is_empty() and SP2_LOADER.pending(actor.source_body_wait): continue
		loads -= 1
		if not actor.attach_source_body(fps) and actor.source_body_problem != "deferred": _body_unavailable[key] = actor.source_body_problem

func source_body_count() -> int:
	var count: int = 0
	for actor: Variant in actors.values():
		if is_instance_valid(actor) and actor.source_body != null: count += 1
	return count

func corpse_done(actor: TwilightAiUser) -> void:
	_remove(actor)

## 귀환: an AI out of potions and nearly dead teleports back to town, restocks
## and returns later as a fresh spawn.
func retreat(actor: TwilightAiUser) -> void:
	if state.state.roster.has(actor.user_id): state.state.roster[actor.user_id].potions = 30
	if world.get("combat_vfx") != null and world.combat_vfx.has_method("ring"):
		world.combat_vfx.ring(actor.global_position, 36.0, Color(0.6, 0.85, 1.0))
	events.append({"kind":"retreat","text":"%s 귀환" % actor.monster_name,"at":state.now()})
	_remove(actor)

func _remove(actor: TwilightAiUser) -> void:
	actors.erase(actor.user_id)
	if world.get("selected_monster") == actor: world.selected_monster = null
	if actor.get_parent() != null: actor.get_parent().remove_child(actor)
	actor.queue_free()

## world._on_monster_died: a monster whose killing blow came from an AI user
## rewards that AI (experience, alignment), never the player.
func claim_monster_kill(monster: TwilightMonster) -> bool:
	if not monster.has_meta("ai_user_killing_blow"): return false
	var id: String = str(monster.get_meta("ai_user_killing_blow"))
	monster.remove_meta("ai_user_killing_blow")
	# The player paid an item for this boss: whoever ends it, the kill and its
	# drops are the player's (user decision 2027-01-01).
	if SUMMONED_BOSS.called(world.get("field_population"), monster):
		monster.ai_user_foe = null
		return false
	monster.set_meta("rewarded_life_id", monster.life_id)
	monster.ai_user_foe = null
	var npc_alignment: int = int(monster.source_m_original.get("Alignment", 0)) if monster.source_m_original is Dictionary else 0
	state.on_monster_kill(id, npc_alignment)
	var gained: int = state.add_exp(id, maxi(1, monster.exp_reward))
	var actor: Variant = actors.get(id)
	if gained > 0 and is_instance_valid(actor) and not actor.dead:
		var entry: Dictionary = state.member(id)
		actor.monster_level = int(entry.level)
		var stats: Dictionary = stats_for(entry)
		var ratio: float = actor.hp_ratio()
		actor.max_hp = int(stats.max_hp); actor.hp = maxi(1, int(actor.max_hp * ratio)); actor.attack_power = int(stats.attack_power); actor.boss_dps = float(stats.boss_dps)
		actor.hp_bar.max_value = actor.max_hp; actor.hp_bar.value = actor.hp
		actor.refresh_name()
		actor.show_status_text("LEVEL UP")
	if is_instance_valid(actor) and actor.foe == monster:
		actor.foe = null; actor.foe_kind = ""
	if world.field_map != null and world.get("field_population") != null: world.field_population.release(monster)
	if monster == world.selected_monster: world.selected_monster = null
	if monster == world.auto_target: world.auto_target = null
	if monster.get_parent() == world.monsters_root and is_instance_valid(world.combat_corpses): monster.reparent(world.combat_corpses, true)
	world.call_deferred("_ensure_monster_count")
	return true

## Excluded from "attack the nearest visible target" unless hostile to the
## player (원본: 공격 버튼은 몬스터 우선, 적대 유저만 자동 지정).
func excluded_from_nearest(actor: TwilightMonster) -> bool:
	if actor.has_meta(CASTLE_WAR.MARK) and actor.get("siege_kind")!=null: return not siege_war().may_hit(actor,false)
	if not actor is TwilightAiUser: return false
	if battle()!=null:return actor.get_meta(siege.KEY,"")!="guard"
	return relation(PLAYER, (actor as TwilightAiUser).user_id) != "hostile" and relation((actor as TwilightAiUser).user_id, PLAYER) != "hostile"

# ------------------------------------------------------------------ panel

func describe(id: String) -> Dictionary:
	var entry: Dictionary = state.member(id)
	var clan: Dictionary = clan_display(str(entry.get("clan","")))
	var mine: String = relation(PLAYER, id)
	var theirs: String = relation(id, PLAYER)
	return {"id":id,"name":str(entry.get("name","")),"level":int(entry.get("level",1)),
		"class":str(STATE.class_record(str(entry.get("class_id",""))).get("name","")),
		"clan":str(clan.get("name","")),"alignment":int(entry.get("alignment",0)),"name_state":state.name_state(id),
		"relation":"hostile" if mine == "hostile" or theirs == "hostile" else ("friendly" if mine == "friendly" else "neutral"),
		"pk":int(entry.get("pk",0)),"online":actors.has(id),"personality":str(entry.get("personality",""))}

func clan_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for raw: Variant in STATE.rules().get("clans", []):
		var clan_id: String = str(raw.get("id",""))
		var probe: String = ""
		for id: String in state.state.roster:
			if str(state.state.roster[id].get("clan","")) == clan_id:
				probe = id
				break
		rows.append({"id":clan_id,"name":str(raw.get("name","")),"disposition":str(raw.get("disposition","")),
			"declared":state.declared(clan_id),"at_war":state.at_war(PLAYER, probe) if not probe.is_empty() else state.declared(clan_id)})
	return rows

func declare_war(clan_id: String, enabled_value: bool) -> bool:
	# 원본 적대 한도·해제 대기(clan523_society) 안에서만 바뀝니다.
	var checked: Dictionary = society().declare_enemy(clan_id) if enabled_value else society().withdraw_enemy(clan_id)
	var ok: bool = checked.get("ok", false)
	if not ok: _message(str(checked.get("reason","")))
	if ok:
		var clan: Dictionary = STATE.clan_record(clan_id)
		_note("war", "%s 혈맹에 적대 %s" % [str(clan.get("name",clan_id)), "선포" if enabled_value else "해제"])
		for actor: Variant in actors.values():
			if is_instance_valid(actor): actor.refresh_name()
		if world.has_method("_request_deferred_save"): world._request_deferred_save()
	return ok
