extends "res://tests/original_proc_main_base.gd"
## The lasting original pictures of running states on actual Main
## (status_pictures523.gd): every control the class skills put on a monster and
## every buff aura follows its own BuffClass -> StatusEffectID -> sprite rows,
## repeats while the state runs and goes with it. One walk over the skill
## catalog, not one test per skill.
const PICTURES = preload("res://scripts/skills/status_pictures523.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
var pictures: RefCounted

func job() -> String: return "기사"
func marker() -> String: return "STATUS_PICTURES523"

func cases() -> void:
	var kept: Array = [EFFECT.raw_effects_in_play, COOKED.COMPOSITOR.screen_copy_available]
	if COOKED.available():
		EFFECT.raw_effects_in_play = false
		COOKED.COMPOSITOR.screen_copy_available = false
		COOKED.reset_for_tests()
	else: original_domains()
	pictures = skills.status_pictures
	rows()
	listed()
	await controls()
	await auras()
	await player_states()
	EFFECT.raw_effects_in_play = kept[0]
	COOKED.COMPOSITOR.screen_copy_available = kept[1]

func sprites(list: Array) -> Array: return list.map(func(row: Dictionary) -> int: return int(row.Value))

func rows() -> void:
	check(sprites(PICTURES.status_rows(21)) == [15873] and sprites(PICTURES.status_rows(1002)) == [18953] and sprites(PICTURES.status_rows(2031)) == [2177], "stun, slow and silence rows")
	check(sprites(PICTURES.status_rows(41)).is_empty(), "a tint-only state has no sprite")
	check(PICTURES.buff_statuses(86) == [21] and PICTURES.buff_statuses(87).is_empty(), "NPC_stun names its picture, NPC_hold has none")

func live(body: Node) -> Array:
	return body.get_children().filter(func(node: Node) -> bool: return node is PREVIEW and node._is_overlay and node._reference_overlay_parent.get("source_reference", {}).get("table") == PICTURES.ATTR and not node.is_queued_for_deletion())

func sprite_of(view: Node) -> int: return int(view._record.get("source_sprite_id", -1))

## Waits for the worker's pages; {sprite: visible} of the pictures on `body`.
func shown(body: Node, seconds: float = 1.5) -> Dictionary:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < until:
		pictures.tick(0.1)
		await process_frame
		if not live(body).is_empty(): break
	var out: Dictionary = {}
	for view: Node in live(body): out[sprite_of(view)] = view.visible
	return out

func controls() -> void:
	var kinds: Dictionary = {}
	var none: Array = []
	for record: Dictionary in catalog.records:
		var kind: String = str(record.get("status", ""))
		if kind.is_empty(): continue
		var wanted: Array = sprites(pictures.debuff_rows(str(record.id), kind))
		if wanted.is_empty() and PICTURES.COMMON_STATUS.has(kind): wanted = sprites(PICTURES.status_rows(int(PICTURES.COMMON_STATUS[kind])))
		if wanted.is_empty(): none.append("%s %s" % [record.name, kind])
		else: kinds.get_or_add(str(wanted), []).append("%s %s" % [record.name, kind])
	evidence["controls"] = kinds
	evidence["controls_without_picture"] = none
	var target: TwilightMonster = spawn(Vector2(world.tile_size, 0))
	var skill: Dictionary = {"id":"approx523:none", "status":"stun", "status_chance":1.0, "duration":60.0}
	check(skills.status.apply(skill, target, world), "a stun lands")
	var seen: Dictionary = await shown(target)
	if check(seen == {15873:true}, "the common stun picture stands on the stunned monster: %s %s" % [seen, pictures._absent]):
		var view: Node2D = live(target)[0]
		check(view.global_position.is_equal_approx(target.global_position), "at the monster's own point")
		var total: float = view.role_direction_seconds("idle", view._overlay_facing)
		for i: int in 5: view.advance_reference_source(total * 0.7, "idle", view._overlay_facing)
		check(is_instance_valid(view) and not view.is_queued_for_deletion(), "it repeats while the stun runs")
		skills.status.apply(skill, target, world)
		pictures.tick(0.1)
		check(live(target).size() == 1, "a second stun adds no second picture")
	target.stun_remaining = 0.0
	pictures.tick(0.1)
	check(live(target).is_empty(), "it ends with the stun")
	await marks(target)
	await crowd()
	target.apply_slow(5.0, 0.6)
	pictures.on_target({"id":""}, target, "slow")
	check((await shown(target)).keys() == [18953], "the slow aura")
	target.dead = true
	pictures.tick(0.1)
	check(live(target).is_empty(), "and nothing stays on a dead monster")
	target.free()

## An area debuff on a crowd: only bodies on the screen, at most the limit, one
## loaded actor for all of them.
func crowd() -> void:
	var many: Array = []
	for i: int in 40: many.append(spawn(Vector2(30 * (i % 8) - 100, 24 * (i / 8) - 60)))
	var far: TwilightMonster = spawn(Vector2(6000, 0))
	for actor: TwilightMonster in many + [far]:
		actor.apply_slow(60.0, 0.6)
		pictures.on_target({"id":""}, actor, "slow")
	for i: int in 30:
		pictures.tick(0.1)
		await process_frame
	var views: Array = []
	for actor: TwilightMonster in many: views.append_array(live(actor).filter(func(view: Node) -> bool: return view.visible))
	check(views.size() == PICTURES.TARGET_LIMIT, "a crowd draws the limit: %d" % views.size())
	check(live(far).is_empty(), "a body off the screen loads nothing")
	check(views.all(func(view: Node) -> bool: return is_same(view._cooked, views[0]._cooked)), "one loaded picture for all")
	var started: int = Time.get_ticks_usec()
	for i: int in 100:
		for view: Node in views: view._process(1.0 / 60.0)
	evidence["crowd_usec_per_frame"] = float(Time.get_ticks_usec() - started) / 100.0
	started = Time.get_ticks_usec()
	for i: int in 100: pictures.tick(0.1)
	evidence["crowd_tick_usec"] = float(Time.get_ticks_usec() - started) / 100.0
	for actor: TwilightMonster in many + [far]: actor.free()
	pictures.tick(0.1)
	check(PICTURES.outranks(1561, 502) and not PICTURES.outranks(502, 1561) and not PICTURES.outranks(21, 1002), "다크 나이트(어벤져) stands instead of 다크 나이트; ungrouped states stand together")

## A debuff without a control keeps its mark while the status service runs it.
func marks(target: TwilightMonster) -> void:
	var record: Dictionary = catalog.record_for("프라임 소드")
	var wanted: Array = sprites(pictures.debuff_rows(str(record.id), ""))
	if not check(wanted.size() == 1, "프라임 소드 leaves one mark: %s" % [wanted]): return
	skills.status.set_modifiers(target, "approx523:" + str(record.id), 5.0, {"ac":1})
	check((await shown(target)).keys() == wanted, "the mark of a running debuff")
	skills.status.remove_modifiers(target, "approx523:" + str(record.id))
	pictures.tick(0.1)
	check(live(target).is_empty(), "and ends with it")

## The committed lists against every original row they come from.
func listed() -> void:
	var statuses: Dictionary = {}
	for row: Dictionary in SOURCE.rows("StatusEffectAttr"):
		if int(row.StatusEffectAttrType) in [8, 48] and int(row.GenderID) == 0 and int(row.Value) > 0: statuses.get_or_add(int(row.StatusEffectID), []).append(int(row.Value))
	check(statuses.size() == PICTURES.data().statuses.size() and statuses.keys().all(func(id: int) -> bool: return sprites(PICTURES.status_rows(id)) == statuses[id]), "every status sprite row")
	var kinds: Dictionary = {}
	for bonus: Dictionary in SOURCE.related("Bonus", "BonusTypeID", 191): kinds[int(bonus.ID)] = int(bonus.Value)
	var buffs: Dictionary = {}
	for link: Dictionary in SOURCE.rows("BuffBonus"):
		if statuses.has(kinds.get(int(link.BonusID), -1)) and not buffs.get_or_add(int(link.BuffClassID), []).has(kinds[int(link.BonusID)]): buffs[int(link.BuffClassID)].append(kinds[int(link.BonusID)])
	for id: int in buffs: buffs[id].sort()
	check(buffs.size() == PICTURES.data().buffs.size() and buffs.keys().all(func(id: int) -> bool: return PICTURES.buff_statuses(id) == buffs[id]), "every buff with a picture")
	for id: String in PICTURES.skills():
		var entry: Dictionary = PICTURES.skills()[id]
		var bound: Dictionary = catalog.source523.bindings.skills.get(id, preload("res://scripts/skills/archived_rows523.gd").row_for(id))
		check(int(bound.get("spell_id", bound.get("ID", -1))) == int(entry.spell_id), id + " is the bound spell")
		for buff: Dictionary in entry.buffs:
			check(SOURCE.row("BuffClass", int(buff.id)).get("IsGood") == false and PICTURES.buff_statuses(int(buff.id)).any(func(status_id: int) -> bool: return not PICTURES.status_rows(status_id).is_empty()), "%s: BuffClass %d has an original picture" % [id, buff.id])

func auras() -> void:
	var found: Dictionary = {}
	for record: Dictionary in catalog.records:
		var wanted: Array = sprites(PICTURES.aura_rows(catalog.source523.profiles.get(str(record.id), {})))
		if not wanted.is_empty(): found[str(record.name)] = wanted
	evidence["auras"] = found
	var one: Dictionary = catalog.record_for("앱솔루트 배리어")
	if not check(found.has("앱솔루트 배리어"), "the barrier aura is found in its own rows"): return
	world.active_skill_buffs = {"앱솔루트 배리어":{"skill_id":str(one.id), "remaining":30.0, "skill_stats":{}}}
	var seen: Dictionary = await shown(world.player)
	check(seen.get(22586) == true, "앱솔루트 배리어 stands on the player: %s %s" % [seen, pictures._absent])
	world.player.velocity = Vector2(50, 0)
	await shown(world.player)
	await shown(world.player, 0.3)
	var walking: Array = live(world.player).filter(func(view: Node) -> bool: return view.visible)
	check(walking.size() == 1 and walking[0]._playback_tracks.idle.source_action_id == PICTURES.WALK_ACTION, "the walking aura while the body walks")
	world.player.velocity = Vector2.ZERO
	world.active_skill_buffs.clear()
	pictures.tick(0.1)
	check(live(world.player).is_empty(), "the aura ends with the buff")

func player_states() -> void:
	world.player.apply_stun(5.0)
	check((await shown(world.player)).has(15873), "a monster's stun shows on the player")
	world.player.stun_remaining = 0.0
	pictures.tick(0.1)
	check(live(world.player).is_empty(), "until it ends")
	world.patch523_npc_spells.player_buffs[60842] = {"id":60842, "remaining":5.0, "values":{}}
	check((await shown(world.player)).keys() == [18953], "a monster spell's own BuffClass")
	world.patch523_npc_spells.player_buffs.clear()
	pictures.clear()
	check(live(world.player).is_empty(), "a map change clears all")
	# The ordinary case costs next to nothing: no state, no picture.
	var started: int = Time.get_ticks_usec()
	for i: int in 1000: pictures.tick(0.1)
	evidence["idle_usec_per_check"] = float(Time.get_ticks_usec() - started) / 1000.0
