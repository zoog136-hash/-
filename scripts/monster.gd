extends CharacterBody2D
class_name TwilightMonster
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const REQUIRED_BUFF523 = preload("res://scripts/monsters/required_buff523.gd")

const BASE508 = preload("res://scripts/lineagem_base508.gd")
const CURRENT523_KILL_EXPERIENCE = preload("res://scripts/monsters/current523_kill_experience.gd")
const EQUIPMENT523_INVOKE_DEBUFF = preload("res://scripts/equipment523/invoke_debuff.gd")
var source_m_original: Dictionary = {}
var source_targeting: Dictionary = {}
var collection_combat_context: Dictionary={}
var source_m_npc_id: int = -1
const SOURCE_M_VIEW = preload("res://scripts/monsters/base508_monster_view.gd")
const CURRENT523_SOURCE_M_VIEW = preload("res://scripts/monsters/current523_source_bank_view.gd")
const NAME_CARD = preload("res://scripts/ui/original_ui/source_name_card.gd")
const OVERHEAD = preload("res://scripts/ui/original_ui/source_overhead.gd")
const ORIGINAL_PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const SOURCE_M_BINDINGS = preload("res://scripts/monsters/base508_monster_bindings.gd")
var source_m_view: SOURCE_M_VIEW = null
const SOURCE_BOSS_COMBAT = preload("res://scripts/monsters/base508_boss_combat.gd")
var source_boss_combat = SOURCE_BOSS_COMBAT.new()
var source_action_contract_required: bool = false
var source_host_stationary: bool = false
var _source_only_native_visuals: bool = false
## Body view recovery for source-only actors (2026-11-29 phone: 질풍의 거대
## 드레이크 kept its name tag, HP bar and hit effects but no body). A source-only
## actor is admitted even when its view fails (no old media may replace it), and
## a view whose frame failed once hides itself for good; a live boss is never
## respawned, so either state lasted the whole encounter. While such an actor is
## on/near screen, the same admitted inputs are configured again with backoff.
const SOURCE_VIEW_RETRY_SECONDS: Array[float] = [1.0, 2.0, 4.0, 8.0, 16.0, 30.0]
var _source_view_inputs: Array = []
var _source_view_retry_clock: float = 0.0
var _source_view_retry_attempts: int = 0
## -1 until asked in this life, then whether an original pack is installed.
var _source_view_expected: int = -1
var mp: int = 0
var max_mp: int = 0
const MOTION = preload("res://scripts/animation/actor_motion.gd")
const ANIMATION_CATALOG = preload("res://scripts/animation/animation_catalog.gd")
const MONSTER_ART = preload("res://scripts/monsters/monster_art.gd")
const VISUAL = preload("res://scripts/monsters/monster_visual.gd")
const AI_POLICY = preload("res://scripts/monsters/monster_ai_policy.gd")
const FIELD_CAMERA = preload("res://scripts/maps/field_camera_scale.gd")
const BOSS_GEOMETRY = preload("res://scripts/monsters/boss_geometry.gd")
var source_option_debuffs: Dictionary={}
var _source_option_move_multiplier: float=1.0
var _source_petrification_origin: String=""
var source_option_sequence := 0
var ai: Dictionary = {}
var aggro_remaining: float = 0.0
var life_id: int = 0
var concealed523: bool = false
var reveal_lock523: float = 0.0

## 오림의 흔적 actors only (dungeon_play_service.spawn_actor); every other monster
## keeps 0 / false and the pixel rules. Speed and reach count cells of the
## field's own grid (`cell_basis`: screen offset -> grid offset, Chebyshev), and
## only the run's automatic black magic (take_hero_damage) hurts the actor.
var cell_speed: float = 0.0
var cell_reach: float = 0.0
var cell_basis: Transform2D = Transform2D.IDENTITY
var hero_magic_only: bool = false
## BuffClass the player needs to hurt it (monsters/required_buff523.gd), 0 for none.
var required_buff523: int = 0
var _hero_magic: bool = false

func _cells(offset: Vector2) -> float:
	var grid: Vector2 = cell_basis.basis_xform(offset)
	return maxf(absf(grid.x),absf(grid.y))

## Distance to the target in the unit of current_attack_range().
func _target_distance() -> float:
	var offset: Vector2 = target_player.global_position-global_position
	return _cells(offset) if cell_reach > 0.0 else offset.length()

func take_hero_damage(amount: int) -> void:
	_hero_magic = true
	take_damage(amount,false,"magic")
	_hero_magic = false

func set_concealed523(value: bool) -> bool:
	if value and reveal_lock523 > 0: return false
	concealed523 = value
	modulate.a = .15 if value else 1.0
	return true

func reveal523(seconds: float) -> void:
	set_concealed523(false)
	reveal_lock523 = maxf(reveal_lock523, seconds)

func tick_reveal523(delta: float) -> void:
	reveal_lock523 = maxf(0, reveal_lock523 - delta)
var species_visual: TwilightMonsterVisual
var special_sequence: int = -1
var special_attack: Dictionary = {} # authoritative warning geometry for this action
var symbol_hit_context: Dictionary = {} # Scoped to one emitted impact, never actor-global history.
var released_sequence: int = -1
var committed_attack_type: String = "melee"
var special_cooldown: float = 3.0
var blink_cooldown: float = 0.0
var returning_home: bool = false
var enraged: bool = false
var social_alert_cooldown: float = 0.0
var decision_elapsed: float = 0.0
## Time an off-screen actor's source view did not advance (see _physics_step).
var source_view_skipped: float = 0.0
const SOURCE_VIEW_SKIP_CAP: float = 30.0
var sight_clock: float = 0.0
var sight_cached: bool = false
var motion: TwilightActorMotion = MOTION.new()
var animation_base_scale: Vector2 = Vector2.ONE
var attack_interval: float = 1.25
var configured_attack_range: float = 0.0
var animation_state: String = "idle"
var visual_height: float = 72.0
var motion_connected: bool = false

const LOOT_DROP = preload("res://scripts/loot_drop.gd")

signal died(monster: TwilightMonster)
signal player_hit(attacker: TwilightMonster, damage: int, attack_type: String)
signal selected(monster: TwilightMonster)

@onready var sprite: Sprite2D = $Sprite2D
@onready var navigation_agent: NavigationAgent2D = $NavigationAgent2D
@onready var name_label: Label = $NameLabel
@onready var hp_bar: ProgressBar = $HPBar

var monster_name: String = "몬스터"
var monster_type: String = ""
var undead: bool = false
var element_resistance: Dictionary = {}
var attack_element: String = "physical"
var damage_hit_count: int = 0
## Final hit value, including overkill. Both monsters and AI players reach
## _show_damage_number after their own reductions, even with numbers hidden.
var last_damage_amount: int = 0
var monster_level: int = 1
var defense_value: int = 0
var _guardian_base_armor_class: int = -10
var armor_class: int:
	get:
		if is_instance_valid(world_controller) and world_controller.get("growth")!=null:return _guardian_base_armor_class+world_controller.growth.guardian_combat.npc_ac_delta(self)
		return _guardian_base_armor_class
	set(value):_guardian_base_armor_class=value
var hp: int = 100
# Only actual hostile spawners opt in, after template and regional overrides.
# AI players, helper summons and unspawned catalog rows never opt in.
var _hunt_scaled: bool = false
var _hunt_boss: bool = false
## Of a boss of the towers and the world and master dungeons
## (monsters/dungeon_boss_rules523.gd): its part of the HP and its drop factors.
var hp_share: float = 1.0
var drop_factors: Dictionary = {}
var _guardian_base_max_hp: int = 100
var source_523_base_max_hp: int:
	get: return _guardian_base_max_hp
	set(value): _guardian_base_max_hp = value
var max_hp: int:
	get:
		var base: int = _guardian_base_max_hp
		if is_instance_valid(world_controller) and world_controller.get("growth") != null:
			base = maxi(1,base+world_controller.growth.guardian_combat.npc_max_hp_delta(self))
		var source523 = _patch523_service()
		if source523 != null: base = source523.extensions.remaining.maximum_hp(self,base)
		if _hunt_boss: base = base >> 1
		return maxi(1, base if hp_share == 1.0 else int(base * hp_share))
	set(value): _guardian_base_max_hp = value
var attack_power: int = 8
var _source_basic_dice: Dictionary = {}
var _source_bow_ammo_sprite: int = 0
const SOURCE_NPC_CATALOG = preload("res://scripts/monsters/patch523_npc_catalog.gd")
const TRAITS523 = preload("res://scripts/monsters/npc_traits523.gd")
const TENDENCY523 = preload("res://scripts/monsters/npc_tendency523.gd")
const SOURCE_ROWS523 = preload("res://scripts/resources/current523_definition_rows.gd")
var melee_accuracy: int = 12
var ranged_accuracy: int = 12
var magic_accuracy: int = 12
var _guardian_base_magic_resistance: int = 10
var magic_resistance: int:
	get:
		if is_instance_valid(world_controller) and world_controller.get("growth")!=null:return _guardian_base_magic_resistance+world_controller.growth.guardian_combat.npc_mr_delta(self)
		return _guardian_base_magic_resistance
	set(value):_guardian_base_magic_resistance=value
var melee_critical_rate: int = 5
var ranged_critical_rate: int = 5
var magic_critical_rate: int = 5
var critical_resistance: int = 0
var stun_accuracy: int = 0
var dark_resistance: int=0
var ice_resistance: int=0
var dark_accuracy: int=0
var ice_accuracy: int=0
var dark_duration: float=0.0
var ice_duration: float=0.0
var stun_resistance: int = 0
var stun_duration: float = 0.0
var stun_remaining: float = 0.0
## 수면: a stun that the next landed hit ends (original IsEraseOnAttacked).
var sleep_remaining: float = 0.0
var silence_accuracy: int = 0
var silence_resistance: int = 0
var silence_duration: float = 0.0
var silence_remaining: float = 0.0
var hold_accuracy: int = 0
var hold_resistance: int = 0
var hold_duration: float = 0.0
var hold_remaining: float = 0.0
var fear_accuracy: int = 0
var fear_resistance: int = 0
var fear_duration: float = 0.0
var fear_remaining: float = 0.0
var fear_source_position: Vector2 = Vector2.ZERO
var fear_move_multiplier: float = 0.82
var poison_accuracy: int = 0
var poison_resistance: int = 0
var poison_duration: float = 0.0
var poison_tick_damage: int = 0
var poison_tick_interval: float = 1.0
var poison_remaining: float = 0.0
var poison_tick_clock: float = 0.0
var bleed_accuracy: int = 0
var bleed_resistance: int = 0
var bleed_duration: float = 0.0
var bleed_tick_damage: int = 0
var bleed_tick_interval: float = 0.75
var bleed_remaining: float = 0.0
var bleed_tick_clock: float = 0.0
var patch523_weapon_bleed: Dictionary = {}
var attack_type: String = "melee"
var move_speed: float = 90.0
var base_move_speed: float = 90.0
var slow_remaining: float = 0.0
var slow_multiplier: float = 1.0
var exp_reward: int = 25
var gold_reward: int = 40
var grade: String = "일반"
var is_boss: bool = false
## Original field spawn slots can identify a boss independently of the
## combat record. Keep that classification on the presentation path.
var field_boss_presentation: bool = false
var status_immunities: Array = []
var drop_items: Array[String] = []
var loot_source_identity: Dictionary = {}
var target_player: TwilightPlayer = null
var world_controller: Node = null
var auto_area_tracker: RefCounted
var attack_cooldown: float = 0.0
var repath_cooldown: float = 0.0
var path_stuck_elapsed: float = 0.0
var path: PackedVector2Array = PackedVector2Array()
var path_index: int = 0
var dead: bool = false
# Sleeping-actor visual residency: while the field population keeps a
# ordinary monster asleep (far outside the screen), it holds only its first
# frame instead of every pose texture. Waking restores the same SpriteFrames
# before the actor can reach the screen, so presentation is unchanged.
var visual_parked: bool = false
const VISUAL_PARK_AFTER_MSEC := 4000
var _asleep_since_msec: int = -1
var _awake_since_setup: bool = false
var home_position: Vector2 = Vector2.ZERO
var spawn_region_id: String = ""
var roaming_radius: float = 180.0
var roam_clock: float = 0.0

func retire_for_pool() -> void:
	name_held = false
	ai_user_foe = null
	_boss_foes = null
	_ai_user_strike_sequence = -1
	var source523 = _patch523_service()
	if source523 != null: source523.forget(self)
	source_targeting.clear()
	source_boss_combat.clear()
	source_action_contract_required = false
	source_host_stationary = false
	loot_source_identity.clear()
	# Death presentation is complete before this is called. Release all visual
	# owners while keeping the lightweight body for the next life/region.
	set_physics_process(false)
	_release_boss_overhead()
	_clear_source_m_view()
	_source_only_native_visuals = false
	if has_meta("current523_source_only_visual"): remove_meta("current523_source_only_visual")
	loot_source_identity = {}
	input_pickable = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector2.ZERO
	path = PackedVector2Array()
	path_index = 0
	_forget_routes()
	damage_hit_count = 0
	ai_user_first = false
	last_damage_amount = 0
	special_attack.clear()
	source_option_debuffs.clear()
	_source_option_move_multiplier=1.0
	_source_petrification_origin=""
	patch523_weapon_bleed.clear()
	if is_instance_valid(world_controller):
		var died_callback:=Callable(world_controller,"_on_monster_died")
		var hit_callback:=Callable(world_controller,"_on_player_hit")
		var selected_callback:=Callable(world_controller,"_select_monster")
		if died.is_connected(died_callback): died.disconnect(died_callback)
		if player_hit.is_connected(hit_callback): player_hit.disconnect(hit_callback)
		if selected.is_connected(selected_callback): selected.disconnect(selected_callback)
	target_player = null
	world_controller = null
	motion = MOTION.new()
	motion_connected = false
	sprite.texture = null
	sprite.material = null
	if is_instance_valid(species_visual):
		species_visual.effect_texture = null
		# These dictionaries may alias catalog records; replace the references.
		species_visual.visual = {}
		species_visual.special = {}
		species_visual.warning_active = false
		species_visual.original_source = false
		species_visual.hide()
	ai.clear()
	status_immunities.clear()
	element_resistance.clear()
	drop_items.clear()

## The map a spawned actor's record must be bound to: the same identity the
## population bound it with (its field's map_id). On a 523 source field that is
## already installed when the first bosses spawn, before the world flag updates.
static func spawn_host_map_id(world_ref: Node) -> String:
	if world_ref == null: return ""
	var field: Variant = world_ref.get("field_map")
	if field is OriginalPlayableField and (field.get_meta("current523_source_field",false) or bool(world_ref.get("current523_aden_play_active"))):
		var field_map: String = str((field as OriginalPlayableField).data.get("map_id", ""))
		if not field_map.is_empty(): return field_map
	return str(world_ref.get("active_map_id"))

const SETUP_TRACE = preload("res://scripts/monsters/spawn_setup_trace.gd")

func setup(record: Dictionary, player_ref: TwilightPlayer, world_ref: Node, texture: Texture2D) -> bool:
	var trace := SETUP_TRACE.new()
	trace.identify(record)
	var accepted: bool = _setup_traced(record,player_ref,world_ref,texture,trace)
	trace.finish(accepted)
	return accepted

func _setup_traced(record: Dictionary, player_ref: TwilightPlayer, world_ref: Node, texture: Texture2D, trace: SETUP_TRACE) -> bool:
	var source523 = _patch523_service()
	if source523 != null: source523.forget(self)
	source_targeting.clear()
	source_option_debuffs.clear()
	_source_option_move_multiplier=1.0
	_source_petrification_origin=""
	_debuff_move_factor=1.0
	_debuff_cannot_see=false
	source_boss_combat.clear()
	_clear_source_m_view()
	_source_only_native_visuals = false
	if has_meta("current523_source_only_visual"): remove_meta("current523_source_only_visual")
	trace.phase("admission")
	var host_map_id: String = spawn_host_map_id(world_ref)
	var incoming: Dictionary = preload("res://scripts/monsters/patch523_spawn_policy.gd").admit(record, host_map_id)
	if not incoming.ok: return _reject_patch523_spawn(str(incoming.reason))
	trace.phase("binding")
	var source_record: Dictionary = SOURCE_M_BINDINGS.apply(record, host_map_id)
	trace.phase("bound_admission")
	var admission: Dictionary = preload("res://scripts/monsters/patch523_spawn_policy.gd").admit(source_record, host_map_id)
	if not admission.ok:
		return _reject_patch523_spawn(str(admission.reason))
	source_record = admission.record
	remove_meta("patch523_spawn_hold")
	if has_meta("current523_source_bank_selection"): remove_meta("current523_source_bank_selection")
	# Canonical definition/projection precedes the visual request. Keep this as
	# the single project_actor_record call when adopting the data-owner checkpoint.
	# world_controller is not assigned for this pooled life yet.
	trace.phase("definition")
	var current_service: Variant = world_ref.get("patch523_npc_spells") if world_ref != null else null
	var current_catalog: Variant = current_service.get("catalog") if current_service != null else null
	var candidate_npc_id: int = int(source_record.get("source_m_npc_id",-1))
	if candidate_npc_id >= 0:
		source_record = BASE508.npc_record(candidate_npc_id,source_record)
		trace.phase("projection")
		if current_catalog != null and current_catalog.has_method("project_actor_record"):
			var projected: Variant = current_catalog.project_actor_record(source_record)
			if projected is Dictionary: source_record = projected
	trace.identify(source_record)
	trace.phase("identity")
	# A saved native NPC identity never authorizes an old final media input.
	_source_only_native_visuals = candidate_npc_id >= 0
	admission.erase("current523_npc_source_identity")
	if _source_only_native_visuals:
		source_record["current523_source_only"] = true
		# Retained inactive registry data is preservation only, never admission.
		if current_catalog != null and current_catalog.get("source_available") == true:
			var registry: Variant = current_catalog.get("admitted_source_identities")
			if registry is Dictionary:
				var identity: Variant = registry.get(str(candidate_npc_id),{})
				if identity is Dictionary: admission["current523_npc_source_identity"] = identity.duplicate(true)
		# A missing new visual does not reject or replace an already admitted actor.
		record = source_record
	elif int(record.get("source_m_npc_id",-1)) >= 0:
		record = source_record
	admission.record = source_record
	trace.phase("legacy_view")
	if not _source_only_native_visuals and source_record.has("source_m_asset_manifest_path"):
		var native_view := SOURCE_M_VIEW.new()
		if native_view.configure(source_record, str(source_record.source_m_asset_manifest_path)):
			record = source_record
			source_m_view = native_view
			add_child(source_m_view)
		else:
			native_view.free() # Retain the prior actor/stats if any original pixel fails verification.
	# The current bank supplies visuals only for the same already-admitted source
	# encounter. It cannot create a binding, placement, stat update or spawn context.
	trace.phase("current_view")
	_source_view_inputs = []
	_source_view_retry_clock = 0.0
	_source_view_retry_attempts = 0
	_source_view_expected = -1
	if has_meta("current523_source_view_recovery"): remove_meta("current523_source_view_recovery")
	if _source_only_native_visuals: _source_view_inputs = [source_record, admission]
	if not is_instance_valid(source_m_view) and (admission.applied or _source_only_native_visuals):
		var population: Variant = world_ref.get("field_population") if world_ref != null else null
		var current_view: CURRENT523_SOURCE_M_VIEW = population.take_prepared_view(admission) if population is Current523SourcePopulation else null
		var prepared: bool = current_view != null
		if not prepared: current_view = CURRENT523_SOURCE_M_VIEW.new()
		if prepared or current_view.configure_admitted(source_record,admission):
			current_view.follow_field_motion(world_ref.get("field_map") if world_ref != null else null)
			record = source_record
			source_m_view = current_view
			add_child(source_m_view)
			set_meta("current523_source_bank_selection",current_view.selection_status.duplicate(true))
		else:
			set_meta("current523_source_bank_selection",current_view.selection_status.duplicate(true))
			var deferred: bool = current_view.selection_status.get("reason") == CURRENT523_SOURCE_M_VIEW.PREVIEW.REFERENCE_BANK.ROLE_DEFERRED
			current_view.free()
			# A first bank build spread over frames: the population retries this
			# slot shortly; never place an actor without its original pixels.
			if deferred: return _reject_patch523_spawn("current523_view_deferred")
			if not _source_only_native_visuals: return _reject_patch523_spawn("patch523_original_pixels_not_ready")
	trace.phase("actor_identity")
	if _source_only_native_visuals:
		var selected_visual: bool = is_instance_valid(source_m_view)
		set_meta("current523_source_only_visual",{"required":true,"state":"current_source_view_selected" if selected_visual else "source_only_pending","legacy_media_fallback_allowed":false,"selection":get_meta("current523_source_bank_selection",{}).duplicate(true)})
	set_meta("patch523_spawn_admission", record.get("source_m_patch523_admission", {}).duplicate(true))
	# Only an exact namespaced source ID opts into native stats. No name/Sprite/legacy-ID guessing.
	source_m_npc_id = int(record.get("source_m_npc_id", -1))
	# Main projects once before visual selection; reuse that service for the
	# original drop identity input without applying the projection a second time.
	var definition_service: Variant = current_service
	source_m_original = record.get("source_m_original", {}).duplicate(true)
	if source_m_npc_id >= 0:
		source_targeting = record.get("source_m_targeting", {}).duplicate(true)
		if source_targeting.is_empty():
			var category: Dictionary = record.get("source_m_context", {}).get("category", {})
			source_targeting = {"snapshot":"base508", "category_id":category.get("ID", -1)}
			for flag: String in ["IsAutoSelectable", "IsSelectable"]:
				if category.get(flag) is bool: source_targeting[flag] = category[flag]
	var context: Variant=record.get("collection_combat_context",{})
	collection_combat_context=context.duplicate(true) if context is Dictionary else {}
	source_action_contract_required = not record.get("source_m_host_action_contract", {}).is_empty()
	source_host_stationary = (source_action_contract_required and bool(record.get("source_m_host_stationary",false)) and bool(record.get("source_m_host_action_contract",{}).get("host_stationary",false))) or walkless_body()
	# Reset with every pooled life. Keep only the small reviewed identity tuple.
	trace.phase("loot_identity")
	# Drops come from the original 523 tables only (the L1J source3 reviewed
	# drop identity was retired 2026-12-09).
	loot_source_identity = LOOT_DROP.PATCH523_DROPS.identity(record,definition_service.catalog if definition_service != null else null)
	trace.phase("stats_reset")
	# Full reset is required when a corpse is reused by the bounded field pool.
	life_id += 1
	_hunt_scaled = false
	_hunt_boss = false
	hp_share = 1.0
	drop_factors = {}
	local_power = false
	last_attack_row = {}
	cell_speed = 0.0
	cell_reach = 0.0
	hero_magic_only = false
	required_buff523 = REQUIRED_BUFF523.needed(source_m_npc_id)
	reveal_lock523 = 0
	set_concealed523(bool(record.get("estimated_concealed", false)))
	motion = MOTION.new()
	motion_connected = false
	dead = false
	damage_hit_count = 0
	ai_user_first = false
	last_damage_amount = 0
	attack_cooldown = 0.
	repath_cooldown = float(get_instance_id()%11)*.025
	path_stuck_elapsed = 0.0
	path = PackedVector2Array()
	path_index = 0
	velocity = Vector2.ZERO
	stun_remaining = 0.; sleep_remaining = 0.; silence_remaining = 0.; hold_remaining = 0.; fear_remaining = 0.
	for kind: String in ["dark","ice"]:
		set(kind+"_resistance",clampi(int(record.get(kind+"_resistance",0)),0,100))
		set(kind+"_accuracy",clampi(int(record.get(kind+"_accuracy",0)),0,100))
		set(kind+"_duration",clampf(float(record.get(kind+"_duration",0)),0,30))
	poison_remaining = 0.; poison_tick_clock = 0.; bleed_remaining = 0.; bleed_tick_clock = 0.
	patch523_weapon_bleed.clear()
	aggro_remaining = 0.; returning_home = false; taunt_remaining = 0.
	_forget_routes()
	enraged = false; social_alert_cooldown = 0.0
	decision_elapsed = 0.; sight_clock = 0.; sight_cached = false
	special_attack.clear(); released_sequence = -1; committed_attack_type = "melee"
	special_sequence = -1; special_cooldown = 3.; blink_cooldown = 0.; roam_clock = 0.
	ai = (record.get("ai",{}) as Dictionary).duplicate(true)
	# A 523 actor attacks first only when its original NpcClass.Tendency says
	# so (npc_tendency523.gd); its record carries no "ai" (the default was
	# aggressive for every class).
	if source_m_npc_id >= 0 and not ai.has("aggressive"):
		ai["aggressive"] = TENDENCY523.npc_aggressive(SOURCE_ROWS523.row("NpcClass", source_m_npc_id))
	status_immunities = (record.get("status_immunities", []) as Array).duplicate()
	show()
	input_pickable = true
	collision_layer = 2
	collision_mask = 3
	set_physics_process(true)
	home_position = global_position
	# Overhead name/HP visibility is decided by distance at the end of setup.
	if has_node("GroundShadow") and not _source_only_native_visuals: $GroundShadow.show()
	monster_name = str(record.get("name", "몬스터"))
	monster_type = str(record.get("type", record.get("race", "")))
	undead = bool(record.get("undead", monster_type == "언데드")) or TRAITS523.undead(source_m_npc_id)
	# Weapon and ammunition dice read this mark; a pooled body keeps no old one.
	if source_m_npc_id >= 0: set_meta("size_class", TRAITS523.size_class(source_m_original))
	elif has_meta("size_class"): remove_meta("size_class")
	var raw_resistance: Variant = record.get("element_resistance", {})
	element_resistance = (raw_resistance as Dictionary).duplicate(true) if raw_resistance is Dictionary else {}
	attack_element = str(record.get("attack_element", "physical"))
	monster_level = maxi(1, int(record.get("lv", record.get("level", 1))))
	defense_value = maxi(0, int(record.get("def", record.get("defense", record.get("방어력", 0)))))
	var default_ac: int = -(10 + monster_level + defense_value * 2)
	armor_class = int(record.get("ac", record.get("AC", default_ac)))
	if armor_class > 0 and source_m_original.is_empty():
		armor_class = -armor_class
	max_hp = int(record.hp) if not source_m_original.is_empty() else maxi(30, int(record.get("hp", record.get("HP", 100))))
	max_mp = int(record.get("mp", 0)) if not source_m_original.is_empty() else 0
	mp = max_mp
	hp = max_hp
	attack_power = maxi(3, int(record.get("atk", record.get("attack", record.get("공격력", 8)))))
	_source_basic_dice = {}
	_source_bow_ammo_sprite = 0
	if record.get("source_m_default_basic_attack")==true and current_catalog!=null:
		_source_basic_dice=current_catalog.default_physical_dice(source_m_npc_id)
		if current_service.has_method("prepare"): current_service.prepare(source_m_npc_id)
		if not source_action_contract_required:
			_source_bow_ammo_sprite=current_catalog.ordinary_bow_ammo_sprite(source_m_npc_id)
	var default_accuracy: int = monster_level + 10 + int(round(float(attack_power) * 0.25))
	melee_accuracy = maxi(1, int(record.get("melee_accuracy", record.get("accuracy", record.get("hit", record.get("명중", default_accuracy))))))
	ranged_accuracy = maxi(1, int(record.get("ranged_accuracy", record.get("원거리 명중", melee_accuracy))))
	var default_magic_accuracy: int = monster_level + 10 + int(round(float(attack_power) * 0.20))
	magic_accuracy = maxi(1, int(record.get("magic_accuracy", record.get("마법 명중", default_magic_accuracy))))
	var default_mr: int = 10 + monster_level + defense_value
	magic_resistance = maxi(0, int(record.get("mr", record.get("MR", record.get("마법 방어력", default_mr)))))
	var generic_critical: int = maxi(0, int(record.get("crit", record.get("critical_rate", record.get("치명타", 5)))))
	melee_critical_rate = clampi(int(record.get("melee_crit", record.get("근거리 치명타", generic_critical))), 0, 50)
	ranged_critical_rate = clampi(int(record.get("ranged_crit", record.get("원거리 치명타", generic_critical))), 0, 50)
	magic_critical_rate = clampi(int(record.get("magic_crit", record.get("마법 치명타", generic_critical))), 0, 50)
	critical_resistance = clampi(int(record.get("critical_resistance", record.get("crit_resist", record.get("치명타 저항", 0)))), 0, 50)
	var default_stun_accuracy: int = 5 + int(floor(float(monster_level) / 5.0))
	var default_stun_resistance: int = 5 + int(floor(float(monster_level) / 10.0))
	stun_accuracy = clampi(int(record.get("stun_accuracy", record.get("스턴 적중", default_stun_accuracy))), 0, 100)
	stun_resistance = clampi(int(record.get("stun_resistance", record.get("stun_resist", record.get("스턴 내성", default_stun_resistance)))), 0, 100)
	stun_duration = maxf(0.0, float(record.get("stun_duration", record.get("스턴 지속시간", 0.0))))
	var default_silence_resistance: int = 5 + int(floor(float(monster_level) / 10.0))
	silence_accuracy = clampi(int(record.get("silence_accuracy", record.get("침묵 적중", 0))), 0, 100)
	silence_resistance = clampi(int(record.get("silence_resistance", record.get("silence_resist", record.get("침묵 내성", default_silence_resistance)))), 0, 100)
	silence_duration = maxf(0.0, float(record.get("silence_duration", record.get("침묵 지속시간", 0.0))))
	var default_hold_resistance: int = 5 + int(floor(float(monster_level) / 10.0))
	hold_accuracy = clampi(int(record.get("hold_accuracy", record.get("홀드 적중", 0))), 0, 100)
	hold_resistance = clampi(int(record.get("hold_resistance", record.get("hold_resist", record.get("홀드 내성", default_hold_resistance)))), 0, 100)
	hold_duration = maxf(0.0, float(record.get("hold_duration", record.get("홀드 지속시간", 0.0))))
	var default_fear_resistance: int = 5 + int(floor(float(monster_level) / 10.0))
	fear_accuracy = clampi(int(record.get("fear_accuracy", record.get("공포 적중", 0))), 0, 100)
	fear_resistance = clampi(int(record.get("fear_resistance", record.get("fear_resist", record.get("공포 내성", default_fear_resistance)))), 0, 100)
	fear_duration = maxf(0.0, float(record.get("fear_duration", record.get("공포 지속시간", 0.0))))
	var default_poison_resistance: int = 5 + int(floor(float(monster_level) / 10.0))
	poison_accuracy = clampi(int(record.get("poison_accuracy", record.get("독 적중", 0))), 0, 100)
	poison_resistance = clampi(int(record.get("poison_resistance", record.get("poison_resist", record.get("독 내성", default_poison_resistance)))), 0, 100)
	poison_duration = maxf(0.0, float(record.get("poison_duration", record.get("독 지속시간", 0.0))))
	poison_tick_damage = maxi(0, int(record.get("poison_tick_damage", record.get("독 피해", 0))))
	poison_tick_interval = maxf(0.1, float(record.get("poison_tick_interval", record.get("독 주기", 1.0))))
	var default_bleed_resistance: int = 5 + int(floor(float(monster_level) / 10.0))
	bleed_accuracy = clampi(int(record.get("bleed_accuracy", record.get("출혈 적중", 0))), 0, 100)
	bleed_resistance = clampi(int(record.get("bleed_resistance", record.get("bleed_resist", record.get("출혈 내성", default_bleed_resistance)))), 0, 100)
	bleed_duration = maxf(0.0, float(record.get("bleed_duration", record.get("출혈 지속시간", 0.0))))
	bleed_tick_damage = maxi(0, int(record.get("bleed_tick_damage", record.get("출혈 피해", 0))))
	bleed_tick_interval = maxf(0.1, float(record.get("bleed_tick_interval", record.get("출혈 주기", 0.75))))
	attack_type = str(record.get("attack_type", record.get("attackType", record.get("공격타입", "melee")))).to_lower()
	if attack_type != "ranged" and attack_type != "magic":
		attack_type = "melee"
	exp_reward = CURRENT523_KILL_EXPERIENCE.reward(record) if not source_m_original.is_empty() else maxi(10, int(record.get("xp", record.get("exp", record.get("경험치", int(float(source_523_base_max_hp) / 4.0))))))
	gold_reward = int(record.get("gold", 0)) if not source_m_original.is_empty() else maxi(10, int(record.get("gold", record.get("아데나", int(float(source_523_base_max_hp) / 3.0)))))
	grade = str(record.get("grade", record.get("등급", "일반")))
	is_boss = LOOT_DROP.is_boss_record(record)
	field_boss_presentation = false
	drop_items.clear()
	var drop_value: Variant = record.get("drop", [])
	if drop_value is Array:
		for item_value: Variant in drop_value as Array:
			var item_name: String = str(item_value)
			if not item_name.is_empty():
				drop_items.append(item_name)
	move_speed = float(record.get("speed", 70.0 + float(mini(70, int(float(source_523_base_max_hp) / 10.0)))))
	base_move_speed = move_speed
	slow_remaining = 0.0
	slow_multiplier = 1.0
	target_player = player_ref
	world_controller = world_ref
	hp = max_hp # Initial life starts at its effective cap; boundary entry never heals.
	set_meta("patch523_hp_was_enabled",max_hp != source_523_base_max_hp)
	trace.phase("boss_combat")
	source_boss_combat.configure(self,world_controller,record)
	trace.phase("overhead_ui")
	if world_controller is TwilightWorld:
		motion.reduced_motion = bool(world_controller.presentation_settings.get("reduced_motion", false))
	if _source_only_native_visuals:
		sprite.texture = null
		sprite.hide()
	else:
		sprite.show()
		sprite.texture = texture
	sprite.material = null
	if texture != null and not _source_only_native_visuals:
		var size: Vector2 = texture.get_size()
		var largest: float = maxf(size.x, size.y)
		if largest > 1.0:
			var desired: float = 72.0 if largest > 100.0 else 56.0
			var scale_value: float = desired / largest
			sprite.scale = Vector2(scale_value, scale_value)
	name_label.text = monster_name if not source_m_original.is_empty() and str(record.get("source_m_level_origin", "")).begins_with("local_") else "Lv.%d %s" % [monster_level, monster_name]
	apply_original_name_font()
	hp_bar.max_value = max_hp
	hp_bar.value = hp
	# Start with the same distance rule the AI applies every decision tick.
	# Showing every new actor's label until its first AI tick made the first
	# frame on a crowded field (Aden: ~360 actors) stall for tens of seconds
	# while hundreds of offscreen labels were laid out and drawn at once.
	_refresh_overhead_ui()
	_attach_boss_overhead()
	navigation_agent.path_desired_distance = 8.0
	navigation_agent.target_desired_distance = 42.0
	trace.phase("animation")
	_setup_animation(record)
	trace.phase("presentation")
	if not _source_only_native_visuals and (record.has("visual") or is_boss):
		if record.has("visual") and motion.frame_source == null:
			sprite.material = MONSTER_ART.material_for(record.visual,sprite.texture)
		if not is_instance_valid(species_visual):
			species_visual = VISUAL.new()
			species_visual.actor = self
			add_child(species_visual)
		species_visual.visual = record.get("visual", {})
		species_visual.original_source = not preload("res://scripts/animation/visual_manifest.gd").monster_binding(record).is_empty()
		species_visual.special = ai.get("special",{})
		species_visual.warning_active = false
		species_visual.reset_presentation()
		species_visual.show()
		species_visual.update_pose()
	elif is_instance_valid(species_visual): species_visual.hide()
	if is_instance_valid(source_m_view):
		sprite.hide()
		$GroundShadow.hide()
		if is_instance_valid(species_visual): species_visual.hide()
		motion.profile.death_duration = maxf(motion.profile.death_duration, source_m_view.duration("death"))
	_hide_source_only_native_media()
	return true

func _reject_patch523_spawn(reason: String) -> bool:
	source_targeting.clear()
	retire_for_pool()
	dead = true
	hp = 0
	source_m_npc_id = -1
	source_m_original = {}
	loot_source_identity = {}
	set_meta("patch523_spawn_hold", reason)
	set_meta("patch523_spawn_admission", {})
	hide()
	queue_free()
	return false

## A fixed (고정형) actor: its original body declares no walk action
## (current523_source_bank_selection WALK_FROM_IDLE_STATUS: 교만의 왕자 데우스,
## 기르타스, 공허의 기르타스, 제브 레퀴 ...). The original cannot draw it
## walking, so it never leaves its spot: no chase, patrol, return walk, charge,
## blink or knockback. It still turns, attacks in reach, takes damage and dies.
func walkless_body() -> bool:
	return source_m_view is CURRENT523_SOURCE_M_VIEW and str(source_m_view.selection_status.get("core_role_status", "")).contains(CURRENT523_SOURCE_M_VIEW.SELECTION.WALK_FROM_IDLE_STATUS)

func _clear_source_m_view() -> void:
	if is_instance_valid(source_m_view):
		source_m_view.hide()
		source_m_view.queue_free()
	source_m_view = null

func permits_auto_selection() -> bool:
	if source_view_withheld(): return false
	if required_buff523 > 0 and not REQUIRED_BUFF523.held(world_controller, required_buff523): return false
	return source_targeting.is_empty() or (source_targeting.get("IsAutoSelectable") is bool and source_targeting.IsAutoSelectable)

var _source_view_frame: int = -1

func _advance_source_m_view(delta: float) -> void:
	if is_instance_valid(source_m_view):
		var view_started: int = FRAME_HITCH.now()
		if is_boss and source_m_view is CURRENT523_SOURCE_M_VIEW: source_m_view.boss = true
		source_m_view.advance(delta, animation_state, motion.facing8, motion.sequence, motion.active, dead)
		FRAME_HITCH.detail("monster.view", view_started)
	_hide_source_only_native_media()

## A live source-only actor that should show its original body but has none:
## no view (its admission-time configuration failed) or a 523 view that hid
## itself after a frame failure.
func source_view_missing() -> bool:
	if dead or _source_view_inputs.is_empty(): return false
	if not is_instance_valid(source_m_view): return true
	return source_m_view is CURRENT523_SOURCE_M_VIEW and not source_m_view.visible

## Its body cannot be drawn although an original pack is installed (a damaged
## file, or a cooked file without the asked action): the player cannot see it,
## so it neither strikes nor is picked by auto hunt until the body is back.
## Without a pack no body is expected and every monster acts as before.
func source_view_withheld() -> bool:
	if not source_view_missing(): return false
	if _source_view_expected < 0:
		var record: Variant = _source_view_inputs[0]
		_source_view_expected = 1 if record is Dictionary and CURRENT523_SOURCE_M_VIEW.SELECTION.SOURCE.options(record).get("ok", false) else 0
	return _source_view_expected == 1

func _tick_source_view_recovery(delta: float) -> void:
	if _source_view_retry_attempts >= SOURCE_VIEW_RETRY_SECONDS.size():
		# Every attempt failed: the field takes it away and tries a new one later.
		if source_view_withheld() and is_instance_valid(world_controller):
			var population: Variant = world_controller.get("field_population")
			if population is FieldPopulation: population.put_away(self)
		return
	_source_view_retry_clock += maxf(delta, 0.0)
	if _source_view_retry_clock < SOURCE_VIEW_RETRY_SECONDS[_source_view_retry_attempts]: return
	_source_view_retry_clock = 0.0
	retry_source_view()

func source_view_inputs() -> Array:
	return _source_view_inputs

## Configures the actor's original body again from the inputs it was admitted
## with (same record, same admission: no new binding, stats or placement).
func retry_source_view() -> bool:
	if _source_view_inputs.size() != 2: return false
	_source_view_retry_attempts += 1
	var previous_status: Dictionary = source_m_view.selection_status.duplicate(true) if source_m_view is CURRENT523_SOURCE_M_VIEW else get_meta("current523_source_bank_selection", {})
	var view := CURRENT523_SOURCE_M_VIEW.new()
	var started: int = FRAME_HITCH.now()
	var ok: bool = view.configure_admitted(_source_view_inputs[0], _source_view_inputs[1])
	FRAME_HITCH.detail("monster.view_recovery", started)
	var status: Dictionary = view.selection_status.duplicate(true)
	if not ok:
		view.free()
		set_meta("current523_source_view_recovery", {"state":"failed", "attempts":_source_view_retry_attempts, "status":str(status.get("status", "")), "reason":str(status.get("reason", "")), "previous_reason":str(previous_status.get("reason", ""))})
		FRAME_HITCH.count("monster.view_recovery_failed")
		if _source_view_retry_attempts == 1: push_warning("Source body view unavailable for NPC %d: %s" % [source_m_npc_id, str(status.get("reason", status.get("status", "")))])
		return false
	view.follow_field_motion(world_controller.get("field_map") if is_instance_valid(world_controller) else null)
	_clear_source_m_view()
	source_m_view = view
	add_child(source_m_view)
	if walkless_body(): source_host_stationary = true
	set_meta("current523_source_bank_selection", status)
	set_meta("current523_source_view_recovery", {"state":"recovered", "attempts":_source_view_retry_attempts, "previous_reason":str(previous_status.get("reason", ""))})
	if has_meta("current523_source_only_visual"):
		var only: Dictionary = get_meta("current523_source_only_visual")
		only["state"] = "current_source_view_selected"
		only["selection"] = status.duplicate(true)
		set_meta("current523_source_only_visual", only)
	_source_view_retry_attempts = 0
	_source_view_retry_clock = 0.0
	_source_view_frame = -1
	FRAME_HITCH.count("monster.view_recovered")
	return true

func _hide_source_only_native_media() -> void:
	if not _source_only_native_visuals: return
	# These are the historical Sprite/species owners, not the current source view.
	# They stay as they are from step to step: write only what came back.
	if motion.frame_source != null: motion.frame_source = null
	if sprite.texture != null: sprite.texture = null
	if sprite.material != null: sprite.material = null
	if sprite.visible: sprite.hide()
	if is_instance_valid(species_visual) and species_visual.visible: species_visual.hide()
	if not is_instance_valid(_ground_shadow): _ground_shadow = get_node_or_null("GroundShadow")
	if _ground_shadow != null and _ground_shadow.visible: _ground_shadow.hide()

var _ground_shadow: Node = null

## The historical sprite follows the motion pose. An actor drawn by its original
## 523 body keeps that sprite empty and hidden: only the pose's own state moves.
func _pose_sprite() -> void:
	if _source_only_native_visuals and motion.frame_source == null and sprite.texture == null and not sprite.visible: motion.sample_hidden()
	else: motion.apply(sprite, animation_base_scale)

## Nothing holds, stuns, frightens, petrifies or freezes this monster. false
## only means "ask each of them".
func _uncontrolled() -> bool:
	return stun_remaining <= 0.0 and hold_remaining <= 0.0 and fear_remaining <= 0.0 and _source_petrification_origin.is_empty() \
		and EQUIPMENT523_INVOKE_DEBUFF._active.is_empty() and not custom_frozen()

func custom_frozen() -> bool:
	return is_instance_valid(world_controller) and world_controller.get("halphas_star")!=null and world_controller.halphas_star.combat.frozen(self)

const OFFSCREEN_DECISION_INTERVAL: float = .4

func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED and auto_area_tracker != null:
		auto_area_tracker.queue_position_update(self)

func _physics_process(delta: float) -> void:
	if FRAME_HITCH._trail_until_msec != 0: FRAME_HITCH.trail("monster.begin %s %d" % [monster_name, source_m_npc_id])
	var hitch_started: int = FRAME_HITCH.now()
	var hitch_nested: int = FRAME_HITCH.nested()
	_physics_step(delta)
	FRAME_HITCH.add_self("monsters", hitch_started, hitch_nested)

func _physics_step(delta: float) -> void:
	var pre_started: int = FRAME_HITCH.now()
	var source523 = _patch523_service()
	if source523 != null and not dead: source523.extensions.remaining.sync_actor(self)
	if not dead:
		var effective_hp: int=max_hp
		if hp_bar.max_value!=effective_hp:
			hp=mini(hp,effective_hp)
			hp_bar.max_value=effective_hp;hp_bar.value=hp
	# Most monsters carry none of these: ask before calling.
	if reveal_lock523 != 0.0: tick_reveal523(delta)
	if not source_option_debuffs.is_empty(): advance_source_option_debuffs(delta)
	if not patch523_weapon_bleed.is_empty(): preload("res://scripts/loot/patch523_weapon_bleed.gd").tick(self,delta)
	source_boss_combat.tick(delta)
	# Only bosses own warning/release lifetimes; normal actors have no such clock.
	if is_boss and is_instance_valid(species_visual): species_visual.tick(delta)
	FRAME_HITCH.detail("monster.pre", pre_started)
	if dead:
		if visual_parked: restore_visual()
		velocity = Vector2.ZERO
		motion.advance(delta, Vector2.ZERO)
		_pose_sprite()
		animation_state = motion.state
		_advance_source_m_view(delta)
		if is_instance_valid(species_visual):
			species_visual.warning_active = false
			if not _source_only_native_visuals: species_visual.update_pose()
		if motion.death_clock >= maxf(1.0, motion.profile.death_duration + .45):
			if world_controller.has_method("recycle_monster") and world_controller.recycle_monster(self): return
			queue_free()
		return
	var previous: Vector2 = global_position
	decision_elapsed += delta
	var on_screen: bool = get_viewport_rect().grow(160).has_point(get_global_transform_with_canvas().origin)
	# Off-screen actors that are only roaming re-decide at 2.5 Hz (was 5 Hz;
	# they are not drawn, movement along the chosen path still advances every
	# step); anything engaged, returning, casting, status-affected or a boss
	# keeps 30 Hz.
	var decision_interval: float = .032
	if not on_screen and not is_boss and not motion.active and aggro_remaining <= 0.0 and not returning_home \
			and (_uncontrolled() or (not is_stunned() and not is_held() and not is_feared())) and poison_remaining <= 0.0 and bleed_remaining <= 0.0:
		decision_interval = OFFSCREEN_DECISION_INTERVAL
	if ai.is_empty() or decision_elapsed>=decision_interval:
		var ai_started: int = FRAME_HITCH.now()
		_tick_ai(decision_elapsed)
		FRAME_HITCH.detail("monster.ai", ai_started)
		decision_elapsed = 0.
	elif not motion.active and (_uncontrolled() or (not is_stunned() and not is_held() and not custom_frozen())):
		# Decisions/status clocks run at 30 Hz. Movement, facing, animation and
		# strike markers still advance every physics frame at the engine cadence.
		_move_on_map()
	if not _uncontrolled() and (is_stunned() or is_feared() or custom_frozen()): motion.cancel_attack()
	var motion_started: int = FRAME_HITCH.now()
	motion.advance(delta, (global_position - previous) / maxf(delta, 0.001))
	FRAME_HITCH.detail("monster.motion", motion_started)
	if is_instance_valid(species_visual) and species_visual.warning_active:
		species_visual.warning_progress = clampf(motion.attack_elapsed / maxf(.01, motion.attack_duration * motion.attack_hit_ratio), 0.0, 1.0)
	# Boss warning geometry keeps ticking even at the camera fringe.
	# Resolve its authored eight-direction pose too, or a previously sampled
	# frame can persist across a live telegraph (notably NW). Ordinary remote
	# mobs retain their previous offscreen animation budget.
	var boss_telegraph: bool = is_boss and is_instance_valid(species_visual) and species_visual.warning_active
	var drawn: bool = boss_telegraph or on_screen or get_viewport_rect().grow(160).has_point(get_global_transform_with_canvas().origin)
	if drawn:
		var anim_started: int = FRAME_HITCH.now()
		_pose_sprite()
		if is_instance_valid(species_visual): species_visual.update_pose()
		FRAME_HITCH.detail("monster.anim", anim_started)
	animation_state = motion.state
	if not motion.active and velocity.length_squared() > 1.0:
		animation_state = "patrol" if velocity.length() < move_speed * 0.7 else "chase"
	if drawn and source_view_missing(): _tick_source_view_recovery(delta)
	# Like motion.apply above, the 523 source view only draws on/near screen:
	# every layer re-textures and re-checks its SP2 member each frame. Its
	# events only spawn visual overlays. Skipped time is handed over when the
	# actor comes back into view, so its clock is where it would have been.
	if drawn or not is_instance_valid(source_m_view):
		# Drawn once per rendered frame: a slow frame runs several physics
		# steps, and each re-advanced every layer (2026-11-16 523.530:
		# monster.view 378 ms x 70 calls per second at 4 fps). The time of the
		# later steps is handed to the next frame's advance, like off-screen
		# time above. Direct calls outside the engine's physics step (tools,
		# tests) advance every time.
		var frame: int = Engine.get_process_frames()
		if frame != _source_view_frame or not Engine.is_in_physics_frame() or not is_instance_valid(source_m_view):
			_source_view_frame = frame
			_advance_source_m_view(delta + source_view_skipped)
			source_view_skipped = 0.0
		else:
			source_view_skipped = minf(source_view_skipped + delta, SOURCE_VIEW_SKIP_CAP)
	else:
		source_view_skipped = minf(source_view_skipped + delta, SOURCE_VIEW_SKIP_CAP)
		_hide_source_only_native_media()

func _tick_ai(delta: float) -> void:
	if dead or not is_instance_valid(target_player):
		velocity = Vector2.ZERO
		return
	# Each clock is asked at its own turn: poison can kill, a tick can add another.
	if stun_remaining != 0.0 or sleep_remaining != 0.0: _tick_stun(delta)
	if silence_remaining != 0.0: _tick_silence(delta)
	if hold_remaining != 0.0: _tick_hold(delta)
	if fear_remaining != 0.0: _tick_fear(delta)
	if poison_remaining > 0.0: _tick_poison(delta)
	if bleed_remaining > 0.0: _tick_bleed(delta)
	if slow_remaining > 0.0: _tick_slow(delta)
	if dead: velocity = Vector2.ZERO; return
	if source_action_contract_required and (not source_boss_combat.active() or not is_instance_valid(source_m_view)):
		# An explicit native action actor must never fall back to a host basic
		# attack if its private combat table/view is absent or rejected.
		velocity = Vector2.ZERO
		motion.cancel_attack()
		return
	attack_cooldown = maxf(0.,attack_cooldown-delta)
	repath_cooldown = maxf(0.,repath_cooldown-delta)
	aggro_remaining = maxf(0.,aggro_remaining-delta)
	social_alert_cooldown = maxf(0.0, social_alert_cooldown-delta)
	special_cooldown = maxf(0.,special_cooldown-delta)
	blink_cooldown = maxf(0.,blink_cooldown-delta)
	sight_clock = maxf(0.,sight_clock-delta)
	home_blocked_remaining = maxf(0.,home_blocked_remaining-delta)
	foe_blocked_remaining = maxf(0.,foe_blocked_remaining-delta)
	_missing_wait = maxf(0.,_missing_wait-delta)
	if source_view_withheld():
		# Clocks above keep running: it strikes at once when its body is back.
		motion.cancel_attack()
		if is_instance_valid(species_visual): species_visual.warning_active = false
		velocity = Vector2.ZERO
		return
	if _boss_foes != null: _boss_foes.tick(self,delta)
	if taunt_remaining > 0.0: taunt_remaining = maxf(0.0, taunt_remaining - delta)
	elif ai_user_foe != null and _tick_ai_user_foe(delta): return
	var distance: float = global_position.distance_to(target_player.global_position)
	var enrage_value: Variant = ai.get("enrage", {})
	var enrage_settings: Dictionary = enrage_value as Dictionary if enrage_value is Dictionary else {}
	# Only a boss can enrage: an ordinary monster skips the effective-max-HP
	# lookup (growth delta + 523 extension) on every AI tick.
	var next_enraged: bool = AI_POLICY.should_enrage(is_boss, hp, max_hp if is_boss else 0, enrage_settings)
	if next_enraged and not enraged:
		show_status_text("ENRAGE")
	enraged = next_enraged
	_refresh_overhead_ui(distance)
	if cell_reach > 0.0: distance = _target_distance()
	if not _uncontrolled() and (is_stunned() or is_feared() or custom_frozen()):
		motion.cancel_attack()
		if is_instance_valid(species_visual): species_visual.warning_active = false
		velocity = _fear_velocity() if is_feared() and not is_held() and not custom_frozen() and not source_option_petrified() else Vector2.ZERO
		path = PackedVector2Array(); path_index = 0
		_move_on_map()
		return
	var field_active: bool = world_controller.field_map!=null
	# CannotSee is an observer-local visibility flag. Reuse the host's existing
	# concealed-target policy; no invented source sight radius or stun duration.
	var concealed: bool = source_option_cannot_see() or (world_controller.has_method("is_player_concealed") and world_controller.is_player_concealed())
	var safe: bool = field_active and world_controller.field_map.is_safe(target_player.global_position)
	# No way home was found a moment ago: fight on here instead of standing.
	var leash: float = float(ai.get("leash_distance",1050.)) if home_blocked_remaining <= 0. else INF
	var home_distance: float = global_position.distance_to(home_position)
	# Once a monster disengages, finish walking home before re-acquiring its
	# target. This prevents infinite pursuit/re-aggro loops at the leash edge.
	if field_active and AI_POLICY.should_keep_returning(returning_home,home_distance):
		motion.cancel_attack()
		if is_instance_valid(species_visual): species_visual.warning_active = false
		_walk_home(delta)
		return
	if returning_home:
		returning_home = false
		aggro_remaining = 0.0
	var disengage: bool = AI_POLICY.should_disengage(field_active,safe,concealed,
		home_distance,target_player.global_position.distance_to(home_position),
		distance,aggro_remaining,float(ai.get("aggro_radius",550.)),leash)
	if disengage:
		motion.cancel_attack()
		if is_instance_valid(species_visual): species_visual.warning_active = false
		aggro_remaining = 0.
		if not returning_home: repath_cooldown = 0.
		returning_home = true
		if home_distance > AI_POLICY.RETURN_RADIUS:
			_walk_home(delta)
		else:
			returning_home = false
			velocity = Vector2.ZERO
		return
	if concealed:
		_stop_chasing_concealed_player()
		return
	var provoked: bool = aggro_remaining>0. or ((bool(ai.get("aggressive",true)) or awakened_land523 and source_m_npc_id>=0) and distance<=float(ai.get("aggro_radius",550.)) and not _hidden_by_card())
	if field_active and not provoked:
		motion.cancel_attack()
		_roam_field(delta)
		return
	if provoked: aggro_remaining = maxf(aggro_remaining,2.)
	var kind: String = current_attack_type()
	var attack_range: float = current_attack_range()
	var source523 = _patch523_service()
	var original_attacks: bool = source523 != null and source523.owns_actor(self)
	if original_attacks:
		var row_reach: float = source523.reach(self,distance)
		if row_reach > 0.0: attack_range = row_reach
	if motion.active:
		# A moving melee target can invalidate the windup and trigger pursuit;
		# an already released projectile remains independent of this pose.
		if kind=="melee" and not motion.released and special_sequence!=motion.sequence and distance>attack_range*1.35:
			motion.cancel_attack()
			repath_cooldown = 0.
		else:
			velocity = Vector2.ZERO
			return
	if sight_clock<=0.:
		sight_clock = .12+float(get_instance_id()%5)*.008
		sight_cached = world_controller._has_line_of_sight_world(global_position,target_player.global_position) if distance<=maxf(attack_range,620. if is_boss else attack_range) else false
	var sight: bool = sight_cached and distance<=maxf(attack_range,620. if is_boss else attack_range)
	# 어쌔신 82731: for 2 s nothing new is begun at the player; the pursuit goes on.
	var skills: Variant = world_controller.get("original_skills")
	var untargetable: Variant = skills.get("untargetable") if skills is Object else null
	if untargetable is float and untargetable > 0.0:
		if (distance > attack_range or not sight) and not is_held() and not source_host_stationary: _chase_player(delta)
		else: velocity = Vector2.ZERO
		return
	if original_attacks:
		if source523.try_begin(self,sight):
			if _boss_foes != null: _boss_foes.attacked(null,int(last_attack_row.get("change_target",0)))
			return
		# Never turn an unhandled heal/summon/plate into the generic damage or
		# authored special attack. Existing movement/safe/leash logic remains.
		# In reach behind a corner is not a place to stand: no strike starts
		# without sight, so keep walking the route until the target is seen.
		if (distance > attack_range or not sight) and not is_held(): _chase_player(delta)
		else: velocity = Vector2.ZERO
		return
	if source_boss_combat.try_begin(sight): return
	if source_action_contract_required:
		# All strikes for this adoption belong to the native action controller.
		# Preserve the existing host pursuit/hold range, without a second
		# legacy special/basic-attack path during its cooldown or rejection.
		velocity = Vector2.ZERO
		if not source_host_stationary and not is_held() and (distance > attack_range or not sight) and distance <= float(ai.get("aggro_radius",760.))*1.7:
			_chase_player(delta)
		return
	if is_boss and ai.has("special") and special_cooldown<=0. and distance<=620. and sight and not is_silenced():
		_begin_special()
		return
	if bool(ai.get("blink",false)) and distance<105. and blink_cooldown<=0. and not is_held() and not source_host_stationary:
		blink_cooldown = 8.
		var goal: Vector2 = target_player.global_position+target_player.global_position.direction_to(global_position)*190.
		if field_active and _patrol_allows(goal) and world_controller.field_map.walkable(goal) and world_controller.field_map.point_clear(goal) and not world_controller.field_map.is_safe(goal):
			global_position = goal
			repath_cooldown = 0.
			if world_controller.combat_vfx!=null: world_controller.combat_vfx.ring(global_position,40.,Color(.7,.4,1.))
	var retreat: float = float(ai.get("retreat_distance",0))
	if kind in ["ranged","magic"] and distance<retreat and not is_held() and field_active:
		var goal: Vector2 = global_position+target_player.global_position.direction_to(global_position)*72.
		if world_controller.field_map.walkable(goal) and world_controller.field_map.point_clear(goal):
			_move_toward(goal,delta,.85)
			return
	if distance<=attack_range and sight:
		velocity = Vector2.ZERO
		if attack_cooldown<=0.:
			var source_speed: float=attack_speed_factor()
			attack_cooldown = AI_POLICY.attack_interval(attack_interval, enraged)/source_speed
			var style: String = motion.profile.motion_style if kind=="melee" else ("magic" if kind=="magic" else "bow")
			motion.begin_attack(minf(.68,attack_interval*.75)/source_speed,target_player.global_position-global_position,style,motion.profile.marker_for(style))
			committed_attack_type = "ranged" if kind=="melee" and _source_bow_ammo_sprite>0 else kind
		return
	if is_held():
		velocity = Vector2.ZERO
		path = PackedVector2Array(); path_index = 0
		return
	if distance>float(ai.get("aggro_radius",760.))*1.7:
		velocity = Vector2.ZERO
		return
	_chase_player(delta)

## TWILIGHT AI 유저(docs/ai_users.md): 이 몬스터를 공격한 AI 유저에게 반격합니다.
## 플레이어 대상 AI·보상 경로는 바뀌지 않으며, 반격 대상이 사라지거나 멀어지면
## 기존 판단으로 돌아갑니다.
var ai_user_foe: Node = null
## An AI user's hit was the first of this life (매너 모드).
var ai_user_first: bool = false
var _ai_user_strike_sequence: int = -1
const BOSS_FOES = preload("res://scripts/monsters/boss_foes.gd")
## Who struck this boss lately and whom it turned to; null for other monsters.
var _boss_foes: BOSS_FOES = null
const AI_USER_FOE_DROP_DISTANCE: float = 900.0

## An AI user's hit: an ordinary monster answers them at once, a boss by
## boss_foes.gd.
func struck_by_ai_user(user: Node) -> void:
	if damage_hit_count == 0: ai_user_first = true
	if shows_boss_marker(): _note_boss_hit(user)
	else: ai_user_foe = user

func _note_boss_hit(by: Node) -> void:
	if _boss_foes == null: _boss_foes = BOSS_FOES.new()
	_boss_foes.note(self,by)

## ChangeTarget of the original row this strike at an AI user would have been.
## Their damage stays the game's own; only the number is read.
func _ai_strike_change_target(distance: float) -> int:
	if _boss_foes == null or _boss_foes.hits.size() < 2: return 0
	var source523 = _patch523_service()
	if source523 == null or not source523.owns_actor(self): return 0
	var row: Dictionary = source523.next_row(self,distance)
	source523.choices.erase(get_instance_id())
	return int(row.get("change_target",0))

func _tick_ai_user_foe(delta: float) -> bool:
	if not is_instance_valid(ai_user_foe) or ai_user_foe.dead or source_action_contract_required \
			or global_position.distance_to(ai_user_foe.global_position) > AI_USER_FOE_DROP_DISTANCE:
		ai_user_foe = null
		return false
	# No way to that AI user was found a moment ago: act on the player.
	if foe_blocked_remaining > 0.0: return false
	if is_stunned() or is_feared() or custom_frozen() or source_option_cannot_see(): return false
	var goal: Vector2 = ai_user_foe.global_position
	if motion.active:
		velocity = Vector2.ZERO
		return true
	if global_position.distance_to(goal) <= current_attack_range():
		velocity = Vector2.ZERO
		if attack_cooldown <= 0.0:
			attack_cooldown = AI_POLICY.attack_interval(attack_interval, enraged)
			var kind: String = current_attack_type()
			var style: String = motion.profile.motion_style if kind=="melee" else ("magic" if kind=="magic" else "bow")
			_ai_user_strike_sequence = motion.begin_attack(minf(.68,attack_interval*.75),goal-global_position,style,motion.profile.marker_for(style))
			if _boss_foes != null: _boss_foes.attacked(ai_user_foe,_ai_strike_change_target(global_position.distance_to(goal)))
		return true
	# A fixed (고정형) body cannot walk to a foe out of its reach: it goes on
	# with the player instead of standing idle beside them.
	if source_host_stationary: return false
	if is_held():
		velocity = Vector2.ZERO
		return true
	route_failed = false # Not a miss left by another walk (a step back, an AI user).
	_nearest_allowed = not shows_boss_marker()
	_move_toward(goal,delta)
	_nearest_allowed = false
	if not route_failed: return true
	route_failed = false
	foe_blocked_remaining = ROUTE_BLOCKED_SECONDS
	return false

const OVERHEAD_UI_DISTANCE: float = 520.0

func shows_boss_marker() -> bool:
	return is_boss or field_boss_presentation

## Original undead mark, size and resistances of an actor whose host names its
## NpcClass after setup (혈맹 레이드, 오림 던전). Call before apply_hunt_balance.
func adopt_declared_npc(npc_id: int) -> void:
	var traits: Dictionary = TRAITS523.declared(npc_id)
	if traits.is_empty(): return
	undead = undead or bool(traits.undead)
	set_meta("size_class", traits.size_class)
	element_resistance.merge(traits.element, true)
	for field: String in traits.status:
		if field in self: set(field, traits.status[field])
	for kind: String in traits.immune:
		if not status_immunities.has(kind): status_immunities.append(kind)

func set_hp_share(share: float) -> void:
	hp_share = share
	hp = mini(hp, max_hp)
	hp_bar.max_value = max_hp
	hp_bar.value = hp

func apply_hunt_balance() -> void:
	if _hunt_scaled: return
	_hunt_scaled = true
	_hunt_boss = shows_boss_marker()
	# 턴 언데드 never kills a boss at once (skill turn_boss_factor 0). That rule
	# reads is_boss, which a field boss of the original spawn rows does not set.
	if _hunt_boss and undead and not status_immunities.has("turnUndead"): status_immunities.append("turnUndead")
	# Accuracy defaults were derived from the original power in setup.
	if local_power: attack_power *= LOCAL_POWER
	if _hunt_boss:
		hp = mini(hp, max_hp)
		hp_bar.max_value = max_hp
		hp_bar.value = hp
	elif local_power:
		melee_accuracy *= 2
		ranged_accuracy *= 2
		magic_accuracy *= 2

## The hunt adjustment's x2 on damage and accuracy. Since 2026-12-24 ("몬스터 공격력
## 원본대로해") a monster has neither; only a host whose foes
## are balanced by the game itself (혈맹 레이드, 켄트 공성 근위병, a boss's
## summoned helpers) sets local_power and keeps the former result.
const LOCAL_POWER: int = 2
var local_power: bool = false
## The compiled original NpcAttack row of the last attack begun on the player
## (npc_attack_rows523.gd: "id", "change_target", ...); {} before the first one.
## A strike on an AI user picks no row and leaves this as it is.
var last_attack_row: Dictionary = {}

# Physical NpcAttack dice replace attack_power; never scale both inputs.
func hunt_physical_roll(amount: int) -> int:
	return amount * LOCAL_POWER if _hunt_scaled and local_power else amount

## The strike on an AI user, as before that decision.
func ai_user_power() -> int:
	return attack_power * LOCAL_POWER if _hunt_scaled and not local_power else attack_power

## The monster's attack speed from its own haste and from the player's debuffs.
func attack_speed_factor() -> float:
	var settings: Dictionary = world_controller.PATCH523_ENHANCE.policy()
	var factor: float = 1.0+source_equipment_modifier("source_attack_speed_pct")/100.0
	var service523 = _patch523_service()
	if service523 != null: factor *= service523.extensions.speed_factor(self,"AttackSpeedBonus")
	return clampf(factor,float(settings.get("source_buff_attack_speed_factor_min",.05)),float(settings.get("source_buff_attack_speed_factor_max",5)))

func hunt_base_experience() -> int:
	return exp_reward * 2 if _hunt_scaled and not _hunt_boss else exp_reward

## Boss drop rolls (2026-12-07 user decision "보스는 보스 드랍으로 처리"): a
## boss record or a field-boss spawn (mode "boss" slot: [필드보스 rows and the
## fixed bosses of current523_source_spawns.STATIONARY_BOSSES) rolls its drop
## rows with the boss chances (loot_drop BOSS_* rates, 3 equipment rolls).
## Boss AI stays keyed by is_boss only.
func rolls_boss_drops() -> bool:
	return is_boss or field_boss_presentation

## Name and HP bar are only shown for actors near the player.
## The original 523 boss mark (UIBossNpcClass -> NameCardLayout_BossMonster)
## centred on top of the name label; it shows and hides with the label.
func _release_boss_overhead() -> void:
	var old: Node2D = name_label.get_node_or_null("SourceBossOverhead") as Node2D
	if old == null: return
	name_label.remove_child(old)
	if not (is_instance_valid(world_controller) and world_controller.has_method("return_boss_overhead") and world_controller.return_boss_overhead(old)): old.queue_free()

func _attach_boss_overhead(npc_class_id: int = -1) -> void:
	_release_boss_overhead()
	var original_id: int = npc_class_id if npc_class_id >= 0 else source_m_npc_id
	if not shows_boss_marker() or original_id < 0 or not is_instance_valid(world_controller) or not world_controller.has_method("original_boss_overhead"): return
	var mark: Variant = world_controller.original_boss_overhead(original_id)
	if not mark is Node2D: return
	(mark as Node2D).position = Vector2(name_label.size.x * 0.5, 0.0)
	name_label.add_child(mark)

## 설정 > 픽업 셀렉터 사용: the name shows while a finger holds the target. On
## release a name that was already shown (also one a siege object forces on) is
## left to the distance rule.
var name_held: bool = false
var _named_before: bool = false
func set_name_held(held: bool) -> void:
	if held == name_held or dead or not is_instance_valid(name_label): return
	name_held = held
	if held:
		_named_before = name_label.visible
		if not _named_before: _refresh_overhead_ui()
	elif not _named_before: name_label.hide()

func _refresh_overhead_ui(distance: float = -1.0) -> void:
	if distance < 0.0:
		distance = global_position.distance_to(target_player.global_position) if is_instance_valid(target_player) else INF
	var near: bool = distance <= OVERHEAD_UI_DISTANCE
	var named: bool = near or name_held
	if is_instance_valid(world_controller):
		var source_hidden: bool = has_meta("source_invisible") or has_meta("source_camouflaged")
		if world_controller.has_method("equipment523_actor_invisible"): source_hidden = source_hidden or world_controller.equipment523_actor_invisible(self)
		if source_hidden and world_controller.has_method("equipment523_can_detect"):
			var detected: bool = world_controller.equipment523_can_detect(self)
			near = near and detected
			named = named and detected
		if has_meta("source_doppel_name") and world_controller.has_method("equipment523_target_name"):
			var caption: String = world_controller.equipment523_target_name(self)
			if name_label.text.begins_with("Lv."): caption = "Lv.%d %s" % [monster_level,caption]
			if name_label.text != caption: name_label.text = caption
	if named and not overhead_head_measured: _measure_overhead_head()
	if name_label.visible != named: name_label.visible = named
	if hp_bar.visible != near: hp_bar.visible = near

## A* searches of all monsters share a per-physics-step budget. On the 523
## Aden field a search toward an unreachable target expands up to the field's
## search limit in GDScript; a crowd repathing in the same step measured
## 240-476 ms "몬스터" steps. Past the budget a monster keeps its path and
## searches on the next step (the first search of a step always runs).
const PATH_SEARCH_BUDGET_USEC: int = 4000
## A chase search expands at most this many cells (the 523 Aden field's own
## limit is 8192: one unreachable target cost 100-170 ms in GDScript). A chase
## target this far around obstacles is past the leash anyway.
const PATH_SEARCH_NODES: int = 1024
static var _path_budget_frame: int = -1
## 각성의 가루 runs in this Land (original_item_uses523.tick): every monster of
## it attacks first (NpcTendencyToAggressiveByLand).
static var awakened_land523: bool = false
static var _path_budget_spent: int = 0

static func _path_budget_open() -> bool:
	var frame: int = Engine.get_physics_frames()
	if frame != _path_budget_frame:
		_path_budget_frame = frame
		_path_budget_spent = 0
	return _path_budget_spent < PATH_SEARCH_BUDGET_USEC

## A route past PATH_SEARCH_NODES. Around the walls of a tower floor or the
## 용의 계곡 the bounded search came back empty every 0.65 s and the actor stood
## there, neither walking nor striking, however long it was hit (user report
## 2026-12-23 "보스들 가끔 가만히 멈춰"). A boss now carries that search on over
## several physics steps (hunt_path_step, the field's own 8192 cell limit) in
## place of repeating the failed one; `route_failed` says that no route exists,
## and each caller then does something else than stand.
const LONG_SEARCH_STEP_GAP: int = 4
const LONG_SEARCH_RETRY_SECONDS: float = 2.0
const LONG_START_SLACK: float = 8.0
const LONG_GOAL_SLACK: float = 240.0
const ROUTE_BLOCKED_SECONDS: float = 10.0
## The same failed search is not repeated for this long unless its goal moved a
## few cells: a crowd behind a wall spent ~300 ms per second of search on it.
## The straight line to the goal is still tried every 0.65 s.
const MISSING_RETRY_SECONDS: float = 3.0
const MISSING_GOAL_SLACK: float = 72.0
## An ordinary monster whose bounded search fails walks to the reached cell
## nearest its goal and searches on from there; it used to stand where it was.
## Only a cell this many cells nearer counts, so every such walk ends nearer the
## same goal and in a dead end it stands still instead of pacing to and fro.
const NEAREST_GAIN_CELLS: int = 3
const NEAREST_ROUTE = preload("res://scripts/monsters/nearest_route.gd")
## A route is walked on while its goal stays put. Searched again every 0.65 s it
## began at the middle of the actor's own cell, a step of up to 16 px back at
## every corner, and cost a search each time.
const ROUTE_GOAL_SLACK: float = 24.0
static var _long_search_frame: int = -LONG_SEARCH_STEP_GAP
var route_failed: bool = false
var home_blocked_remaining: float = 0.0
var foe_blocked_remaining: float = 0.0
var _missing_wait: float = 0.0
var _missing_goal: Vector2 = Vector2.INF
var _route_goal: Vector2 = Vector2.INF
var _long_search: Dictionary = {}
var _long_route: bool = false
var _nearest_allowed: bool = false
var _nearest_walk: bool = false
var _nearest_cells: Array[Vector2i] = []

func _forget_routes() -> void:
	route_failed = false
	home_blocked_remaining = 0.0
	foe_blocked_remaining = 0.0
	_missing_wait = 0.0
	_long_search = {}
	_long_route = false
	_nearest_walk = false
	_route_goal = Vector2.INF

func _walk_home(delta: float) -> void:
	route_failed = false # Not a miss left by another walk (a step back, an AI user).
	_nearest_allowed = not shows_boss_marker()
	_move_toward(home_position,delta,.8)
	_nearest_allowed = false
	if not route_failed: return
	route_failed = false
	returning_home = false
	home_blocked_remaining = ROUTE_BLOCKED_SECONDS

## An ordinary monster keeps waiting for a way to the player, as before; a boss
## whose full search found none ends the fight and goes home.
func _chase_player(delta: float) -> void:
	route_failed = false # Not a miss left by another walk (a step back, an AI user).
	_nearest_allowed = not shows_boss_marker()
	_move_toward(target_player.global_position,delta)
	_nearest_allowed = false
	if not route_failed: return
	route_failed = false
	if not shows_boss_marker() or world_controller.field_map == null: return
	if global_position.distance_to(home_position) <= AI_POLICY.RETURN_RADIUS: return
	aggro_remaining = 0.
	returning_home = true
	repath_cooldown = 0.

## The bounded search found nothing.
func _on_route_missing(goal: Vector2) -> void:
	# Still on an earlier long route: walk it to its end.
	if _long_route and path_index < path.size():
		repath_cooldown = LONG_SEARCH_RETRY_SECONDS
		return
	path = PackedVector2Array()
	path_index = 0
	_long_route = false
	_nearest_walk = false
	_route_goal = Vector2.INF
	if _walk_to_nearest(goal): return
	var field: Object = world_controller.field_map
	if shows_boss_marker() and field != null and field.has_method("hunt_path_step"):
		_long_search = {"from":global_position,"to":goal,"work":{}}
		repath_cooldown = 0.
	else:
		route_failed = true
		_missing_wait = MISSING_RETRY_SECONDS
		_missing_goal = goal

func _walk_to_nearest(goal: Vector2) -> bool:
	var field: Object = world_controller.field_map
	var cells: Array[Vector2i] = _nearest_cells
	if not _nearest_allowed or not field is OriginalPlayableField or cells.size() < 2: return false
	var target: Vector2i = field.world_to_cell(goal)
	if NEAREST_ROUTE.left(cells[0],target) - NEAREST_ROUTE.left(cells[-1],target) < NEAREST_GAIN_CELLS: return false
	for cell: Vector2i in cells: path.append(field.cell_to_world(cell))
	if field.line_clear(global_position,path[1]): path.remove_at(0)
	_nearest_walk = true
	_missing_goal = goal
	return true

func _advance_long_search(goal: Vector2) -> void:
	var frame: int = Engine.get_physics_frames()
	if frame >= _long_search_frame and frame - _long_search_frame < LONG_SEARCH_STEP_GAP: return
	if not _path_budget_open(): return
	_long_search_frame = frame
	if global_position.distance_to(_long_search.from) > LONG_START_SLACK or goal.distance_to(_long_search.to) > LONG_GOAL_SLACK:
		_long_search = {"from":global_position,"to":goal,"work":{}}
	var started: int = FRAME_HITCH.now()
	var step: Dictionary = world_controller.field_map.hunt_path_step(_long_search.from,_long_search.to,_long_search.work)
	_path_budget_spent += FRAME_HITCH.now() - started
	FRAME_HITCH.detail("monster.path_long", started)
	if bool(step.get("pending",false)):
		_long_search.work = step.work
		return
	_long_search = {}
	path = step.path
	path_index = 0
	_route_goal = Vector2.INF
	_long_route = not path.is_empty()
	route_failed = path.is_empty()
	repath_cooldown = LONG_SEARCH_RETRY_SECONDS

func _move_toward(goal: Vector2, delta: float, speed_ratio: float = 1.) -> void:
	if source_host_stationary:
		velocity = Vector2.ZERO
		path = PackedVector2Array(); path_index = 0
		return
	if is_held(): velocity = Vector2.ZERO; return
	if repath_cooldown<=0.:
		# Most crowded fights are in one open hunting room. Avoid one expensive
		# AStar search per creature when its straight movement corridor is clear.
		if world_controller.field_map!=null and world_controller.field_map.line_clear(global_position,goal):
			repath_cooldown = .65+float(get_instance_id()%7)*.015
			path = PackedVector2Array([goal])
			path_index = 0
			_route_goal = goal
			_long_search = {}
			_long_route = false
			_nearest_walk = false
		elif _nearest_walk and _nearest_allowed and path_index < path.size() and goal.distance_to(_missing_goal) < MISSING_GOAL_SLACK:
			repath_cooldown = .65+float(get_instance_id()%7)*.015 # Walk it to its end first.
		elif not _long_search.is_empty():
			_advance_long_search(goal)
		elif not _nearest_walk and path_index < path.size() and goal.distance_to(_route_goal) < ROUTE_GOAL_SLACK:
			repath_cooldown = .65+float(get_instance_id()%7)*.015 # The way it walks still leads there.
		elif _missing_wait > 0. and goal.distance_to(_missing_goal) < MISSING_GOAL_SLACK:
			repath_cooldown = .65+float(get_instance_id()%7)*.015
			route_failed = true
		elif _path_budget_open():
			repath_cooldown = .65+float(get_instance_id()%7)*.015
			var search_started: int = FRAME_HITCH.now()
			var field: Object = world_controller.field_map
			var found: PackedVector2Array
			_nearest_cells.clear()
			if _nearest_allowed and field is OriginalPlayableField:
				var search: Dictionary = NEAREST_ROUTE.search(field,global_position,goal,PATH_SEARCH_NODES)
				found = search.path
				_nearest_cells = search.nearest
			else:
				var bounded: bool = field != null and "path_search_limit_override" in field
				if bounded: field.path_search_limit_override = PATH_SEARCH_NODES
				found = world_controller.find_world_path(global_position,goal)
				if bounded: field.path_search_limit_override = -1
			_path_budget_spent += FRAME_HITCH.now() - search_started
			FRAME_HITCH.detail("monster.path", search_started)
			if found.is_empty():
				FRAME_HITCH.count("monster.path_empty")
				_on_route_missing(goal)
			else:
				path = found
				path_index = 0
				_route_goal = goal
				_long_route = false
				_nearest_walk = false
		else:
			# This physics step's searches are spent: keep the current path and
			# search again on the next step (no cooldown, no teleport).
			FRAME_HITCH.count("monster.path_deferred")
	_pass_route_points()
	if path_index>=path.size():
		if _nearest_walk:
			# Search on from here at once.
			_nearest_walk = false
			repath_cooldown = 0.0
		velocity = Vector2.ZERO
		path_stuck_elapsed = 0.0
		return
	var point: Vector2 = path[path_index]
	var before_move: Vector2 = global_position
	var tactical_speed: float = move_speed * source_523_speed_factor() * speed_ratio * AI_POLICY.chase_speed_factor(enraged and not returning_home)
	if cell_speed > 0.0: tactical_speed = cell_speed / maxf(.0001,_cells(global_position.direction_to(point))) * slow_multiplier * source_523_speed_factor() * speed_ratio
	velocity = global_position.direction_to(point)*minf(tactical_speed,global_position.distance_to(point)/maxf(.001,delta))
	# The map refuses a step by zeroing the velocity, so what this step asked
	# for is read before it; read after, a refused step never counted as stuck.
	var requested: float = velocity.length()
	_move_on_map()
	path_stuck_elapsed = AI_POLICY.next_stuck_elapsed(path_stuck_elapsed,
		global_position.distance_to(before_move),requested,delta)
	# A route through a cell corner misses it by a hair and the map refuses the
	# step. Go round over the open side cell at once: the next route search
	# (0.65 s) turned the actor back to the middle of its cell before the stuck
	# time below was ever reached, so it paced on the spot for good.
	if path_stuck_elapsed >= CORNER_REFUSED_SECONDS and _round_corner(point): return
	if AI_POLICY.should_repath(path_stuck_elapsed):
		# Only clear the path and try AStar again; never teleport through walls.
		# The same search from the same foot point returns the same step, so a
		# step refused at a cell corner is first walked over its open side cell.
		path_stuck_elapsed = 0.0
		if _round_corner(point): return
		repath_cooldown = 0.0
		path = PackedVector2Array()
		path_index = 0

## A point is reached within 8 px, but left for the next one only by a line the
## map allows: a diagonal step begun beside the middle of its cell misses the
## corner by a hair, is refused, and going round it is a step back.
func _pass_route_points() -> void:
	while path_index < path.size():
		var left: float = global_position.distance_to(path[path_index])
		if left >= 8.0: return
		if left > 0.5 and path_index + 1 < path.size() and is_instance_valid(world_controller) and world_controller.field_map is OriginalPlayableField \
				and not world_controller.field_map.line_clear(global_position,path[path_index+1]): return
		path_index += 1

const CORNER_REFUSED_SECONDS: float = 0.06

func _round_corner(point: Vector2) -> bool:
	var side: Vector2 = _open_corner_side(point)
	if not side.is_finite(): return false
	path_stuck_elapsed = 0.0
	path = PackedVector2Array([side]) + path.slice(path_index)
	path_index = 0
	repath_cooldown = maxf(repath_cooldown,0.65)
	return true

## The open cell beside a diagonal step to `point`, reached and left by lines
## the field allows; INF when the next step is not a diagonal one.
func _open_corner_side(point: Vector2) -> Vector2:
	var field: Object = world_controller.field_map
	if not field is OriginalPlayableField: return Vector2.INF
	var from: Vector2i = field.world_to_cell(global_position)
	var step: Vector2i = field.world_to_cell(point) - from
	if absi(step.x) != 1 or absi(step.y) != 1: return Vector2.INF
	for offset: Vector2i in [Vector2i(step.x, 0), Vector2i(0, step.y)]:
		var side: Vector2 = field.cell_to_world(from + offset)
		if field.line_clear(global_position, side) and field.line_clear(side, point): return side
	return Vector2.INF

func _begin_special() -> void:
	if dead or is_stunned() or is_feared() or is_silenced() or not _target_attackable() or not ai.has("special"): return
	var skill: Dictionary = (ai.special as Dictionary).duplicate(true)
	var aim: Vector2 = BOSS_GEOMETRY.direction(target_player.global_position-global_position, motion.direction)
	special_cooldown = float(skill.get("cooldown",12.))*(.7 if hp*2<max_hp else 1.)
	velocity = Vector2.ZERO
	special_sequence = motion.begin_attack(float(skill.get("windup",1.15)),aim,str(motion.profile.presentation.get("special_motion", "magic")),.85)
	if special_sequence < 0: return
	special_attack = {"skill":skill, "center":global_position, "aim":aim}
	motion.action_role = "special"
	motion.invalidate_pose()
	if is_instance_valid(species_visual):
		species_visual.warning_active = true
		species_visual.special = skill.duplicate(true)
		species_visual.warning_center = special_attack.center
		species_visual.warning_aim = aim
		species_visual.warning_progress = 0.
		species_visual.prepare_warning()
	if world_controller.has_method("show_combat_number"):
		world_controller.show_combat_number(global_position+Vector2(0,-visual_height-30),str(skill.get("label","특수 공격")),Color(1,.55,.2),true)

func _resolve_special() -> void:
	if special_attack.is_empty() or not motion.released or released_sequence != special_sequence: return
	# Consume before callbacks (damage/death/map changes can re-enter combat).
	var action: Dictionary = special_attack
	special_attack = {}
	if is_instance_valid(species_visual): species_visual.warning_active = false; species_visual.queue_redraw()
	if dead or is_stunned() or is_feared() or is_silenced() or not _target_attackable(): return
	var skill: Dictionary = action.skill
	var kind: String = str(skill.get("kind","nova"))
	var center: Vector2 = action.center
	var aim: Vector2 = action.aim
	var relative: Vector2 = target_player.global_position-center
	var radius: float = float(skill.get("radius",200))
	var hit: bool = BOSS_GEOMETRY.contains(kind, radius, relative, aim)
	if kind=="charge" and not is_held() and not source_host_stationary:
		var goal: Vector2 = center+aim*minf(radius*2.,relative.length())
		if world_controller.field_map!=null and _patrol_allows(goal) and world_controller.field_map.walkable(goal) and world_controller.field_map.point_clear(goal) and world_controller.field_map.line_clear(center,goal):
			global_position = goal
	if kind=="summon":
		if world_controller.field_population!=null: world_controller.field_population.summon_for(self)
		hit = false
	if kind=="volley" and world_controller.combat_flights!=null:
		for i: int in range(3):
			_launch_projectile(special_sequence,"ranged",float(i)*.14,.55,{"boss_kind":"volley"})
		hit = false
	if is_instance_valid(species_visual):
		# Both the warning and release renderer consume the same combat snapshot.
		species_visual.special = skill.duplicate(true)
		species_visual.warning_center = center
		species_visual.warning_aim = aim
		species_visual.prepare_warning()
		species_visual.release_special()
	elif world_controller.combat_vfx!=null:
		world_controller.combat_vfx.ring(center,minf(radius,150.),Color(1,.34,.15))
	if hit and world_controller._has_line_of_sight_world(center,target_player.global_position):
		var resolving_life: int = life_id
		_emit_symbol_hit(int(attack_power*float(skill.get("multiplier",1.6))),"magic" if kind not in ["charge","cone"] else "melee",{"boss_kind":kind})
		if kind=="drain" and not dead and life_id == resolving_life: hp = mini(max_hp,hp+source_option_healing(attack_power*2)); hp_bar.value = hp

func _stop_chasing_concealed_player() -> void:
	velocity = Vector2.ZERO
	path = PackedVector2Array()
	path_index = 0

func _roam_field(delta: float) -> void:
	if is_held() or source_host_stationary:
		velocity = Vector2.ZERO
		return
	roam_clock -= delta
	if roam_clock <= 0.0:
		roam_clock = world_controller.rng.randf_range(3.5,7.0)
		var angle: float = world_controller.rng.randf_range(0.0,TAU)
		var goal: Vector2 = home_position + Vector2.from_angle(angle)*world_controller.rng.randf_range(30.0,roaming_radius)
		if not _patrol_allows(goal) or world_controller.field_map.is_safe(goal) or not world_controller.field_map.walkable(goal) or not world_controller.field_map.point_clear(goal):
			goal = home_position
		path = world_controller.find_world_path(global_position,goal)
		path_index = 0
		_route_goal = Vector2.INF # A stroll is not the way a chase or the way home left.
		path_stuck_elapsed = 0.0
	_pass_route_points()
	if path_index >= path.size():
		velocity = Vector2.ZERO
		return
	var point: Vector2 = path[path_index]
	var direction: Vector2 = global_position.direction_to(point)
	velocity = direction * minf(move_speed*source_523_speed_factor()*.48,global_position.distance_to(point)/maxf(delta,.001))
	var before_move: Vector2 = global_position
	var requested: float = velocity.length()
	_move_on_map()
	# A refused corner step is walked round here too; it stood until its next stroll.
	path_stuck_elapsed = AI_POLICY.next_stuck_elapsed(path_stuck_elapsed,global_position.distance_to(before_move),requested,delta)
	if path_stuck_elapsed >= CORNER_REFUSED_SECONDS: _round_corner(point)
	if absf(velocity.x)>1:
		sprite.flip_h = velocity.x<0

func _tick_poison(delta: float) -> void:
	if dead or poison_remaining <= 0.0 or poison_tick_damage <= 0:
		return
	var active_delta: float = minf(delta, poison_remaining)
	poison_remaining = maxf(0.0, poison_remaining - delta)
	poison_tick_clock -= active_delta
	while poison_tick_clock <= 0.0 and poison_tick_damage > 0 and not dead:
		if hero_magic_only: take_hero_damage(poison_tick_damage)
		else: take_damage(poison_tick_damage, false, "poison")
		poison_tick_clock += poison_tick_interval
	if poison_remaining <= 0.0 or dead:
		poison_tick_clock = 0.0
		if not dead:
			poison_tick_damage = 0

func is_poisoned() -> bool:
	if dead:return false
	if poison_remaining > 0.0 and poison_tick_damage > 0:return true
	for entry: Dictionary in source_option_debuffs.values():
		if float(entry.remaining) > 0 and entry.has("venom"):return true
	return false

func apply_poison(duration: float, damage: int, interval: float = 1.0) -> void:
	if dead or status_immunities.has("poison"):
		return
	var safe_duration: float = maxf(0.0, duration)
	var safe_interval: float = maxf(0.1, interval)
	var was_poisoned: bool = is_poisoned()
	poison_remaining = maxf(poison_remaining, safe_duration)
	poison_tick_damage = maxi(poison_tick_damage, maxi(1, damage))
	poison_tick_interval = safe_interval
	if not was_poisoned or poison_tick_clock <= 0.0:
		poison_tick_clock = safe_interval
	else:
		poison_tick_clock = minf(poison_tick_clock, safe_interval)
	show_status_text("POISON")

func clear_poison() -> void:
	poison_remaining = 0.0
	poison_tick_clock = 0.0
	poison_tick_damage = 0
	for entry: Dictionary in source_option_debuffs.values():entry.erase("venom")

func _tick_bleed(delta: float) -> void:
	if dead or bleed_remaining <= 0.0 or bleed_tick_damage <= 0:
		return
	var active_delta: float = minf(delta, bleed_remaining)
	bleed_remaining = maxf(0.0, bleed_remaining - delta)
	bleed_tick_clock -= active_delta
	while bleed_tick_clock <= 0.0 and bleed_tick_damage > 0 and not dead:
		take_damage(bleed_tick_damage, false, "bleed")
		bleed_tick_clock += bleed_tick_interval
	if bleed_remaining <= 0.0 or dead:
		bleed_tick_clock = 0.0
		if not dead:
			bleed_tick_damage = 0

func is_bleeding() -> bool:
	return (bleed_remaining > 0.0 and bleed_tick_damage > 0 or not patch523_weapon_bleed.is_empty()) and not dead

func apply_patch523_weapon_bleed(effect: Dictionary, interval: float, rule: String) -> void:
	preload("res://scripts/loot/patch523_weapon_bleed.gd").apply(self,effect,interval,rule)

func apply_bleed(duration: float, damage: int, interval: float = 0.75) -> void:
	if dead:
		return
	var safe_duration: float = maxf(0.0, duration)
	var safe_interval: float = maxf(0.1, interval)
	var was_bleeding: bool = is_bleeding()
	bleed_remaining = maxf(bleed_remaining, safe_duration)
	bleed_tick_damage = maxi(bleed_tick_damage, maxi(1, damage))
	bleed_tick_interval = safe_interval
	if not was_bleeding or bleed_tick_clock <= 0.0:
		bleed_tick_clock = safe_interval
	else:
		bleed_tick_clock = minf(bleed_tick_clock, safe_interval)
	show_status_text("BLEED")

func clear_bleed() -> void:
	bleed_remaining = 0.0
	bleed_tick_clock = 0.0
	bleed_tick_damage = 0

func _tick_fear(delta: float) -> void:
	fear_remaining = maxf(0.0, fear_remaining - delta)

func is_feared() -> bool:
	return fear_remaining > 0.0

func apply_fear(duration: float, source_position: Vector2) -> void:
	if dead or status_immunities.has("fear"):
		return
	fear_remaining = maxf(fear_remaining, maxf(0.0, duration))
	fear_source_position = source_position
	if is_feared(): motion.cancel_attack()
	velocity = Vector2.ZERO
	path = PackedVector2Array()
	path_index = 0
	show_status_text("FEAR")

func _fear_velocity() -> Vector2:
	var away: Vector2 = global_position - fear_source_position
	if away.length_squared() < 0.01:
		away = Vector2.RIGHT
	# A fear with its own MoveSpeedDecrease moves at that speed, not at both.
	return away.normalized() * move_speed * source_523_speed_factor() / minf(1.0, _debuff_move_factor / slow_multiplier) * minf(fear_move_multiplier, _debuff_move_factor)

func _tick_hold(delta: float) -> void:
	hold_remaining = maxf(0.0, hold_remaining - delta)

func is_held() -> bool:
	return hold_remaining > 0.0 or EQUIPMENT523_INVOKE_DEBUFF.control_active(self,"hold")

func apply_hold(duration: float) -> void:
	if dead or status_immunities.has("hold"):
		return
	hold_remaining = maxf(hold_remaining, maxf(0.0, duration))
	velocity = Vector2.ZERO
	path = PackedVector2Array()
	path_index = 0
	show_status_text("HOLD")

func current_attack_type() -> String:
	if attack_type == "magic" and is_silenced():
		return "melee"
	return attack_type

func _tick_silence(delta: float) -> void:
	silence_remaining = maxf(0.0, silence_remaining - delta)

func is_silenced() -> bool:
	return silence_remaining > 0.0

func apply_silence(duration: float) -> void:
	if dead or status_immunities.has("silence"):
		return
	silence_remaining = maxf(silence_remaining, maxf(0.0, duration))
	if is_silenced() and motion.active and (motion.attack_style == "magic" or special_sequence == motion.sequence):
		motion.cancel_attack()
	show_status_text("SILENCE")

func _tick_stun(delta: float) -> void:
	stun_remaining = maxf(0.0, stun_remaining - delta)
	sleep_remaining = maxf(0.0, sleep_remaining - delta)

func is_stunned() -> bool:
	return stun_remaining > 0.0 or sleep_remaining > 0.0 or source_option_petrified() or EQUIPMENT523_INVOKE_DEBUFF.control_active(self,"stun")

func on_equipment523_control(kind: String) -> void:
	# The equipment layer owns its timer. Preserve timers from every other
	# skill so its expiry or clear cannot erase an unrelated stun or hold.
	if dead or kind not in ["stun","hold"]: return
	if kind == "stun": motion.cancel_attack()
	velocity = Vector2.ZERO
	path = PackedVector2Array()
	path_index = 0
	show_status_text("STUN" if kind == "stun" else "HOLD")

func apply_stun(duration: float) -> void:
	if dead or status_immunities.has("stun"):
		return
	stun_remaining = maxf(stun_remaining, maxf(0.0, duration))
	if is_stunned(): motion.cancel_attack()
	velocity = Vector2.ZERO
	path = PackedVector2Array()
	path_index = 0
	show_status_text("STUN")

func apply_sleep(duration: float) -> void:
	if dead or status_immunities.has("stun") or status_immunities.has("sleep"): return
	sleep_remaining = maxf(sleep_remaining, maxf(0.0, duration))
	motion.cancel_attack()
	velocity = Vector2.ZERO
	path = PackedVector2Array()
	path_index = 0
	show_status_text("SLEEP")

## A landed hit wakes a sleeping actor; poison and bleeding are no attack.
func _wake_on_hit(damage_kind: String) -> void:
	if sleep_remaining <= 0.0 or damage_kind in ["poison","bleed"]: return
	sleep_remaining = 0.0
	if is_instance_valid(world_controller) and world_controller.get("original_skills") != null: world_controller.original_skills.status.wake(self)

## MoveSpeedDecrease (percent) and CannotSee rows of the original debuffs on
## this actor (status_service owns their timers).
var _debuff_move_factor: float = 1.0
var _debuff_cannot_see: bool = false
func set_source_debuff_state(move_decrease: float, cannot_see: bool) -> void:
	var factor: float = 1.0 if move_decrease <= 0.0 or status_immunities.has("slow") else clampf(1.0 - move_decrease / 100.0, 0.2, 1.0)
	if factor < _debuff_move_factor and not dead: show_status_text("SLOW")
	_debuff_move_factor = factor
	if cannot_see == _debuff_cannot_see: return
	_debuff_cannot_see = cannot_see
	if not cannot_see or dead: return
	motion.cancel_attack()
	_stop_chasing_concealed_player()
	sight_cached = false
	sight_clock = 0
	if is_inside_tree(): show_status_text("시야 차단")

func show_status_text(text_value: String) -> void:
	if dead:
		return
	var label: Label = Label.new()
	label.text = text_value
	label.position = Vector2(-48.0, -112.0)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.93, 0.78, 0.30, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.02, 1.0))
	label.add_theme_constant_override("outline_size", 4)
	label.z_index = 34
	add_child(label)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position", label.position + Vector2(0.0, -28.0), 0.60)
	tween.tween_property(label, "modulate:a", 0.0, 0.60)
	tween.set_parallel(false)
	tween.tween_callback(label.queue_free)

func critical_rate_for_type(kind: String) -> int:
	match kind:
		"ranged":
			return ranged_critical_rate
		"magic":
			return magic_critical_rate
		_:
			return melee_critical_rate

func apply_slow(duration: float, multiplier: float = 0.65) -> void:
	if dead:
		return
	slow_remaining = maxf(slow_remaining, maxf(0.0, duration))
	slow_multiplier = minf(slow_multiplier, clampf(multiplier, 0.2, 1.0))
	move_speed = base_move_speed * slow_multiplier
	show_status_text("SLOW")

func end_slow() -> void: _tick_slow(slow_remaining)

func _tick_slow(delta: float) -> void:
	if slow_remaining <= 0.0:
		return
	slow_remaining = maxf(0.0, slow_remaining - delta)
	if slow_remaining <= 0.0:
		slow_multiplier = 1.0
	move_speed = base_move_speed * slow_multiplier

## Marker for runtime "is this a monster" checks in modules that the narrow
## bake keys scan (current523_bake_dependencies.gd): naming the class there
## would pull this script, and through it the world, into their inputs.
func is_twilight_monster() -> bool:
	return true

func is_undead() -> bool:
	return undead or monster_type == "언데드"

func elemental_resistance_percent(element_name: String) -> float:
	return float(element_resistance.get(element_name, 0.0)) + source_equipment_modifier("source_resist_" + element_name)

func take_damage(amount: int, critical: bool = false, damage_kind: String = "", critical_weapon_type: int = 0, final_blow: bool = false) -> void:
	if dead or (hero_magic_only and not _hero_magic):
		return
	var source523 = _patch523_service()
	if source523 != null: amount = source523.extensions.before_damage(self,amount,damage_kind)
	if amount <= 0: return
	if required_buff523 > 0 and damage_kind != "ai_user" and not REQUIRED_BUFF523.held(world_controller, required_buff523):
		show_miss()
		REQUIRED_BUFF523.hint(world_controller, required_buff523)
		return
	if source523 != null and amount >= hp: source523.extensions.remaining.capture_rewards(self)
	damage_hit_count += 1
	_wake_on_hit(damage_kind)
	aggro_remaining = 10.
	if damage_kind != "ai_user" and shows_boss_marker(): _note_boss_hit(null)
	if social_alert_cooldown <= 0.0 and is_instance_valid(world_controller) and world_controller.get("field_population")!=null:
		social_alert_cooldown = AI_POLICY.SOCIAL_ALERT_DELAY
		world_controller.field_population.alert_social(self)
	hp = maxi(0, hp - amount)
	hp_bar.value = hp
	_show_damage_number(amount,critical,final_blow)
	if world_controller is TwilightWorld:
		world_controller.monster_combat_feedback(self, critical, damage_kind, critical_weapon_type, final_blow)
	elif is_instance_valid(world_controller) and world_controller.has_method("monster_combat_feedback"):
		world_controller.monster_combat_feedback(self, critical, damage_kind)
	motion.react(critical, target_player.global_position.direction_to(global_position) if is_instance_valid(target_player) else Vector2.ZERO)
	if hp <= 0:
		dead = true
		motion.die()
		if has_node("GroundShadow"): $GroundShadow.hide()
		name_label.hide()
		hp_bar.hide()
		input_pickable = false
		set_deferred("collision_layer", 0)
		set_deferred("collision_mask", 0)
		set_physics_process(true)
		died.emit(self)

func show_miss() -> void:
	if dead:
		return
	if is_instance_valid(world_controller) and world_controller.has_method("show_combat_number"):
		var point: Vector2 = combat_caption_position()
		if world_controller is TwilightWorld:
			world_controller.show_combat_number(point, "MISS", Color(0.78, 0.86, 1.0), false, false, true)
		else:
			world_controller.show_combat_number(point, "MISS", Color(0.78, 0.86, 1.0))
		return
	var label: Label = Label.new()
	label.text = "MISS"
	label.position = Vector2(-36.0, -88.0)
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", Color(0.78, 0.86, 1.0, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.08, 0.14, 1.0))
	label.add_theme_constant_override("outline_size", 4)
	label.z_index = 30
	add_child(label)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position", label.position + Vector2(0.0, -30.0), 0.50)
	tween.tween_property(label, "modulate:a", 0.0, 0.50)
	tween.set_parallel(false)
	tween.tween_callback(label.queue_free)

func _show_damage_number(amount: int, critical: bool = false, final_blow: bool = false) -> void:
	last_damage_amount = amount
	if is_instance_valid(world_controller) and world_controller.has_method("show_combat_number"):
		var point: Vector2 = combat_caption_position()
		var text: String = ("CRIT " if critical else "") + str(amount)
		var color: Color = Color(1.0, 0.45, 0.2) if critical else Color(1.0, 0.83, 0.4)
		if world_controller is TwilightWorld:
			world_controller.show_combat_number(point, text, color, critical, final_blow, true)
		else:
			world_controller.show_combat_number(point, text, color, critical)
		return
	var label: Label = Label.new()
	label.text = ("CRIT " + str(amount)) if critical else str(amount)
	label.position = Vector2(-28.0, -88.0)
	label.add_theme_font_size_override("font_size", 24 if critical else 20)
	label.add_theme_color_override("font_color", Color(1.0, 0.40, 0.18, 1.0) if critical else Color(1.0, 0.77, 0.28, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.12, 0.03, 0.01, 1.0))
	label.add_theme_constant_override("outline_size", 4)
	label.z_index = 30
	add_child(label)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position", label.position + Vector2(0.0, -34.0), 0.55)
	tween.tween_property(label, "modulate:a", 0.0, 0.55)
	tween.set_parallel(false)
	tween.tween_callback(label.queue_free)

func _input_event(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			selected.emit(self)
	elif event is InputEventScreenTouch:
		var touch_event: InputEventScreenTouch = event
		if touch_event.pressed:
			selected.emit(self)

func note_asleep() -> void:
	# Park only after the actor has stayed asleep for a while, so actors at the
	# sleep boundary never thrash their frames. An actor spawned asleep has
	# never been seen, so it parks at once and the spawn burst stays small.
	if not _awake_since_setup:
		park_visual()
	elif _asleep_since_msec < 0:
		_asleep_since_msec = Time.get_ticks_msec()
	elif Time.get_ticks_msec() - _asleep_since_msec >= VISUAL_PARK_AFTER_MSEC:
		park_visual()

func park_visual() -> void:
	# Bosses keep their frames: their save/respawn lifecycle and encounter
	# presentation are checked against the live frames.
	if visual_parked or motion.frame_source == null or is_boss or dead or motion.active or _source_only_native_visuals: return
	if motion.profile == null or motion.profile.frames_path.is_empty(): return
	var first: Texture2D = ANIMATION_CATALOG.first_texture(motion.frame_source)
	motion.frame_source = null
	motion._track_source = null
	motion._native_hit_source = null
	motion._native_hit_clock = 0.0
	motion._tracks = {}
	motion._resolved_profile = null
	motion._resolved_key = ""
	if first != null: sprite.texture = first
	visual_parked = true

func restore_visual() -> void:
	_asleep_since_msec = -1
	_awake_since_setup = true
	if not visual_parked: return
	visual_parked = false
	var frames: SpriteFrames = ANIMATION_CATALOG.frames_for_profile(motion.profile, "")
	var first: Texture2D = ANIMATION_CATALOG.first_texture(frames)
	if first == null: return
	motion.frame_source = frames
	sprite.texture = first
	motion.apply(sprite, animation_base_scale)

func _setup_animation(record: Dictionary) -> void:
	visual_parked = false
	_asleep_since_msec = -1
	_awake_since_setup = false
	motion.profile = ANIMATION_CATALOG.for_record("monster", record)
	# Sample optional native art onto the existing Sprite2D; no scene/AI/UI changes.
	motion.frame_source = null
	if not _source_only_native_visuals and not motion.profile.frames_path.is_empty():
		var frames: SpriteFrames = ANIMATION_CATALOG.frames_for_profile(motion.profile, "")
		var first: Texture2D = ANIMATION_CATALOG.first_texture(frames)
		if first != null:
			motion.frame_source = frames
			sprite.texture = first
			sprite.material = null # pooled portrait shaders must not warp native views
	motion.profile.reference_speed = maxf(1.0, base_move_speed)
	visual_height = float(record.get("visual_height", 92.0 if is_boss else (62.0 if motion.profile.motion_style == "crawl" else 72.0)))
	if sprite.texture != null:
		animation_base_scale = Vector2.ONE * (visual_height / maxf(1.0, maxf(sprite.texture.get_width(), sprite.texture.get_height())))
		if record.has("visual") and motion.frame_source==null:
			var scale_value: float = minf(visual_height/maxf(1.,sprite.texture.get_height()),visual_height*1.65/maxf(1.,sprite.texture.get_width()))
			animation_base_scale = Vector2.ONE*scale_value
			visual_height = sprite.texture.get_height()*scale_value
	else:
		animation_base_scale = Vector2.ONE
	if motion.profile.pixel_scale > 0.0:
		animation_base_scale = Vector2.ONE * motion.profile.pixel_scale
	if motion.frame_source != null:
		animation_base_scale.x *= motion.profile.native_width_ratio
	# Foot anchor and hit point depend on visible body size, not one fixed offset.
	motion.profile.sprite_offset = Vector2(0, -visual_height * 0.46)
	motion.profile.hit_position = Vector2(0, -visual_height * 0.42)
	motion.profile.projectile_origin = Vector2(visual_height * 0.15, -visual_height * 0.48)
	motion.profile.shadow_size = Vector2(visual_height * 0.25, visual_height * 0.08)
	var overrides: Dictionary = ANIMATION_CATALOG.records.get(motion.profile.profile_id, {}).duplicate(true)
	overrides.merge(record.get("animation_profile", {}), true)
	for property: String in ["sprite_offset", "hit_position", "projectile_origin", "shadow_size"]:
		var value: Variant = overrides.get(property)
		if value is Array and value.size() == 2: motion.profile.set(property, Vector2(value[0], value[1]))
	preload("res://scripts/monsters/reviewed_existing_visuals.gd").apply_anchor(motion.profile, record)
	attack_interval = maxf(0.12, float(record.get("attack_interval", 1.25)))
	configured_attack_range = maxf(0.0, float(record.get("attack_range", 0.0)))
	var shape: CircleShape2D = $CollisionShape2D.shape.duplicate() as CircleShape2D
	shape.radius = maxf(1.0,float(record.get("collision_radius",19.)))
	$CollisionShape2D.shape = shape
	$CollisionShape2D.position = motion.profile.collision_offset
	# The overhead stack starts at -visual_height until the drawn body's
	# head is known (_refresh_overhead_ui measures it once per life).
	overhead_head_measured = false
	place_overhead(-visual_height)
	if not motion_connected:
		motion.strike.connect(_release_attack)
		motion.cancelled.connect(_cancel_attack)
		motion_connected = true
	if not has_node("GroundShadow"):
		var shadow: Node2D = preload("res://scripts/animation/actor_shadow.gd").new()
		shadow.name = "GroundShadow"
		shadow.radius = motion.profile.shadow_size
		add_child(shadow)
	$GroundShadow.visible = not _source_only_native_visuals and not motion.profile.embedded_shadow
	motion.apply(sprite, animation_base_scale)
	_hide_source_only_native_media()

## An equipped 변신's "선공 인식 불가" (NpcTendencyToPassive) for this NPC's group:
## no first attack. A monster already fighting keeps fighting.
func _hidden_by_card() -> bool:
	return source_m_npc_id > 0 and world_controller != null and world_controller.has_method("card_hides_from_first_attack") and world_controller.card_hides_from_first_attack(source_m_npc_id)

## Original ForceFixTarget: for this long only the player who cast it is
## attacked. `reach` cells is LimitMaxAttackRange (0 = none); one cell is the
## reach of an ordinary close attacker.
var taunt_remaining: float = 0.0
var taunt_reach: int = 0
const ONE_CELL_REACH: float = 58.0
func apply_taunt(seconds: float, reach: int) -> void:
	if dead or seconds <= 0.0: return
	taunt_remaining = seconds
	taunt_reach = reach
	aggro_remaining = maxf(aggro_remaining, seconds)

func current_attack_range() -> float:
	if taunt_remaining > 0.0 and taunt_reach > 0: return minf(_own_attack_range(), float(taunt_reach) if cell_reach > 0.0 else ONE_CELL_REACH * taunt_reach)
	return _own_attack_range()

func _own_attack_range() -> float:
	if cell_reach > 0.0: return cell_reach
	if configured_attack_range > 0.0 and not is_silenced(): return configured_attack_range
	var kind: String = current_attack_type()
	return 280.0 if kind == "magic" else (220.0 if kind == "ranged" else 58.0)

func combat_hit_position() -> Vector2:
	return global_position + motion.profile.hit_position

func combat_caption_position() -> Vector2:
	var bounds: Rect2 = source_m_view.displayed_body_bounds() if source_m_view is CURRENT523_SOURCE_M_VIEW else ORIGINAL_PREVIEW.sprite_world_bounds(sprite)
	var head: Vector2 = Vector2(bounds.get_center().x,bounds.position.y) if bounds.has_area() else global_position - Vector2(0.0,visual_height)
	return head - Vector2(0.0,4.0 * FIELD_CAMERA.text_scale())

func apply_original_name_font() -> void:
	if not is_instance_valid(name_label): return
	var hud: Object = world_controller.get("hud") if is_instance_valid(world_controller) else null
	var original: FontFile = hud.original_world_name_font() if is_instance_valid(hud) and hud.has_method("original_world_name_font") else null
	if original != null:
		name_label.add_theme_font_override("font",original)
	else:
		name_label.remove_theme_font_override("font")
	# The original overhead name text (source_name_card). Text_NameCard's own
	# colour is white; a caller (AI users) may colour it afterwards.
	NAME_CARD.style(name_label, original, Color.WHITE)
	OVERHEAD.lift(name_label)
	OVERHEAD.lift(hp_bar)
	if original != null and hud.has_method("original_overhead_pack"): OVERHEAD.style_hp_bar(hp_bar, hud.original_overhead_pack())
	place_overhead(overhead_head)

## --- Overhead stack (source_overhead: UIOverhead slot 4 from the head up:
## HP bar, then the name card; the boss mark sits on top of the name).
var overhead_head: float = -72.0
var overhead_head_measured: bool = false

## The body the overhead stack follows (an AI user's own original body
## overrides this).
func overhead_body() -> Object:
	return source_m_view if source_m_view is CURRENT523_SOURCE_M_VIEW else null

## Lays out the HP bar and name above `head` (local y of the body's top).
func place_overhead(head: float) -> void:
	overhead_head = head
	if not is_instance_valid(name_label) or not is_instance_valid(hp_bar): return
	var bar_bottom: float = head - OVERHEAD.px(OVERHEAD.HPMP_LIFT)
	hp_bar.position = Vector2(-hp_bar.size.x * 0.5, bar_bottom - hp_bar.size.y)
	FIELD_CAMERA.keep_screen_size(hp_bar, Vector2(hp_bar.size.x * 0.5, head - hp_bar.position.y))
	OVERHEAD.place_name(name_label, head - OVERHEAD.hp_step(is_boss), head)
	FIELD_CAMERA.keep_screen_size(name_label, name_label.pivot_offset)
	var mark: Node2D = name_label.get_node_or_null("SourceBossOverhead") as Node2D
	if mark != null: mark.position = Vector2(name_label.size.x * 0.5, 0.0)

## Once per life, when the body is first drawn: the stack follows its head.
func _measure_overhead_head() -> void:
	if overhead_head_measured: return
	var body: Object = overhead_body()
	# Only a standing or moving pose: an attack, hit or death frame (a drake
	# rearing up, a corpse) would leave the names far above or inside the body.
	if body != null and body.has_method("pose_role") and not str(body.pose_role()) in ["idle", "walk", "run"]: return
	var head: float = OVERHEAD.head_y(self, body) if body != null else NAN
	if is_nan(head) and body == null and _source_only_native_visuals == false and is_instance_valid(sprite) and sprite.texture != null:
		var bounds: Rect2 = ORIGINAL_PREVIEW.sprite_world_bounds(sprite)
		if bounds.has_area(): head = to_local(Vector2(bounds.get_center().x, bounds.position.y)).y
	if is_nan(head): return
	overhead_head_measured = true
	if not is_equal_approx(head, overhead_head): place_overhead(head)

func _cancel_attack(id: int) -> void:
	var source523 = _patch523_service()
	if source523 != null: source523.cancel(self,id)
	source_boss_combat.cancel(id)
	if id != special_sequence: return
	special_attack.clear()
	special_sequence = -1
	if is_instance_valid(species_visual):
		species_visual.warning_active = false
		species_visual.queue_redraw()

func _release_attack(id: int) -> void:
	var started: int = FRAME_HITCH.now()
	_release_attack_timed(id)
	FRAME_HITCH.detail("monster.release", started)

func _release_attack_timed(id: int) -> void:
	if dead or id != motion.sequence or id == released_sequence or not motion.active or not motion.released: return
	released_sequence = id
	if id == _ai_user_strike_sequence:
		_ai_user_strike_sequence = -1
		if is_instance_valid(ai_user_foe) and not ai_user_foe.dead and global_position.distance_to(ai_user_foe.global_position) <= current_attack_range()*1.35:
			ai_user_foe.receive_monster_hit(self)
		return
	var source523 = _patch523_service()
	if source523 != null and source523.release(self,id): return
	if source_boss_combat.release(id): return
	if source_action_contract_required: return
	if not _target_attackable(): return
	if is_stunned() or is_feared() or custom_frozen(): return
	if id==special_sequence:
		_resolve_special()
		return
	if _target_distance() > current_attack_range(): return
	if not world_controller._has_line_of_sight_world(global_position, target_player.global_position): return
	if world_controller.is_player_concealed(): return
	if world_controller.field_map != null and world_controller.field_map.is_safe(target_player.global_position): return
	var kind: String = committed_attack_type
	if kind == "magic" and is_silenced(): return
	if kind in ["ranged", "magic"] and world_controller.combat_flights != null:
		_launch_projectile(id,kind)
	else:
		_resolve_attack(id, kind)

func _target_attackable() -> bool:
	if source_option_cannot_see() or not is_instance_valid(target_player) or world_controller.hp<=0: return false
	if world_controller.is_player_concealed(): return false
	return world_controller.field_map==null or not world_controller.field_map.is_safe(target_player.global_position)

func _launch_projectile(id: int, kind: String, delay: float = 0., ratio: float = 1., context: Dictionary = {}) -> void:
	var aim: Vector2 = target_player.combat_hit_position()
	var origin: Vector2 = combat_hit_position()+motion.direction*visual_height*.18
	var color: Color = {"fire":Color(1,.35,.10),"water":Color(.2,.7,1),"wind":Color(.5,1,.75),"earth":Color(.8,.65,.35),"dark":Color(.75,.4,1)}.get(attack_element,Color(1,.87,.5))
	var options: Dictionary = {"aim":aim,"hit_radius":30.,"obstruction":_projectile_clear,"color":color}
	if kind=="ranged" and _source_bow_ammo_sprite>0 and context.is_empty() and source_m_view is CURRENT523_SOURCE_M_VIEW:
		var bank: Dictionary = source_m_view.selection_status.get("source_bank_context",{}).get("current523_source_bank",{})
		var visual: Dictionary = preload("res://scripts/animation/current523_ammo_flight.gd").npc_arrow_options(
			world_controller.combat_flights,origin,aim,_source_bow_ammo_sprite,bank)
		options.merge(visual)
	world_controller.combat_flights.launch(origin,target_player,kind,_resolve_attack.bind(id,kind,life_id,ratio,context.duplicate(true)),800. if kind=="magic" else 1100.,delay,options)

## The arrow of an original bow row: its own rolled damage lands where it hits.
func fire_npc_arrow(raw: int, ammo: int) -> void:
	_source_bow_ammo_sprite = ammo
	var options: Dictionary = {"aim":target_player.combat_hit_position(),"hit_radius":30.,"obstruction":_projectile_clear,"color":Color(1,.87,.5)}
	var origin: Vector2 = combat_hit_position()+motion.direction*visual_height*.18
	if source_m_view is CURRENT523_SOURCE_M_VIEW:
		var bank: Dictionary = source_m_view.selection_status.get("source_bank_context",{}).get("current523_source_bank",{})
		options.merge(preload("res://scripts/animation/current523_ammo_flight.gd").npc_arrow_options(world_controller.combat_flights,origin,options.aim,ammo,bank))
	world_controller.combat_flights.launch(origin,target_player,"ranged",_land_npc_arrow.bind(raw,life_id),1100.,0.,options)

func _land_npc_arrow(raw: int, born: int) -> void:
	if dead or born != life_id or not _target_attackable(): return
	if not world_controller._has_line_of_sight_world(global_position,target_player.global_position): return
	world_controller.resolve_patch523_npc_hit(self,raw,{},"ranged")

func _projectile_clear(from: Vector2, to: Vector2) -> bool:
	if dead: return false
	# Projectiles draw at torso height; map obstruction checks use their ground
	# projection, the same navigational/physical geometry as walking actors.
	var offset: Vector2 = motion.profile.hit_position
	return world_controller._has_ray_sight_world(from-offset,to-offset)

func _resolve_attack(id: int, kind: String, born: int = -1, ratio: float = 1., context: Dictionary = {}) -> void:
	if dead or (born!=-1 and born!=life_id) or not _target_attackable(): return
	if kind=="melee" and (id!=motion.sequence or _target_distance()>current_attack_range()): return
	if not world_controller._has_line_of_sight_world(global_position,target_player.global_position): return
	var raw: int = maxi(1,int(attack_power*ratio))
	if not _source_basic_dice.is_empty() and context.is_empty() and is_equal_approx(ratio,1.0) and kind in ["melee","ranged"]:
		raw = hunt_physical_roll(SOURCE_NPC_CATALOG.roll_damage(_source_basic_dice,world_controller.rng))
	_emit_symbol_hit(raw,kind,context)

func _emit_symbol_hit(amount: int, kind: String, context: Dictionary) -> void:
	var previous: Dictionary=symbol_hit_context
	symbol_hit_context=context.duplicate(true)
	player_hit.emit(self,amount,kind)
	symbol_hit_context=previous

func _move_on_map() -> void:
	if source_host_stationary:
		velocity = Vector2.ZERO
		return
	var move_started: int = FRAME_HITCH.now()
	var controller: Node = world_controller
	# A standing monster has no step to refuse; it still settles its contacts.
	if velocity != Vector2.ZERO:
		if not _patrol_allows(global_position+velocity*get_physics_process_delta_time()): velocity = Vector2.ZERO
		if is_instance_valid(controller) and controller.has_method("constrain_original_motion"):
			controller.constrain_original_motion(self)
	move_and_slide()
	FRAME_HITCH.detail("monster.move", move_started)

func _patrol_allows(point: Vector2) -> bool:
	if not is_instance_valid(world_controller): return true
	# New PNG encounters opt normals into their authored habitat/portal limits.
	# Older fields keep their existing free-roaming normal-monster behavior.
	var field: Variant = world_controller.field_map
	if not is_boss and (field==null or not bool(field.data.get("constrain_all_population_patrol",false))): return true
	var population: Node = world_controller.field_population
	return not is_instance_valid(population) or not population.has_method("destination_allowed") or population.destination_allowed(self,point)

## 107823 → 70541. Refresh one independent timed movement source. Do not
## extend a stronger unrelated slow or create a floating label on each pulse.
const URAKAN_SLOW := "skill:107823"
## Timed equipment proc debuffs (equipment_proc_spell523): they end by their
## own clock, not with the worn card.
const PROC_DEBUFF_PREFIX := "equipment_proc:"

func apply_urakan_slow(duration: float) -> void:
	if dead or duration <= 0.0 or status_immunities.has("slow"): return
	source_option_sequence += 1
	source_option_debuffs[URAKAN_SLOW] = {
		"remaining":duration, "sequence":source_option_sequence, "effects":[],
		"movement":1.0 - 600000.0 / 1000000.0
	}
	_refresh_source_option_speed()

func apply_source_option_debuff(origin: String,duration: float,effects: Array,source_darkness: bool=false) -> bool:
	if dead or duration<=0:return false
	var movement: float=1.0
	var darkness_rows: Dictionary={}
	for effect: Dictionary in effects:
		if int(effect.bonus.BonusApplicationTypeID)!=0 or int(effect.bonus.BonusApplicationTargetID)!=0:return false
		var kind: String=effect.type.Name
		if source_darkness:
			if darkness_rows.has(kind) or int(effect.link.CharacterLevel)!=0 or int(effect.link.CharacterClass)!=0 or int(effect.link.MinSpellLevel)!=0:return false
			darkness_rows[kind]=true
		if kind == "CannotSee":
			if effect.unit.Name != "TrueFalse" or int(effect.bonus.Value) != 1:return false
		elif source_darkness and kind=="MoveSpeedDecrease":
			var weight: int=int(effect.bonus.Value)
			if effect.unit.Name!="Percentage" or weight<=0 or weight>=1000000:return false
			movement=1.0-float(weight)/1000000.0
		elif source_darkness and kind=="StatusEffectID":
			if effect.unit.Name!="StatusEffectID" or int(effect.bonus.Value)!=1831:return false
		elif source_darkness or kind not in ["HPHealDecreasePercent","HPPotionDecreasePercent"] or effect.unit.Name!="Percentage":return false
	if source_darkness and darkness_rows.size()!=3:return false
	var was_slowed: bool=source_option_debuffs.get(origin,{}).has("movement")
	source_option_sequence += 1
	source_option_debuffs[origin]={"remaining":duration,"effects":effects.duplicate(true),"sequence":source_option_sequence}
	if source_darkness:source_option_debuffs[origin].movement=movement
	if source_darkness or was_slowed:_refresh_source_option_speed()
	if source_option_cannot_see():
		motion.cancel_attack()
		_stop_chasing_concealed_player()
		sight_cached = false
		sight_clock = 0
		if is_inside_tree():show_status_text("시야 차단")
	return true

const PETRIFICATION_CONTROL_FLAGS := [
	"CannotMove","CannotAttack","CannotCastSpell","CannotCastSkill",
	"CannotUseItem","CannotTeleport","CannotLoot",
]

func apply_source_option_petrification(origin: String,duration: float,effects: Array) -> bool:
	if dead or origin.is_empty() or duration<=0.0 or status_immunities.has("lapidification") or source_option_petrified():return false
	var seen: Dictionary={}
	for effect: Dictionary in effects:
		var kind: String=effect.type.Name
		var bonus: Dictionary=effect.bonus
		if seen.has(kind) or int(effect.link.CharacterLevel)!=0 or int(effect.link.CharacterClass)!=0 or int(effect.link.MinSpellLevel)!=0:return false
		seen[kind]=true
		if kind=="SpecialResistance":
			if effect.unit.Name!="Percentage" or int(bonus.BonusApplicationTypeID)!=2 or int(bonus.BonusApplicationTargetID)!=2 or int(bonus.Value)!=1000000:return false
		else:
			if int(bonus.BonusApplicationTypeID)!=0 or int(bonus.BonusApplicationTargetID)!=0:return false
			if kind=="StatusEffectID":
				if effect.unit.Name!="StatusEffectID" or int(bonus.Value)!=51:return false
			elif kind not in PETRIFICATION_CONTROL_FLAGS or effect.unit.Name!="TrueFalse" or int(bonus.Value)!=1:return false
	if seen.size()!=PETRIFICATION_CONTROL_FLAGS.size()+2:return false
	source_option_sequence+=1
	source_option_debuffs[origin]={"remaining":duration,"effects":[],"sequence":source_option_sequence,"petrified":true}
	_source_petrification_origin=origin
	motion.cancel_attack()
	_stop_chasing_concealed_player()
	if is_inside_tree():show_status_text("석화")
	return true

func source_option_petrified() -> bool:
	if _source_petrification_origin.is_empty():return false
	var entry: Variant=source_option_debuffs.get(_source_petrification_origin)
	return entry is Dictionary and entry.has("petrified")

func source_option_cannot_see() -> bool:
	if dead:return false
	if _debuff_cannot_see:return true
	for entry: Dictionary in source_option_debuffs.values():
		if float(entry.remaining) <= 0:continue
		for effect: Dictionary in entry.effects:
			if effect.type.Name == "CannotSee" and int(effect.bonus.Value) == 1:return true
	return false

func configure_totem_venom(origin: String, interval: float, raw_percent: int, minimum: int, maximum: int, policy_id: String) -> bool:
	# Explicit host adapter: source rate/min/max, local tick and clamp procedure.
	if dead or status_immunities.has("poison") or origin != "totem:17524" or not source_option_debuffs.has(origin):return false
	if not is_finite(interval) or interval < 0.25 or interval > 10 or raw_percent < 0 or raw_percent > 1000000 or minimum <= 0 or maximum < minimum:return false
	var damage := clampi(int(floor(float(max_hp)*float(raw_percent)/1000000.0)),minimum,maximum)
	source_option_debuffs[origin]["venom"] = {"clock":interval,"interval":interval,"damage":damage,"policy":policy_id}
	if is_inside_tree():show_status_text("중독")
	return true
func prune_source_option_debuffs(enabled: Dictionary, origin_prefix: String = "") -> void:
	var speed_changed: bool=false
	for origin: String in source_option_debuffs.keys():
		if origin_prefix.is_empty() and (origin.begins_with("skill:") or origin.begins_with("totem:") or origin.begins_with(PROC_DEBUFF_PREFIX)): continue
		if not origin_prefix.is_empty() and not origin.begins_with(origin_prefix): continue
		if dead or not enabled.has(origin):
			speed_changed=source_option_debuffs[origin].has("movement") or speed_changed
			source_option_debuffs.erase(origin)
	if speed_changed:_refresh_source_option_speed()

func _refresh_source_option_speed() -> void:
	_source_option_move_multiplier=1.0
	for origin: String in source_option_debuffs:
		_source_option_move_multiplier=minf(_source_option_move_multiplier,float(source_option_debuffs[origin].get("movement",1.0)))
func source_equipment_modifier(key: String) -> float:
	if not is_instance_valid(world_controller) or world_controller.original_skills==null:return 0
	return world_controller.original_skills.status.modifier(self,key)

func source_option_healing(amount: int,potion: bool=false) -> int:
	var maximum: int=maxi(EQUIPMENT523_INVOKE_DEBUFF.healing_weight(self,potion),maxi(0,int(source_equipment_modifier("source_potion_heal_decrease_raw" if potion else "source_hp_heal_decrease_raw"))))
	for entry: Dictionary in source_option_debuffs.values():
		for effect: Dictionary in entry.effects:
			if effect.type.Name==("HPPotionDecreasePercent" if potion else "HPHealDecreasePercent"):maximum=maxi(maximum,int(effect.bonus.Value))
	# Native Percentage uses 1,000,000 raw units for 100%. Keep raw values,
	# clamp the resulting recovery at zero; never turn healing into damage.
	return maxi(0,int(float(amount)*(1.0-clampf(float(maximum)/1000000.0,0,1))))

func advance_source_option_debuffs(delta: float) -> void:
	var speed_changed: bool=false
	for origin: String in source_option_debuffs.keys():
		if not source_option_debuffs.has(origin):continue
		var entry: Dictionary = source_option_debuffs[origin]
		var active_delta := minf(maxf(0,delta),maxf(0,float(entry.remaining)))
		entry.remaining -= maxf(0,delta)
		var born := life_id
		var sequence := int(entry.get("sequence",-1))
		if entry.has("venom"):
			entry.venom.clock -= active_delta
			while float(entry.venom.clock) <= 0.000001 and not dead:
				if life_id != born or int(source_option_debuffs.get(origin,{}).get("sequence",-2)) != sequence:break
				entry.venom.clock += float(entry.venom.interval)
				take_damage(int(entry.venom.damage),false,"poison")
		if life_id == born and int(source_option_debuffs.get(origin,{}).get("sequence",-2)) == sequence and (dead or float(entry.remaining) <= 0):
			speed_changed=entry.has("movement") or speed_changed
			source_option_debuffs.erase(origin)
	if speed_changed:_refresh_source_option_speed()

func hit_armor_class() -> int:
	# A native NPC hits with its original NpcClass.AC as-is: a positive AC is
	# worse armor and makes it easier to hit (physical_hit_chance).
	var base: int = armor_class
	var source523 = _patch523_service()
	if source523 == null: return base
	var buffs: Dictionary = source523.extensions.actor_values(self)
	return base-int(buffs.get("ArmorClass",0))-int(buffs.get("ArmorClassBonus",0))

func _patch523_service() -> RefCounted:
	return world_controller.get("patch523_npc_spells") if is_instance_valid(world_controller) else null

func source_523_speed_factor() -> float:
	var source523 = _patch523_service()
	var native_speed: float=source523.extensions.remaining.speed(self) if source523 != null else 1.0
	# move_speed already holds slow_multiplier: the stronger of it and a debuff's
	# MoveSpeedDecrease counts, not both.
	return native_speed*_source_option_move_multiplier*minf(1.0,_debuff_move_factor/slow_multiplier)

func effective_source_attribute(attribute: String) -> float:
	if is_instance_valid(world_controller) and world_controller.get("growth")!=null:return float(world_controller.growth.guardian_combat.attribute(self,attribute).after)
	return float(source_m_original.get(attribute.capitalize(),0))


