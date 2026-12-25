extends SceneTree
## What the player sees of a monster's debuff, on actual Main with the original
## pack: a slot in the original ListView_DBuff, its name over the head once, the
## shown stats after one publish per change, and the next hit with the new values
## while it runs, after it ended and after a cleanse. AUTO hunts on by itself
## after a lock and a stun (the real frame loop).
## Before: the HUD showed no debuff, 석화 and the like landed without a word, and
## the shown stats waited for the next full publish.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const ROSTER = preload("res://scripts/monsters/base508_source_roster.gd")
const STATUS = preload("res://scripts/skills/status_service.gd")
const Scene = preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Strip = preload("res://scripts/ui/original_ui/source_main_buff_strip.gd")
const Records = preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const Images = preload("res://scripts/ui/source523_skill_buff_images.gd")
const CROSSROADS := [33267, 32414]
const WEREWOLF := 248
const GHOUL := 285 # casts 272, 석화
const VENOM := 92392 # casts 95452, a poison
const WARNING := 302
const STONE := 115
const FROZEN := 11131 # 동빙
const STUN := 86
const HOLD := 87
const DARK := 61952 # 다크 스턴 (어벤져), BuffListPriority 1
const SILENT := 52942 # 홀드 without a list icon
const HIDDEN := 94161 # IsHide
const DEBUFF_LIST := 5420 # ListView_DBuff in Set_T_Cen_BuffLayout
## Classes whose spells bring those (난쟁이 장군, 셸로브, 아이스 데몬, 릴리, 변신 연출).
const CASTERS := [390, 263, 5121, 64382, 44512]
## Every number a debuff can take from the player's own.
const WEAK := {"MagicResist":-20, "ArmorClassBonus":-12, "MeleeHit":-6, "RangeHit":-7, "MagicHit":-8, "MeleeDamage":-9, "RangeDamage":-10, "RangeEvasion":5, "DamageReduction":4}
var world: Node
var hud: Node
var service
var debuffs
var keys: Dictionary = {}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_DEBUFFVIEW_FAIL: ", label)
	return ok

func frames(count: int = 5) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.absent(self, "RULES523_DEBUFFVIEW_RESULT", "monster debuffs on the HUD of actual Main"): return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await frames(6)
	if check(QA.enter_game(world, "기사"), "character ready"):
		await QA.wait_for_aden_source(self, world)
		world.save_timer = -100000
		still(true)
		world.background_transactions_enabled = false
		world._clear_monsters()
		await frames(3)
		for region: Dictionary in world.field_map.data.monster_spawn:
			var key: String = str(region.get("source_m_key", ""))
			if key.contains(":npc:"): keys[int(key.get_slice(":npc:", 1).get_slice(":", 0))] = key
		service = world.patch523_npc_spells
		hud = world.hud
		debuffs = world.get("player_debuffs")
		if check(debuffs != null and hud.has_method("publish_debuffs"), "Main publishes the debuffs on the player"):
			world.level = 80
			for npc: int in CASTERS: check(service.catalog._admit_original_actor(DEF.row("NpcClass", npc)), "class %d is read" % npc)
			world._update_hud()
			await frames()
			names()
			timers()
			order_and_flags()
			next_hit()
			cost()
			ends()
			if not OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS").is_empty(): await original_list()
			else: evidence["original_list"] = "needs TWILIGHT_SOURCE523_UI_ICONS"
			await auto_after_lock()
	world.queue_free()
	await frames(4)
	print("RULES523_DEBUFFVIEW_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func still(on: bool) -> void:
	world.set_process(not on)
	world.player.set_physics_process(not on)
	world.field_population.set_process(false)
	world.original_population.set_process(false)

func spawn(npc: int, at: Vector2) -> TwilightMonster:
	var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(monster)
	monster.global_position = at
	var found: Dictionary = ROSTER.for_spawn_lookup(str(keys.get(npc, "")), str(world.field_map.data.map_id), true).record
	if found.is_empty() or not monster.setup(found, world.player, world, null):
		monster.free()
		return null
	monster.set_physics_process(false)
	return monster

func land_status(monster: TwilightMonster, spell: int) -> bool:
	for i: int in 300:
		if service.apply_status(monster, spell): return true
	return false

func put(id: int, seconds: float, values: Variant = null, kind: String = "") -> bool:
	return service.apply_player_buff(id, seconds, service.buff_values(id) if values == null else values, kind)

func original_name(id: int) -> String:
	return str(DEF.row("DescData_Korean", int(DEF.row("BuffClass", id).DescID)).Description)

## Texts drawn over the player's head that say exactly `text`; taken away.
func said(text: String) -> int:
	var found: Array = world.combat_vfx.active.filter(func(entry: Dictionary) -> bool: return entry.get("text") == text and entry.point.distance_to(world.player.global_position + Vector2(0, -136)) < 1.0)
	for entry: Dictionary in found: world.combat_vfx.active.erase(entry)
	return found.size()

func silent() -> void: world.combat_vfx.active.clear()

func shown() -> Array: return hud._debuffs.map(func(row: Dictionary) -> String: return row.key)

func reset() -> void:
	service.clear()
	world.player.clear_status_effects()
	debuffs.frame(world, 0.0)
	silent()

## Real spells of real monsters: what stands in the list and over the head.
func names() -> void:
	var here: Vector2 = world.player.global_position + Vector2(40, 0)
	debuffs.frame(world, 0.0)
	reset()
	var idle: Dictionary = debuffs.counts.duplicate()
	for i: int in 300: debuffs.frame(world, 1.0)
	check(debuffs.counts == idle, "without a debuff nothing is published: %s" % debuffs.counts)
	var ghoul: TwilightMonster = spawn(GHOUL, here)
	var stone: String = original_name(STONE)
	if check(ghoul != null and land_status(ghoul, 272), "구울's 석화 lands"):
		check(said(stone) == 0, "the warning effect locks nothing and says nothing")
		debuffs.frame(world, 0.0)
		check(shown() == [stone], "but it is listed: %s" % [shown()])
		service.tick(float(service.player_buffs[WARNING].remaining) + 0.01)
		debuffs.frame(world, 0.0)
		check(said(stone) == 1 and shown() == [stone] and int(hud._debuffs[0].effect.buff_id) == STONE, "the lock after it says its original name once and takes its slot")
		put(STONE, 10.0)
		service.tick(1.0)
		check(said(stone) == 0, "a refresh of the same one says nothing")
		evidence["석화"] = {"text":stone, "slot":shown(), "icon":int(DEF.row("BuffClass", STONE).OnIconID)}
	ghoul.free()
	reset()
	put(FROZEN, 3.0)
	debuffs.frame(world, 0.0)
	check(said("동빙") == 1 and shown() == ["동빙"], "동빙: name and slot")
	evidence["동빙"] = {"text":"동빙", "slot":shown(), "icon":int(DEF.row("BuffClass", FROZEN).OnIconID)}
	reset()
	var scorpion: TwilightMonster = spawn(VENOM, here)
	if check(scorpion != null and land_status(scorpion, 95452), "스콜피온's poison lands"):
		debuffs.frame(world, 0.0)
		var poison: String = shown()[0] if shown().size() == 1 else ""
		check(poison == original_name(int(service.player_buffs.keys()[0])) and said(poison) == 0, "a poison is listed by its original name; it stops nothing, so no text: %s" % [shown()])
		evidence["독"] = {"text":"", "slot":shown(), "icon":int(DEF.row("BuffClass", int(service.player_buffs.keys()[0])).OnIconID)}
	scorpion.free()
	reset()
	put(STUN, 3.0, null, "stun")
	debuffs.frame(world, 0.0)
	check(said("스턴") == 1 and shown() == ["스턴"], "a stun: name and slot")
	evidence["기절"] = {"text":"스턴", "slot":shown(), "icon":int(DEF.row("BuffClass", STUN).OnIconID)}
	reset()
	# Fears whose BuffClass brings no number of its own show as the bare 공포.
	var bare: Array = []
	var seen: Dictionary = {}
	for npc: int in keys:
		for attack: Dictionary in DEF.related("NpcAttack", "NpcClassID", npc):
			var plan: Dictionary = service.status_plan(int(attack.SpellID)) if bool(attack.IsSpell) and int(attack.SpellID) > 0 else {}
			for buff: Dictionary in plan.get("buffs", []):
				var title: String = original_name(buff.id)
				if not seen.has(title): seen[title] = {}
				seen[title][str(DEF.row("DescData_Korean", int(DEF.row("NpcClass", npc).DescId)).get("Description", npc))] = true
			if bool(plan.get("fear", false)) and plan.buffs.is_empty() and not bare.has(int(attack.SpellID)): bare.append(int(attack.SpellID))
	evidence["fear_spells_without_buff_values"] = bare
	for title: String in seen: seen[title] = seen[title].keys()
	evidence["debuffs_of_this_map"] = seen

## The player's own status timers, without one state twice.
func timers() -> void:
	var player: TwilightPlayer = world.player
	for kind: String in debuffs.STATUS:
		var id: int = debuffs.STATUS[kind][1]
		if kind in ["stun", "silence", "hold", "poison"]: check(original_name(id) == debuffs.STATUS[kind][0], "%s has the original name of BuffClass %d" % [kind, id])
	for id: int in [87, 88, 9]:
		var row: Dictionary = DEF.row("BuffClass", id)
		check(not bool(row.IsGood) and int(row.OnIconID) > 0, "BuffClass %d has a debuff icon" % id)
	player.apply_stun(2.5)
	player.apply_silence(3.0)
	player.apply_hold(4.0)
	player.apply_fear(1.5, player.global_position + Vector2(50, 0))
	player.apply_poison(8.0, 1)
	player.apply_bleed(9.0, 1)
	debuffs.frame(world, 0.0)
	check(shown() == ["스턴", "사일런스", "홀드", "공포", "중독", "출혈"], "every timer has a slot: %s" % [shown()])
	check(said("스턴") == 1 and said("사일런스") == 1 and said("홀드") == 1 and said("공포") == 1, "each control says its name")
	player.apply_stun(3.0)
	player.apply_hold(5.0)
	check(said("스턴") == 0 and said("홀드") == 0, "a longer one of the same kind says nothing")
	for index: int in [3, 5]: check(not hud._debuffs[index].effect.has("source_buff_class"), "%s has no single original icon" % hud._debuffs[index].key)
	put(STUN, 5.0, null, "stun")
	put(HOLD, 5.0, null, "hold")
	debuffs.frame(world, 0.0)
	check(shown().count("스턴") == 1 and shown().count("홀드") == 1 and shown().size() == 6, "a state the monster's effect shows is not listed twice: %s" % [shown()])
	var before: int = debuffs.counts.lists
	for i: int in 200:
		player._tick_stun(0.02)
		player._tick_silence(0.02)
		debuffs.frame(world, 0.0)
	check(not shown().has("사일런스") and debuffs.counts.lists == before + 1, "two timers that ran out in one frame leave the list in one publish: %d" % (debuffs.counts.lists - before))
	reset()
	check(shown().is_empty(), "and all go with a clear")

func order_and_flags() -> void:
	put(HOLD, 9.0, null, "hold")
	put(DARK, 5.0, null, "stun")
	debuffs.frame(world, 0.0)
	check(shown() == [original_name(DARK), "홀드"], "BuffListPriority 1 stands before 5: %s" % [shown()])
	reset()
	put(SILENT, 5.0)
	debuffs.frame(world, 0.0)
	check(int(DEF.row("BuffClass", SILENT).IsShownBuffIcon) == 0 and shown().is_empty() and said("홀드") == 1, "IsShownBuffIcon 0 has no slot; the lock still says its name")
	reset()
	service.catalog.content.tables.BuffClass[str(HIDDEN)] = {"row":DEF.row("BuffClass", HIDDEN)}
	check(put(HIDDEN, 5.0, {"CannotMove":1}), "a hidden effect runs")
	debuffs.frame(world, 0.0)
	check(int(DEF.row("BuffClass", HIDDEN).IsHide) == 1 and shown().is_empty() and said(original_name(HIDDEN)) == 0, "IsHide shows nothing")
	reset()

## What the next hit really asks, in both directions.
func hits(wolf: TwilightMonster) -> Dictionary:
	var result: Dictionary = {}
	for kind: String in ["melee", "ranged", "magic"]: result["taken_" + kind] = world._monster_hit_chance(wolf, kind)
	result["taken_physical_damage"] = world._physical_damage_after_reduction(5000)
	for kind: String in ["melee", "ranged"]:
		result["hit_" + kind] = world._normal_attack_hit_chance(wolf, kind)
		world.rng.seed = 523
		result["damage_" + kind] = int(world._normal_hit_damage_roll(wolf, kind, {}, 0).damage)
	result["hit_magic"] = world._player_magic_hit_chance(wolf)
	return result

func between(read: Callable, write: Callable) -> void:
	for value: int in range(-400, 1200, 5):
		write.call(value)
		var chance: float = read.call()
		if chance > 0.35 and chance < 0.6: return

func next_hit() -> void:
	var wolf: TwilightMonster = spawn(WEREWOLF, world.player.global_position + Vector2(40, 0))
	# Chances away from their limits, so a changed number shows.
	between(func() -> float: return world._monster_hit_chance(wolf, "melee"), func(v: int) -> void: wolf.melee_accuracy = v)
	between(func() -> float: return world._monster_hit_chance(wolf, "ranged"), func(v: int) -> void: wolf.ranged_accuracy = v)
	between(func() -> float: return world._monster_hit_chance(wolf, "magic"), func(v: int) -> void: wolf.magic_accuracy = v)
	between(func() -> float: return world._normal_attack_hit_chance(wolf, "melee"), func(v: int) -> void: wolf.armor_class = -v)
	between(func() -> float: return world._player_magic_hit_chance(wolf), func(v: int) -> void: wolf.magic_resistance = v)
	world._update_hud()
	debuffs.frame(world, 0.0)
	var before: Dictionary = hits(wolf)
	var stats: Dictionary = shown_stats()
	var full: int = world.hud_publish_counts.full
	for ending: String in ["expiry", "cleanse"]:
		var counts: Dictionary = debuffs.counts.duplicate()
		put(STONE, 5.0, WEAK, "lapidification")
		put(HOLD, 5.0, {"MoveSpeedDecrease":300000}, "hold")
		var during: Dictionary = hits(wolf)
		var same: Array = during.keys().filter(func(key: String) -> bool: return during[key] == before[key])
		check(same.is_empty(), "the next hit after the landing uses the new values: %s / %s -> %s" % [same, before, during])
		check(during.taken_melee > before.taken_melee and during.taken_magic > before.taken_magic and during.taken_ranged != before.taken_ranged and during.hit_melee < before.hit_melee and during.hit_magic < before.hit_magic and during.damage_melee < before.damage_melee, "in the right direction")
		debuffs.frame(world, 0.0)
		check(debuffs.counts.lists == counts.lists + 1 and debuffs.counts.stats == counts.stats + 1, "two landings in one frame are one publish: %s -> %s" % [counts, debuffs.counts])
		var now: Dictionary = shown_stats()
		check(now.mr == stats.mr - 20 and now.ac == stats.ac + 12 and now.melee_accuracy == stats.melee_accuracy - 6 and now.ranged_accuracy == stats.ranged_accuracy - 7 and now.magic_accuracy == stats.magic_accuracy - 8
			and now.melee_damage == stats.melee_damage - 9 and now.ranged_damage == stats.ranged_damage - 10 and now.er == stats.er + 5 and now.damage_reduction == stats.damage_reduction + 4 and now.move_speed_bonus < stats.move_speed_bonus, "the shown stats follow: %s -> %s" % [stats, now])
		if ending == "expiry":
			evidence["shown"] = {"before":stats, "during":now}
			same_as_full("during")
			full = world.hud_publish_counts.full
			service.tick(5.01)
		else:
			STATUS.cleanse(world.player, ["lapidification", "hold"])
		check(hits(wolf) == before, "after the %s the next hit is as before: %s" % [ending, hits(wolf)])
		debuffs.frame(world, 0.0)
		check(shown_stats() == stats and shown().is_empty(), "and so are the shown stats after the %s" % ending)
		check(debuffs.counts.lists == counts.lists + 2 and debuffs.counts.stats == counts.stats + 2 and world.hud_publish_counts.full == full, "one light publish for the end, no full one")
	same_as_full("after")
	# A lock that moves no shown number publishes no stats.
	var quiet: int = debuffs.counts.stats
	put(STONE, 5.0)
	debuffs.frame(world, 0.0)
	check(debuffs.counts.stats == quiet, "석화 itself moves no shown stat")
	wolf.free()
	reset()

func shown_stats() -> Dictionary:
	var result: Dictionary = {}
	for key: String in ["ac", "mr", "er", "damage_reduction", "melee_accuracy", "ranged_accuracy", "magic_accuracy", "melee_damage", "ranged_damage", "move_speed_bonus", "attack_speed_bonus", "attack_interval"]: result[key] = hud.character_state.get(key)
	return result

## The light publish leaves the same character state as the full one.
func same_as_full(when: String) -> void:
	var light: Dictionary = hud.character_state.duplicate()
	world._publish_timed_buff_hud()
	var different: Array = light.keys().filter(func(key: Variant) -> bool: return light[key] != hud.character_state.get(key))
	check(different.is_empty(), "%s: the state equals a full publish: %s" % [when, different])

func cost() -> void:
	var usec: Dictionary = {"landing_lock":[], "landing_stats":[], "end":[], "seconds":[], "idle_frame":[], "full_publish":[]}
	for i: int in 40:
		usec.landing_lock.append(time(func() -> void: put(STONE, 5.0); debuffs.frame(world, 0.0)))
		usec.seconds.append(time(func() -> void: debuffs.frame(world, 1.1)))
		usec.idle_frame.append(time(func() -> void: debuffs.frame(world, 0.0001)))
		reset()
		usec.landing_stats.append(time(func() -> void: put(STONE, 5.0, WEAK); debuffs.frame(world, 0.0)))
		usec.end.append(time(func() -> void: service.tick(5.1); debuffs.frame(world, 0.0)))
		reset()
	for i: int in 5: usec.full_publish.append(time(func() -> void: world._publish_timed_buff_hud()))
	var ms: Dictionary = {}
	for key: String in usec:
		usec[key].sort()
		ms[key] = {"median":usec[key][usec[key].size() / 2] / 1000.0, "worst":usec[key][-1] / 1000.0}
	evidence["cost_ms"] = ms
	check(ms.landing_stats.median < ms.full_publish.median, "a landing costs less than the full publish: %s" % ms)

static func time(work: Callable) -> int:
	var started: int = Time.get_ticks_usec()
	work.call()
	return Time.get_ticks_usec() - started

## Map change, load and death.
func ends() -> void:
	var stats: Dictionary = shown_stats()
	put(STONE, 600.0, WEAK)
	debuffs.frame(world, 0.0)
	world.combat_generation += 1
	service.tick(0.0)
	debuffs.frame(world, 0.0)
	check(shown().is_empty() and shown_stats() == stats, "a map change ends the slot and its stats")
	put(STONE, 600.0, WEAK)
	debuffs.frame(world, 0.0)
	check(world._save_game(true) == OK and not FileAccess.get_file_as_string(world.save_path()).contains("status_changes"), "nothing of it is saved")
	world._load_game(true)
	still(true)
	debuffs.frame(world, 0.0)
	check(shown().is_empty() and int(hud.character_state.mr) == world._effective_mr() and int(hud.character_state.ac) == world._effective_ac(), "loading a save starts without it")
	put(STONE, 600.0, WEAK)
	debuffs.frame(world, 0.0)
	world._clear_combat_actions()
	debuffs.frame(world, 0.0)
	check(shown().is_empty() and int(hud.character_state.mr) == world._effective_mr(), "and so does death")
	reset()

func rect(control: Control) -> Rect2: return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func touch(control: Control) -> void:
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = rect(control).get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await frames(10)

## The original place, icon and seconds; a touch opens 버프 정보 on 디버프.
func original_list() -> void:
	var controller: Node = hud.original_main_ui_controller
	var strip: RefCounted = controller.buff_strip()
	if not check(strip != null and is_same(hud._buff_strip, strip), "the original strip is mounted"): return
	var pack: RefCounted = Records.selected(controller._pack, Strip.SPANS, {})
	var place: Dictionary = Scene._node_at_offset(controller._pack.layout_source(Strip.MAIN).nodeTree, Strip.PROJECT).options.nodeOptions
	var list: Dictionary = Scene._node_at_offset(pack.scene(Strip.LAYOUT).nodeTree, DEBUFF_LIST).options.widgetOptions
	check(list.name == "ListView_DBuff", "the record is ListView_DBuff")
	var matrix: Transform2D = controller._coordinates.get_global_transform_with_canvas()
	var origin: Vector2 = matrix * Vector2(place.position[0] + list.position[0], -place.position[1] - list.position[1] - list.size[1] * list.scale[1] * 0.5)
	check(rect(strip.debuff_row).position.distance_to(origin) < 1.0 and not rect(strip.debuff_row).intersects(rect(strip.row)), "the list starts at its own original place, under the good effects")
	await frames(20) # what a load still has to do
	reset()
	var many: Dictionary = {}
	for i: int in 9: many["효과 %d" % i] = {"remaining":50.0}
	put(STONE, 9.4)
	put(HOLD, 20.0, null, "hold")
	world.player.apply_silence(5.0)
	world.player.apply_fear(5.0, Vector2.ZERO)
	debuffs.frame(world, 0.0)
	await frames()
	hud._publish_active_buffs(many)
	check(strip.row.get_child_count() == 8 and strip.debuff_row.get_child_count() == 4, "the good effects keep their eight slots: %d + %d" % [strip.row.get_child_count(), strip.debuff_row.get_child_count()])
	var side: float = 32.0 * float(list.scale[0]) * matrix.get_scale().x
	for index: int in 4:
		var slot: Button = strip.debuff_row.get_child(index)
		check(rect(slot).size.distance_to(Vector2(side, side)) < 0.5 and is_equal_approx(rect(slot).position.x, rect(strip.debuff_row).position.x + side * index), "slot %d is the original 32x32 beside the last" % index)
	for key: String in shown():
		var view: Dictionary = hud._debuff_views[key]
		var icon: TextureRect = view.button.get_child(0)
		var source: Dictionary = view.identity.get("source_buff_class", {})
		check(key == "공포" or (icon.texture != null and icon.texture == Images.describe_buff_class_row(source).texture), "%s shows the ON icon of its BuffClass" % key)
	var stone: String = original_name(STONE)
	check("".join(hud._debuff_views[stone].remaining.source_lines) == "10", "9.4 seconds show 10: %s" % hud._debuff_views[stone].remaining.source_lines)
	var kept: Array[Node] = strip.debuff_row.get_children()
	if not check(service.player_buffs.has(STONE), "still on"): return
	service.player_buffs[STONE].remaining = 7.9
	debuffs.frame(world, 1.1)
	check("".join(hud._debuff_views[stone].remaining.source_lines) == "8" and strip.debuff_row.get_children() == kept, "a second later only the number changes")
	var covered: Array = []
	for button: Node in root.find_children("*", "BaseButton", true, false):
		if button.is_visible_in_tree() and not strip.debuff_row.is_ancestor_of(button) and rect(button).intersects(rect(strip.debuff_row).grow(-1.0)): covered.append("%s %s" % [button.name, rect(button)])
	evidence["buttons_over_the_list"] = covered
	await touch(hud._debuff_views[stone].button)
	var info: RefCounted = controller.feature_window("buff_info")
	check(info != null and info.is_open() and info.tab == "debuff" and info._selected == stone, "a touch opens 버프 정보 on its 디버프")
	check(info != null and info._shown_keys == shown(), "the window lists the same debuffs in the same order: %s" % [info._shown_keys if info != null else []])
	controller.close_feature_windows()
	reset()
	world._update_hud()
	await frames()
	check(strip.debuff_row.get_child_count() == 0, "the list empties")

## The real frame loop: no input after AUTO is on.
func auto_after_lock() -> void:
	world.portal_cooldown = 0.0
	var moved: Dictionary = world.content523_enter_land(4, [CROSSROADS[0] - 2, CROSSROADS[1] - 2, CROSSROADS[0] + 2, CROSSROADS[1] + 2], world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand"])
	if not check(bool(moved.get("ok", false)), "a hunting field"): return
	await frames(10)
	still(true)
	world.ai_users.set_enabled(false) # they strike the monster and the player too
	world._clear_monsters()
	await frames(3)
	var player: TwilightPlayer = world.player
	var near: Vector2 = spot(3)
	var far: Vector2 = spot(6)
	if not check(near.is_finite() and far.is_finite(), "open ground"): return
	var wolf: TwilightMonster = spawn(WEREWOLF, near)
	if not check(wolf != null, "a monster"): return
	wolf.max_hp = 1000000000
	wolf.hp = wolf.max_hp
	world.portal_cooldown = 0.0
	still(false)
	player.set_auto_enabled(true)
	check(await struck(wolf, 25.0) >= 0.0, "AUTO strikes the monster")
	var waits: Dictionary = {}
	for round: Array in [["lock", far], ["stun", near], ["own_stun", far]]:
		service.player_buffs = {}
		silent()
		world.hp = world.max_hp
		match round[0]:
			"lock": put(STONE, 3.0)
			"stun": put(STUN, 3.0, null, "stun")
			"own_stun": player.apply_stun(3.0)
		wolf.global_position = round[1]
		await frames(3)
		var seconds: int = debuffs.counts.seconds
		var lists: int = debuffs.counts.lists
		var stood: Vector2 = player.global_position
		var strayed: float = 0.0
		var hp: int = wolf.hp
		var began: int = Time.get_ticks_msec()
		var numbers: Array = []
		while not hud._debuffs.is_empty() and Time.get_ticks_msec() - began < 6000:
			if service.blocks("CannotMove") or player.is_stunned(): strayed = maxf(strayed, player.global_position.distance_to(stood))
			if wolf.hp != hp and Time.get_ticks_msec() - began < 2500: check(false, "%s: no strike while it runs" % round[0]); hp = wolf.hp
			for view: Dictionary in hud._debuff_views.values():
				var text: String = "".join(view.remaining.source_lines)
				if numbers.is_empty() or numbers[-1] != text: numbers.append(text)
			await process_frame
		check(strayed < 1.0, "%s: the player stands until it ends: %.1f px" % [round[0], strayed])
		check(hud._debuffs.is_empty() and debuffs.counts.seconds - seconds <= 4 and debuffs.counts.lists == lists + 1, "%s: the seconds are written once per second: %d, list %d" % [round[0], debuffs.counts.seconds - seconds, debuffs.counts.lists - lists])
		if not hud._debuff_views.is_empty() or hud._buff_strip != null: check(numbers == ["3", "2", "1"], "%s: 3, 2, 1: %s" % [round[0], numbers.slice(0, 12)])
		check(player.auto_enabled, "%s: AUTO stays on" % round[0])
		waits[round[0]] = await struck(wolf, 25.0)
		check(waits[round[0]] >= 0.0, "%s: AUTO strikes again without input: %s s" % [round[0], waits[round[0]]])
	evidence["auto_seconds_to_the_next_strike"] = waits
	# Walking to a tapped point: the lock drops the destination (the game's own
	# rule; the original tables say nothing about it).
	player.set_auto_enabled(false)
	wolf.free()
	world._clear_combat_actions()
	await frames(3)
	world._set_click_destination(spot(6), "", true)
	var from: Vector2 = player.global_position
	for i: int in 200:
		await physics_frame
		if player.global_position.distance_to(from) > 20.0: break
	check(player.global_position.distance_to(from) > 20.0 and not player.click_path.is_empty(), "the player walks to a tapped point")
	put(STONE, 1.0)
	await frames(5)
	check(player.click_path.is_empty(), "a lock drops the destination")
	var held: Vector2 = player.global_position
	var until: int = Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < until: await process_frame
	check(player.global_position.distance_to(held) < 1.0 and not service.blocks("CannotMove"), "and the player stays there afterwards")
	still(true)

## Open ground about `cells` away that a walk reaches in sight.
func spot(cells: int) -> Vector2:
	var from: Vector2 = world.player.global_position
	for turn: int in 24:
		var at: Vector2 = from + Vector2.RIGHT.rotated(turn * TAU / 24.0) * cells * 40.0
		if world.field_map.walkable(at) and not world.field_map.is_safe(at) and world._has_line_of_sight_world(from, at) and not world.find_world_path(from, at).is_empty(): return at
	return Vector2.INF

func struck(wolf: TwilightMonster, limit: float) -> float:
	var hp: int = wolf.hp
	var began: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < limit * 1000.0:
		if wolf.hp < hp: return (Time.get_ticks_msec() - began) / 1000.0
		await process_frame
	return -1.0
