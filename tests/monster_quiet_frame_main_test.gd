extends SceneTree
## What a monster's step no longer does when nothing asks for it, against the
## way it was always done: posing a sprite nobody sees, asking four times
## whether something holds it, a wall check for a step it does not take, and a
## call per picture to find the one shown (monster.gd, actor_motion.gd,
## original_source_preview.gd). Synthetic TWCA and actors; no source art.
##   godot --headless --path <repo> --script res://tests/monster_quiet_frame_main_test.gd
const QA = preload("res://tests/qa_class_selection.gd")
const MOTION = preload("res://scripts/animation/actor_motion.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const VIEW = preload("res://scripts/monsters/current523_source_bank_view.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const DEBUFF = preload("res://scripts/equipment523/invoke_debuff.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MONSTER_QUIET_FRAME_FAIL: ", label)

func _initialize() -> void: run.call_deferred()

func clocks(motion: MOTION) -> Dictionary:
	var out: Dictionary = {}
	for property: Dictionary in motion.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not property.name in ["profile"]: out[property.name] = motion.get(property.name)
	return out

## Two motions live the same life; one poses an empty hidden sprite.
func hidden_pose() -> void:
	var dice := RandomNumberGenerator.new()
	var struck: int = 0
	for life: int in 40:
		dice.seed = life
		var posed := MOTION.new()
		var sampled := MOTION.new()
		var sprite := Sprite2D.new()
		sprite.hide()
		root.add_child(sprite)
		for step: int in 90:
			var roll: int = dice.randi_range(0, 30)
			var aim := Vector2.from_angle(dice.randf() * TAU)
			var delta: float = [0.016, 0.033, 0.2, 0.7][dice.randi_range(0, 3)]
			var moved: Vector2 = aim * [0.0, 40.0, 160.0][dice.randi_range(0, 2)]
			for motion: MOTION in [posed, sampled]:
				if roll == 1: motion.begin_attack(0.6, aim, "slash")
				elif roll == 2: motion.cancel_attack()
				elif roll == 3: motion.react(true, aim)
				elif roll == 4 and step > 70: motion.die()
				motion.advance(delta, moved)
			if posed.impact_pose_pending: struck += 1
			posed.apply(sprite, Vector2.ONE)
			sampled.sample_hidden()
			var a: Dictionary = clocks(posed)
			var b: Dictionary = clocks(sampled)
			if a != b:
				check(false, "life %d, step %d: the same clocks and pose: %s" % [life, step, a.keys().filter(func(key: String) -> bool: return a[key] != b[key])])
				break
		check(clocks(posed) == clocks(sampled), "life %d ends the same" % life)
		sprite.free()
	check(struck > 10, "impacts were waiting for their pose: %d" % struck)

func spawn(world: Node) -> TwilightMonster:
	var mob: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(mob)
	mob.setup({"name":"시험 몬스터", "hp":100000, "lv":50, "atk":0, "def":0}, world.player, world, null)
	mob.set_physics_process(false)
	mob.global_position = world.player.global_position + Vector2(60, 0)
	# As the field places it: a monster far from its home walks back instead.
	mob.home_position = mob.global_position
	return mob

## The hero enters the world in a town, where every monster gives up its fight.
func leave_safe_ground(world: Node) -> void:
	if world.field_map == null: return
	var from: Vector2 = world.player.global_position
	for step: int in 200:
		for turn: int in 8:
			var near: Dictionary = world.field_map.nearest_clear_point(from + Vector2.from_angle(turn * TAU / 8.0) * step * 150.0)
			if near.ok and not world.field_map.is_safe(near.position):
				world.player.global_position = near.position
				return
	check(false, "ground outside the safe zone is found")

func held(mob: TwilightMonster) -> bool: return mob.is_stunned() or mob.is_held() or mob.is_feared() or mob.custom_frozen()

func controls(world: Node) -> void:
	var mob: TwilightMonster = spawn(world)
	check(mob._uncontrolled() and not held(mob), "a plain monster is free")
	for name: String in ["stun_remaining", "hold_remaining", "fear_remaining"]:
		mob.set(name, 0.5)
		check(not mob._uncontrolled() and held(mob), name + " is asked about")
		mob.set(name, 0.0)
	mob._source_petrification_origin = "시험"
	mob.source_option_debuffs = {"시험":{"petrified":true, "remaining":1.0, "effects":[]}}
	check(not mob._uncontrolled() and held(mob), "petrified")
	mob._source_petrification_origin = ""
	mob.source_option_debuffs = {}
	DEBUFF._active[-1] = {}
	check(not mob._uncontrolled(), "any equipment control in play is asked about")
	DEBUFF._active.erase(-1)
	var ice: RefCounted = world.halphas_star.combat
	var kept: Dictionary = ice.states
	ice.states = {mob.get_instance_id():{"target":weakref(mob), "generation":world.combat_generation, "life":mob.life_id, "ice":3.0, "dark":0.0}}
	check(mob._uncontrolled() == not mob.custom_frozen(), "ice answers for itself")
	ice.states = kept
	check(mob._uncontrolled() and not held(mob), "free again")
	# A held monster stands and drops its attack; a free one keeps it.
	for name: String in ["", "stun_remaining", "fear_remaining"]:
		mob.motion.begin_attack(2.0, Vector2.RIGHT)
		if not name.is_empty(): mob.set(name, 5.0)
		mob._physics_step(0.016)
		check(mob.motion.active == name.is_empty(), "%s: its attack goes on: %s" % [name, name.is_empty()])
		if not name.is_empty(): mob.set(name, 0.0)
		mob.motion.cancel_attack()
	# Every clock still runs out, and one below zero is put right.
	for name: String in ["stun_remaining", "silence_remaining", "hold_remaining", "fear_remaining", "poison_remaining", "bleed_remaining", "slow_remaining"]:
		mob.set(name, 0.05)
		mob.poison_tick_damage = 1; mob.bleed_tick_damage = 1
		mob._tick_ai(0.03)
		check(is_equal_approx(mob.get(name), 0.02), "%s runs: %s" % [name, mob.get(name)])
		mob._tick_ai(0.03)
		check(mob.get(name) == 0.0, name + " runs out")
	mob.stun_remaining = -1.0
	mob._tick_ai(0.01)
	check(mob.stun_remaining == 0.0, "a clock below zero is put right")
	mob.slow_multiplier = 0.5; mob.slow_remaining = 0.01
	mob._tick_ai(0.02)
	check(mob.slow_multiplier == 1.0 and mob.move_speed == mob.base_move_speed, "a slow ends with its speed")
	mob.reveal_lock523 = 0.05
	mob._physics_step(0.02)
	check(is_equal_approx(mob.reveal_lock523, 0.03), "the reveal clock runs")
	mob.queue_free()

## The historical sprite, shadow and species picture of an actor drawn by its
## original body are put away again whenever something brings them back.
func hidden_media(world: Node) -> void:
	var mob: TwilightMonster = spawn(world)
	mob._source_only_native_visuals = true
	for round: int in 3:
		mob.motion.frame_source = SpriteFrames.new()
		mob.sprite.texture = PlaceholderTexture2D.new()
		mob.sprite.material = CanvasItemMaterial.new()
		mob.sprite.show()
		var shadow: Node = mob.get_node_or_null("GroundShadow")
		if shadow != null: shadow.show()
		if is_instance_valid(mob.species_visual): mob.species_visual.show()
		mob._hide_source_only_native_media()
		check(mob.motion.frame_source == null and mob.sprite.texture == null and mob.sprite.material == null and not mob.sprite.visible
			and (shadow == null or not shadow.visible) and (not is_instance_valid(mob.species_visual) or not mob.species_visual.visible), "round %d: all put away" % round)
		if round == 1 and shadow != null:
			# Another shadow under the same name (a pooled body set up again).
			mob.remove_child(shadow); shadow.free()
			mob._hide_source_only_native_media()
			var other := Node2D.new()
			other.name = "GroundShadow"
			mob.add_child(other)
	mob.sprite.show()
	mob.sprite.rotation = 1.0
	mob._pose_sprite()
	check(mob.sprite.rotation == 0.0, "a sprite that is shown is posed")
	mob._hide_source_only_native_media()
	mob.sprite.rotation = 1.0
	mob.motion.impact_pose_pending = true
	mob._pose_sprite()
	check(mob.sprite.rotation == 1.0 and not mob.motion.impact_pose_pending and mob.motion.state == "attack", "a hidden one is left alone, its impact is still taken")
	mob.queue_free()

func fixture(directory: String) -> Dictionary:
	var inputs: Dictionary = STORE.selection_inputs({"ok":true,"consumer":"npc","sprite_id":7,"manifest_path":directory.path_join("bank.json"),"manifest_sha256":"b".repeat(64),"role_actions":{"idle":3,"attack":4,"walk":0},"loop_policy":{"idle":true,"attack":false,"walk":true}})
	var image := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	var states: Array = []
	var tracks: Dictionary = {}
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for role: Array in [["idle", 5, true], ["walk", 8, true], ["attack", 7, false]]:
		var directions: Array = []
		for d: int in 8:
			var times := PackedFloat64Array(); var starts := PackedInt32Array([0]); var ends := PackedFloat64Array(); var shown := PackedInt32Array()
			var numbers := PackedInt32Array(); var groups := PackedInt32Array()
			var step: Vector2 = Vector2.from_angle(float(posmod(d - 3, 8)) * PI / 4.0) * 6.0
			for at: int in role[1]:
				times.append(float(dice.randi_range(1, 6)) / 36.0)
				ends.append(times[at]); starts.append(at + 1); shown.append(states.size()); numbers.append(at + 10 * d); groups.append(at % 3)
				states.append(PackedInt32Array([0, roundi(step.x * at), roundi(step.y * at), 0, 0, -1, 0, 0]))
			directions.append({"durations":times,"source_frames":numbers,"source_groups":groups,"seg_start":starts,"seg_end":ends,"seg_state":shown,"end_state":shown[-1],"eps":d % 2 == 0})
		tracks[role[0]] = {"loop":role[2],"static_pending_timing":false,"directions":directions}
	var index: Dictionary = {"images":PackedInt32Array([0, 0, 0, 32, 32]),"states":states,"entries":[{"inputs":inputs,"tracks":tracks}],"colors":PackedFloat32Array([1, 1, 1, 1])}
	check(FORMAT.write(directory.path_join(FORMAT.FORMAT_TAG).path_join(STORE.file_for(inputs)), index, [image]).ok, "fixture writes")
	return STORE.lookup_inputs(inputs)

func preview(found: Dictionary, tracks: Dictionary) -> PREVIEW:
	var node := PREVIEW.new()
	root.add_child(node)
	node.set_process(false)
	node._cooked = found.actor
	node._cooked_entry = found.entry
	node._playback_tracks = tracks
	node._record = {"id":7}
	node.cancel_walk_root_motion = true
	return node

## Every picture, travel and end of a cooked body by the plain numbers and by
## the call per picture they replace.
func cooked_clock() -> void:
	var directory: String = OS.get_user_data_dir().path_join("monster_quiet_frame_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory.path_join(FORMAT.FORMAT_TAG))
	STORE.reset_for_tests()
	STORE.root_override = directory
	var found: Dictionary = fixture(directory)
	check(not found.is_empty(), "fixture is read through the real lookup")
	if found.is_empty(): return
	var tracks: Dictionary = found.entry.runtime_tracks
	var asked: Dictionary = tracks.duplicate(true)
	for role: String in tracks:
		check(tracks[role].direction_durations.size() == 8, role + " carries its durations")
		asked[role].erase("direction_durations")
		for d: int in 8:
			check(Array(tracks[role].direction_durations[d]) == tracks[role].directions[d].map(func(frame: Dictionary) -> float: return VIEW.PRESENTATION.duration(frame)), "%s %d: the pictures' own durations" % [role, d])
		var view := VIEW.new()
		view._tracks = tracks
		var total: float = 0.0
		for frame: Dictionary in tracks[role].directions[0]: total += VIEW.PRESENTATION.duration(frame)
		check(view.duration(role) == total, role + ": the same length")
		view.free()
	var fast: PREVIEW = preview(found, tracks)
	var slow: PREVIEW = preview(found, asked)
	var steps: Array[Vector2] = [Vector2(24, 12), Vector2(-24, -12), Vector2(-24, 12), Vector2(24, -12), Vector2(0, 24), Vector2(0, -24), Vector2(48, 0), Vector2(-48, 0)]
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var seen: Dictionary = {}
	var moved: int = 0
	for step: int in 6000:
		if step % 23 == 0:
			var role: String = ["idle", "walk", "attack"][dice.randi_range(0, 2)]
			for node: PREVIEW in [fast, slow]:
				if node._role != role:
					node._role = role
					node._clock = 0.0
		if step == 3000:
			for node: PREVIEW in [fast, slow]: node.root_motion_cell_steps = steps
		var direction: int = int(step / 11) % 8
		# Whole pictures too: exactly on a boundary.
		var delta: float = [1.0 / 60.0, 1.0 / 36.0, 3.0 / 36.0, dice.randf() * 0.4][dice.randi_range(0, 3)]
		slow._fit_direction = -1
		fast._advance_selected_source(delta, direction)
		slow._advance_selected_source(delta, direction)
		var a: Array = [fast._cooked_state, fast.last_source_frame, fast.walk_root_motion_offset, fast.position, fast._clock]
		var b: Array = [slow._cooked_state, slow.last_source_frame, slow.walk_root_motion_offset, slow.position, slow._clock]
		if a != b:
			check(false, "step %d, %s %d: %s, asked per picture %s" % [step, fast._role, direction, a, b])
			break
		seen[a[0]] = true
		if fast.walk_root_motion_offset != Vector2.ZERO: moved += 1
	check(seen.size() > 100 and moved > 500, "most of the 160 pictures were shown, walks travel: %d, %d" % [seen.size(), moved])
	fast.clear()
	check(fast._fit_track.is_empty() and fast._fit_direction == -1, "a cleared body keeps no track")
	fast.free(); slow.free()
	STORE.reset_for_tests()

func run() -> void:
	hidden_pose()
	cooked_clock()
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main entry")
	world.field_population.set_process(false); world.player.set_physics_process(false); world.player.auto_enabled = false
	leave_safe_ground(world)
	controls(world)
	hidden_media(world)
	world.queue_free(); await process_frame
	print("MONSTER_QUIET_FRAME_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
