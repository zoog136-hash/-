extends "res://tests/original_proc_main_base.gd"
## User report 2026-12-31 "요정 엘리멘탈 가디언도 안보여": the creature a skill
## summons moved and fought but nothing drew it. On actual Main, for every
## Companion row of the two summoning skills: the NpcClass of the level, the same
## picture request a field NPC of that sprite makes (what the phone's pack
## holds), the actions of its own attacks, its name; then its life: the pose of
## each attack, a jump, a reload, its end, and a phone without the pictures.
const BODY = preload("res://scripts/skills/summon_body523.gd")
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const POSITIONS = preload("res://tests/active_source_test_positions.gd")
const MONSTER = preload("res://scenes/Monster.tscn")
const GUARDIAN := "lmref_c4d92d7699d410cd"
const WIZARD := "lm_df2656bb3d14d806"
const MARIONETTE := "lmref_d3c8451b08a42138"
var summons: RefCounted
var town: Vector2 # where a new character stands

func job() -> String: return "요정"
func marker() -> String: return "SUMMON_BODY523"

func cases() -> void:
	summons = skills.summons
	town = world.player.global_position
	var place: Vector2 = POSITIONS.combat(world, [Vector2(40, 0), Vector2(200, 0)], 25)
	if check(place.is_finite(), "a place outside the towns"): world.player.global_position = place
	rows(GUARDIAN, 44922, 2, 12)
	rows(WIZARD, 38021, 3, 1)
	check(BODY.companion(62734, 94, 90).is_empty(), "고스트 마리오네트 calls a doll of the card deck, no creature")
	catalog.learned[GUARDIAN] = 1; catalog.revision += 1
	world.level = 80
	await life()
	await travel()
	await without_pictures()

## Each level's creature, and what is asked of the picture pack for it.
func rows(id: String, spell: int, class_id: int, group: int) -> void:
	var original: Array = SOURCE.rows("Companion").filter(func(row: Dictionary) -> bool: return int(row.CompanionGroupID) == group and int(row.ClassID) == class_id)
	original.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.Level) < int(b.Level))
	check(original.size() == (4 if group == 12 else 7) and int(catalog.source523.bindings.skills[id].spell_id) == spell, "the rows of spell %d" % spell)
	check(int(BODY.companion(spell, class_id, 1).NpcClassID) == int(original[0].NpcClassID), "below the first level: the first")
	var seen: Dictionary = {}
	for index: int in original.size():
		var row: Dictionary = original[index]
		var last: int = int(original[index + 1].Level) - 1 if index + 1 < original.size() else 200
		for level: int in [int(row.Level), last]: check(int(BODY.companion(spell, class_id, level).NpcClassID) == int(row.NpcClassID), "level %d: %s" % [level, row.Name])
		var npc: int = int(row.NpcClassID)
		check(not BODY.name_of(npc).is_empty(), "%d has its original name" % npc)
		if group == 12: check(skills.elf523.data()[GUARDIAN].guardian.levels.any(func(form: Dictionary) -> bool: return int(form.npc) == npc and int(form.level) == int(row.Level)), "the attacks and the body are of one NpcClass: %d" % npc)
		var core: Dictionary = BODY.selection(npc)
		if not check(core.get("ok", false), "%d: %s" % [npc, core.get("reason", "")]): continue
		var inputs: Dictionary = STORE.selection_inputs(core)
		check(inputs == STORE.selection_inputs(SELECTION.cook_selection(int(core.sprite_id), {})) and STORE.file_for(inputs) == "actors/npc_%d.twca" % int(core.sprite_id), "%d asks what a field NPC of sprite %d asks" % [npc, core.sprite_id])
		var extra: Dictionary = STORE.selection_inputs(BODY.extra_selection(core, BODY.GROUP_ROLES[group]))
		check(extra != inputs and STORE.file_for(extra) == "actors/npc_%d_cast.twca" % int(core.sprite_id), "its own actions are a file of their own")
		var motions: Dictionary = {}
		for attack: Dictionary in SOURCE.related("NpcAttack", "NpcClassID", npc): motions[int(attack.MotionType)] = true
		if group == 12: check(motions.has(9) and motions.has(31) and extra.role_actions == {"appear":95, "cast":18, "alt":30}, "MotionType 9 and 31: %s" % [extra.role_actions])
		seen[npc] = int(core.sprite_id)
	evidence["bodies %d" % spell] = seen
	for motion: int in BODY.STRIKE_ROLES: check(int(SOURCE.row("ListSprAction", int(BODY.EXTRA_ACTIONS[BODY.STRIKE_ROLES[motion]])).MotionType) == motion, "the action of MotionType %d" % motion)
	check(int(SOURCE.row("ListSprAction", 95).MotionType) == 11, "95 is Appear")

func frames(count: int, act: Callable = Callable()) -> void:
	for i: int in count:
		skills.summons.tick(0.02)
		if act.is_valid(): act.call()
		await process_frame

func shown() -> bool:
	return summons.active() and summons.actor.body != null and summons.actor.body.visible

## Its pictures are read on workers.
func wait_shown() -> bool:
	for i: int in 3000:
		if shown() and summons.actor.body.playing() == "": return true
		if summons.active() and not summons.actor._asking and summons.actor.body == null: return false
		await frames(1)
	return false

func call_guardian() -> void:
	summons.clear()
	world.hp = world._effective_max_hp()
	check(summons.spawn(catalog.resolve(catalog.by_id[GUARDIAN])), "the guardian comes")
	check(summons.actor.body == null, "nothing is read in the frame of the cast")

func enemy(offset: Vector2) -> TwilightMonster:
	var target: TwilightMonster = MONSTER.instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"target", "hp":1000000, "lv":1, "mr":0, "ac":0}, world.player, world, null)
	target.set_physics_process(false)
	target.global_position = summons.actor.global_position + offset
	return target

func life() -> void:
	call_guardian()
	if not check(await wait_shown(), "its body is drawn: %s" % summons.actor.body_status): return
	var actor: Node2D = summons.actor
	await frames(4)
	var label: Label = actor.get_node_or_null("SummonName")
	check(label != null and label.text == BODY.name_of(62032) and actor.body.displayed_body_bounds().has_area(), "with its name over the head")
	check(actor.z_index == 0 and actor.get_parent() == world, "sorted among the other bodies")
	for i: int in 3000:
		if actor._extras_asked: break
		await frames(1)
	check(actor.body._extra != null, "and the actions of its own")
	turn_reads(actor)
	var target: TwilightMonster = enemy(Vector2(60, 20))
	var poses: Dictionary = {}
	for part: Array in [[{"weight":95, "base":38}, "attack"], [{"weight":5, "base":43, "motion":31}, "alt"], [{"kind":"ranged", "motion":9}, "cast"]]:
		actor.strike(int(part[0].get("motion", 2)), Vector2(1, 0.3))
		poses[part[1]] = actor.body.playing() if part[1] != "attack" else actor.body.pose_role()
		await frames(60)
		check(actor.body.playing() == "" and actor.body._preview.visible, "after %s it stands again" % part[1])
	check(poses == {"attack":"attack", "alt":"alt", "cast":"cast"}, "each attack has its pose: %s" % poses)
	var kinds: Dictionary = {}
	for i: int in 200:
		var attack: Dictionary = skills.elf523.guardian_attack(target, actor.global_position)
		skills.local_runtime.cooldowns.clear()
		if not attack.is_empty(): kinds[int(attack.get("motion", 2))] = true
	check(kinds.has(2) and kinds.has(9), "the attacks carry the motion of their rows: %s" % [kinds.keys()])
	target.free()
	# A jump cancels what was in flight, not the creature (growth/symbol_travel.gd).
	world.combat_generation += 1
	await frames(2)
	check(shown() and summons.actor == actor, "a jump leaves it")
	# Saved and loaded: it comes back and is drawn again.
	var saved: Dictionary = skills.export_state().duplicate(true)
	skills.import_state(saved)
	await process_frame
	check(summons.active(GUARDIAN) and not is_instance_valid(actor), "a reload calls it again")
	check(await wait_shown(), "and draws it")
	actor = summons.actor
	summons.command("dismiss")
	await process_frame
	check(not is_instance_valid(actor) and not summons.active(), "dismissed: gone with its pictures")
	await frames(3)
	check(not summons.called(), "and it stays away")

## Turning on a walk reads no picture of its strikes; before an enemy the one it
## would strike with that way is read (cooked pictures only).
func turn_reads(actor: Node2D) -> void:
	if actor.body._extra == null or not actor.body._extra.cooked_actor(): return
	var asked: Array[int] = []
	for fights: bool in [false, true]:
		actor.fighting = fights
		STORE._ahead_active.erase(actor.body._extra._cooked.path)
		for facing: int in 8:
			actor._facing8 = facing
			actor._draw_body(0.02)
		asked.append(int(STORE._ahead_active.has(actor.body._extra._cooked.path)))
	actor.fighting = false
	check(asked == [0, 1], "its strikes are read ahead only before an enemy: %s" % [asked])

## Its buff row ends with its time or a death only: it goes where the player goes.
func travel() -> void:
	var buff: Dictionary = SOURCE.row("BuffClass", 59332)
	check(buff.IsEraseOnTimeEnd == true and buff.IsImmuneToDead == false and buff.IsEraseOnMove == false, "the row of the guardian's buff")
	call_guardian()
	summons.command("stay")
	summons.remaining = 1000.0
	var record: Dictionary = catalog.by_id[GUARDIAN]
	# What every map change and the 텔레포트 skill do.
	world._clear_combat_actions()
	check(not summons.active() and summons.called() and not skills.auto_wants(record), "on its way: AUTO does not pay for another")
	var saved: Dictionary = skills.export_state().summon
	check(str(saved.get("skill_id", "")) == GUARDIAN and float(saved.remaining) == 1000.0, "a save on the way keeps it: %s" % saved)
	var from: Vector2 = world.player.global_position
	world.player.global_position = POSITIONS.combat(world, [Vector2(40, 0)], 25)
	await frames(1)
	check(summons.active(GUARDIAN) and summons.order == "stay" and absf(summons.remaining - 1000.0) < 1.0, "it is there with the time that was left")
	check(summons.actor.global_position.distance_to(world.player.global_position) <= 72.0 and world.active_skill_buffs.has(str(record.name)), "beside the player, with its buff")
	# A town has no cell to cast at; one already called still comes along.
	world.player.global_position = town
	if check(world.field_map.is_safe(world.player.global_position), "a town"):
		world._clear_combat_actions()
		await frames(2)
		check(summons.active(GUARDIAN), "it follows into a town")
	world.player.global_position = from
	# The hero of 오림의 흔적 is another body: it waits, its time runs.
	var kept: Dictionary = world.dungeon_play.state.active
	world.dungeon_play.state.active = {"kind":"orim", "status":"active", "orim":{}}
	world._clear_combat_actions()
	var before: float = float(summons.export_state().remaining)
	for i: int in 5: summons.tick(1.0)
	check(not summons.active() and is_equal_approx(before - float(summons.export_state().remaining), 5.0), "it waits outside an 오림 run")
	world.dungeon_play.state.active = kept
	await frames(1)
	check(summons.active(GUARDIAN), "and comes when it is over")
	world._clear_combat_actions()
	summons.tick(5000.0)
	check(not summons.called(), "its time ends on the way too")
	call_guardian()
	world.hp = 0
	world._clear_combat_actions()
	world.hp = world._effective_max_hp()
	await frames(2)
	check(not summons.called(), "a death ends it")
	call_guardian()
	world._clear_combat_actions()
	skills.import_state({})
	await frames(2)
	check(not summons.called(), "another character's save does not get it")

## A pack from before these pictures: it fights unseen, without an error.
func without_pictures() -> void:
	call_guardian()
	summons.actor.npc_id = -1
	await frames(30)
	check(summons.active() and summons.actor.body == null and not summons.actor._asking and not summons.actor.body_status.is_empty(), "no body: %s" % summons.actor.body_status)
	summons.actor.strike(9, Vector2.RIGHT)
	summons.actor.arrive()
	await frames(5)
	check(summons.active(), "and it goes on")
	summons.clear()
