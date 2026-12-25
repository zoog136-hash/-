extends "res://tests/quickslot_empty_tap_register_main_test.gd"
## Why an ON/OFF or proc skill does nothing (actual Main at 2000x897, by screen
## touch on the quick slot and the original skill window):
##  - it switches ON with any weapon (original CastingWeaponType 0) and says
##    which weapon it needs, or which material is short of one proc, at once;
##  - a change to a weapon it cannot use is said once, not per hit or frame,
##    and a loaded save says nothing;
##  - the detail shows the state, the unmet weapon and the material;
##  - a slot tapped twice casts an attack, a buff and an ON/OFF skill;
##  - chances, payments and the weapon rows of the procs stay as they were.
const PROCS = preload("res://scripts/skills/original_procs523.gd")
const RELEASE = preload("res://scripts/ui/release_text.gd")
const IDENTITY_TEXT = preload("res://scripts/ui/source523_item_identity.gd")
const BURNING := "버닝 드라이브"
const CYCLONE := "사이클론"
const TRIPLE := "트리플 애로우"
const BLOW := "스트라이크 블로우"
const ORB := "정령옥"
const MELEE := "근거리 무기 착용 필요"
## job, skill, fitting weapon, wrong weapon ("" = any fits), its words, material, count
const SKILLS := [
	["요정", BURNING, "한손검", "활", MELEE, ORB, 2], ["요정", CYCLONE, "활", "지팡이", "근거리 무기, 활 착용 필요", ORB, 4],
	["요정", TRIPLE, "활", "한손검", "활 착용 필요", "", 0],
	["투사", "체인 플레임", "체인소드", "양손검", "체인소드 착용 필요", "혈정석", 1], ["투사", "팬텀 체인", "체인소드", "양손검", "체인소드 착용 필요", "혈정석", 3],
	["암흑기사", "다크 웨이브", "양손검", "", "", "흑마법 결정체", 1], ["신성검사", "세인트 스톰", "한손검", "", "", "신성석", 4],
	["총사", "멀티 샷", "라이플", "단검", "라이플, 핸드캐넌, 바주카 착용 필요", "정제석", 5],
	["뇌신", "스태틱 필드", "창", "", "", "", 0], ["기사", "타운트", "한손검", "", "", "", 0], ["투사", "포우 슬레이어", "체인소드", "", "", "", 0]]
var skills
var catalog

func run() -> void:
	snapshot_user("user://")
	for full: String in user_files:
		if full.get_file().begins_with("twilight_v20_save"): DirAccess.remove_absolute(full)
	root.size = Vector2i(2000,897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world); current_scene = world
	world.save_timer = -100000
	preload("res://tests/weightless_bag.gd").apply(world)
	var pack_mode: bool = false
	if check(QA.enter_game(world,"요정"), "actual Main map entry"):
		hud = world.hud
		await QA.wait_for_aden_source(self,world)
		await frames(20)
		var ctl: Variant = hud.get("original_main_ui_controller")
		pack_mode = is_instance_valid(ctl) and ctl.get("_pack") != null and not PRESENCE.SOURCE.not_installed()
		if pack_mode and check(settle(), "outside the village"):
			await _switching()
			await _weapon_change()
			await _blocked_spell()
			await _window(ctl)
			await _every_class()
			await _timed_toggles()
			_unchanged()
			await _load_silent()
	print("SKILL_CONDITION_NOTICES_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, pack_mode, "original skills and windows")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func settle() -> bool:
	skills = world.original_skills
	catalog = skills.catalog
	world.player.set_auto_enabled(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	# A proc that kills a passer-by would put its own line on the screen.
	world.ai_users.set_enabled(false)
	world.ai_users.clear_actors()
	world._clear_monsters()
	world.level = 90
	for slot: Dictionary in world.field_population.slots:
		if not world._skill_zone_blocked(): break
		var rect: Variant = slot.region.get("source_rect")
		if rect is Rect2i: world.player.global_position = world.field_map.cell_to_world((rect as Rect2i).get_center() - world.field_map.coordinates.origin)
	return not world._skill_zone_blocked()

func fresh() -> void:
	world.hp = world._effective_max_hp()
	world.mp = world._effective_max_mp()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	world.pending_attack.clear()

func id_of(name: String) -> String: return str(catalog.record_for(name).id)

func learn(names: Array, school: String = "fire") -> void:
	catalog.schools["요정"] = school
	for name: String in names: catalog.learned[id_of(name)] = 1
	catalog.revision += 1
	fresh()

func hold(type: String) -> void:
	world.equipped_items["weapon"] = {"name":"검증 "+type, "slot":"weapon", "type":type} if not type.is_empty() else {}
	world._invalidate_equipment_static()
	world._refresh_speed_modifiers()

func is_on(name: String) -> bool: return bool(skills.toggles.get(id_of(name), false)) or bool(skills.progression.on.get(id_of(name), false))

func said() -> String: return hud.message_label.text

func hush() -> void: hud.message_label.text = "-"

func all_off() -> void:
	skills.toggles.clear()
	skills.progression.on.clear()
	world.active_skill_buffs.clear()

func press(name: String) -> void:
	fresh()
	hush()
	world._cast_job_skill_input(id_of(name))
	await frames(2)

## By a touch on quick slot 1.
func slot_press(name: String) -> void:
	world.quickslots[hud.quickslot_index(1)] = {"kind":"skill", "id":id_of(name), "skill_id":id_of(name), "auto":false}
	world._publish_player_quickslot_hud()
	await frames(3)
	fresh()
	hush()
	await quick_tap(center(slot_control(hud,1)))

func spawn(offset: Vector2 = Vector2(40,0)) -> TwilightMonster:
	var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"검증 대상", "lv":1, "hp":2000000000, "atk":0, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
	actor.set_process(false)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + offset
	world.selected_monster = actor
	return actor

func attack(target: TwilightMonster, kind: String) -> void:
	world.skill_cooldowns.clear()
	world._deal_successful_player_hit(target, 1, false, kind, true, false, {}, true)
	world._try_trigger_passives("on_hit", target, kind, true, false)

func fired(name: String) -> int:
	var total: int = 0
	for key: String in skills.event_counts:
		if key.begins_with("proc523:" + id_of(name)): total += int(skills.event_counts[key])
	return total

func _switching() -> void:
	learn([BURNING, CYCLONE, TRIPLE])
	world.inventory[ORB] = 1000
	hold("활")
	await frames(3)
	await slot_press(BURNING)
	check(is_on(BURNING) and said() == "버닝 드라이브 ON · "+MELEE, "a bow: ON, and why it does nothing: "+said())
	await slot_press(BURNING)
	check(not is_on(BURNING) and said() == "버닝 드라이브 OFF", "OFF says no reason: "+said())
	hold("한손검")
	await frames(3)
	await slot_press(BURNING)
	check(is_on(BURNING) and said() == "버닝 드라이브 ON", "a sword: ON alone: "+said())
	for held: int in [0,3,4]:
		all_off()
		world.inventory[ORB] = held
		await slot_press(CYCLONE)
		check(is_on(CYCLONE) and said() == ("사이클론 ON" if held == 4 else "사이클론 ON · 정령옥이 부족합니다. (%d/4)" % held), "%d 정령옥: %s" % [held, said()])
	# The notice of a proc that fails for its material, every 30 s, is unchanged.
	world.inventory[ORB] = 3
	world.skill_cooldowns.clear()
	hush()
	var target: TwilightMonster = spawn()
	for index: int in 400:
		if said() != "-": break
		attack(target, "melee")
	check(said().begins_with("사이클론 · ") and said().contains(ORB) and fired(CYCLONE) == 0, "a failed proc still says so: "+said())
	target.free()
	world.inventory[ORB] = 1000
	all_off()
	await press(TRIPLE)
	check(is_on(TRIPLE) and said() == "트리플 애로우 ON · 활 착용 필요", "트리플 애로우 with a sword: "+said())
	all_off()
	# The other conditions still refuse: another spirit school.
	catalog.schools["요정"] = "water"
	await press(BURNING)
	check(not is_on(BURNING) and said() != "-", "another school is refused: "+said())
	catalog.schools["요정"] = "fire"

func _weapon_change() -> void:
	hold("한손검")
	await frames(3)
	await press(BURNING)
	await press(CYCLONE)
	hush()
	# The equip path of the bag.
	world._equip_or_acquire_item({"name":"검증 사냥 활", "slot":"weapon", "type":"활", "grade":"일반"})
	if not check(world._current_weapon_type() == "활", "the bow is worn"): hold("활")
	await frames(3)
	check(said() == "버닝 드라이브 · "+MELEE, "said at the change, only for the skill that cannot fire: "+said())
	hush()
	var target: TwilightMonster = spawn()
	for index: int in 200: attack(target, "ranged")
	target.free()
	await frames(20)
	check(said() == "-" and fired(BURNING) == 0, "never per hit or per frame: "+said())
	hold("활")
	await frames(3)
	check(said() == "-", "nor for another bow: "+said())
	hold("")
	await frames(3)
	check(said() == "-", "nor for an empty hand: "+said())
	hold("한손검")
	await frames(3)
	check(said() == "-", "a fitting weapon says nothing: "+said())
	hold("지팡이")
	await frames(3)
	check(said().contains("버닝 드라이브 · "+MELEE) and said().contains("사이클론 · 근거리 무기, 활 착용 필요"), "two skills in one line: "+said())
	await press(BURNING)
	check(not is_on(BURNING), "it can be switched OFF with the wrong weapon")

func _blocked_spell() -> void:
	all_off()
	learn(["에너지 볼트"])
	hold("한손검")
	await frames(3)
	await press(CYCLONE)
	var target: TwilightMonster = spawn()
	var before: int = fired(CYCLONE)
	for index: int in 2000:
		attack(target, "melee")
		if fired(CYCLONE) > before: break
	check(float(world.skill_cooldowns.get("에너지 볼트", 0)) == 3.0, "a 사이클론 proc holds 에너지 볼트 for 3 s")
	world.quickslots[hud.quickslot_index(1)] = {"kind":"skill", "id":id_of("에너지 볼트"), "skill_id":id_of("에너지 볼트"), "auto":false}
	world._publish_player_quickslot_hud()
	hush()
	world.skill_cooldowns["에너지 볼트"] = 3.0
	await quick_tap(center(slot_control(hud,1)))
	check(said() == "스킬 쿨 타임 중이라 사용할 수 없습니다.", "the held spell says it is cooling down: "+said())
	target.free()
	all_off()

func _bring(window: Object, name: String) -> Vector2:
	var id: String = id_of(name)
	window._move_scroll(100000.0)
	for step: int in 60:
		await frames(1)
		for index: int in window._slots:
			var area: Variant = window._slots[index].get("area")
			if str(window._slots[index].id) == id and area is Control:
				var at: Vector2 = center(area)
				if str(hud.original_skill_window_hit_at(at).get("id","")) == id: return at
		window._move_scroll(-40.0)
	return Vector2.INF

func _detail_texts(window: Object, name: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var at: Vector2 = await _bring(window, name)
	if not at.is_finite(): return out
	await quick_tap(at)
	for node: Node in window._scene.find_children("*","Node2D",true,false):
		var button: Variant = node.get_meta("source_button") if node.has_meta("source_button") else null
		if is_instance_valid(button) and button._activation.get_method() == &"_detail_requested" and button._input_available():
			await quick_tap(center(button._input_area))
			break
	await frames(3)
	if not window.detail_is_open(): return out
	var nodes: Array = window._detail._scene.source_nodes.values() + window._detail._scene.find_children("*","Node2D",true,false)
	for node: Node in nodes:
		if node.has_meta("source_text"): out.append(str(node.get_meta("source_text").original_options.get("text","")))
	window.close_detail()
	await frames(2)
	return out

func _window(ctl: Object) -> void:
	learn(["에너지 볼트", "실드", BLOW, CYCLONE, BURNING, TRIPLE])
	hold("한손검")
	await frames(3)
	hud.open_skills()
	await frames(8)
	var window: Object = ctl.skill_window()
	if not check(window != null and window.is_open(), "the original skill window"): return
	var target: TwilightMonster = spawn()
	for name: String in ["에너지 볼트", "실드", CYCLONE]:
		var at: Vector2 = await _bring(window, name)
		if not check(at.is_finite(), name+" in the window"): continue
		fresh()
		await quick_tap(at)
		var cast := func() -> bool:
			match name:
				"실드": return world.active_skill_buffs.has(name)
				CYCLONE: return is_on(name)
			return not world.pending_attack.is_empty() or float(world.skill_cooldowns.get(name,0)) > 0
		check(window.name_shown == id_of(name) and not cast.call(), name+": the first tap shows the name")
		await quick_tap(at)
		check(cast.call(), "%s: the second tap uses it (%s)" % [name, said()])
	target.free()
	var texts: PackedStringArray = await _detail_texts(window, CYCLONE)
	check(texts.has("상태") and texts.has("ON") and not texts.has("조건") and texts.has("종류") and "\n".join(texts).contains("정령옥 4개"), "사이클론: ON and its material: "+str(texts))
	hold("활")
	texts = await _detail_texts(window, BURNING)
	check(texts.has("OFF") and texts.has("조건") and texts.has(MELEE) and "\n".join(texts).contains("정령옥 2개"), "버닝 드라이브 with a bow: OFF and what it lacks: "+str(texts))
	texts = await _detail_texts(window, BLOW)
	check(not texts.has("상태") and not texts.has("조건") and "\n".join(texts).contains("트리플 애로우 10회 사용마다 발동"), "스트라이크 블로우 with a bow: "+str(texts))
	hold("지팡이")
	texts = await _detail_texts(window, BLOW)
	check(texts.has("조건") and "".join(texts).replace(" ","").contains("근거리무기,활착용필요"), "and with a staff: "+str(texts))
	texts = await _detail_texts(window, "실드")
	check(not texts.is_empty() and not texts.has("상태") and not texts.has("조건"), "an ordinary skill keeps its rows")
	window.close()
	hud._close_workspace()
	await frames(3)

func _every_class() -> void:
	for row: Array in SKILLS:
		all_off()
		world.job_class = row[0]
		learn([row[1]])
		hold(row[2])
		if row[5] != "": world.inventory[row[5]] = 1000
		await frames(2)
		await press(row[1])
		check(is_on(row[1]) and said() == row[1]+" ON", "%s with %s: %s" % [row[1], row[2], said()])
		if row[3] != "":
			hush()
			hold(row[3])
			await frames(2)
			check(said() == "%s · %s" % [row[1], row[4]], "%s, then %s: %s" % [row[1], row[3], said()])
			await press(row[1])
			check(not is_on(row[1]), row[1]+" OFF again")
			await press(row[1])
			check(is_on(row[1]) and said() == "%s ON · %s" % [row[1], row[4]], "%s ON with %s: %s" % [row[1], row[3], said()])
		if row[5] != "":
			all_off()
			hold(row[2])
			world.inventory[row[5]] = int(row[6]) - 1
			await frames(2)
			await press(row[1])
			check(is_on(row[1]) and said().contains(row[5]) and said().ends_with("부족합니다. (%d/%d)" % [int(row[6])-1, row[6]]), "%s short of one: %s" % [row[1], said()])

	all_off()
	world.job_class = "투사"
	hold("체인소드")
	await frames(2)
	await press("체인 플레임")
	await press("팬텀 체인")
	hold("양손검")
	await frames(2)
	check(said() == "체인 플레임, 팬텀 체인 · 체인소드 착용 필요", "two skills of one weapon: "+said())
	check(skills.original_procs.weapon_need(id_of("아우라키아")) == "" and skills.original_procs.weapon_need(id_of("체인소드 마스터리")) == "체인소드 착용 필요", "아우라키아 keeps a proc that any weapon fires")
	# A release build filters owners' words out of a notice; none of these is one.
	for line: String in [said(), "다크 웨이브 ON · 흑마법 결정체가 부족합니다. (0/1)", "디그니티 ON · 근거리 무기 착용 필요"]:
		check(RELEASE.notice(line, false) == line and IDENTITY_TEXT.screen_text(line, false) == line, "a release build keeps it: "+RELEASE.notice(line, false))

## The former timed ones stay as the player left them too: a new weapon only
## says what is missing (original CastingWeaponType 0).
func _timed_toggles() -> void:
	for row: Array in [["군주","디그니티","한손검","활",MELEE], ["다크엘프","블러디 크로우","크로우","한손검","크로우, 이도류 착용 필요"], ["요정","슈팅 스타","활","한손검","활 착용 필요"]]:
		all_off()
		world.job_class = row[0]
		learn([row[1]])
		hold(row[2])
		world.inventory["흑요석"] = 0
		await frames(2)
		await press(row[1])
		check(is_on(row[1]) and (row[1] != "블러디 크로우" or said() == "블러디 크로우 ON · 흑요석이 부족합니다. (0/1)"), "%s: %s" % [row[1], said()])
		hush()
		hold(row[3])
		await frames(3)
		check(is_on(row[1]) and said() == "%s · %s" % [row[1], row[4]], "%s, then %s: %s" % [row[1], row[3], said()])
		await press(row[1])
		check(not is_on(row[1]) and said() == row[1]+" OFF", "%s OFF with it: %s" % [row[1], said()])
		await press(row[1])
		check(is_on(row[1]) and said() == "%s ON · %s" % [row[1], row[4]], "%s ON with it: %s" % [row[1], said()])

func _unchanged() -> void:
	world.job_class = "요정"
	all_off()
	learn([BURNING, CYCLONE])
	world.inventory[ORB] = 100000
	for row: Array in [["한손검","melee",{BURNING:0.1,CYCLONE:0.1}], ["활","ranged",{BURNING:0.0,CYCLONE:0.053}]]:
		all_off()
		hold(row[0])
		for name: String in [BURNING, CYCLONE]: skills.toggles[id_of(name)] = true
		var target: TwilightMonster = spawn()
		var before: Dictionary = {BURNING:fired(BURNING), CYCLONE:fired(CYCLONE)}
		var orbs: int = world.inventory[ORB]
		for index: int in 3000: attack(target, row[1])
		var seen: Dictionary = {}
		for name: String in before:
			seen[name] = fired(name) - int(before[name])
			var chance: float = row[2][name]
			check(absf(seen[name] - 3000*chance) <= 5.0*sqrt(3000*chance), "%s with %s fires %d of 3000" % [name, row[0], seen[name]])
		check(orbs - int(world.inventory[ORB]) == int(seen[BURNING])*2 + int(seen[CYCLONE])*4, "and pays 2 and 4 정령옥")
		evidence["fired "+row[0]] = seen
		skills.original_procs.clear()
		target.free()

func _load_silent() -> void:
	all_off()
	hold("한손검")
	await frames(2)
	await press(BURNING)
	world._equip_or_acquire_item({"name":"검증 사냥 활", "slot":"weapon", "type":"활", "grade":"일반"})
	if world._current_weapon_type() != "활": hold("활")
	await frames(3)
	check(said().contains(MELEE), "said before the save")
	check(world._save_game(true) == OK, "save")
	hush()
	var state: Dictionary = skills.export_state()
	skills.import_state(state)
	await frames(10)
	check(is_on(BURNING) and not said().contains("착용 필요"), "restored ON with the bow, silent: "+said())
	world.queue_free()
	await frames(4)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world); current_scene = world
	world.save_timer = -100000
	check(QA.enter_game(world,"요정"), "Main again")
	preload("res://tests/weightless_bag.gd").apply(world)
	hud = world.hud
	skills = world.original_skills
	catalog = skills.catalog
	var heard: PackedStringArray = []
	for index: int in 40:
		await process_frame
		if said().contains("착용 필요"): heard.append(said())
	check(is_on(BURNING) and world._current_weapon_type() == "활", "the save kept ON and the bow: "+world._current_weapon_type())
	check(heard.is_empty(), "a loaded save says nothing: "+str(heard))
