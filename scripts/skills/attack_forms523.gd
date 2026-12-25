extends RefCounted
## Three actives whose original rows do more than one strike (the kill mark of
## 리프 어택, 71882, is skill_service._apply_kill_debuff).
##  - ON/OFF attacks (AttackChangeSpellToggleOff): 소닉 블레이드 95072 / 95082 and
##    리프 어택 74042 / 113622. The state is one of skill_service.toggles; "forms"
##    of data/skills/original_procs523*.json holds the ON form's own move.
##  - the second dash of 플래시(미스틱) ("second_dash"): 107783 opens it for its
##    CastDelay. 107783 is a node without a rule in the tables; its two moves are
##    told apart by name (추정): 107793 with a target, 69831 without one.
const PROCS = preload("res://scripts/skills/original_procs523.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const CELL := 32.0
var owner_ref: WeakRef
var service: RefCounted:
	get: return owner_ref.get_ref() if owner_ref != null else null

func configure(owner: RefCounted) -> void: owner_ref = weakref(owner)

# ------------------------------------------------------------- ON / OFF

static func forms(id: String) -> Dictionary: return PROCS.data().get(id, {}).get("forms", {})

## ON unless the player switched it off (decided 2026-12-25): no table names the
## first state, and only the OFF of the player is kept in the save.
func is_on(id: String) -> bool: return not forms(id).is_empty() and bool(service.toggles.get(id, true))

## Pulling its quick slot up switches the form: free, and it casts nothing.
## False when the skill has only one form.
func switch_form(id: String) -> bool:
	if forms(id).is_empty(): return false
	var record: Dictionary = service.catalog.by_id.get(id, {})
	if record.is_empty() or not service.catalog.owned(record) or service.world.hp <= 0: return false
	if is_on(id): service.toggles[id] = false
	else: service.toggles.erase(id)
	service.original_procs.tell(str(record.name) + (" ON" + service.original_procs.on_notice(service.catalog.resolve(record)) if is_on(id) else " OFF"))
	return true

## The ON form goes to its target with the strike. False: it strikes from where
## it stands (OFF, held in place, no free way, 리프 어택 at a player).
func advance(skill: Dictionary, target: TwilightMonster) -> bool:
	var id: String = str(skill.get("id", ""))
	if id.is_empty(): id = service.catalog.source523.record_for_spell(int(skill.get("source523", {}).get("spell_id", 0)))
	if not is_on(id) or service.world.player.is_held(): return false
	var form: Dictionary = forms(id)
	if bool(form.get("monsters_only", false)) and bool(target.get_meta("is_player_combatant", false)): return false
	var move: Dictionary = {"reference_dash":true}
	if form.has("stop_cells"): move["dash_stop"] = float(form.stop_cells) * CELL
	if not service.PUBLIC_COMBAT.forward_landing(service.world, skill.merged(move), target).is_finite(): return false
	skill.merge(move, true)
	# SkipCloseRangeDashEffects: no picture of the move this near.
	if form.has("picture") and service.world.player.global_position.distance_to(target.global_position) > float(form.get("quiet_cells", 0)) * CELL:
		skill["source523_effect_row"] = ROWS.row("SpellClass", int(form.picture))
	return true

# ------------------------------------------------------------- 플래시(미스틱)

static func _dashes(id: String) -> Dictionary: return PROCS.data().get(id, {}).get("second_dash", {})

## The cast a follow-up stage runs: the move behind the condition node.
static func stage_cast(id: String, spell: int) -> int:
	var rule: Dictionary = _dashes(id)
	return int(rule.cast) if int(rule.get("node", 0)) == spell else spell

## 69851 follows the weapon hit 70841 of the second dash.
static func fill_stage(skill: Dictionary, spell: int) -> void:
	var rule: Dictionary = _dashes(str(skill.id))
	if int(rule.get("cast", 0)) != spell or not skill.has("approx_child"): return
	var hit: Dictionary = skill.approx_child
	while str(hit.get("effect", "")) != "damage" and hit.has("next"): hit = hit.next
	var lost: Dictionary = rule.lost_hp.duplicate()
	lost.merge({"effect":"lost_hp", "effect_spell":int(rule.lost_hp.spell)})
	if hit.has("next"): lost["next"] = hit.next
	hit["next"] = lost
	skill["source523_effect_row"] = ROWS.row("SpellClass", int(rule.lost_hp.spell))

## Neither dash starts while the caster cannot move, like the plain 플래시.
func refuses(skill: Dictionary) -> bool:
	return not _dashes(str(skill.get("id", ""))).is_empty() and service.world.player.is_held()

## A dash with its hits is over: the certain lightning mark, and for a killed
## player the reuse time of 플래시 again (NextSpellByPCKill 107973 -> 69431).
## True: the move itself succeeded, whatever its silence did.
func landed(skill: Dictionary, target: TwilightMonster) -> bool:
	if _dashes(str(skill.id)).is_empty(): return false
	# Only the dash's own hits have the row, not the blow of the last mark.
	var killed: bool = is_instance_valid(target) and target.dead
	service.original_procs.on_dash(skill, target)
	if killed and bool(target.get_meta("is_player_combatant", false)):
		service.world.skill_cooldowns.erase(str(skill.name))
		service.event_counts["flash_reset"] = int(service.event_counts.get("flash_reset", 0)) + 1
	return true

## 69851: a tenth of the HP the target has lost, 300 or more, at most 400 % of
## the caster's melee damage (SpellDamageMaxByHPDamage, a Percentage of
## AttackType 1). Fixed magic damage past every reduction, never missed.
func lost_hp(owner: String, child: Dictionary, target: TwilightMonster) -> void:
	service.fire_expire_spell(owner, {"hit_chance":1.0, "lost_hp_percent":float(child.percent), "min":int(child.min),
		"max":int(service.world._melee_damage_stat() * float(child.max_melee))}, target)
	if int(service.last_expire_spell.damage) > 0: service.log_multi_hit({"name":service.catalog.record_for(owner).name}, target, int(service.last_expire_spell.damage), false)
