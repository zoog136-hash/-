extends "res://tests/original_proc_main_base.gd"
## The lasting original pictures of running states on actual Main
## (status_pictures523.gd): every control the class skills put on a monster and
## every buff aura follows its own BuffClass -> StatusEffectID -> sprite rows,
## repeats while the state runs and goes with it. One walk over the skill
## catalog, not one test per skill.
const PICTURES = preload("res://scripts/skills/status_pictures523.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const GROUP_VIEW = preload("res://scripts/animation/sprite_group_view523.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
var pictures: RefCounted

## SpriteGroups whose pictures were not seen to follow each other: not shown.
## Walking pictures whose own travel cannot be told in every facing: boss auras
## whose facings are turned (16737, 17152, 17154), and pictures drawn anew or cut
## differently for each facing (페어리 18782, 23223, 26842, 27907).
const TURNED_AURAS := [16737, 17152, 17154]
const UNTOLD_AURAS := [16737, 17152, 17154, 18782, 23223, 26842, 27907]
const UNSEEN_GROUPS := [113, 123, 402, 424]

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
	chain_keys()
	await controls()
	await auras()
	await player_states()
	await groups_of_pictures()
	EFFECT.raw_effects_in_play = kept[0]
	COOKED.COMPOSITOR.screen_copy_available = kept[1]

func sprites(list: Array) -> Array: return list.map(func(row: Dictionary) -> int: return int(row.Value))

func all_parts(list: Array) -> Array:
	var out: Array = []
	for row: Dictionary in list: out.append_array(row.Parts.map(func(sprite: Variant) -> int: return int(sprite)))
	return out

func rows() -> void:
	check(sprites(PICTURES.status_rows(21)) == [15873] and sprites(PICTURES.status_rows(1002)) == [18953] and sprites(PICTURES.status_rows(2031)) == [2177], "stun, slow and silence rows")
	check(sprites(PICTURES.status_rows(41)).is_empty(), "a tint-only state has no sprite")
	check(PICTURES.buff_statuses(86) == [21] and PICTURES.buff_statuses(87).is_empty(), "NPC_stun names its picture, NPC_hold has none")

## A follow-up chain's key: its own BuffClass first, else the skill's picture.
func chain_keys() -> void:
	var stun: String = "lm_43e9715d967ef3cb" # 쇼크 스턴, BuffClass 82011
	var own: Array = sprites(pictures.debuff_rows(stun, "stun"))
	var other: int = 53862
	check(not own.is_empty() and sprites(pictures._key_rows("approx523:0:" + stun, "stun")) == own and sprites(pictures._key_rows(stun, "stun")) == own, "a buff without a picture shows the skill's: %s" % [own])
	check(sprites(pictures._key_rows("approx523:%d:%s" % [other, stun], "stun")) == sprites(PICTURES.status_rows(PICTURES.buff_statuses(other)[0])), "BuffClass %d shows its own" % other)
	check(skills._child_key(stun, {"buff_id":other}) == "approx523:%d:%s" % [other, stun], "the key skill_service writes")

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
	target.stun_resistance = 0 # A level 1 monster resists 5%; the picture is tested here, not the roll.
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
	var groups: Dictionary = {}
	for row: Dictionary in SOURCE.rows("SpriteGroupData"): groups.get_or_add(int(row.SpriteGroupID), []).append([int(row.Order), int(row.SpriteID)])
	for id: int in groups: groups[id].sort()
	for row: Dictionary in SOURCE.rows("StatusEffectAttr"):
		if int(row.GenderID) != 0 or int(row.Value) <= 0: continue
		if int(row.StatusEffectAttrType) in [8, 48, 193, 232]: statuses.get_or_add(int(row.StatusEffectID), []).append(int(row.Value))
		var parts: Array = groups.get(int(row.Value), []).map(func(entry: Array) -> int: return entry[1])
		if int(row.StatusEffectAttrType) in [213, 261] and not parts.is_empty() and not int(row.Value) in UNSEEN_GROUPS: statuses.get_or_add(int(row.StatusEffectID), []).append_array(parts)
	check(statuses.size() == PICTURES.data().statuses.size() and statuses.keys().all(func(id: int) -> bool: return all_parts(PICTURES.status_rows(id)) == statuses[id]), "every status sprite row, a group's parts in Order")
	var kinds: Dictionary = {}
	for bonus: Dictionary in SOURCE.related("Bonus", "BonusTypeID", 191): kinds[int(bonus.ID)] = int(bonus.Value)
	var buffs: Dictionary = {}
	for link: Dictionary in SOURCE.rows("BuffBonus"):
		if statuses.has(kinds.get(int(link.BonusID), -1)) and not buffs.get_or_add(int(link.BuffClassID), []).has(kinds[int(link.BonusID)]): buffs[int(link.BuffClassID)].append(kinds[int(link.BonusID)])
	for id: int in buffs: buffs[id].sort()
	check(buffs.size() == PICTURES.data().buffs.size() and buffs.keys().all(func(id: int) -> bool: return PICTURES.buff_statuses(id) == buffs[id]), "every buff with a picture")
	for id: String in PICTURES.data().auras:
		for buff: Variant in PICTURES.data().auras[id].buffs: check(SOURCE.row("BuffClass", int(buff)).get("IsGood") == true and not PICTURES.buff_statuses(int(buff)).is_empty(), "%s: own BuffClass %d has an original picture" % [id, buff])
	for id: String in PICTURES.skills():
		var entry: Dictionary = PICTURES.skills()[id]
		var bound: Dictionary = catalog.source523.bindings.skills.get(id, preload("res://scripts/skills/archived_rows523.gd").row_for(id))
		check(int(bound.get("spell_id", bound.get("ID", -1))) == int(entry.spell_id) or id == "m523:spell:%d" % int(entry.spell_id), id + " is the bound spell")
		for buff: Dictionary in entry.buffs:
			check(SOURCE.row("BuffClass", int(buff.id)).get("IsGood") == false and PICTURES.buff_statuses(int(buff.id)).any(func(status_id: int) -> bool: return not PICTURES.status_rows(status_id).is_empty()), "%s: BuffClass %d has an original picture" % [id, buff.id])

func auras() -> void:
	var found: Dictionary = {}
	for record: Dictionary in catalog.records:
		var wanted: Array = sprites(pictures.aura_rows(str(record.id)))
		if not wanted.is_empty(): found[str(record.name)] = wanted
	evidence["auras"] = found
	var one: Dictionary = catalog.record_for("앱솔루트 배리어")
	if not check(found.has("앱솔루트 배리어"), "the barrier aura is found in its own rows"): return
	# A buff the game runs shows its picture, by the skill's own name.
	for name: String in ["버서커", "버닝 하트", "매직 마스터(에이션트)", "인카네이션", "우라칸", "뱅가드", "카이저", "임페리얼 배리어", "프라이드"]: check(found.has(name), "%s has its own aura" % name)
	world.active_skill_buffs = {"앱솔루트 배리어":{"skill_id":str(one.id), "remaining":30.0, "skill_stats":{}}}
	var seen: Dictionary = await shown(world.player)
	check(seen.get(22586) == true, "앱솔루트 배리어 stands on the player: %s %s" % [seen, pictures._absent])
	world.player.velocity = Vector2(50, 0)
	await shown(world.player)
	await shown(world.player, 0.3)
	var walking: Array = live(world.player).filter(func(view: Node) -> bool: return view.visible)
	check(walking.size() == 1 and walking[0]._playback_tracks.idle.source_action_id == PICTURES.WALK_ACTION, "the walking aura while the body walks")
	walks_in_place()
	world.player.velocity = Vector2.ZERO
	world.active_skill_buffs.clear()
	pictures.tick(0.1)
	check(live(world.player).is_empty(), "the aura ends with the buff")

## A state may name a SpriteGroup: its pictures are the parts of one longer turn,
## shown one at a time in Order, over and over.
func groups_of_pictures() -> void:
	var wanted: Dictionary = {76862:[28291, 28310], 76882:[28306, 28308], 83041:[27310, 27314], 84823:[27976, 27977, 27978], 88904:[28128, 28124, 28126]}
	for buff: int in wanted:
		world.patch523_npc_spells.player_buffs = {buff:{"id":buff, "remaining":50.0, "values":{}}}
		var group: Node2D = null
		for i: int in 300:
			pictures.tick(0.1)
			await process_frame
			var found: Array = world.player.get_children().filter(func(node: Node) -> bool: return node is GROUP_VIEW and not node.is_queued_for_deletion())
			if not found.is_empty(): group = found[0]
			if group != null or not pictures._absent.is_empty(): break
		if group == null:
			check(not pictures._absent.is_empty(), "BuffClass %d shows its group" % buff)
			world.patch523_npc_spells.player_buffs = {}
			pictures.tick(0.1)
			continue
		group.set_process(false)
		var order: Array = [group.current_sprite()]
		var one: bool = true
		for i: int in 600:
			group._process(1.0 / 60.0)
			if i % 4 == 0: await process_frame
			one = one and group.get_children().filter(func(part: Node) -> bool: return part.visible).size() == 1
			if order[-1] != group.current_sprite(): order.append(group.current_sprite())
			if order.size() > wanted[buff].size(): break
		check(one, "BuffClass %d shows one part at a time" % buff)
		check(order == wanted[buff] + [wanted[buff][0]], "BuffClass %d plays its parts in order and again: %s" % [buff, order])
		world.patch523_npc_spells.player_buffs = {}
		pictures.tick(0.1)
		check(not is_instance_valid(group) or group.is_queued_for_deletion(), "and ends with BuffClass %d" % buff)

## The walking action of an aura travels one original cell with the step it was
## drawn for. On a body that moves by itself every layer has to stay where the
## first frame has it: checked for every picture of the list in all 8 facings.
func walks_in_place() -> void:
	const STEPS: Dictionary = {0:Vector2(-24, -12), 1:Vector2(0, -24), 2:Vector2(24, -12), 3:Vector2(48, 0), 4:Vector2(24, 12), 5:Vector2(0, 24), 6:Vector2(-24, 12), 7:Vector2(-48, 0)}
	var preview: Node2D = world.player.original_source_preview
	var walking: int = 0
	var left: Array = [] # facings whose travel the pictures do not tell
	var most: float = 0.0
	var done: Dictionary = {}
	for id: String in PICTURES.data().statuses:
		for row: Array in PICTURES.data().statuses[id]:
			for part: Variant in row.slice(2):
				var sprite: int = int(part)
				if done.has(sprite): continue
				done[sprite] = true
				if not COOKED.available() and not sprite in [18953, 17216, 22586]: continue # raw: each is decoded
				var view: Node2D = preview.make_looping_table_effect(PICTURES.ATTR, {"ID":1, "Value":sprite}, "Value", PICTURES.WALK_ACTION)
				if view == null: continue
				var directions: Array = view._playback_tracks.idle.directions
				for facing: int in 8:
					var travel: Array = view._aura_travel_of(directions, facing)
					var other: int = posmod(facing + 4, 8)
					if travel.is_empty():
						if directions[facing].size() == 8 and directions[other].size() == 8:
							var near: PackedVector2Array = view._aura_places(directions[facing][7], 7, facing)
							var far: PackedVector2Array = view._aura_places(directions[other][7], 7, other)
							var first: PackedVector2Array = view._aura_places(directions[facing][0], 0, facing)
							var last: PackedVector2Array = view._aura_places(directions[other][0], 0, other)
							if near.size() != far.size() or near.size() != first.size() or range(near.size()).any(func(at: int) -> bool: return ((near[at] - far[at]) - (first[at] - last[at])).length() > 4.0): left.append("%d:%d" % [sprite, facing])
						continue
					walking += 1
					for index: int in 8:
						for layer: int in travel[index].size():
							var step: Vector2 = travel[index][layer]
							if step != Vector2.ZERO and sprite not in TURNED_AURAS and step != STEPS[facing] * index / 8.0: failures.append("aura %d facing %d frame %d is put back by %s, not by its cell" % [sprite, facing, index, step])
				if view._cooked != null and not view._aura_travel.is_empty(): most = maxf(most, sway(view))
				view.free()
	evidence["walking_facings"] = walking
	evidence["walking_unknown"] = left
	evidence["walking_sway"] = snappedf(most, 0.1)
	check(walking >= (1100 if COOKED.available() else 8), "the walking auras are put back: %d facings" % walking)
	var unknown: Dictionary = {}
	for entry: String in left: unknown[int(entry.get_slice(":", 0))] = true
	check(unknown.keys().all(func(sprite: int) -> bool: return sprite in UNTOLD_AURAS), "only the known odd pictures are left: %s" % [unknown.keys()])
	var standing: Node2D = preview.make_looping_table_effect(PICTURES.ATTR, {"ID":1, "Value":18953}, "Value", PICTURES.STAND_ACTION)
	check(standing != null and standing._aura_travel.is_empty(), "a standing aura is left as it is")
	if standing != null: standing.free()

## How far the drawn layers of the walking 슬로우 aura leave the standing place.
func sway(view: Node2D) -> float:
	if int(view._record.source_sprite_id) != 18953: return 0.0
	var directions: Array = view._playback_tracks.idle.directions
	world.player.add_child(view)
	view.set_process(false)
	var out: float = 0.0
	var each: float = view.role_direction_seconds("idle", view._overlay_facing) / 8.0
	view.advance_reference_source(each * 0.5, "idle", view._overlay_facing)
	for index: int in 8:
		var same: PackedVector2Array = []
		var one: PackedVector2Array = view._aura_places(directions[view._overlay_facing][index], index, view._overlay_facing)
		var two: PackedVector2Array = view._aura_places(directions[posmod(view._overlay_facing + 4, 8)][index], index, posmod(view._overlay_facing + 4, 8))
		for layer: int in one.size(): same.append((one[layer] + two[layer]) / 2.0) # the place without any step
		for layer: int in same.size():
			var sprite: Sprite2D = view._cooked_sprites[layer]
			var middle: Vector2 = sprite.position + sprite.region_rect.size / 2.0
			out = maxf(out, middle.distance_to(same[layer]))
		view.advance_reference_source(each, "idle", view._overlay_facing)
	check(out <= 1.0, "슬로우's aura stays on the walking body: %.1f px" % out)
	return out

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
