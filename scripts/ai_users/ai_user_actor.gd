extends TwilightMonster
## TWILIGHT AI 유저 한 명(필드 위 캐릭터).
##
## TwilightMonster 를 확장해서 플레이어의 기존 공격·스킬·상태이상·선택 UI가
## 그대로 대상으로 삼을 수 있습니다. 메타 is_player_combatant=true 로 기존
## PvP 경로(가디언·원본 조건부 PvP 옵션·장비 PvP 판정)가 켜집니다.
## 판단(사냥·물약·귀환·적대 대상 공격)은 여기서, 관계·보상·PvP 규칙은
## ai_user_service.gd 가 담당합니다. 몬스터 보상 경로(_on_monster_died)에는
## 연결하지 않습니다: AI 유저를 죽여도 몬스터 경험치·드롭이 없습니다.

const STATE = preload("res://scripts/ai_users/ai_user_state.gd")
const VISUAL_SCRIPT = preload("res://scripts/ai_users/ai_user_visual.gd")
const SOURCE_BODY = preload("res://scripts/ai_users/ai_user_source_body.gd")
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const THINK_INTERVAL := 0.2
const CORPSE_SECONDS := 2.2

var service: Object = null
var user_id: String = ""
var class_record: Dictionary = {}
var personality: String = "defender"
var clan_id: String = ""
var potions: int = 30
var potion_cooldown: float = 0.0
var pvp_damage: int = 0
## Damage a second to a boss (ai_user_service.gd _strike_monster).
var boss_dps: float = 1.0
var pvp_reduction: int = 0
## 랭커 버프 'PVP 무기 크리티컬 확률': its weapon attacks on the player only.
var pvp_weapon_critical: int = 0
## 죽음 (KarmaDeath): raises the experience a player loses to this killer.
var death_stat: int = 0
var damage_reduction: int = 0
var gear: float = 1.0
## Current enemy: a TwilightMonster, another TwilightAiUser or the player.
var foe: Node = null
var foe_kind: String = ""
var think_clock: float = 0.0
var wander_goal: Vector2 = Vector2.INF
var wander_clock: float = 0.0
var corpse_clock: float = 0.0
var retreating: bool = false
var visual: Node2D = null
## Original 523 class body (budgeted by the service; null = procedural figure).
var source_body: Node2D = null
var body_context: Dictionary = {}
## Worker inputs a deferred original body waits for (no retry until ready).
var source_body_wait: Array = []
var _strike_kind: String = "melee"
var _prev_position: Vector2 = Vector2.ZERO

func configure(owner_service: Object, world_ref: Node, entry: Dictionary, stats: Dictionary) -> void:
	service = owner_service
	world_controller = world_ref
	target_player = world_ref.get("player") as TwilightPlayer
	user_id = str(entry.get("id",""))
	class_record = STATE.class_record(str(entry.get("class_id","knight")))
	personality = str(entry.get("personality","defender"))
	clan_id = str(entry.get("clan",""))
	potions = int(entry.get("potions",30))
	gear = float(entry.get("gear",1.0))
	monster_name = str(entry.get("name","AI"))
	monster_type = "ai_user"
	monster_level = int(entry.get("level",1))
	grade = "유저"
	life_id += 1
	dead = false
	retreating = false
	siege_clan = ""
	foe = null; foe_kind = ""
	corpse_clock = 0.0
	max_hp = int(stats.get("max_hp",100))
	hp = max_hp
	mp = 0; max_mp = 0
	attack_power = int(stats.get("attack_power",10))
	boss_dps = float(stats.get("boss_dps",1.0))
	armor_class = int(stats.get("armor_class",-10))
	defense_value = 0
	magic_resistance = int(stats.get("magic_resistance",20))
	melee_accuracy = int(stats.get("accuracy",20)); ranged_accuracy = melee_accuracy; magic_accuracy = melee_accuracy
	melee_critical_rate = 8; ranged_critical_rate = 8; magic_critical_rate = 8
	damage_reduction = int(stats.get("damage_reduction",0))
	pvp_damage = int(stats.get("pvp_damage",0))
	death_stat = int(stats.get("death_stat",0))
	pvp_reduction = int(stats.get("pvp_reduction",0))
	pvp_weapon_critical = int(stats.get("pvp_weapon_critical",0))
	attack_type = str(class_record.get("attack_type","melee"))
	committed_attack_type = attack_type
	configured_attack_range = float(class_record.get("range",70.0))
	attack_interval = float(class_record.get("interval",1.0))
	move_speed = float(stats.get("move_speed",200.0)); base_move_speed = move_speed
	exp_reward = 0; gold_reward = 0
	drop_items.clear(); loot_source_identity = {}
	ai = {"aggressive":false}
	set_meta("is_player_combatant", true)
	set_meta("ai_user_id", user_id)
	set_meta("size_class", "small")
	motion = MOTION.new()
	motion.profile.hit_position = Vector2(0, -32)
	motion.strike.connect(_on_strike)
	motion_connected = true
	input_pickable = true
	collision_layer = 2
	collision_mask = 1
	sprite.texture = null
	hp_bar.max_value = max_hp; hp_bar.value = hp; hp_bar.show()
	name_label.show()
	if visual == null:
		visual = VISUAL_SCRIPT.new()
		visual.name = "AiUserVisual"
		add_child(visual)
	visual.dead = false; visual.death_time = 0.0
	visual.body_color = Color(str(class_record.get("color","8a9bb8")))
	var clan: Dictionary = service.clan_display(clan_id) if service != null and service.has_method("clan_display") else STATE.clan_record(clan_id)
	visual.cape_color = Color(str(clan.get("color","000000"))) if not clan.is_empty() else Color(0,0,0,0)
	visual.weapon = {"ranged":"bow","magic":"staff"}.get(attack_type, "dagger" if str(class_record.get("id","")) == "darkelf" else "sword")
	detach_source_body()
	var gender: int = int(entry.get("gender", 1 + absi(hash(user_id)) % 2))
	body_context = SOURCE_BODY.context_for(str(class_record.get("name","기사")), gender, str(class_record.get("weapon","한손검")))
	# AI users skip Monster.setup: style the name card and lay the stack out
	# from the figure's head until the original body is drawn.
	overhead_head_measured = false
	overhead_head = -visual_height
	apply_original_name_font()
	_prev_position = global_position
	set_physics_process(true)

## The service grants the original body to the nearest few AI users only.
## Returns "ok", "deferred" (bank still building; retry later) or the reason.
var source_body_problem: String = ""
func attach_source_body(frames_per_second: float) -> bool:
	if source_body != null or dead: return source_body != null
	var body: Node2D = SOURCE_BODY.new()
	body.name = "AiUserOriginalBody"
	add_child(body)
	if not body.configure(body_context, frames_per_second):
		source_body_problem = "deferred" if body.deferred() else body.problem
		source_body_wait = body.input_wait.duplicate()
		remove_child(body); body.queue_free()
		return false
	source_body_problem = ""
	source_body = body
	if is_instance_valid(visual): visual.figure_hidden = true; visual.queue_redraw()
	# The name stack moves to this body's head once it is drawn.
	overhead_head_measured = false
	return true

func detach_source_body() -> void:
	if source_body != null and is_instance_valid(source_body):
		source_body.release()
		remove_child(source_body)
		source_body.queue_free()
	source_body = null
	if is_instance_valid(visual): visual.figure_hidden = false; visual.queue_redraw()
	if overhead_head_measured:
		overhead_head_measured = false
		place_overhead(-visual_height)

func _on_screen() -> bool:
	if not is_inside_tree(): return false
	var rect: Rect2 = get_viewport_rect().grow(160.0)
	return rect.has_point(get_global_transform_with_canvas().origin)

## The name uses the monster's original overhead name card (Monster
## apply_original_name_font / place_overhead); the clan name is its own card
## above it (UIOverhead ClanName, Order 11, above Name 8). Only changed text
## and the name state's colour are written here.
var clan_card: Label = null
## The side this user fights for in the 켄트 성 공성전 ("" = own clan).
var siege_clan: String = ""
func refresh_name() -> void:
	if not is_instance_valid(name_label) or service == null: return
	# Joining or leaving the player's clan changes the roster entry.
	clan_id = str(service.state.member(user_id).get("clan", clan_id)) if siege_clan.is_empty() else siege_clan
	var clan: Dictionary = service.clan_display(clan_id) if service.has_method("clan_display") else STATE.clan_record(clan_id)
	var clan_name: String = str(clan.get("name",""))
	var text: String = "%s Lv.%d" % [monster_name, monster_level]
	var color: Color = STATE.name_color(service.state.name_state(user_id))
	if name_label.get_theme_color("font_color") != color: name_label.add_theme_color_override("font_color", color)
	if name_label.text != text: name_label.text = text
	if not clan_name.is_empty() and not is_instance_valid(clan_card):
		clan_card = Label.new()
		clan_card.name = "ClanCard"
		name_label.add_child(clan_card)
		var hud: Variant = world_controller.get("hud") if is_instance_valid(world_controller) else null
		NAME_CARD.style(clan_card, hud.original_world_name_font() if is_instance_valid(hud) and hud.has_method("original_world_name_font") else null, Color.WHITE)
		_place_clan_card()
	if is_instance_valid(clan_card):
		if clan_card.text != clan_name: clan_card.text = clan_name
		if clan_card.visible == clan_name.is_empty(): clan_card.visible = not clan_name.is_empty()
	set_name_card_shown(OPTION_PREFS.character_names())

## Monster styles the card white (Text_NameCard); an AI user's name keeps
## its ColorTable name-state colour, and the clan card follows the font.
func apply_original_name_font() -> void:
	super.apply_original_name_font()
	if is_instance_valid(clan_card):
		var font: Font = name_label.get_theme_font("font") if name_label.has_theme_font_override("font") else null
		NAME_CARD.style(clan_card, font as FontFile, Color.WHITE)
		_place_clan_card()
	refresh_name()

## The clan card is a child of the name card, one name element higher, so
## it follows the name's placement, zoom scale and visibility.
func _place_clan_card() -> void:
	if not is_instance_valid(clan_card): return
	clan_card.size = name_label.size
	clan_card.position = Vector2(0.0, -OVERHEAD.name_step())

func place_overhead(head: float) -> void:
	super.place_overhead(head)
	_place_clan_card()

## The overhead stack follows the user's own original class body.
func overhead_body() -> Object:
	return source_body.preview if is_instance_valid(source_body) and source_body.ready_to_draw() else null

## 설정 > 출력 > 플레이어 캐릭터 이름 출력. The label's own visibility follows
## distance (Monster._refresh_overhead_ui); the option fades it out instead.
func set_name_card_shown(shown: bool) -> void:
	if is_instance_valid(name_label): name_label.modulate.a = 1.0 if shown or name_held else 0.0

## An AI user's name follows its own option, not the distance.
func set_name_held(held: bool) -> void:
	name_held = held and not dead
	set_name_card_shown(OPTION_PREFS.character_names())

## Never picked by automatic hunting/targeting (원본: 자동 사냥은 유저를 공격하지 않음).
func permits_auto_selection() -> bool:
	return false

## One cell is the range of the close-combat classes (ai_user_rules.json).
const MELEE_CELL := 70.0
func current_attack_range() -> float:
	var own: float = minf(configured_attack_range, MELEE_CELL) if attack_type == "magic" and is_silenced() else configured_attack_range
	return minf(own, MELEE_CELL * taunt_reach) if taunt_remaining > 0.0 and taunt_reach > 0 else own

func combat_hit_position() -> Vector2:
	return global_position + Vector2(0, -32)

func combat_caption_position() -> Vector2:
	return global_position + Vector2(0, -70)

## Read by world._on_player_hit for a hit on the player.
func critical_rate_for_type(kind: String) -> int:
	return super(kind) + (pvp_weapon_critical if kind in ["melee", "ranged"] else 0)

func hp_ratio() -> float:
	return float(hp) / maxf(1.0, float(max_hp))

# ------------------------------------------------------------------ damage

## Damage dealt through the world's player combat (normal hits, skills,
## summons, damage over time). PvP: the AI's PvP reduction applies.
func take_damage(amount: int, critical: bool = false, damage_kind: String = "", critical_weapon_type: int = 0, final_blow: bool = false) -> void:
	if dead or amount <= 0: return
	if service != null and not service.on_player_hits_ai(self): return
	# Original PvP-only numbers: the player's PvP reduction ignore (title, item,
	# card, collection rows) pierces only this PvP reduction, never below zero.
	var pierce: int = int(service.world._pvp_stat("pvp_reduction_ignore")) if service != null and is_instance_valid(service.world) else 0
	# The hit's leftover damage-reduction ignore (skill_service.target_damage)
	# lowers this AI user's own damage reduction, never below 0. 아머 피어싱 cuts it first.
	var held: int = damage_reduction
	if service != null and is_instance_valid(service.world) and service.world.original_skills != null: held = roundi(service.world.original_skills.status.cut_reduction(self, float(held)))
	var own: int = preload("res://scripts/crafting/patch523_equipment_combat.gd").reduction_after_ignore(held, preload("res://scripts/crafting/patch523_equipment_combat.gd").take_ignore(self))
	var reduced: int = maxi(1, amount - maxi(0, pvp_reduction - pierce) - own)
	# The original critical picture belongs to the attacker's weapon or spell
	# (WeaponType / SpellClass CriticalEffectSpriteID); spells that only target
	# users declare one too (39004, 65291). Same drawing as on a monster.
	if critical and service != null and service.world is TwilightWorld: service.world.monster_combat_feedback(self, true, damage_kind, critical_weapon_type, final_blow)
	_apply_damage(reduced, critical, final_blow, STATE.PLAYER, damage_kind)

## Damage from a monster or another AI user (no player PvP side effects).
func receive_damage(amount: int, attacker_id: String, critical: bool = false) -> void:
	if dead or amount <= 0: return
	_apply_damage(amount, critical, false, attacker_id, "")

## A monster's retaliation strike (monster.gd _tick_ai_user_foe).
func receive_monster_hit(attacker: TwilightMonster) -> void:
	if dead or service == null: return
	service.monster_hits_ai(attacker, self)

func _apply_damage(amount: int, critical: bool, final_blow: bool, attacker_id: String, _damage_kind: String) -> void:
	damage_hit_count += 1
	_wake_on_hit(_damage_kind)
	if service != null and attacker_id != "monster" and service.battle() == null: service.state.add_damage(user_id, attacker_id, mini(amount, hp))
	hp = maxi(0, hp - amount)
	hp_bar.value = hp
	_show_damage_number(amount, critical, final_blow)
	if is_instance_valid(visual): visual.flash()
	if hp <= 0: _die(attacker_id)

func _die(killer_id: String) -> void:
	if dead: return
	dead = true
	velocity = Vector2.ZERO
	motion.cancel_attack()
	motion.die()
	name_label.hide(); hp_bar.hide()
	input_pickable = false
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	if is_instance_valid(visual): visual.dead = true
	# The procedural figure plays the fall; the original body is released.
	detach_source_body()
	if service != null: service.on_ai_died(self, killer_id)
	died.emit(self)

func drink_potion() -> bool:
	if potions <= 0 or potion_cooldown > 0.0 or dead or source_equipment_modifier("source_cannot_use_item") > 0.0: return false
	potions -= 1
	potion_cooldown = float(STATE.rule("combat","potion_cooldown",1.6))
	var full: int = maxi(1, int(max_hp * float(STATE.rule("combat","potion_heal_ratio",0.25))))
	# HPPotionDecreasePercent (1,000,000 = 100 %): what it takes beyond the whole
	# potion is damage, as for a heal (skill_service.reference_npc_healing;
	# 데스페라도 61471, 150 %: "회복량이 대미지로 치환").
	var beyond: float = source_equipment_modifier("source_potion_heal_decrease_raw") / 1000000.0 - 1.0
	if beyond > 0.0:
		take_damage(maxi(1, int(full * beyond + 0.0001)), false, "skill_reversed_healing")
		return true
	var heal: int = source_option_healing(full, true)
	hp = mini(max_hp, hp + heal)
	hp_bar.value = hp
	if is_instance_valid(world_controller) and world_controller.has_method("show_combat_number"):
		world_controller.show_combat_number(combat_caption_position(), "+%d" % heal, Color(0.45, 1.0, 0.45))
	return true

# ------------------------------------------------------------------ frame

func _physics_process(delta: float) -> void:
	if dead:
		velocity = Vector2.ZERO
		motion.advance(delta, Vector2.ZERO)
		corpse_clock += delta
		if is_instance_valid(visual): visual.advance(delta, motion, Vector2.ZERO)
		if corpse_clock >= CORPSE_SECONDS and service != null: service.corpse_done(self)
		return
	if service == null or not is_instance_valid(world_controller): return
	_tick_stun(delta); _tick_silence(delta); _tick_hold(delta); _tick_fear(delta)
	_tick_poison(delta); _tick_bleed(delta); _tick_slow(delta)
	if taunt_remaining > 0.0: taunt_remaining = maxf(0.0, taunt_remaining - delta)
	if dead: return
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	repath_cooldown = maxf(0.0, repath_cooldown - delta)
	potion_cooldown = maxf(0.0, potion_cooldown - delta)
	think_clock -= delta
	if think_clock <= 0.0:
		think_clock = THINK_INTERVAL + float(get_instance_id() % 5) * 0.01
		var think_started: int = FRAME_HITCH.now()
		_think()
		# AI users skip Monster._refresh_overhead_ui: the name stack measures
		# the drawn body's head here, once per body, in a standing or moving
		# pose (an attack swing would lift it).
		if not overhead_head_measured and source_body != null and motion.state in ["idle", "walk", "run"]: _measure_overhead_head()
		FRAME_HITCH.detail("ai.think", think_started)
	# Thinking or acting can hand this user back to the service (leave,
	# despawn): the rest of the step needs the scene tree (viewport rect).
	if not is_inside_tree(): return
	var act_started: int = FRAME_HITCH.now()
	if not retreating: _act(delta)
	act_started = FRAME_HITCH.detail_next("ai.act", act_started)
	if not is_inside_tree(): return
	var moved: Vector2 = (global_position - _prev_position) / maxf(delta, 0.001)
	_prev_position = global_position
	motion.advance(delta, moved)
	if is_instance_valid(visual): visual.advance(delta, motion, moved)
	act_started = FRAME_HITCH.detail_next("ai.visual", act_started)
	if source_body != null:
		source_body.advance(delta, motion, _on_screen())
		FRAME_HITCH.detail("ai.body", act_started)

func _think() -> void:
	if retreating: return
	# Forced on the caster (unless blind): no other foe, no potion (CannotUseItem) and no way
	# home (CannotTeleport) until it ends.
	if taunt_remaining > 0.0 and not source_option_cannot_see() and service.foe_valid(self, target_player, "player"):
		if foe != target_player:
			foe = target_player; foe_kind = "player"
			path = PackedVector2Array(); path_index = 0; repath_cooldown = 0.0
		return
	var ratio: float = 1.0 if has_meta("kent_siege") else hp_ratio()
	if ratio < float(STATE.rule("combat","potion_threshold",0.45)) and drink_potion(): return
	if ratio < float(STATE.rule("combat","retreat_threshold",0.18)) and potions <= 0 and source_equipment_modifier("source_cannot_teleport") <= 0.0:
		retreating = true
		service.retreat(self)
		return
	if source_option_cannot_see(): return # no foe is seen: _act wanders
	var choice: Dictionary = service.choose_foe(self)
	var next: Node = choice.get("node", null)
	if next != foe:
		foe = next
		foe_kind = str(choice.get("kind",""))
		path = PackedVector2Array(); path_index = 0; repath_cooldown = 0.0
		if foe_kind in ["player","ai"] and is_instance_valid(foe): show_status_text("적대!")

func _foe_position() -> Vector2:
	return (foe as Node2D).global_position

func _act(delta: float) -> void:
	if is_stunned() or is_feared() or is_held():
		motion.cancel_attack()
		velocity = _fear_velocity() if is_feared() and not is_held() else Vector2.ZERO
		if velocity != Vector2.ZERO: _move_on_map()
		return
	# 쉐도우 블라인드 (CannotSee): it loses its foe, also one that hits it meanwhile.
	if foe == null or source_option_cannot_see() or not is_instance_valid(foe) or not service.foe_valid(self, foe, foe_kind):
		if motion.active and source_option_cannot_see(): motion.cancel_attack()
		foe = null; foe_kind = ""
		_wander(delta)
		return
	var target_position: Vector2 = _foe_position()
	var distance: float = global_position.distance_to(target_position)
	if motion.active:
		velocity = Vector2.ZERO
		return
	if distance <= current_attack_range() and world_controller._has_line_of_sight_world(global_position, target_position):
		velocity = Vector2.ZERO
		if attack_cooldown <= 0.0 and not (foe_kind == "player" and world_controller.original_skills != null and world_controller.original_skills.untargetable > 0.0):
			attack_cooldown = attack_interval
			_strike_kind = current_attack_type() # no magic while silenced, as every monster
			var style: String = "slash" if _strike_kind == "melee" else ("magic" if _strike_kind == "magic" else "bow")
			motion.begin_attack(minf(0.6, attack_interval * 0.7), target_position - global_position, style)
		return
	_move_toward(service.siege_war().way(self, target_position), delta)

func _wander(delta: float) -> void:
	wander_clock -= delta
	if wander_clock <= 0.0 or wander_goal == Vector2.INF or global_position.distance_to(wander_goal) < 24.0:
		wander_clock = world_controller.rng.randf_range(4.0, 8.0)
		wander_goal = service.wander_point(self)
		path = PackedVector2Array(); path_index = 0; repath_cooldown = 0.0
	if wander_goal == Vector2.INF:
		velocity = Vector2.ZERO
		return
	_move_toward(service.siege_war().way(self, wander_goal), delta, 0.6)

func _on_strike(id: int) -> void:
	if dead or id != motion.sequence or service == null: return
	if foe == null or not is_instance_valid(foe) or not service.foe_valid(self, foe, foe_kind): return
	var target_position: Vector2 = _foe_position()
	if global_position.distance_to(target_position) > current_attack_range() * 1.35: return
	if not world_controller._has_line_of_sight_world(global_position, target_position): return
	service.resolve_strike(self, foe, foe_kind, _strike_kind)
