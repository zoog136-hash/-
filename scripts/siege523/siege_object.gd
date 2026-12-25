extends "res://scripts/monster.gd"
## A gate or the guardian tower of a siege. The tables give their HP (성문 952,
## 서문/동문 428, 수호탑 362) but no rule for the damage they take, and a normal
## hit is worth thousands. TWILIGHT rule: every hit that lands takes 1 (4 in 아덴
## 성, castle_rules.gd "hit"), so the
## original HP counts hits and more attackers break a gate faster. They never
## move, strike or drop anything.
var siege_kind: String = ""
var war: WeakRef
## Where it stands; a pull or push skill does not move it.
var post: Vector2 = Vector2.INF

func take_damage(amount: int, critical: bool = false, _damage_kind: String = "", _critical_weapon_type: int = 0, _final_blow: bool = false) -> void:
	var owner_war: Object = war.get_ref() if war != null else null
	if dead or amount <= 0 or owner_war == null: return
	if not owner_war.may_hit(self,_damage_kind == "ai_user"):
		if siege_kind == "tower" and _damage_kind != "ai_user": owner_war.tell_seal()
		return
	damage_hit_count += 1
	var taken: int = owner_war.plan.hit
	hp = maxi(0,hp - taken)
	owner_war.state.war.hp[siege_kind] = hp
	hp_bar.value = hp
	_show_damage_number(taken,critical)
	motion.react(false,Vector2.ZERO)
	if hp > 0: return
	dead = true
	motion.die()
	name_label.hide()
	hp_bar.hide()
	input_pickable = false
	set_deferred("collision_layer",0)
	set_deferred("collision_mask",0)
	owner_war.broken(self)

func permits_auto_selection() -> bool: return false

func _physics_process(delta: float) -> void:
	velocity = Vector2.ZERO
	if post.is_finite() and global_position != post: global_position = post
	motion.advance(delta,Vector2.ZERO)
	animation_state = motion.state
	_advance_source_m_view(delta)
	if dead and motion.death_clock >= maxf(1.0,motion.profile.death_duration + .45): queue_free()
