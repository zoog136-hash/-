extends RefCounted
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
## The one owner of an original NpcClass's attacks on the player (2026-12-24 user
## decision "몬스터 공격력 원본대로해"): one NpcAttack row per attack
## (npc_attack_rows523.gd), its own dice or spell and its own range. The attack
## clock, the hit and damage formulas and the pixels of a range step stay the
## game's own. A class without a row that can run keeps the game's basic strike.
const ROWS = preload("res://scripts/monsters/npc_attack_rows523.gd")
const AI_POLICY = preload("res://scripts/monsters/monster_ai_policy.gd")
const DEBUFF_TIME = preload("res://scripts/crafting/debuff_time_decrease523.gd")
const DEBUFF_VIEW = preload("res://scripts/ui/player_debuffs523.gd")
const BUILD_FLAGS = preload("res://scripts/boot/build_flags.gd")
const DEFAULT_MANIFEST_SHA = "ca260fc0481076fd9de0327cbb4b24df45d75d47d16b4fc6578713a44aff4a64"
const CATALOG = preload("res://scripts/monsters/patch523_npc_catalog.gd")
## Its mr_coefficient_unit_raw is the MR part of SpellHitProbabilityMultiplier.
const MR_POLICY = preload("res://scripts/crafting/patch523_enhancement.gd")
## Kinds with a resistance stat of their own on the character sheet.
const RESISTED := ["stun","hold","fear","silence","poison"]
const AURA = preload("res://scripts/crafting/enchant_aura523.gd")
const DEFAULT_EFFECT_SHA = "507d5e16fe860ad38960adabc2673693fb9479adff3e4b5294561c78c73c54cf"
const PREVIOUS_EFFECT_SHA = "f9e9ce484e45e83fa0cb98a60a3778dc0f482d59968bda4c7ac6a8a602b79f2d"
var catalog: CATALOG = CATALOG.new():
	set(value):
		catalog = value
		attack_rows.catalog = value
		attack_rows.reset()
var attack_rows = ROWS.new()
## A mobile monster walks up to the row it chose. One that could not start it for
## this long (no path, a held body) takes a row that reaches the player instead.
const REACH_PATIENCE_MSEC: int = 3000
## instance id -> {"life", "row", "at"}: the row of the next attack.
var choices: Dictionary = {}
## instance id -> {"life", row id -> time it may be chosen again}.
var reuse: Dictionary = {}
var row_rng := RandomNumberGenerator.new()
## Game time of this service (ms), so a pause does not run a wait out.
var _clock_msec: float = 0.0
var source_effects = preload("res://scripts/monsters/patch523_effect_frames.gd").new()
var compatibility = preload("res://scripts/monsters/patch523_boss_compat.gd").new()
var extensions = preload("res://scripts/monsters/patch523_npc_extensions.gd").new()
## 끌어당기기, 장판 and 묶음 시전.
var fields = preload("res://scripts/monsters/npc_field_spells523.gd").new()
var world: Node
var host_enabled: bool = false
var pending: Dictionary = {}
var followups: Dictionary = {}
var effect_status: Dictionary = {}
var player_buffs: Dictionary = {}:
	set(value):
		player_buffs = value
		player_changes += 1
## Grows whenever a debuff lands, ends, is refreshed or is taken away: what the
## player sees of them follows it (player_debuffs523.gd).
var player_changes: int = 0
## Move and attack speed the player's speeds were last set with.
var _speed_debuffs: Array = [0.0,0.0]
## The last debuff name shown over the player and its time.
var _named: Array = []
var _guard_kinds: Dictionary = {}
var last_event: Dictionary = {}
var generation: int = -1
const EFFECT_TEXTURE_LIMIT: int = 64 * 1024 * 1024
var effects: Array[Node2D] = []
# Active source effects and their child layers share one texture ledger.
var _effect_texture_budget: Dictionary = {"limit":EFFECT_TEXTURE_LIMIT,"used":0,"reserved":0}
var effect_manifest: String = ""
var effect_manifest_sha: String = ""
var input_status: Dictionary = {}

func _init() -> void:
	attack_rows.catalog = catalog
	fields.configure(self)

func configure(scene: Node) -> bool:
	world = scene
	attack_rows.catalog = catalog
	host_enabled = true
	var path: String = ""; var digest: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--patch523-npc-catalog="): path = arg.trim_prefix("--patch523-npc-catalog=")
		if arg.begins_with("--patch523-npc-sha256="): digest = arg.trim_prefix("--patch523-npc-sha256=")
		if arg.begins_with("--patch523-effect-manifest="): effect_manifest = arg.trim_prefix("--patch523-effect-manifest=")
		if arg.begins_with("--patch523-effect-manifest-sha256="): effect_manifest_sha = arg.trim_prefix("--patch523-effect-manifest-sha256=")
	source_effects.load_settings()
	# Original data and visual delivery are independent. No old manifest is
	# selected as a default/fallback, and no unowned new visual pin is fabricated.
	source_effects.records.clear()
	source_effects.root_path = ""
	source_effects.error = "current523_visual_pin_pending"
	var loaded: bool = catalog.configure_original()
	input_status = {"mode":"current523_original","legacy_catalog_input_ignored":not path.is_empty() or not digest.is_empty(),
		"legacy_effect_input_deferred":not effect_manifest.is_empty() or not effect_manifest_sha.is_empty(),
		"visual":"independent_current_visual_pin_required"}
	compatibility.configure(self)
	extensions.configure(self)
	extensions.enabled = true # Spells with an MP cost, heals, buffs and cancels are part of play.
	return loaded

func clear() -> void:
	extensions.clear()
	compatibility.clear()
	fields.clear()
	if is_instance_valid(world) and is_instance_valid(world.get("player")):
		world.player.set("source_523_movement_blocked",false)
	var old_actions: Array = pending.values()
	pending.clear(); choices.clear(); reuse.clear(); followups.clear(); last_event.clear(); effect_status.clear()
	if not player_buffs.is_empty(): player_buffs = {}
	sync_restrictions()
	for action: Dictionary in old_actions:
		var actor: Node = action.actor.get_ref()
		if is_instance_valid(actor) and int(actor.life_id) == int(action.life) and actor.motion.get_instance_id() == int(action.motion_id) and int(actor.motion.sequence) == int(action.sequence):
			actor.motion.cancel_attack()
	for effect: Node2D in effects:
		if is_instance_valid(effect): effect.clear(); effect.queue_free()
	effects.clear()

func tick(delta: float) -> void:
	_clock_msec += maxf(0.0,delta)*1000.0
	if int(world.get("combat_generation")) != generation or int(world.get("hp")) <= 0:
		clear(); generation = int(world.get("combat_generation"))
	if host_enabled: extensions.tick_player(delta)
	for id: int in player_buffs.keys():
		player_buffs[id].remaining -= maxf(0.0,delta)
		if float(player_buffs[id].remaining) > 0.0: continue
		var ended: Dictionary = player_buffs[id]
		player_buffs.erase(id)
		player_changes += 1
		_start_chain(ended)
	if is_instance_valid(world.get("player")):
		world.player.set("source_523_movement_blocked",blocks("CannotMove"))
	for key: int in pending.keys():
		var action: Dictionary = pending[key]
		var actor: Node = action.actor.get_ref()
		if not valid_action(actor,action) or not actor.motion.active or int(actor.motion.sequence) != int(action.sequence):
			compatibility.remove_marker(action.get("compat_warning")); pending.erase(key)
	for key: int in followups.keys():
		var action: Dictionary = followups[key]
		var actor: Node = action.actor.get_ref()
		if not valid_action(actor,action) or int(actor.motion.sequence) != int(action.sequence) or actor.is_stunned() or actor.is_feared() or not actor._target_attackable() or bool(actor.get("returning_home")) or silenced_for_attack(actor,action.attack): followups.erase(key)
	# Untyped: a list can hold an effect freed with the monster it was on, and the
	# engine refuses to hand a freed object to a typed parameter.
	if not effects.is_empty(): effects = effects.filter(func(effect: Variant) -> bool: return is_instance_valid(effect) and not effect.is_queued_for_deletion())
	compatibility.tick(delta)
	fields.tick(delta)
	sync_restrictions()
	extensions.tick_environment(delta)

func forget(actor: Node) -> void:
	extensions.remaining.forget(actor)
	compatibility.forget(actor)
	fields.forget(actor)
	var action: Dictionary = pending.get(actor.get_instance_id(),{})
	pending.erase(actor.get_instance_id()); followups.erase(actor.get_instance_id())
	choices.erase(actor.get_instance_id()); reuse.erase(actor.get_instance_id())
	for effect: Variant in effects.duplicate():
		if is_instance_valid(effect) and (effect.get_parent() == actor or int(effect.get_meta("patch523_owner_id",0)) == actor.get_instance_id()):
			effect.clear(); effect.queue_free(); effects.erase(effect)
	if not action.is_empty() and int(actor.life_id) == int(action.life) and actor.motion.get_instance_id() == int(action.motion_id) and int(actor.motion.sequence) == int(action.sequence): actor.motion.cancel_attack()

func valid_actor(actor: Node) -> bool:
	if not is_instance_valid(actor) or bool(actor.get("dead")): return false
	var id: int = int(actor.get("source_m_npc_id"))
	if id < 0: return false
	var source: Dictionary = catalog.content.get("tables",{}).get("NpcClass",{}).get(str(id),{}).get("row",{}) if catalog.source_available else {}
	var original: Variant = actor.get("source_m_original")
	return not source.is_empty() and not bool(source.get("TestNPC",false)) and original is Dictionary and int(original.get("ID",-1)) == id and int(original.get("Sprite",-1)) == int(source.get("Sprite",-2))

func owns_actor(actor: Node) -> bool:
	if not host_enabled or not valid_actor(actor) or actor.get("local_power") == true: return false
	var plan: Dictionary = attack_rows.plan(self,int(actor.source_m_npc_id))
	if plan.is_empty(): return false
	# Seven classes only cast spells with an MP cost. Without MP they strike with
	# the game's basic attack instead of standing still.
	return bool(plan.free) or plan.picks.any(func(row: Dictionary) -> bool: return extensions.can_pay(actor,row.spell))

## The rows of a class are read when its first monster is set up, never in the
## frame of an attack.
func prepare(npc_id: int) -> void:
	if host_enabled and catalog.source_available: attack_rows.plan(self,npc_id)

func _reach(actor: Node, row: Dictionary) -> float:
	return float(row.reach) if float(row.reach) > 0.0 else float(actor.current_attack_range())

func _usable(actor: Node, row: Dictionary) -> bool:
	if not bool(row.native): return true
	if actor.is_silenced() and not bool(row.through_silence): return false
	if not fields.zones.is_empty() and fields.waits(actor,row): return false
	return int(row.cost) == 0 or extensions.can_pay(actor,row.spell)

## One row by its Prob weight. `within` limits it to rows that reach that far; a
## player nearer than a spell's MinCastRange rules that spell out.
func _pick(actor: Node, plan: Dictionary, within: float = 0.0, distance: float = INF) -> Dictionary:
	var waits: Dictionary = reuse.get(actor.get_instance_id(),{})
	if not waits.is_empty() and int(waits.life) != int(actor.life_id): waits = {}
	var now: int = int(_clock_msec)
	var picks: Array = plan.picks
	var weights: Array[int] = plan.weights
	for honour_waits: bool in ([true,false] if not waits.is_empty() else [false]):
		var total: int = 0
		for i: int in picks.size():
			if _choosable(actor,picks[i],within,waits,now,honour_waits,distance): total += weights[i]
		if total <= 0: continue
		var roll: int = row_rng.randi_range(1,total)
		for i: int in picks.size():
			if not _choosable(actor,picks[i],within,waits,now,honour_waits,distance): continue
			roll -= weights[i]
			if roll <= 0: return picks[i]
	return {}

func _choosable(actor: Node, row: Dictionary, within: float, waits: Dictionary, now: int, honour_waits: bool, distance: float) -> bool:
	return _usable(actor,row) and float(row.near) <= distance and (within <= 0.0 or _reach(actor,row) >= within) and not (honour_waits and int(waits.get(row.id,0)) > now)

## The row of the monster's next attack: the queued NextAttack, else the row
## chosen by Prob, kept until it starts. A body that cannot walk takes only rows
## that reach the player where they stand.
func next_row(actor: Node, distance: float) -> Dictionary:
	var key: int = actor.get_instance_id()
	var plan: Dictionary = attack_rows.plan(self,int(actor.source_m_npc_id))
	if plan.is_empty(): return {}
	var fixed: bool = actor.get("source_host_stationary") == true or (actor.has_method("is_held") and actor.is_held())
	if followups.has(key):
		var queued: Dictionary = followups[key]
		if distance <= float(queued.reach) or not (fixed or int(_clock_msec)-int(queued.at) >= REACH_PATIENCE_MSEC): return queued.row
		followups.erase(key)
	var choice: Dictionary = choices.get(key,{})
	var row: Dictionary = choice.get("row",{})
	var now: int = int(_clock_msec)
	if row.is_empty() or int(choice.life) != int(actor.life_id) or not _usable(actor,row) or float(row.near) > distance:
		row = _pick(actor,plan,0.0,distance)
		if row.is_empty(): return {}
		choices[key] = {"life":int(actor.life_id),"row":row,"at":now}
		choice = choices[key]
	if distance > _reach(actor,row):
		if fixed or now-int(choice.at) >= REACH_PATIENCE_MSEC:
			var near: Dictionary = _pick(actor,plan,distance,distance)
			if not near.is_empty(): row = near
			choices[key] = {"life":int(actor.life_id),"row":row,"at":now}
	return row

## Pixels the monster's current or next attack reaches; 0: not this owner's.
func reach(actor: Node, distance: float) -> float:
	var action: Dictionary = pending.get(actor.get_instance_id(),{})
	if not action.is_empty() and int(action.life) == int(actor.life_id): return float(action.reach)
	var row: Dictionary = next_row(actor,distance)
	return _reach(actor,row) if not row.is_empty() else 0.0

func valid_action(actor: Node, action: Dictionary) -> bool:
	return valid_actor(actor) and int(actor.get("life_id")) == int(action.life) and actor.motion.get_instance_id() == int(action.motion_id) and int(world.get("combat_generation")) == int(action.generation) and is_instance_valid(world.get("player")) and world.player.get_instance_id() == int(action.target) and int(world.get("hp")) > 0

## The timed effects of a spell on the player (npc_attack_rows523.gd status()).
func status_plan(spell_id: int) -> Dictionary:
	return attack_rows.status(self,spell_id)

const ELEMENTS := {1:"fire",2:"water",3:"wind",4:"earth"}
const FLAGS := ["CannotMove","CannotUseItem","CannotAttack","CannotCastSpell","CannotCastSkill","CannotLoot","CannotTeleport","Stunned","Invulnerable","CannotHealed"]
## The player's own numbers a debuff changes. Every one has a reader in the game.
const NUMBERS := ["MeleeHit","RangeHit","MagicHit","MeleeDamage","RangeDamage","ArmorClassBonus","ArmorClass","MagicResist","RangeEvasion","DamageReduction",
	"HPHealDecreasePercent","HPPotionDecreasePercent","PoisonDamageDiceNumber","PoisonDamageDiceSpotCount","MoveSpeedDecrease","AttackSpeedBonus",
	"AttackedMeleeDamageScale","AttackedRangeDamageScale","AttackedMagicDamageScale","AttackedDarkDamageScale","ChainBuffClassID","ChainBuffDuration"]

func buff_values(id: int) -> Dictionary:
	var result: Dictionary = {}
	for name: String in FLAGS:
		if attack_rows.scalar("BuffBonus",id,name) == 1: result[name] = 1
	for name: String in NUMBERS:
		var values: Array = attack_rows.values("BuffBonus",id,name)
		if values.size() == 1 and values[0] != 0: result[name] = values[0]
	# SpecialResistance names its SpecialResistanceType (application type 2).
	for term: Array in attack_rows.terms("BuffBonus",id).get("SpecialResistance",[]):
		if term[2] == 2: result["SpecialResistance:%d" % term[3]] = term[0]
	# ElementalResistance names its ElementalType (application type 3).
	for term: Array in attack_rows.terms("BuffBonus",id).get("ElementalResistance",[]):
		if term[2] == 3 and ELEMENTS.has(int(term[3])): result["ElementalResistance:%s" % ELEMENTS[int(term[3])]] = term[0]
	return result

func sync_restrictions() -> void:
	if is_instance_valid(world) and is_instance_valid(world.get("player")):
		world.player.set("source_523_movement_blocked",blocks("CannotMove"))
		if world.player.has_method("set_source_523_restrictions"):
			world.player.set_source_523_restrictions({"spell":blocks("CannotCastSpell"),"stunned":blocks("Stunned"),"attack":blocks("CannotAttack"),"skill":blocks("CannotCastSkill"),"poisoned":blocks("PoisonDamageDiceNumber")})
		if world.has_method("set_forced_form523"): world.set_forced_form523(extensions.FORCED_FORM.running(player_buffs) if not player_buffs.is_empty() else 0)
	var speeds: Array = [modifier("MoveSpeedDecrease"),modifier("AttackSpeedBonus")]
	if speeds != _speed_debuffs:
		_speed_debuffs = speeds
		if is_instance_valid(world) and world.has_method("_refresh_speed_modifiers"): world._refresh_speed_modifiers()

func damage_spec(attack: Dictionary, spell: Dictionary = {}) -> Dictionary:
	var id: int = int(spell.get("ID",0))
	var native_spell: bool = bool(attack.get("IsSpell",false))
	var base: int = int(attack_rows.scalar("SpellBonus",id,"SpellDamageBase","Value")) if native_spell else int(attack.get("DiceBonus",0))
	var count: int = int(attack_rows.scalar("SpellBonus",id,"SpellDamageDiceNumber","Value")) if native_spell else int(attack.get("DiceCount",0))
	var spots: int = int(attack_rows.scalar("SpellBonus",id,"SpellDamageDiceSpotCount","Value")) if native_spell else int(attack.get("DiceSpots",0))
	if base < 0 or count < 0 or count > 1000 or spots < 0 or spots > 1000000 or (count > 0 and spots <= 0) or (base == 0 and count == 0): return {}
	return {"base":base,"count":count,"spots":spots}

## Kept per spell: the full check walks every bonus row of the spell.
func guard_attack_kind(spell: Dictionary, fallback: String = "magic") -> String:
	if spell.is_empty(): return fallback
	if catalog.source_mode != "current523_original" or catalog.source_identity.is_empty(): return _guard_attack_kind(spell,fallback)
	var key: Array = [int(spell.get("ID",0)),fallback]
	if not _guard_kinds.has(key): _guard_kinds[key] = _guard_attack_kind(spell,fallback)
	return _guard_kinds[key]

func _guard_attack_kind(spell: Dictionary, fallback: String) -> String:
	# SpellAttackType is a typed guard context, not a replacement damage formula.
	var id: int = int(spell.get("ID",0))
	if id <= 0 or catalog.row("SpellClass",id).is_empty(): return fallback
	var found: Array = []
	for detail: Dictionary in catalog.bonuses("SpellBonus",id):
		if detail.type.get("Name","") != "SpellAttackType": continue
		if int(detail.type.get("UnitID",-1)) != 10431 or int(detail.unit.get("ID",-1)) != 10431 or detail.unit.get("Name","") != "AttackTypeID": return fallback
		if int(detail.link.get("MinSpellLevel",0)) != 0 or int(detail.bonus.get("BonusApplicationTypeID",-1)) != 0 or int(detail.bonus.get("BonusApplicationTargetID",-1)) != 0: return fallback
		var value: Variant = detail.bonus.get("Value")
		if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value)) or float(value) != floorf(float(value)): return fallback
		var attack: int = int(value)
		var expected: String = str({1:"Melee",2:"Range",3:"Magic"}.get(attack,""))
		if expected.is_empty() or catalog.row("AttackType",attack).get("Name","") != expected: return fallback
		found.append({1:"melee",2:"ranged",3:"magic"}[attack])
	return str(found[0]) if found.size() == 1 else fallback

func support_reason(attack: Dictionary) -> String:
	if not bool(attack.get("IsSpell",false)): return "사용 가능 · 기본 공격" if not damage_spec(attack).is_empty() else "기본 피해 정의 확인 필요"
	var id: int = int(attack.get("SpellID",0))
	var spell: Dictionary = catalog.row("SpellClass",id)
	if spell.is_empty(): return "주문 정의 미확보"
	if compatibility.handles(spell): return "사용 가능 · TWILIGHT 자체 후속/지면/소환 규칙"
	if extensions.handles(spell): return "사용 가능 · 자체 대상/해제 계약"
	if extensions.flat_cost_supported(spell) and not fields.spec(spell).is_empty(): return "사용 가능 · 끌어당기기/장판/묶음"
	if bool(spell.get("TestSpell",false)): return "테스트 정의 · 실행 보류"
	if int(spell.get("TargettingTypeID",0)) not in [1,2] or not ROWS.HOSTILE_KINDS.has(int(spell.get("TargetKindID",0))): return "대상·장판·소환 해석 필요"
	if not extensions.flat_cost_supported(spell) or (int(spell.get("MPCost",0)) > 0 and not extensions.enabled): return "자원 소모 계약 필요"
	var category: int = int(spell.get("SpellCategoryID",0))
	if category == 4: return "회복 주문 · 대상 선택 해석 필요"
	if category == 8: return "사용 가능 · 일부 상태" if not status_plan(id).is_empty() or not damage_spec(attack,spell).is_empty() else "상태 수식·효과 해석 필요"
	if category not in [1,10]: return "주문 종류 실행 규칙 필요"
	return "사용 가능 · 공격" if not damage_spec(attack,spell).is_empty() else "피해 정의 확인 필요"

func supported(attack: Dictionary) -> bool:
	return support_reason(attack).begins_with("사용 가능")

func silenced_for_attack(actor: Node, attack: Dictionary) -> bool:
	if not bool(attack.get("IsSpell",false)) or not actor.is_silenced(): return false
	# Caster permission is separate from the target's CannotCastSpell/Skill.
	return attack_rows.scalar("SpellBonus",int(attack.get("SpellID",0)),"IgnoreCannotCastSpell","TrueFalse") != 1

func try_begin(actor: Node, line_of_sight: bool, explicit_attack_id: int = -1) -> bool:
	if not host_enabled or not valid_actor(actor) or not line_of_sight: return false
	if pending.has(actor.get_instance_id()) or actor.motion.active or float(actor.attack_cooldown) > 0 or actor.is_stunned() or actor.is_feared() or not actor._target_attackable(): return false
	var distance: float = actor.global_position.distance_to(world.player.global_position)
	if explicit_attack_id < 0:
		var linked: Dictionary = compatibility.take_ready(actor)
		if not linked.is_empty() and distance <= float(linked.action.reach):
			var source_attack: Dictionary = linked.action.attack
			var child_spell: Dictionary = catalog.row("SpellClass",int(linked.spell_id))
			if compatibility.handles(child_spell) and not (actor.is_silenced() and catalog.scalar("SpellBonus",int(child_spell.ID),"IgnoreCannotCastSpell","TrueFalse") != 1):
				var began: bool = begin_action(actor,source_attack,[],"host_conditional_NextSpell_at_source_minimum_delay",child_spell,linked)
				if began: compatibility.waiting.erase(linked)
				return began
	var key: int = actor.get_instance_id()
	var attack: Dictionary = {}
	var seen: Array = []
	var selection: String = "NpcAttack.Prob"
	if explicit_attack_id > 0:
		attack = catalog.attack(int(actor.source_m_npc_id),explicit_attack_id)
		selection = "explicit_host_start_attack_id"
		followups.erase(key)
		if attack.is_empty(): return false
	elif followups.has(key):
		var queued: Dictionary = followups[key]
		if distance > float(queued.reach): return false
		followups.erase(key)
		if valid_action(actor,queued) and int(actor.motion.sequence) == int(queued.sequence) and not fields.waits(actor,queued.row):
			attack = queued.attack; seen = queued.chain.duplicate()
			selection = "exact_source_NextAttack_at_host_clock"
	if attack.is_empty():
		var row: Dictionary = next_row(actor,distance)
		if row.is_empty() or distance > _reach(actor,row): return false
		attack = row.attack
	var kept: Dictionary = _row_for(actor,attack)
	if not bool(kept.runs) or not _usable(actor,kept) or distance > _reach(actor,kept): return false
	return begin_action(actor,attack,seen,selection)

## The kept row of an attack; an attack outside the class plan reads its own.
func _row_for(actor: Node, attack: Dictionary) -> Dictionary:
	var plan: Dictionary = attack_rows.plan(self,int(actor.source_m_npc_id))
	var row: Dictionary = plan.get("by_id",{}).get(int(attack.ID),{})
	return row if not row.is_empty() else attack_rows._compile(self,attack)

func begin_action(actor: Node, attack: Dictionary, seen: Array, selection: String, spell_override: Dictionary = {}, linked: Dictionary = {}) -> bool:
	var key: int = actor.get_instance_id()
	var row: Dictionary = _row_for(actor,attack)
	var native_spell: bool = bool(row.native)
	var kind: String = str(row.kind)
	var style: String = "magic" if native_spell else (str(actor.motion.profile.motion_style) if kind == "melee" else "bow")
	var speed: float = float(actor.attack_speed_factor()) if actor.has_method("attack_speed_factor") else 1.0
	var sequence: int = actor.motion.begin_attack(minf(.68,float(actor.attack_interval)*.75)/speed,world.player.global_position-actor.global_position,style,actor.motion.profile.marker_for(style))
	if sequence < 0: return false
	if actor is TwilightMonster: actor.last_attack_row = row
	choices.erase(key)
	if int(row.wait_msec) > 0:
		if int(reuse.get(key,{}).get("life",-1)) != int(actor.life_id): reuse[key] = {"life":int(actor.life_id)}
		reuse[key][row.id] = int(_clock_msec)+int(row.wait_msec)
	pending[key] = {"actor":weakref(actor),"life":actor.life_id,"generation":world.combat_generation,"target":world.player.get_instance_id(),"sequence":sequence,"motion_id":actor.motion.get_instance_id(),"attack":attack,"row":row,"reach":_reach(actor,row),"kind":kind,"chain":seen}
	if not spell_override.is_empty():
		pending[key]["spell_override"] = spell_override
		pending[key]["compat_point"] = linked.point
		pending[key]["compat_warning"] = linked.marker
	actor.attack_cooldown = AI_POLICY.attack_interval(float(actor.attack_interval),bool(actor.enraged))/speed
	actor.velocity = Vector2.ZERO
	var spell: Dictionary = spell_override if not spell_override.is_empty() else row.spell
	# SpellClass.Name is an internal label ("NPC_island shelob storm1").
	if native_spell and BUILD_FLAGS.developer_ui(): world.show_combat_number(actor.global_position+Vector2(0,-actor.visual_height-22),str(spell.get("Name","")),Color("efbd75"))
	last_event = {"phase":"cast","attack_id":attack.ID,"spell_id":spell.get("ID",0),"selection":selection,"native_cast_delay_raw":spell.get("CastDelay",0),"native_fixed_delay_raw":attack.get("FixedDelayTime",0)}
	if native_spell: emit_effect(actor,spell,"CasterEffectSpriteID",actor.global_position)
	return true

func cancel(actor: Node, sequence: int) -> void:
	compatibility.cancel(actor,sequence)
	var action: Dictionary = pending.get(actor.get_instance_id(),{})
	if int(action.get("sequence",-1)) == sequence:
		compatibility.remove_marker(action.get("compat_warning")); pending.erase(actor.get_instance_id())
	var queued: Dictionary = followups.get(actor.get_instance_id(),{})
	if int(queued.get("sequence",-1)) == sequence: followups.erase(actor.get_instance_id())

func release(actor: Node, sequence: int) -> bool:
	var started: int = FRAME_HITCH.now()
	var released: bool = _release_timed(actor, sequence)
	FRAME_HITCH.detail("npc523.release", started)
	return released

func _release_timed(actor: Node, sequence: int) -> bool:
	var key: int = actor.get_instance_id()
	var action: Dictionary = pending.get(key,{})
	if action.is_empty() or int(action.sequence) != sequence: return false
	pending.erase(key) # Consume before callbacks and reentrant death/map transitions.
	compatibility.remove_marker(action.get("compat_warning"))
	if not valid_action(actor,action) or actor.motion.sequence != sequence or not actor.motion.active or not actor.motion.released or actor.is_stunned() or actor.is_feared() or not actor._target_attackable(): return true
	if actor.global_position.distance_to(world.player.global_position) > float(action.reach) or not world._has_line_of_sight_world(actor.global_position,world.player.global_position): return true
	var attack: Dictionary = action.attack
	var native_spell: bool = bool(attack.get("IsSpell",false))
	var row: Dictionary = action.row
	var spell: Dictionary = action.get("spell_override",row.spell)
	if native_spell and actor.is_silenced() and not bool(row.through_silence if not action.has("spell_override") else attack_rows.scalar("SpellBonus",int(spell.get("ID",0)),"IgnoreCannotCastSpell","TrueFalse") == 1): return true
	var id: int = int(spell.get("ID",0))
	var hit: bool = false
	var harmful: bool = true
	var raw: int = 0
	if native_spell and int(spell.get("MPCost",0)) > 0:
		if not extensions.enabled or not extensions.flat_cost_supported(spell) or not extensions.can_pay(actor,spell): return true
		actor.mp -= int(spell.MPCost)
	if native_spell and int(spell.get("HPCost",0)) > 0: # Its own HP; a cost never kills it.
		actor.hp = maxi(1,int(actor.hp)-int(spell.HPCost))
		actor.hp_bar.value = actor.hp
	if native_spell and extensions.handles(spell): harmful = extensions.harmful(spell)
	if native_spell and not fields.spec(spell).is_empty():
		var landed: bool = fields.release(actor,spell)
		last_event = {"phase":"impact","npc":int(actor.source_m_npc_id),"attack_id":attack.ID,"spell_id":id,"raw":0,"host_resolved":landed,"field":fields.spec(spell).kind}
		if valid_action(actor,action): queue_next_attack(actor,action)
		return true
	if harmful and float(row.area) > 0.0 and not action.has("spell_override") and actor.global_position.distance_to(world.player.global_position) > float(row.area):
		# Cast in the row's range, but the area around the caster ends before the player.
		last_event = {"phase":"impact","npc":int(actor.source_m_npc_id),"attack_id":attack.ID,"spell_id":id,"raw":0,"host_resolved":false,"outside_area":true}
		emit_effect(actor,spell,"EffectSpriteID",actor.global_position)
		queue_next_attack(actor,action)
		return true
	if native_spell and extensions.handles(spell):
		hit = extensions.release(actor,spell,true)
	elif native_spell and compatibility.handles(spell):
		hit = bool(compatibility.release(actor,spell,action).get("hit",false))
	else:
		var dice: Dictionary = row.dice if not action.has("spell_override") else damage_spec(attack,spell)
		if not dice.is_empty():
			raw = CATALOG.roll_damage(dice,world.rng)
			if not native_spell and str(action.kind) == "ranged" and int(row.ammo) > 0 and actor is TwilightMonster and world.get("combat_flights") != null:
				# The arrow owns this hit from here on.
				actor.fire_npc_arrow(raw,int(row.ammo))
				queue_next_attack(actor,action)
				return true
			var before_hp: int = int(world.hp)
			var hit_started: int = FRAME_HITCH.now()
			hit = bool(world.resolve_patch523_npc_hit(actor,raw,spell,str(action.kind)))
			FRAME_HITCH.detail("npc523.hit", hit_started)
			if hit and int(spell.get("SpellCategoryID",0)) == 10: _drain(actor,id,before_hp-int(world.hp))
		elif native_spell and int(spell.get("SpellCategoryID",0)) == 8:
			hit = world._roll_monster_hit(actor,"magic") and not countered(spell)
		else: return true
	if not valid_action(actor,action): return true
	last_event = {"phase":"impact","npc":int(actor.source_m_npc_id),"attack_id":attack.ID,"spell_id":id,"raw":raw,"host_resolved":hit,"followup_execution":"NextSpell pending native trigger/target; NextAttack uses explicit host-release contract"}
	if native_spell and compatibility.handles(spell):
		last_event["host_compat_rules"] = compatibility.last_event.duplicate(true)
		last_event["followup_execution"] = "TWILIGHT conditional followup/ground/summon policy; native activation/geometry/membership not asserted"
	if native_spell:
		if hit:
			if not extensions.handles(spell): apply_status(actor,id)
			emit_effect(actor,spell,"SuccessEffectSpriteID",world.player.global_position if harmful else actor.global_position)
		elif harmful: emit_effect(actor,spell,"FailEffectSpriteID",world.player.global_position)
		var center: Vector2 = actor.global_position if int(spell.get("TargettingTypeID",0)) == 1 or not harmful else world.player.global_position
		emit_effect(actor,spell,"EffectSpriteID",center)
		if hit and harmful: emit_effect(actor,spell,"EffectExplosionSpriteID",world.player.global_position)
	if not action.has("spell_override"): queue_next_attack(actor,action)
	return true

func queue_next_attack(actor: Node, action: Dictionary) -> void:
	var next: int = int(action.attack.get("NextAttack",0))
	if next <= 0: return
	var row: Dictionary = attack_rows.plan(self,int(actor.source_m_npc_id)).get("by_id",{}).get(next,{})
	var seen: Array = action.chain.duplicate(); seen.append(int(action.attack.ID))
	var reason: String = ""
	if row.is_empty(): reason = "missing_or_different_npc_attack"
	elif seen.has(next) or seen.size() >= 32: reason = "cycle_or_depth_limit"
	elif not bool(row.runs): reason = str(row.reason)
	if not reason.is_empty():
		last_event["next_attack_pending"] = {"id":next,"reason":reason}
		return
	var queued: Dictionary = action.duplicate()
	queued["attack"] = row.attack; queued["chain"] = seen
	queued["row"] = row
	queued["reach"] = _reach(actor,row)
	queued["at"] = int(_clock_msec)
	followups[actor.get_instance_id()] = queued
	last_event["queued_next_attack_id"] = next
	last_event["next_attack_clock"] = "after valid host impact attempt; existing recovery/cooldown; native trigger/time not asserted"

## 카운터 매직 also stops a spell that deals no damage (a debuff or a cancel).
func countered(spell: Dictionary) -> bool:
	return world.get("active_item_buffs") is Dictionary and world.active_item_buffs.has("카운터 매직") and world._try_counter_magic523(spell,false)

## IgnoreMagicResistance (BonusType 3451) of a monster's spell.
func ignores_mr(spell: Dictionary) -> bool:
	return not spell.is_empty() and attack_rows.scalar("SpellBonus",int(spell.get("ID",0)),"IgnoreMagicResistance","TrueFalse") == 1.0

## SpellDrainHP: the monster heals itself by that share of the HP it took.
func _drain(actor: Node, spell_id: int, taken: int) -> void:
	var share: float = attack_rows.scalar("SpellBonus",spell_id,"SpellDrainHP","Percentage")/1000000.0
	if share > 0.0 and taken > 0 and is_instance_valid(actor) and not bool(actor.dead): extensions.heal_actor(actor,int(float(taken)*share))

## 동빙·석화·수면·암흑 내성 (%) of the worn gear, an item's always-on buff (발록의
## 핏빛 투구) and the half elixir: what the character sheet shows.
const WORN_RESISTANCE := {"ice":"ice_resistance","lapidification":"stone_resistance","sleep":"sleep_resistance","dark":"dark_resistance"}
func worn_resistance(kind: String) -> float:
	if world == null or not WORN_RESISTANCE.has(kind) or not world.has_method("_equipment_original_defense_sum"): return 0.0
	var key: String = WORN_RESISTANCE[kind]
	var total: float = float(world._equipment_original_defense_sum(key))+float(world.equipment_buff523.buff_value(key))
	if kind == "dark": total += float(world.half_elixir.value("SpecialResistance","Dark"))
	return total

## Percentage points a level is worth per SpellHitProbabilityMultiplier of a
## SpellHitProbabilityByLevel row, in the rows' scale (1000000 = 100 %).
const LEVEL_UNIT := 10000.0

## How likely a spell with its own SpellHitProbability rows lands (추정: how the
## rows combine is in no table; the same reading as the player's skills and
## equipment). Base, plus the multiplier in %p per level the monster stands above
## the player for a ByLevel row, or less the player's MR times the multiplier for
## the others, never above the row's Max; then the resistance (%) its
## SpecialResistanceType names, never below the row's Min.
func row_chance(actor: Node, row: Dictionary, resistance: float) -> float:
	var value: float = float(row.base)
	if bool(row.by_level):
		if int(actor.monster_level) > 1: value += float(row.rate)*LEVEL_UNIT*float(int(actor.monster_level)-int(world.level))
	elif float(row.rate) > 0.0 and not bool(row.no_mr): value -= float(row.rate)*maxf(0.0,float(world._effective_mr()))*float(MR_POLICY.policy().get("source_equipment_buff_mr_coefficient_unit_raw",0))
	value = clampf(value,0.0,float(row.high))*(1.0-clampf(resistance/100.0,0.0,1.0))
	return clampf(value,float(row.low),1000000.0)/1000000.0

## The timed effects of a spell that landed. A spell that names a
## SpecialResistanceType rolls against that resistance of the player. One without
## SpellHitProbability rows uses the game's one status formula, against MR when
## it names no type.
func apply_status(actor: Node, spell_id: int) -> bool:
	var plan: Dictionary = status_plan(spell_id)
	if plan.is_empty() or int(world.hp) <= 0: return false
	var kind: String = str(plan.kind)
	var extra: float = modifier("SpecialResistance:%d" % int(plan.resist)) if int(plan.resist) > 0 else 0.0
	if int(plan.resist) > 0: extra += worn_resistance(kind)*10000.0
	if extra >= 1000000.0: return false # Resistance of 100% or more is an immunity.
	# A control an equipment self buff refuses (램페이지) is refused here too.
	var refused: Variant = world.player.get("status_immunities") if is_instance_valid(world.player) else null
	if refused is Dictionary and refused.has(kind): return false
	var skills: Variant = world.get("original_skills")
	if kind == "poison" and skills != null and skills.stat("poisonImmune") > 0.0: return false
	var accuracy: int = int(actor.magic_accuracy)
	var resistance: int
	var reader: String = "_%s_resistance_stat" % kind
	if kind in RESISTED and world.has_method(reader):
		accuracy = int(actor.stun_accuracy)
		resistance = int(world.call(reader))
	else: resistance = int(world._effective_mr())
	resistance += int(extra/10000.0)
	var chance: float
	if plan.chance.is_empty(): chance = float(world._status_effect_chance(accuracy,int(actor.monster_level),resistance,int(world.level)))
	else: chance = row_chance(actor,plan.chance,float(resistance) if kind in RESISTED else extra/10000.0)
	if world.rng.randf() >= chance:
		if is_instance_valid(world.player) and world.player.has_method("show_status_text"): world.player.show_status_text("RESIST")
		return false
	var seconds: float = world.rng.randf_range(plan.duration.x,plan.duration.y)
	if kind == "stun" and world is TwilightWorld: seconds = DEBUFF_TIME.reduce(world,spell_id,seconds)
	if seconds <= 0.0: return false
	for buff: Dictionary in plan.buffs: apply_player_buff(int(buff.id),seconds,buff.values,kind if not kind.is_empty() else group_kind(int(buff.id)),bool(plan.fear))
	if bool(plan.fear) and world.player.has_method("apply_fear"): world.player.apply_fear(seconds,actor.global_position,plan.buffs.any(func(buff: Dictionary) -> bool: return player_buffs.has(int(buff.id))))
	return true

## A cleanse names BuffGroups (SpellBuffGroup), so it also ends a stun, hold,
## silence, sleep or fear whose spell names no SpecialResistanceType.
const GROUP_KINDS := {4:"stun",17:"hold",22:"silence",32:"sleep",1862:"fear"}
func group_kind(buff_id: int) -> String:
	return str(GROUP_KINDS.get(int(catalog.row("BuffClass",buff_id).get("BuffGroupID",0)),""))

## Ends the monster debuffs of these kinds (stun, hold, fear, silence, poison,
## dark, ice, ...). True when one was there.
func cleanse(kinds: Array) -> bool:
	var found: bool = false
	for id: int in player_buffs.keys():
		if not _held_kind(id,kinds): continue
		player_buffs.erase(id); found = true
	if found: player_buffs_changed()
	return found

## After player_buffs lost or gained an entry.
func player_buffs_changed() -> void:
	player_changes += 1
	sync_restrictions()

func has_kind(kinds: Array) -> bool:
	for id: int in player_buffs:
		if _held_kind(id,kinds): return true
	return false

## Whether one of these kinds names the effect. "curse" (리무브 커스 77) is a
## BuffGroup, not a kind: that of its own BuffClass 29 (3 Debuff_Curse), up to
## its priority 31 (해석: a stage of 100, the finished paralysis, stays).
func _held_kind(id: int, kinds: Array) -> bool:
	if kinds.has(str(player_buffs[id].get("kind",""))): return true
	if not kinds.has("curse"): return false
	# The catalog keeps the monsters' own rows only; the cure is not one of them.
	var cure: Dictionary = catalog.DEFINITIONS.row("BuffClass",29)
	var held: Dictionary = catalog.DEFINITIONS.row("BuffClass",id)
	return not cure.is_empty() and int(held.get("BuffGroupID",-1)) == int(cure.BuffGroupID) and int(held.get("BuffGroupPriority",0)) <= int(cure.BuffGroupPriority)

## ChainBuffClassID: the effect that starts when this one runs out (석화 after
## its first warning). A cleansed or cancelled effect starts none.
func _start_chain(ended: Dictionary) -> void:
	var next: int = int(ended.values.get("ChainBuffClassID",0))
	var seconds: float = float(ended.values.get("ChainBuffDuration",0))
	if next > 0 and seconds > 0.0: apply_player_buff(next,seconds,buff_values(next),str(ended.get("kind","")))

func apply_player_buff(id: int, seconds: float, values: Dictionary, kind: String = "", fear: bool = false) -> bool:
	var source: Dictionary = catalog.row("BuffClass",id)
	if source.is_empty() or seconds <= 0 or seconds > 86400: return false
	var group: int = int(source.get("BuffGroupID",0))
	if AURA.blocks_buff_group(world,group): return false # 램페이지: DecreaseCasterSpellBuffGroupProb 100 %
	var definition: Dictionary = catalog.row("BuffGroup",group)
	for old_id: int in player_buffs.keys():
		var old_source: Dictionary = catalog.row("BuffClass",old_id)
		if int(old_source.get("BuffGroupID",-1)) == group and old_id != id:
			if definition.is_empty(): return false # No inferred group policy.
			if not bool(definition.get("IsAllowOverlap",false)):
				# Priority numbers remain evidence until replacement ordering is
				# established. Never guess a winning barrier/debuff variant.
				return false
	var landed: bool = not player_buffs.has(id)
	player_buffs[id] = {"id":id,"remaining":seconds,"values":values.duplicate(true),"kind":kind}
	player_buffs_changed()
	if landed and (fear or DEBUFF_VIEW.LOCKS.any(func(flag: String) -> bool: return values.has(flag))): _name_debuff(source)
	return true

## Why the character stops: the original name of the debuff over its head, once
## when it lands. Two effects of one name in the same moment are one text.
func _name_debuff(source: Dictionary) -> void:
	var title: String = DEBUFF_VIEW.desc(int(source.get("DescID",0)))
	if title.is_empty() or source.get("IsHide",false) == true or _named == [title,_clock_msec]: return
	_named = [title,_clock_msec]
	if is_instance_valid(world) and is_instance_valid(world.get("player")) and world.player.has_method("show_debuff_name"): world.player.show_debuff_name(title)

func modifier(name: String) -> float:
	if player_buffs.is_empty(): return 0.0
	var result: float = 0.0
	for buff: Dictionary in player_buffs.values(): result += float(buff.values.get(name,0))
	# IgnorePercentOfMoveSpeedDecrease ("둔화 효과 면역") of 린드비오르 armour and,
	# while its 슈퍼 아머 runs, 실렌 armour.
	if name == "MoveSpeedDecrease" and result > 0.0 and world != null and world.has_method("_equipment_original_defense_sum"):
		result *= 1.0-minf(float(world._equipment_original_defense_sum("slow_ignore_pct"))+AURA.buff_value(world,"slow_ignore_pct"),100.0)/100.0
	return result

func blocks(name: String) -> bool:
	return modifier(name) > 0

func remaining_effect_bytes() -> int:
	var reserved: int = 0
	for effect: Node2D in effects:
		if is_instance_valid(effect) and not effect.is_queued_for_deletion(): reserved += int(effect.get_meta("patch523_frame_bytes",0))
	_effect_texture_budget["reserved"] = reserved
	return maxi(0,EFFECT_TEXTURE_LIMIT - reserved - int(_effect_texture_budget.used))

func emit_effect(actor: Node, spell: Dictionary, field: String, point: Vector2) -> bool:
	var sprite: int = int(spell.get(field,0))
	if sprite <= 0: return false
	var key: String = "%d:%s" % [int(spell.get("ID",0)),field]
	effect_status[key] = {"sprite_id":sprite,"state":"pending"}
	if int(spell.get("ID",0)) == 0:
		# No SpellClass row: the picture is a buff's own Bonus (피지컬가드 breaking,
		# OnBuffRemovedEffectSpriteID 29090), named by the field.
		var preview: Variant = actor.get("original_source_preview")
		var shown: bool = is_instance_valid(preview) and preview.has_method("notify_current_source_bonus_effect") and preview.notify_current_source_bonus_effect(field,sprite,point,0)
		effect_status[key].state = "current_bonus_source" if shown else "original_bonus_picture_unavailable"
		return shown
	var requested_action: int = int(spell.get("EffectSpriteActionNo",0)) if field == "EffectSpriteID" else -1
	var visual_policy: Variant = actor.get_meta("current523_source_only_visual",{})
	if visual_policy is Dictionary and visual_policy.get("required") == true:
		# The admitted actor's final source policy excludes both former candidate
		# effect packs and old card-manifest overlays. The event owner is unchanged.
		return _emit_source_bank_visual(actor,spell,field,point,key)
	if source_effects.records.has(str(sprite)):
		if effects.size() >= 16: return false
		var pose: Variant = actor.get("motion")
		var candidate: Node2D = source_effects.make_effect(sprite,requested_action,remaining_effect_bytes(),int(pose.facing8) if pose != null else 0)
		if candidate == null:
			effect_status[key].state = "candidate_disabled_budget_or_frame_rejected"; return false
		candidate.set_meta("patch523_owner_id",actor.get_instance_id())
		world.add_child(candidate); candidate.global_position = point; effects.append(candidate)
		remaining_effect_bytes()
		effect_status[key].state = "M_source_pixels_candidate_raster_timing_blend; native_runtime_not_verified"
		return true
	# Keep the existing renderer first. Only presentation construction falls
	# through; this caller still owns the admitted Spell, stage, point and limits.
	if _emit_legacy_source_overlay(actor,sprite,requested_action,point,key): return true
	return _emit_source_bank_visual(actor,spell,field,point,key)

func _emit_legacy_source_overlay(actor: Node, sprite: int, requested_action: int, point: Vector2, key: String) -> bool:
	if requested_action > 0:
		effect_status[key].state = "exact_nonzero_action_binding_required"
		last_event["effect_pending"] = "exact_nonzero_action_binding_required"; return false
	if effect_manifest.is_empty() or not FileAccess.file_exists(effect_manifest) or effects.size() >= 16:
		effect_status[key].state = "original_overlay_not_installed_or_budget_full"
		last_event["effect_pending"] = "original_overlay_not_installed_or_budget_full"; return false
	var manifest_file: FileAccess = FileAccess.open(effect_manifest,FileAccess.READ)
	if manifest_file == null or manifest_file.get_length() > CATALOG.MAX_BYTES or effect_manifest_sha.length() != 64 or FileAccess.get_sha256(effect_manifest) != effect_manifest_sha:
		effect_status[key].state = "effect_manifest_pin_or_size_rejected"
		return false
	# Existing renderer consumes declared frames and strict/compatible timing. Use the exact
	# 523 field rather than looking up a numerically equal 508 spell identity.
	var preview = preload("res://scripts/animation/original_source_preview.gd").new()
	if not preview.configure("overlay:"+str(sprite),effect_manifest):
		effect_status[key].state = "exact_overlay_not_available"
		preview.free(); return false
	actor.add_child(preview)
	preview.global_position = point
	preview.set("_overlay_facing",int(actor.motion.facing8))
	effects.append(preview)
	effect_status[key].state = "external_overlay_configured; native_523_pixel_timing_equivalence_not_verified"
	return true

func _emit_source_bank_visual(actor: Node, spell: Dictionary, field: String, point: Vector2, key: String) -> bool:
	if effects.size() >= 16: return false
	var budget: int = remaining_effect_bytes()
	if budget <= 0:
		effect_status[key]["state"] = "source_effect_texture_budget_exhausted"
		return false
	var stage: String = ""
	for name: String in preload("res://scripts/resources/current523_source_effect_selection.gd").STAGES:
		if preload("res://scripts/resources/current523_source_effect_selection.gd").STAGES[name] == field:
			stage = name
			break
	if stage.is_empty(): return false
	var pose: Variant = actor.get("motion")
	var facing: int = int(pose.facing8) if pose != null else 0
	var factory = preload("res://scripts/animation/original_source_preview.gd").new()
	# Keep this effect on the bank selected for its admitted NPC, including
	# an explicit private config. The factory still checks the complete Spell row.
	var source_context: Dictionary = {}
	var selected_visual: Variant = actor.get_meta("current523_source_bank_selection",{})
	# Core body actions can be pending after a successful source selection.
	# Its retained bank context is still the input for this separately admitted
	# Spell event; effect selection performs its own complete-row/pin checks.
	if selected_visual is Dictionary and selected_visual.get("consumer") == "npc" and selected_visual.get("source_snapshot") == "patch523":
		var selected_context: Variant = selected_visual.get("source_bank_context",{})
		if selected_context is Dictionary: source_context = selected_context.duplicate(true)
	var candidate: Node2D = factory.make_current_source_spell_effect(spell,stage,facing,source_context,_effect_texture_budget)
	var result: Dictionary = factory.source_effect_status.duplicate(true)
	factory.free()
	effect_status[key]["source_bank"] = result
	if candidate == null: return false
	candidate.set_meta("patch523_owner_id",actor.get_instance_id())
	actor.add_child(candidate)
	# The existing event supplies a world snapshot; the NPC still owns lifetime.
	candidate.set_as_top_level(true)
	TwilightWorldRenderScale.follow_world(candidate)
	candidate.global_position = point
	if not bool(candidate.call("advance_reference_source",0.0,"idle",int(candidate.get("_overlay_facing")))):
		result["ok"] = false
		result["status"] = "initial_source_frame_unavailable"
		result["frame_problem"] = candidate.get("reference_bank_status").duplicate(true)
		candidate.free()
		return false
	effects.append(candidate)
	result["status"] = "configured_existing_source_effect"
	var previous_state: String = str(effect_status[key].get("state","pending"))
	effect_status[key]["previous_renderer_state"] = previous_state
	effect_status[key].state = "current_source_bank_visual; native_trigger_and_composition_unverified"
	if str(last_event.get("effect_pending","")) == previous_state: last_event.erase("effect_pending")
	return true
