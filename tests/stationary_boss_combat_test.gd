extends SceneTree
## Fixed (고정형) bosses: 2026-12-07 user report "고정형 보스 확인".
##
## A fixed actor is one whose original body declares no walk action
## (current523_source_bank_selection WALK_FROM_IDLE_STATUS). The pack audit of
## tests/boss_body_visual_test.gd lists 20 such bodies among the original boss
## NpcClass rows; the six below are the bosses the current523 spawn tables
## (current523_source_spawns.apply: admitted, attackable, not held by a
## schedule) actually place on a Land. The rest are event/quest/scheduled rows
## or summon stones that no field spawns (development audit 2026-12-07).
##
## Synthetic part (always, CI): a monster whose current523 view reports the
## walkless status is fixed: no chase, patrol, return walk or push, while it
## still turns and can attack, be hit and die.
##
## Installed-pack part (--source523-pack=<root>, actual Main on the original
## Aden Land): for each fixed boss its Land's spawn table is built with
## current523_source_spawns.apply (the region with that exact source key
## exists), then the region is placed beside the player and spawned through
## the field population's own _spawn_slot (roster, admission, original body
## from the raw SP2 bank, Android budgets and retries). Each boss must:
## spawn; draw a non-empty body; never move (chase range and out of reach);
## be selectable by AUTO and by hand; attack the player in reach; take damage
## from the player's normal attack; die through the player kill path (reward,
## drop roll); be released to its slot's respawn timer and spawn again.
## Without the pack the installed part reports skipped.
##
## An AI user that hit a fixed boss (기르타스의 분신 only: the
## bosses of the 월드 던전 are not theirs): in the boss's reach it is
## the boss's foe as for any monster; out of reach the boss cannot walk to it
## and fights the player beside it instead of standing idle until that user
## dies or goes 900 px away. The player still gets the kill's reward.
##
## Bosses (2026-12-07 user decision "보스는 보스 드랍으로 처리",
## current523_source_spawns.STATIONARY_BOSSES): each is placed as a field boss
## (mode "boss", one life per class, wall-clock timer of boss_respawn_seconds
## for its Land, in the 월드 던전 the fixed days of dungeon_boss_rules523), shows the boss mark over its name, rolls boss drops (boss
## chances, 3 equipment rolls) and every trial drop comes from its boss drop
## table (its own NpcItemDropView rows; 63981 uses 64802's rows, a TWILIGHT
## approximation). After death it waits for the boss timer: no respawn before
## it, a respawn once it has elapsed.
const PACK = preload("res://scripts/boot/source523_pack.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
const DUNGEON_BOSS = preload("res://scripts/monsters/dungeon_boss_rules523.gd")
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
const VIEW = preload("res://scripts/monsters/current523_source_bank_view.gd")
const ROSTER = preload("res://scripts/monsters/base508_source_roster.gd")
const LINKS = preload("res://scripts/maps/patch523_world_links.gd")
const FORMS = preload("res://scripts/monsters/npc_second_form523.gd")

## [npc id, view id, territory link id, Land id, Land AssetPath, name]
const FIXED_BOSSES: Array = [
	[47734, 277482, 136562, 44014, "13162/", "[티칼] 제브 레퀴(남)"],
	[47744, 277472, 136572, 44014, "13162/", "[티칼] 제브 레퀴(여)"],
	[63981, 262251, 131021, 47091, "13311/", "기르타스의 분신"],
	[64852, 268442, 134152, 47232, "13318/", "기르타스"],
	[71684, 351404, 155534, 47914, "13398/", "교만의 왕자 데우스"],
	[89102, 505382, 192332, 49242, "13502/", "공허의 기르타스"],
]

var checks: int = 0
var failures: Array[String] = []
var world: Node
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("STATIONARY_BOSS_CHECK_FAILED: ", label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _pack_root() -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): return value.trim_prefix("--source523-pack=")
	return ""

func _wait_for(condition: Callable, frames: int) -> bool:
	for _frame: int in frames:
		if condition.call(): return true
		await process_frame
	return condition.call()

## --- synthetic ------------------------------------------------------------
func synthetic() -> void:
	var holder := Node2D.new()
	root.add_child(holder)
	var monster: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	holder.add_child(monster)
	monster.set_physics_process(false)
	var view: Node2D = VIEW.new()
	view.selection_status = {"ok":true, "core_role_status":SELECTION.WALK_FROM_IDLE_STATUS + ",source_hit_action_absent"}
	monster.source_m_view = view
	monster.add_child(view)
	check(monster.walkless_body(), "a view with the walkless status marks a fixed body")
	monster.source_host_stationary = monster.walkless_body()
	monster.global_position = Vector2(100, 100)
	monster.home_position = Vector2(300, 300)
	monster._move_toward(Vector2(400, 100), 1.0 / 30.0)
	check(monster.velocity == Vector2.ZERO and monster.path.is_empty(), "a fixed body does not chase")
	monster.velocity = Vector2(500, 0)
	monster._move_on_map()
	check(monster.global_position == Vector2(100, 100) and monster.velocity == Vector2.ZERO, "a fixed body is not pushed")
	view.selection_status = {"ok":true, "core_role_status":"core_actions_declared"}
	check(not monster.walkless_body(), "a body with a walk is not fixed")
	holder.free()

## --- installed pack -------------------------------------------------------
class LandStub extends RefCounted:
	var data: Dictionary = {}
	var source_asset: String = ""
	var source_bounds: Rect2i = Rect2i()

func _land_region(boss: Array) -> Dictionary:
	var stub := LandStub.new()
	stub.data = {"source_land_id": int(boss[3])}
	stub.source_asset = str(boss[4])
	stub.set_meta("current523_source_field", true)
	var summary: Dictionary = SPAWNS.apply(stub)
	var key: String = SPAWNS.context_key(int(boss[0]), int(boss[1]), int(boss[2]))
	for region: Dictionary in stub.data.get("monster_spawn", []):
		if str(region.get("source_m_key", "")) == key: return region
	return {"summary": summary}

func _open_spot() -> bool:
	var field: Object = world.field_map
	var origin: Vector2i = field.world_to_cell(world.player.global_position)
	# The start point is in the original Giran village (a safe zone, about
	# 216 x 270 cells): search far enough to leave it.
	for r: int in range(4, 320, 2):
		for dx: int in range(-r, r + 1, 2):
			for c: Vector2i in [origin + Vector2i(dx, -r), origin + Vector2i(dx, r), origin + Vector2i(-r, dx), origin + Vector2i(r, dx)]:
				var p: Vector2 = field.cell_to_world(c)
				if not field.walkable(p) or field.is_safe(p): continue
				var open: bool = true
				for step: Vector2i in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q: Vector2 = field.cell_to_world(c + step)
					open = open and field.walkable(q) and not field.is_safe(q) and field.line_clear(p, q)
				if not open: continue
				world.player.global_position = p
				world.player.clear_click_path()
				world.combat_generation += 1
				return true
	return false

func _body_drawn(actor: TwilightMonster) -> bool:
	if not actor.source_m_view is VIEW or not actor.source_m_view.visible: return false
	var preview: Variant = actor.source_m_view.get("_preview")
	return preview != null and preview.has_drawable_pose()

func _spawn(region: Dictionary, key: String) -> Dictionary:
	var population: Node = world.field_population
	var source_cell: Vector2i = world.field_map.world_to_cell(world.player.global_position) + world.field_map.coordinates.origin
	var placed: Dictionary = region.duplicate(true)
	placed.id = "stationary_test:" + key
	# Beside the player on this Land: two cells east, one cell wide.
	placed.source_rect = Rect2i(source_cell + Vector2i(2, 0), Vector2i(1, 1))
	population.records[key] = ROSTER.for_spawn(key, str(world.field_map.data.map_id))
	var slot: Dictionary = {"region":placed, "index":0, "slot_id":population.slots.size(), "monster":null, "remaining":0.0, "has_spawned":false}
	population.slots.append(slot)
	var started: int = Time.get_ticks_msec()
	# A cold original bank role is built off the main thread: the first
	# attempt defers the view and the population's own retry queue
	# (current523_source_population._drain_retry) spawns it once the inputs
	# are ready. Under a loaded CI runner that took longer than the former
	# 900 frames (about 16 s). Wait on the clock instead, up to 120 s.
	var deadline: int = started + 120000
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(slot.monster): break
		if not slot.has("patch523_spawn_hold") and float(slot.get("remaining", 0.0)) < 1000.0:
			population._spawn_slot(slot)
		if is_instance_valid(slot.monster) or slot.has("patch523_spawn_hold"): break
		await process_frame
	return {"slot":slot, "ms":Time.get_ticks_msec() - started}

func _fight(boss: Array, region: Dictionary) -> Dictionary:
	var key: String = SPAWNS.context_key(int(boss[0]), int(boss[1]), int(boss[2]))
	var label: String = "%d %s" % [int(boss[0]), str(boss[5])]
	var row: Dictionary = {"key":key, "mode":region.get("mode"), "respawn_time":region.get("respawn_time")}
	# The original spells reach up to 15 cells with their original dice, so the
	# player has to outlive them from the moment the boss stands.
	world.max_hp = 100000000
	world.hp = world.max_hp
	var spawned: Dictionary = await _spawn(region, key)
	var slot: Dictionary = spawned.slot
	row["spawn_ms"] = spawned.ms
	if not check(is_instance_valid(slot.monster), label + ": spawns through the population (" + str(slot.get("patch523_spawn_hold", "no actor")) + ")"):
		return row
	var actor: TwilightMonster = slot.monster
	actor.set_physics_process(true)
	# Boss treatment: field-boss region, boss mark, boss drop rolls and table.
	var npc_id: int = int(boss[0])
	var drop_npc: int = SPAWNS.boss_drop_npc(npc_id)
	var boss_seconds: float = SPAWNS.boss_respawn_seconds(int(boss[3]))
	row["drop_npc"] = drop_npc
	row["boss_respawn_seconds"] = boss_seconds
	check(SPAWNS.STATIONARY_BOSSES.has(npc_id), label + ": declared a fixed boss")
	check(str(region.get("mode")) == "boss" and str(region.get("boss_id", "")) == "m523:boss:%d" % npc_id and str(region.get("respawn_policy", "")) == "wall_clock" and int(region.get("max_count", 0)) == 1, label + ": its spawn table places it as a field boss (mode %s)" % str(region.get("mode")))
	check(boss_seconds >= 1.0 and is_equal_approx(float(region.get("respawn_time", 0.0)), boss_seconds) and not region.has("source_respawn_seconds"), label + ": boss respawn time %.0f s (not the 60-120 s normal window)" % float(region.get("respawn_time", 0.0)))
	check(actor.field_boss_presentation and actor.shows_boss_marker() and actor.rolls_boss_drops(), label + ": boss presentation and boss drop rolls")
	check(is_equal_approx(world.monster_hit_multiplier(actor), 1.0) and world._monster_hit_chance(actor, "melee") <= 0.95, label + ": original hit chance, no local ×5")
	row["boss_mark"] = actor.name_label.get_node_or_null("SourceBossOverhead") != null
	check(bool(row.boss_mark), label + ": boss mark over its name")
	check(int(actor.loot_source_identity.get("source_npc_id", -1)) == drop_npc and actor.loot_source_identity.get("current_source_admitted") == true, label + ": rolls the drop rows of NpcClass %d (%s)" % [drop_npc, str(actor.loot_source_identity.get("source_npc_id", "none"))])
	row["sprite"] = int(actor.get_meta("current523_source_bank_selection", {}).get("sprite_id", -1))
	row["core_role_status"] = str(actor.get_meta("current523_source_bank_selection", {}).get("core_role_status", ""))
	check(actor.walkless_body() and actor.source_host_stationary, label + ": walkless body is fixed: " + str(row.core_role_status))
	await _wait_for(func() -> bool: return _body_drawn(actor), 120)
	check(_body_drawn(actor), label + ": body is drawn")
	# Fixed: out of reach but in aggro range, it stays on its spot.
	var spot: Vector2 = actor.global_position
	actor.aggro_remaining = 10.0
	world.player.global_position = spot + (world.player.global_position - spot).normalized() * minf(actor.current_attack_range() + 160.0, 300.0)
	for i: int in 90:
		world.hp = world.max_hp
		await process_frame
	check(actor.global_position.distance_to(spot) < 1.0, label + ": does not move toward a player out of reach (%.1f px)" % actor.global_position.distance_to(spot))
	# Targetable: AUTO candidate list and manual selection.
	var candidates: Array = world._reachable_target_candidates(INF, true, true).map(func(c: Dictionary) -> int: return int(c.actor_id))
	row["auto_selectable"] = actor.permits_auto_selection()
	check(not actor.permits_auto_selection() or candidates.has(actor.get_instance_id()), label + ": AUTO sees it as a target")
	world._select_monster(actor)
	check(world.selected_monster == actor, label + ": manual selection")
	# In reach: it attacks the player.
	var reach_cell: Vector2 = spot.lerp(world.player.global_position, 0.0) + (world.player.global_position - spot).normalized() * minf(24.0, actor.current_attack_range() * 0.5)
	world.player.global_position = reach_cell
	# Its original attacks land through the NPC attack owner (four of the six
	# only cast).
	var hits: int = 0
	var seen: Variant = world.patch523_npc_spells.last_event
	actor.aggro_remaining = 10.0
	var attack_frames: int = 0
	for i: int in 600:
		world.hp = world.max_hp
		actor.aggro_remaining = 10.0
		await process_frame
		attack_frames += 1
		if _landed(actor, seen): hits += 1; break
	row["attack_frames"] = attack_frames
	row["attacked"] = hits > 0
	check(hits > 0, label + ": attacks the player in reach (%d frames)" % attack_frames)
	check(actor.global_position.distance_to(spot) < 1.0, label + ": stays on its spot while fighting")
	if boss == FIXED_BOSSES[2]: await _ai_user_foe(actor, label, row)
	# Takes damage from the player's normal attack.
	var hp_before: int = actor.hp
	# High-AC bosses (AC -187..-350) are often missed by a starter knight:
	# the hit chance must be above zero and a hit must land within the swings.
	row["hit_chance"] = snappedf(world._normal_attack_hit_chance(actor, "melee"), 0.0001)
	check(float(row.hit_chance) > 0.0, label + ": the player's attack can hit it (%.4f)" % float(row.hit_chance))
	var swings: int = 0
	for swing: int in 200:
		swings += 1
		if actor.hp < hp_before or actor.dead: break
		world.selected_monster = actor
		world.auto_attack_timer = 0.0
		world._attack()
		for i: int in 40:
			world.hp = world.max_hp
			await process_frame
			if actor.hp < hp_before: break
	row["damage_taken"] = hp_before - actor.hp
	row["swings"] = swings
	check(actor.hp < hp_before, label + ": takes damage from the player's attack")
	# Dies through the player kill path; reward and drop roll; respawn timer.
	# The original drop rows of this NPC (the roll the kill makes) and 200
	# trial rolls with the same identity: a boss with rows drops something.
	var groups: Dictionary = world.LOOT_DROP.PATCH523_DROPS.candidates(actor.loot_source_identity, world.loot_catalog, true)
	row["is_boss"] = actor.is_boss
	row["drop_groups"] = groups.keys().map(func(k: Variant) -> String: return "%s:%s" % [str(k), str(groups[k].get("kind", "")) if groups[k] is Dictionary else "?"])
	var trial := RandomNumberGenerator.new()
	trial.seed = 523
	var trial_items: int = 0
	var foreign: Array = []
	for roll: int in 200:
		var earned: Array[Dictionary] = world.LOOT_DROP.roll_detailed(actor.drop_items, actor.rolls_boss_drops(), world.loot_catalog, trial, actor.monster_name, actor.loot_source_identity, world._kill_map_id())
		trial_items += earned.size()
		# Every trial drop is a row of the boss drop table.
		for entry: Dictionary in earned:
			var proof: Dictionary = entry.get("source_m_drop_proof", {})
			if int(proof.get("source_npc_id", -1)) != drop_npc or not groups.has(str(int(proof.get("source_item_class_id", -1)))):
				foreign.append(str(entry.get("item_name", "")))
	# The same 200 kills rolled with the ordinary chances (what these bosses
	# used to get): the boss chances drop more.
	var ordinary := RandomNumberGenerator.new()
	ordinary.seed = 523
	var ordinary_items: int = 0
	for roll: int in 200:
		ordinary_items += world.LOOT_DROP.roll_detailed(actor.drop_items, false, world.loot_catalog, ordinary, actor.monster_name, actor.loot_source_identity, world._kill_map_id()).size()
	row["trial_items_per_200_kills"] = trial_items
	row["ordinary_items_per_200_kills"] = ordinary_items
	var has_rows: bool = not groups.is_empty()
	check(has_rows, label + ": its boss drop table resolves to items (NpcClass %d)" % drop_npc)
	check(not has_rows or trial_items > 0, label + ": its original drop rows produce loot (%d items in 200 kills)" % trial_items)
	check(foreign.is_empty(), label + ": every trial drop comes from its boss drop table: " + str(foreign.slice(0, 5)))
	check(not has_rows or trial_items > ordinary_items, label + ": boss chances drop more than ordinary ones (%d > %d in 200 kills)" % [trial_items, ordinary_items])
	var loot_before: int = world.ground_loot.records.size()
	var loot_ids: Array = world.ground_loot.records.keys()
	var gold_before: int = int(world.gold)
	var exp_before: int = int(world.experience)
	world._deal_successful_player_hit(actor, actor.hp + 1)
	for i: int in 10: await process_frame
	check(actor.dead, label + ": dies")
	row["drops"] = world.ground_loot.records.size() - loot_before
	# The kill's own floor drops with a drop proof name the boss drop table.
	var kill_sources: Array = []
	for id: Variant in world.ground_loot.records:
		if loot_ids.has(id): continue
		var item: Variant = world.ground_loot.records[id].get("item_record", {})
		var proof: Variant = item.get("source_m_drop_proof") if item is Dictionary else null
		if proof is Dictionary: kill_sources.append(int(proof.get("source_npc_id", -1)))
	row["kill_drop_sources"] = kill_sources
	check(kill_sources.all(func(v: int) -> bool: return v == drop_npc), label + ": the kill's floor drops come from its boss drop table: " + str(kill_sources))
	row["gold"] = int(world.gold) - gold_before
	row["experience"] = int(world.experience) - exp_before
	if row.has("ai_user"):
		check(actor.has_meta("rewarded_life_id") or int(row.experience) > 0, label + ": hit by an AI user before, its kill still rewards the player (%d)" % int(row.experience))
		check(int(world.ai_users.state.member(str(row.ai_user)).get("exp", 0)) == int(row.ai_user_exp), label + ": the AI user gets no part of that kill")
	check(not is_instance_valid(slot.monster) or slot.monster != actor or actor.dead, label + ": slot released")
	# A boss that changes into another one (기르타스 -> 진 기르타스) has one life
	# over all its forms: no timer yet, and each later form is beaten too.
	var form: int = FORMS.next_form(int(boss[0]))
	while form > 0:
		var next_form: int = form
		var changed: bool = await _wait_for(func() -> bool:
			if not is_instance_valid(slot.monster) or slot.monster.dead:
				world.field_population._wake_slots(0.0, true)
			return is_instance_valid(slot.monster) and not slot.monster.dead and slot.monster.source_m_npc_id == next_form, 900)
		if not check(changed, label + ": changes into its next form (NpcClass %d)" % form): break
		check(str(world.field_population.boss_director.state_for(str(world.field_map.data.map_id), slot.region).get("phase", "")) != "cooldown", label + ": its boss timer waits for the last form")
		slot.monster.set_physics_process(false)
		world._deal_successful_player_hit(slot.monster, slot.monster.hp + 1)
		for i: int in 10: await process_frame
		check(not is_instance_valid(slot.monster) or slot.monster.dead, label + ": NpcClass %d dies" % form)
		form = FORMS.next_form(form)
	# Boss respawn timer: the boss director's wall-clock deadline is the boss
	# time of its Land (a boss slot's own countdown is not used).
	var map_id: String = str(world.field_map.data.map_id)
	var director: TwilightBossDirector = world.field_population.boss_director
	var state: Dictionary = director.state_for(map_id, slot.region)
	var wait: float = float(state.get("ready_at", 0.0)) - Time.get_unix_time_from_system()
	row["respawn_seconds"] = snappedf(wait, 1.0)
	# 제브 레퀴 and 데우스 stand in the 월드 던전: back on its fixed days.
	var due: float = DUNGEON_BOSS.back_at(slot.region, Time.get_unix_time_from_system()) - Time.get_unix_time_from_system()
	check(slot.region.has("respawn_moments") == (DUNGEON_BOSS.kind(int(boss[3])) == "world") and (slot.region.has("respawn_moments") or absf(due - boss_seconds) < 2.0), label + ": the timer of its Land")
	check(str(state.get("phase", "")) == "cooldown" and absf(wait - due) < 60.0, label + ": boss respawn timer set (%.0f s of %.0f s)" % [wait, due])
	# Before the timer: waking the slots brings no new life.
	slot.remaining = 0.0
	for i: int in 30:
		world.field_population._wake_slots(0.0, true)
		await process_frame
	check(not director.can_spawn(map_id, slot.region) and (not is_instance_valid(slot.monster) or slot.monster.dead), label + ": no respawn before its boss timer")
	# Respawn: the timer elapses and the population wakes the slot again.
	# The player steps out of view first, inside the slot's zone.
	for i: int in 120: await process_frame
	var fight_spot: Vector2 = world.player.global_position
	var home: Vector2 = world.field_map.coordinates.to_world(Vector2((slot.region.source_rect as Rect2i).position))
	var stepped: bool = false
	for distance: float in range(300, 3000, 100):
		for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			world.player.global_position = fight_spot + direction * distance
			for i: int in 3: await process_frame
			if world.field_map.source_spawn_active(slot.region, world.player.global_position) and not world.field_population._source_visible(home):
				stepped = true
				break
		if stepped: break
	check(stepped, label + ": a player spot off screen inside the slot's zone")
	for i: int in 10: await process_frame
	# The boss time has passed (deadline moved to now: the test does not wait
	# a day of wall clock).
	state.ready_at = Time.get_unix_time_from_system() - 1.0
	check(director.can_spawn(map_id, slot.region), label + ": its boss timer elapsed")
	slot.remaining = 0.0
	var again: bool = await _wait_for(func() -> bool:
		if not is_instance_valid(slot.monster) or slot.monster.dead:
			world.field_population._wake_slots(0.0, true)
		return is_instance_valid(slot.monster) and not slot.monster.dead, 900)
	check(again, label + ": respawns after its timer")
	if again:
		var reborn: TwilightMonster = slot.monster
		check(reborn.source_host_stationary, label + ": respawned life is fixed too")
		check(reborn.source_m_npc_id == int(boss[0]), label + ": respawned life starts as its first form")
		check(reborn.rolls_boss_drops() and int(reborn.loot_source_identity.get("source_npc_id", -1)) == drop_npc, label + ": respawned life is a boss with the same drop table")
		reborn.set_physics_process(false)
		reborn.take_damage(reborn.hp + 1)
		world.field_population.release(reborn)
	# The slot stays (slot ids are indexes); it waits for good.
	slot.remaining = INF
	world.player.global_position = fight_spot
	return row

## The player stands in reach the whole time and the boss is always provoked;
## only the AI user's distance changes. Counts over six seconds of game time.
func _ai_user_foe(actor: TwilightMonster, label: String, row: Dictionary) -> void:
	var service: Variant = world.ai_users
	service.clear_actors()
	service._populated = true # no other AI user joins this fight
	var user: Variant = service.spawn_one()
	if not check(user != null, label + ": an AI user on the field"): return
	user.set_physics_process(false)
	row["ai_user"] = str(user.user_id)
	row["ai_user_exp"] = int(service.state.member(str(user.user_id)).get("exp", 0))
	var spot: Vector2 = actor.global_position
	for i: int in 100: # its own strike path; one landed hit makes it the foe
		if actor.ai_user_foe == user: break
		service._strike_monster(user, actor)
	if not check(actor.ai_user_foe == user, label + ": the AI user's hit makes it the boss's foe"): return
	var near: Vector2 = Vector2(0, 40)
	var far: Vector2 = Vector2(0, 300)
	var alone: Dictionary = await _foe_window(actor, null, [far])
	var close: Dictionary = await _foe_window(actor, user, [near])
	var away: Dictionary = await _foe_window(actor, user, [far])
	# The boss decides every second frame: a period of three meets both.
	var edge: Dictionary = await _foe_window(actor, user, [near, far, far])
	row["ai_user_foe"] = {"alone":alone, "near":close, "far":away, "edge":edge}
	check(int(alone.player) >= 3, label + ": attacks the player with no AI user: " + str(alone))
	check(int(close.strikes) >= int(alone.strikes) - 1 and int(close.player) == 0, label + ": an AI user in reach is fought as before: " + str(close))
	check(int(away.player) >= int(alone.player) - 1, label + ": an AI user out of reach does not stop it from attacking the player beside it: " + str(away))
	check(int(edge.strikes) >= int(alone.strikes) - 1 and int(edge.strikes) <= int(alone.strikes) + 1 and int(edge.cancelled) == 0, label + ": a foe at the edge of its reach neither breaks nor speeds up its attacks: " + str(edge))
	check(actor.ai_user_foe == user and actor.global_position.distance_to(spot) < 1.0, label + ": it keeps that foe and its spot")
	service.clear_actors()
	service._populated = true
	service.respawn_clock = -100000.0

## True when the actor's attack landed or missed since `seen`.
func _landed(actor: TwilightMonster, seen: Variant) -> bool:
	var event: Dictionary = world.patch523_npc_spells.last_event
	return not is_same(event, seen) and event.get("phase") == "impact" and int(event.get("npc", -1)) == actor.source_m_npc_id

func _foe_window(actor: TwilightMonster, foe: Variant, offsets: Array) -> Dictionary:
	var count: Dictionary = {"strikes":0, "player":0, "cancelled":0}
	var on_strike: Callable = func(_id: int) -> void: count.strikes += 1
	var on_cancel: Callable = func(_id: int) -> void: count.cancelled += 1
	# An attack begun in the previous window ends before this one counts.
	actor.ai_user_foe = foe
	for i: int in 600:
		if not actor.motion.active: break
		actor.aggro_remaining = 10.0
		world.hp = world.max_hp
		await physics_frame
	actor.attack_cooldown = 0.0
	actor.motion.strike.connect(on_strike)
	actor.motion.cancelled.connect(on_cancel)
	var seen: Variant = world.patch523_npc_spells.last_event
	for i: int in 360:
		actor.aggro_remaining = 10.0
		world.hp = world.max_hp
		world.ai_users.respawn_clock = 0.0
		if foe != null:
			foe.hp = foe.max_hp
			foe.global_position = actor.global_position + (offsets[i % offsets.size()] as Vector2)
		await physics_frame
		if _landed(actor, seen):
			seen = world.patch523_npc_spells.last_event
			count.player += 1
	actor.motion.strike.disconnect(on_strike)
	actor.motion.cancelled.disconnect(on_cancel)
	return count

func real_main(base: String) -> void:
	if root.get_node_or_null("Source523Pack") == null or not bool(root.get_node("Source523Pack").get("configured")):
		var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
		check(read.ok, "installed pack descriptor")
		if read.ok: PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
	HOST.refresh()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	var opened: bool = await _wait_for(func() -> bool: return bool(world.get("current523_aden_play_active")), 1500)
	if not check(opened, "523 play mode active: " + str(world.get("current523_aden_play_problem"))): return
	check(QA.enter_game(world), "class chosen (game entered)")
	await _wait_for(func() -> bool: return world.player.original_source_preview.installed(), 600)
	for i: int in 60: await process_frame
	world.level = maxi(int(world.level), 60)
	world.save_timer = -100000.0
	check(_open_spot(), "an open hunting spot on the Aden Land")
	var rows: Array = []
	for boss: Array in FIXED_BOSSES:
		var region: Dictionary = _land_region(boss)
		var label: String = "%d %s" % [int(boss[0]), str(boss[5])]
		if not check(region.has("source_m_key"), label + ": its Land's spawn table places it: " + str(region.get("summary", {}))):
			continue
		# Clear the area: other actors are not part of this fight.
		for node: Node in world.monsters_root.get_children():
			if node is TwilightMonster and node.global_position.distance_to(world.player.global_position) < 400.0:
				node.set_physics_process(false)
		var fixed_spot: Vector2 = world.player.global_position
		rows.append(await _fight(boss, region))
		world.player.global_position = fixed_spot
		world.player.clear_click_path()
		world._clear_combat_actions()
	evidence["bosses"] = rows

func _run() -> void:
	synthetic()
	var base: String = _pack_root()
	evidence["installed"] = not base.is_empty()
	if not base.is_empty():
		await real_main(base)
		if is_instance_valid(world): world.queue_free()
		for i: int in 5: await process_frame
	print("STATIONARY_BOSS_RESULT " + JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, not base.is_empty(), "fixed bosses on the original Aden Land in actual Main")))
	quit(0 if failures.is_empty() else 1)
