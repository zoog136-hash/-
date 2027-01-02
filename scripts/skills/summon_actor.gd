extends Node2D
class_name TwilightSkillSummonActor

## The creature of a summoning skill, drawn with its original NpcClass body
## (summon_body523.gd). The service drives both pose and hit markers. Without the
## body it stays unseen: no other picture is drawn (user rule 2026-11-17).
const BODY = preload("res://scripts/skills/summon_body523.gd")
const NAME_CARD = preload("res://scripts/ui/original_ui/source_name_card.gd")
const OVERHEAD = preload("res://scripts/ui/original_ui/source_overhead.gd")
const FIELD_CAMERA = preload("res://scripts/maps/field_camera_scale.gd")
const CELL := 48.0
## The body waits this long at most for its Appear action.
const APPEAR_WAIT := 0.35
var age: float = 0
var walking: bool = false
var facing: Vector2 = Vector2.RIGHT
var strike_phase: float = -1
var recovery_remaining: float = 0
var recovery_duration: float = 0
var just_struck: bool = false
var body: BODY = null
var npc_id: int = 0
## Why there is no body yet, for tests and records.
var body_status: String = ""
var _group: int = 0
var _speed: float = 0.0
var _field: WeakRef
var _font: FontFile
var _waits: Array = []
var _asking: bool = false
var _appearing: bool = false
var _waited: float = 0.0
var _extras_asked: bool = false
var _facing8: int = 2
var _strikes: int = 0
var _named: bool = false
## The service has an enemy for it now.
var fighting: bool = false

## `companion`: the original row (summon_body523.companion), {} when the skill
## calls no creature of its own.
func wear(companion: Dictionary, world: Node, speed: float) -> void:
	npc_id = int(companion.get("NpcClassID", 0))
	_group = int(companion.get("CompanionGroupID", 0))
	_speed = speed
	_field = weakref(world.field_map) if world.field_map != null else null
	var hud: Variant = world.get("hud")
	_font = hud.original_world_name_font() if is_instance_valid(hud) and hud.has_method("original_world_name_font") else null
	_asking = npc_id > 0
	_appearing = true
	body_status = BODY.BANK.ROLE_DEFERRED if _asking else "no_original_body"

func _ask() -> void:
	if not _asking or BODY.BANK.LOADER.pending(_waits): return
	var made := BODY.new()
	body_status = made.prepare(npc_id, _group, _waits)
	if not body_status.is_empty():
		made.free()
		_asking = body_status == BODY.BANK.ROLE_DEFERRED
		return
	_asking = false
	body = made
	body.hide()
	add_child(body)
	if _field != null: body.follow_field_motion(_field.get_ref())
	# One walk loop covers one cell.
	var loop: float = body.duration("walk")
	if loop > 0.0 and _speed > 0.0: body.walk_rate = loop * _speed / CELL

func update_pose(delta: float, moving: bool, direction: Vector2, attack_phase: float) -> void:
	age += delta
	walking = moving
	# At rest it keeps its last heading instead of turning after the player.
	if (moving or attack_phase >= 0) and direction.length_squared() > .01:
		facing = direction.normalized()
		_facing8 = posmod(int(round(facing.angle()/(PI/4.0))),8)
	if not just_struck: recovery_remaining = maxf(0,recovery_remaining-delta)
	just_struck = false
	strike_phase = recovery_remaining/maxf(.001,recovery_duration) if recovery_remaining > 0 else attack_phase
	_draw_body(delta)

## It comes to the player again after a jump.
func arrive() -> void:
	if body != null and body.visible: body.play("appear", _facing8)

## A strike begins: `motion` is the NpcAttack.MotionType of the attack.
func strike(motion: int, direction: Vector2) -> void:
	if direction.length_squared() > .01:
		facing = direction.normalized()
		_facing8 = posmod(int(round(facing.angle()/(PI/4.0))),8)
	_strikes += 1
	if body == null or not body.visible: return
	if not body.play(str(BODY.STRIKE_ROLES.get(motion, "")), _facing8): body.advance(0.0, "idle", _facing8, _strikes, true, false)

func finish_strike(duration: float) -> void:
	recovery_duration = duration
	recovery_remaining = duration
	strike_phase = 1
	just_struck = true

func _draw_body(delta: float) -> void:
	if body == null:
		_ask() # the frame after the cast, and the extra actions one later
		return
	if _appearing:
		var settled: bool = body.extras_settled(_facing8)
		_waited += delta
		if not settled and _waited < APPEAR_WAIT: return
		_appearing = false
		body.show()
		body.play("appear", _facing8)
	elif not _extras_asked: _extras_asked = body.extras_settled(_facing8)
	body.fighting = fighting
	body.advance(delta, "walk" if walking else "idle", _facing8, _strikes, false, false)
	_name_it()

## NpcClass.DescId over the head, as the field's NPCs have it.
func _name_it() -> void:
	if _named or body.playing() != "" or body.pose_role() not in ["idle", "walk"]: return
	var head: float = OVERHEAD.head_y(self, body)
	if is_nan(head): return
	_named = true
	var label := Label.new()
	label.name = "SummonName"
	label.text = BODY.name_of(npc_id)
	NAME_CARD.style(label, _font, Color.WHITE)
	OVERHEAD.lift(label)
	add_child(label)
	OVERHEAD.place_name(label, head, head)
	FIELD_CAMERA.keep_screen_size(label, label.pivot_offset)
