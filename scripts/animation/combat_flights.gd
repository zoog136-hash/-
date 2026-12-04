extends Node2D
class_name TwilightCombatFlights

## Flight lifetime is independent of the visual budget. Never drop a damage callback
## because the screen is busy. Weak targets cannot hit a newly selected enemy.
var flights: Array[Dictionary] = []
var available: Array[Dictionary] = []
var generation: int = 0
const MAX_POOL: int = 128
var resolved_count: int = 0
var visual_limit: int = 64
var original_visuals_only: bool = false

func _ready() -> void:
	set_physics_process(false)

func launch(origin: Vector2, target: Node2D, kind: String, impact: Callable, speed: float = 1100.0, delay: float = 0.0, options: Dictionary = {}) -> void:
	if not is_instance_valid(target): return
	var record: Dictionary = available.pop_back() if not available.is_empty() else {}
	record.merge({"origin":origin, "position":origin, "previous":origin, "target":weakref(target), "kind":kind,
		"callback":impact, "speed":speed, "age":-maxf(0.0, delay)})
	record.merge(options,true)
	if target is TwilightMonster: record["target_life_id"] = target.life_id
	flights.append(record)
	set_physics_process(true)

func _retire(index: int) -> Callable:
	var flight: Dictionary = flights[index]
	var callback: Callable = flight.callback
	var visual_end: Callable = flight.get("visual_end", Callable())
	if visual_end.is_valid(): visual_end.call()
	flights.remove_at(index)
	flight.clear()
	if available.size() < MAX_POOL: available.append(flight)
	return callback

func clear() -> void:
	generation += 1
	for i: int in range(flights.size() - 1, -1, -1): _retire(i)
	set_physics_process(false)
	if not original_visuals_only: queue_redraw()

func _physics_process(delta: float) -> void:
	var batch_generation: int = generation
	for i: int in range(flights.size() - 1, -1, -1):
		if batch_generation != generation: break
		if i >= flights.size(): continue
		var flight: Dictionary = flights[i]
		var target: Node2D = flight.target.get_ref() as Node2D
		if not is_instance_valid(target) or not target.is_inside_tree() or (target is TwilightMonster and (target.dead or target.life_id != int(flight.get("target_life_id", target.life_id)))):
			_retire(i)
			continue
		var previous_age: float = flight.age
		flight.age += maxf(0.0, delta)
		if flight.age < 0.0: continue
		if flight.kind == "timed":
			_step_visual(flight)
			var timed_callback: Callable = _retire(i)
			if timed_callback.is_valid(): timed_callback.call()
			continue
		if flight.age > 3.0:
			_retire(i)
			continue
		var end: Vector2 = target.combat_hit_position() if target.has_method("combat_hit_position") else target.global_position + Vector2(0, -24)
		if flight.has("aim"): end = flight.aim
		flight.previous = flight.position
		# A delayed volley only travels the portion of this tick after release.
		# Using the whole delta makes low-FPS shots arrive before their own trail.
		var travel_delta: float = maxf(0.0, float(flight.age) - maxf(0.0, previous_age))
		flight.position = (flight.position as Vector2).move_toward(end, float(flight.speed) * travel_delta)
		var obstruction: Callable = flight.get("obstruction",Callable())
		if obstruction.is_valid() and not obstruction.call(flight.previous,flight.position):
			_retire(i)
			continue
		_step_visual(flight)
		if (flight.position as Vector2).distance_squared_to(end) <= 0.25:
			if flight.has("aim") and end.distance_to(target.combat_hit_position())>float(flight.get("hit_radius",28.)):
				_retire(i)
				continue
			var visual_impact: Callable = flight.get("visual_impact",Callable())
			var callback: Callable = _retire(i)
			resolved_count += 1
			if visual_impact.is_valid(): visual_impact.call(end)
			if callback.is_valid(): callback.call()
	if not original_visuals_only: queue_redraw()
	if flights.is_empty(): set_physics_process(false)

func _step_visual(flight: Dictionary) -> void:
	var observer: Callable = flight.get("visual_step", Callable())
	if observer.is_valid(): flight["visual_active"] = bool(observer.call(flight))

func _draw() -> void:
	if original_visuals_only: return
	var drawn: int = 0
	var view: Rect2 = get_viewport_rect().grow(32)
	var canvas: Transform2D = get_global_transform_with_canvas()
	for i: int in range(flights.size()):
		var flight: Dictionary = flights[i]
		if flight.age < 0.0 or flight.kind == "timed": continue
		if bool(flight.get("visual_active", false)): continue
		var tip: Vector2 = to_local(flight.position)
		if not view.has_point(canvas * tip): continue
		if drawn >= visual_limit: break
		drawn += 1
		var direction: Vector2 = (flight.position as Vector2) - (flight.previous as Vector2)
		direction = direction.normalized()
		var color: Color = flight.get("color",Color(0.5, 0.75, 1.0) if flight.kind == "magic" else Color(1.0, 0.85, 0.5))
		draw_line(tip - direction * 18.0, tip, color, 2.0, true)
		var motif := str(flight.get("motif", ""))
		if motif == "bullets":
			draw_line(tip - direction * 26, tip, color, 3, true)
		elif motif in ["ice", "rune", "earth"]:
			var shard := PackedVector2Array([tip+direction*7,tip+direction.rotated(1.7)*6,tip-direction*8,tip+direction.rotated(-1.7)*6])
			draw_colored_polygon(shard, color)
		elif flight.kind == "magic": draw_circle(tip, 3.5, color)
		else:
			draw_line(tip, tip - direction.rotated(0.5) * 6.0, color, 1.5, true)
			draw_line(tip, tip - direction.rotated(-0.5) * 6.0, color, 1.5, true)
