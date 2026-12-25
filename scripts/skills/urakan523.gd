extends RefCounted
## Only the two timed riders of 70091. The existing 107203 hit, damage
## rolls, target-effect queue and player buff remain owned by SkillService.
const OWNER := "lmref_7960b239328179c9"
const AREA := {"shape":"self_circle", "radius":144.0, "targets":4}
const WINDOW := 5.8
const SLOW := {"id":OWNER,"status":"slow","status_chance":0.4}
const SLOW_SPELL := 107823

var active := false
var _elapsed := 0.0
var _last_second := 0
var _name := ""
var _map := ""
var _mark: Dictionary = {}
var _slow: Dictionary = SLOW
var _roll := RandomNumberGenerator.new()

func clear() -> void:
	active = false
	_mark = {}

func start(service, skill: Dictionary, victims: Array) -> void:
	clear()
	if int(skill.get("source_direct523",{}).get("spell_id",0)) != 70091: return
	var area: Dictionary = skill.approx_pc_area_after_buff
	if int(area.limit) != AREA.targets or float(area.radius) != AREA.radius: return
	var prerequisite: String = service.catalog.source523.record_for_spell(70371)
	if not prerequisite.is_empty():
		var passive: Dictionary = service.catalog.record_for(prerequisite)
		if not passive.is_empty() and service.catalog.owned(passive): _mark = service.catalog.resolve(passive)
	_slow = SLOW.merged(service.catalog.source523.level_rows(SLOW_SPELL))
	_name = str(skill.name)
	_map = service.world.active_map_id
	_elapsed = 0.0
	_last_second = 0
	# Separate draws for slow. Never consume the damage or loot stream.
	_roll.seed = hash([107823,service.world.rng.state])
	active = true
	_pulse(service,victims,true)

func tick(service, delta: float) -> void:
	if not active: return
	var world: Node = service.world
	if world.hp <= 0 or world.active_map_id != _map or not world.active_skill_buffs.has(_name):
		clear()
		return
	_elapsed += delta
	if _elapsed >= WINDOW:
		clear()
		return
	var second := floori(_elapsed + 0.000001)
	if second <= _last_second: return
	# Use one live selection for coincident pulses. Do not replay stale
	# positions or multiply attempts on the first frame following a stall.
	var mark_due := second / 2 > _last_second / 2
	_last_second = second
	if world._skill_zone_blocked(false): return
	_pulse(service,service.targets(AREA,null),mark_due)

func _pulse(service, victims: Array, mark_due: bool) -> void:
	var marked := false
	for target: TwilightMonster in victims:
		if not is_instance_valid(target) or target.dead or target.is_queued_for_deletion(): continue
		if mark_due and not _mark.is_empty():
			marked = service.apply_thunder_mark(_mark,target,true) or marked
		# 107823 uses the existing local approximate skill resistance policy,
		# with the level step of its own rows (status_service.level_bonus).
		if service.status.can_affect(_slow,target) and _roll.randf() < service.status.chance(_slow,target,service.world):
			var duration := 10.0
			if target.is_boss: duration *= float(service.status.rules.get("boss_duration_factor",0.35))
			target.apply_urakan_slow(duration)
	if marked: service.original_procs.on_mark()
