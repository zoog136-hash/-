extends SceneTree
## The player's original 523 body is drawn again in the call that sets it up
## (a weapon on or off, a loaded save). It used to wait for the player's next
## physics step: one drawn frame without a body at every weapon change, and no
## body at all while the game holds the player (death screen, open Orim card).
## Actual Main with the original pack:
## - physics running: after a weapon change every frame ends with a body;
## - held player: a weapon change and a loaded save keep the body;
## - really dead, then the dead save loaded: the body is there;
## - an attack goes on: same marker, duration and picture progress as without a
##   weapon change; a walk stays a walk at the same part of its step;
## - the class window's class shows its own body (tests/qa_class_selection.gd).
## Without the pack only the pose hand-over runs (partial).
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const SOURCE_BANK = preload("res://scripts/resources/current523_source_bank.gd")
const MARK = "PLAYER_BODY_REDRAW_RESULT"
const KINDS = ["한손검", "단검", "양손검", "도끼"]
const DEADLINE_SECONDS = 900.0
const STEP = 1.0 / 60.0

## Runs after every other node's _process: what this frame will draw.
class Watch:
	extends Node
	var read: Callable
	var counts: Array[int] = []
	func _init() -> void: process_priority = 1000000
	func _process(_delta: float) -> void: counts.append(int(read.call()))

var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var ran: bool = false
var w: Node
var strikes: Array[int] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PLAYER_BODY_REDRAW_FAIL ", label)
	return ok

func _initialize() -> void:
	create_timer(DEADLINE_SECONDS, true, false, true).timeout.connect(func() -> void:
		check(false, "finished within its time")
		finish())
	call_deferred("run")

func frames(count: int) -> void:
	for i: int in count: await process_frame

func finish() -> void:
	print(MARK, " ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, ran, "weapon changes of the original player body on actual Main")))
	quit(0 if failures.is_empty() else 1)

func body() -> Node2D:
	return w.player.original_source_preview

func drawn() -> int:
	var count: int = 0
	for sprite: Node in body().find_children("*", "Sprite2D", true, false):
		if sprite.is_visible_in_tree() and sprite.texture != null and sprite.modulate.a > 0.0: count += 1
	return count

## A pose handed to a body whose loops and swings are longer.
func pose_check() -> void:
	var probe: Node2D = PREVIEW.new()
	var known: bool = probe.has_method("resume_source_pose")
	probe.free()
	if not check(known, "a body set up again takes over the shown pose"): return
	var made: Array = []
	for seconds: float in [1.0, 2.0]:
		var view: Node2D = PREVIEW.new()
		view._record = {"source_sprite_id": 1}
		for role: String in ["idle", "walk", "attack"]:
			view._playback_tracks[role] = {"loop": role != "attack", "directions": [[{"duration": seconds, "presentation_duration": seconds}]]}
		made.append(view)
	var old: Node2D = made[0]
	var fresh: Node2D = made[1]
	old._role = "walk"; old._clock = 3.25
	fresh.resume_source_pose(old.source_pose())
	check(fresh._role == "walk" and is_equal_approx(fresh._clock, 0.5), "a walk goes on at the same quarter of its step (%s)" % fresh._clock)
	old._role = "attack"; old._clock = 0.4; old._sequence = 7; old._source_attack = true
	fresh.resume_source_pose(old.source_pose())
	check(fresh._role == "attack" and is_equal_approx(fresh._clock, 0.4) and fresh._sequence == 7 and fresh._source_attack, "an attack keeps its elapsed time and its sequence")
	check(is_equal_approx(fresh._annotation_clock, 0.4) and is_equal_approx(fresh._reference_overlay_clock, 0.4), "what the attack already started is not started again")
	fresh._playback_tracks.erase("attack"); fresh._role = "idle"
	fresh.resume_source_pose(old.source_pose())
	check(fresh._role == "idle", "an action the new body does not have is not taken over")
	for view: Node2D in made: view.free()

func reference(id: String) -> String:
	return str(w.item_instances[id].name) + "@@@" + id

## One original weapon of each kind the knight may wear, in the bag.
func grant_weapons() -> Dictionary:
	var ids: Dictionary = {}
	for raw: Variant in w.catalog_db.get("아이템", []):
		if ids.size() == KINDS.size(): break
		if not raw is Dictionary or w._equipment_slot_base(raw) != "weapon": continue
		var kind: String = w._normalized_weapon_type(str(raw.get("type", "")))
		if not kind in KINDS or ids.has(kind) or str(raw.get("sourceId", "")).is_empty(): continue
		var before: Dictionary = w.item_instances.duplicate()
		w._grant_playtest_catalog_variant(str(raw.sourceId), 1)
		for id: String in w.item_instances:
			if before.has(id): continue
			w._equip_reference_in_slot(reference(id), "weapon")
			if w._current_weapon_type() == kind: ids[kind] = id
			w._unequip_item_reference(reference(id))
	return ids

func wear(id: String) -> void: w._equip_reference_in_slot(reference(id), "weapon")
func take_off(id: String) -> void: w._unequip_item_reference(reference(id))

## Every frame from this change on, physics running.
func watched(label: String, act: Callable) -> void:
	var watch := Watch.new()
	watch.read = drawn
	root.add_child(watch)
	await frames(2)
	act.call()
	var after: int = drawn()
	await frames(12)
	check(after > 0 and watch.counts.size() >= 10 and not 0 in watch.counts, "%s: no frame without a body (right after %d, frames %s)" % [label, after, str(watch.counts)])
	watch.queue_free()

func _on_strike(_id: int) -> void: strikes.append(strikes.size())

## A one-second swing stepped by hand; at step 20 `swap` runs.
func swing(swap: Callable) -> Dictionary:
	var player: Node = w.player
	strikes.clear()
	player.cancel_attack()
	for i: int in 5: player._update_visual(STEP)
	var sequence: int = player.start_combat_attack(player.global_position + Vector2(100, 0), 1.0, "slash")
	var out: Dictionary = {"strike": -1, "end": -1, "clock": [], "roles": [], "sequence_kept": true}
	for i: int in 90:
		if i == 20: swap.call()
		player._update_visual(STEP)
		if out.strike < 0 and not strikes.is_empty(): out.strike = i
		if out.end < 0 and not player.motion.active: out.end = i
		if i >= 18 and i <= 24:
			out.clock.append(snappedf(body()._clock, 0.0001))
			out.roles.append(body().source_role())
		out.sequence_kept = out.sequence_kept and player.motion.sequence == sequence
	out["strikes"] = strikes.size()
	return out

func run() -> void:
	pose_check()
	if not PRESENCE.definitions():
		finish()
		return
	if DisplayServer.get_name() == "headless": root.size = Vector2i(1280, 720)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene = w
	w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main map entry"):
		finish()
		return
	await QA.wait_for_aden_source(self, w)
	# Headless opens no class window at the start: the knight has no gender yet.
	if w.source_gender_id == 0: check(w.set_source_character_gender(1), "the knight's gender")
	w.field_population.set_process(false)
	w._clear_monsters()
	w.level = 85
	await frames(10)
	check(drawn() > 0, "the body is drawn after entry")
	var ids: Dictionary = grant_weapons()
	await frames(5)
	if not check(ids.size() == KINDS.size(), "four weapon kinds to wear (%s)" % str(ids.keys())):
		finish()
		return
	for kind: String in KINDS:
		await watched(kind + " on", wear.bind(ids[kind]))
		check(w._current_weapon_type() == kind and int(body().source_weapon_status.get("requested_weapon_type", -1)) == int(w.player.source_visual_context.source_weapon_type), kind + ": the body is the one of this weapon")
		await watched(kind + " off", take_off.bind(ids[kind]))

	# A walk goes on.
	w.player.touch_vector = Vector2.RIGHT
	for i: int in 60:
		await process_frame
		if body().source_role() in ["walk", "run"]: break
	await frames(5)
	var before: Dictionary = {"role": body().source_role(), "clock": body()._clock, "cycle": body().role_cycle_seconds(body().source_role())}
	wear(ids[KINDS[0]])
	var cycle: float = body().role_cycle_seconds(body().source_role())
	check(before.role in ["walk", "run"] and body().source_role() == before.role and absf(fposmod(before.clock, before.cycle) / before.cycle - body()._clock / cycle) < 0.001, "a walk keeps its action and its part of the step (%s -> %s %s)" % [str(before), body().source_role(), str(body()._clock)])
	w.player.touch_vector = Vector2.ZERO
	await frames(20)

	# The player held as by the open Orim card, or the death screen.
	w.player.set_physics_process(false)
	w.player.motion.strike.connect(_on_strike)
	var plain: Dictionary = swing(func() -> void: pass)
	var swapped: Dictionary = swing(wear.bind(ids[KINDS[1]]))
	evidence["swing"] = {"plain": plain, "swapped": swapped}
	check(plain.strikes == 1 and swapped.strikes == 1 and plain.strike == swapped.strike and plain.end == swapped.end and swapped.sequence_kept, "a weapon change leaves the attack's marker, length and sequence alone (%s / %s)" % [str([plain.strike, plain.end]), str([swapped.strike, swapped.end])])
	check(plain.clock == swapped.clock and plain.roles == swapped.roles, "the attack picture plays on (%s %s / %s %s)" % [str(plain.roles), str(plain.clock), str(swapped.roles), str(swapped.clock)])
	w.player.motion.strike.disconnect(_on_strike)
	var cost: Dictionary = {"change_ms": [], "next_visual_ms": []}
	for kind: String in KINDS + KINDS:
		take_off(str(w.equipped_items.get("weapon", {}).get("instance_id", ids[kind])))
		await frames(2)
		check(drawn() > 0, "held player, weapon off before %s: the body stays" % kind)
		var started: int = Time.get_ticks_usec()
		wear(ids[kind])
		cost.change_ms.append(snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.01))
		var count: int = drawn()
		started = Time.get_ticks_usec()
		w.player._update_visual(0.0)
		cost.next_visual_ms.append(snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.01))
		check(count > 0, "held player, %s on: the body stays" % kind)
	evidence["cost"] = cost
	w._save_game(true)
	w._load_game(true)
	w.player.set_physics_process(false)
	await frames(3)
	check(drawn() > 0, "held player, save loaded: the body stays")

	# Really dead, and that save loaded again.
	w.player.set_physics_process(true)
	await frames(3)
	w.hp = 0
	w.death_recovery.begin_death("test")
	await frames(3)
	check(w.death_recovery.blocked() and not w.player.is_physics_processing() and drawn() > 0, "dead: the body lies there")
	w._load_game(true)
	await frames(5)
	check(w.death_recovery.blocked() and not w.player.is_physics_processing() and drawn() > 0, "a save loaded while dead shows the body")

	# The QA class window shows the chosen class.
	w.player.set_physics_process(true)
	for job: String in ["마법사", "요정"]:
		if not check(QA.enter_game(w, job), job + " chosen"): continue
		await frames(3)
		var row: Dictionary = SOURCE_BANK.table_row("Class", w.BASE508.source_class_id(job))
		var wanted: int = int(row["MaleSpriteID" if w.source_gender_id == 1 else "FemaleSpriteID"])
		check(int(body()._record.get("source_sprite_id", -1)) == wanted and drawn() > 0, "%s is drawn with its own body %d (%s)" % [job, wanted, str(body()._record.get("source_sprite_id"))])
	ran = true
	finish()
