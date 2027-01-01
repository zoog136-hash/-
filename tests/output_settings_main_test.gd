extends SceneTree
## 설정 > 출력 / 알림 / 환경 on actual Main (user 2026-12-23: the rows were saved
## but the game never read them): 호칭, 선택 대상 강조, 발동형 스킬 이펙트 출력
## 범위 and 자동 사냥 중 피격 알림 act; a row whose sound or effect the game does
## not have shows that and stores nothing. Untouched, nothing changes.
const QA = preload("res://tests/qa_class_selection.gd")
const Prefs = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_option_window.gd")
const WARNINGS = preload("res://scripts/ui/original_ui/source_option_warnings.gd")
const AI_SERVICE = preload("res://scripts/ai_users/ai_user_service.gd")
var world: TwilightWorld
var window: RefCounted
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("OUTPUT_SETTINGS_FAIL ", label)
	return ok

func reset() -> void:
	DirAccess.remove_absolute(Prefs.OPTION_PATH)
	Prefs.reload_saved()

func run() -> void:
	var kept: PackedByteArray = FileAccess.get_file_as_bytes(Prefs.OPTION_PATH) if FileAccess.file_exists(Prefs.OPTION_PATH) else PackedByteArray()
	reset()
	root.size = Vector2i(2000, 897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	for i: int in 6: await process_frame
	if check(QA.enter_game(world, "기사"), "Main entered"):
		await QA.wait_for_aden_source(self, world)
		if world.current523_aden_play_active: world.close_current523_aden_play(false)
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world._clear_monsters()
		window = WINDOW.new()
		window._hud = weakref(world.hud)
		unsupported()
		nickname()
		target_mark()
		invoke_effects()
		attacked()
	world.queue_free()
	await process_frame
	reset()
	if not kept.is_empty():
		var file := FileAccess.open(Prefs.OPTION_PATH, FileAccess.WRITE)
		file.store_buffer(kept)
		file.close()
	print("OUTPUT_SETTINGS_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

func unsupported() -> void:
	for key: String in WINDOW.UNSUPPORTED:
		var shown: String = window.row_value(key, "on")
		world.hud.message_label.text = ""
		window.choose(key, "off" if shown == "on" else "on")
		check(shown == WINDOW.UNSUPPORTED[key] and window.row_value(key, "on") == shown and not Prefs.has(key), key + " keeps showing what the game does")
		check(str(world.hud.message_label.text).contains("지원하지"), key + " says why")
	for key: String in WINDOW.UNSUPPORTED:
		if not WINDOW.POPUPS.has(key): continue
		world.hud.message_label.text = ""
		window._choice_pressed(key)
		check(window._popup.is_empty() and str(world.hud.message_label.text).contains("지원하지"), key + " opens no popup, says why")
	# The hunt tab's party row is the same setting: 거부, not the authored 전체
	# (the second one's place holds 오프라인 보상, offline_reward523_main_test).
	for key: String in ["control/ListView_AutoControl/Panel_9"]:
		window.choose(key, "All")
		check(window.row_value(key, "All") == "Reject" and not Prefs.has(key), key + " shows 거부")
	check(window.slider_percent("sound/Content_0/AmbientSound") == 0 and window.slider_percent("sound/Content_1/WarningSound") == 0, "the silent sounds read 0")
	for row: Array in [[Prefs.CHARACTER_NICKNAMES_KEY, "on"], [Prefs.TARGET_MARK_KEY, "on"], [Prefs.INVOKE_FX_KEY, "All"], [Prefs.WARN_ATTACK_KEY, "off"]]:
		check(window.row_value(row[0], "All" if row[1] == "All" else "on") == row[1], "untouched: " + str(row))
	check(not FileAccess.file_exists(Prefs.OPTION_PATH), "nothing is stored")

func nickname() -> void:
	var badge: Label = world.title_badge
	badge.text = "시험 호칭"
	world.set_character_nicknames_visible(true)
	check(badge.visible, "untouched: the title shows")
	window.choose(Prefs.CHARACTER_NICKNAMES_KEY, "off")
	check(not badge.visible and world.player_name_card.visible, "호칭 Off hides the title, not the name")
	window.choose(Prefs.CHARACTER_NICKNAMES_KEY, "on")
	check(badge.visible, "On again shows it")
	badge.text = ""
	world.set_character_nicknames_visible(true)
	check(not badge.visible, "no title, no card")
	reset()

func target_mark() -> void:
	var overlay: Control = world.world_interactions.overlay
	check(overlay.emphasis, "untouched: a selected target is marked")
	window.choose(Prefs.TARGET_MARK_KEY, "off")
	check(not overlay.emphasis, "강조 Off: no mark")
	window.choose(Prefs.TARGET_MARK_KEY, "on")
	check(overlay.emphasis, "On again")
	reset()

func invoke_effects() -> void:
	var service: RefCounted = world.original_skills
	var visuals: RefCounted = world.option_awakening.combat
	var spell: Dictionary = {"ID":1, "EffectSpriteID":987654}
	for hide: bool in [false, true]:
		if hide: Prefs.store(Prefs.INVOKE_FX_KEY, "Hide")
		check(not service._triggered_fx_hidden(), "a skill in use always shows")
		service.proc_depth = 1
		check(service._triggered_fx_hidden() == hide, "a triggered skill: hidden %s" % hide)
		service.proc_depth = 0
		service.triggered_fx = 1
		check(service._triggered_fx_hidden() == hide, "one that starts by itself elsewhere: hidden %s" % hide)
		service.triggered_fx = 0
		service.stacks.erase("qa")
		service.stack("qa", {}, 3, 5.0, true)
		check(int(service.stacks.qa.count) == 1, "the triggered stack itself still counts")
		visuals.visual_results.clear()
		visuals.emit_spell(spell, world.player)
		check(visuals.visual_results.is_empty() == hide, "a triggered option spell: hidden %s" % hide)
		visuals.visual_results.clear()
		visuals.emit_spell(spell, world.player, false)
		check(not visuals.visual_results.is_empty(), "a used guardian skill always shows")
		check(world.equipment523_emit_spell(spell, world.player).is_empty() == hide, "a set effect: hidden %s" % hide)
	Prefs.store(Prefs.INVOKE_FX_KEY, "Me")
	check(Prefs.invoke_effects(), "내 캐릭터만 shows the player's own")
	service.stacks.erase("qa")
	reset()

func hit(actor: TwilightMonster) -> String:
	WARNINGS.reset()
	world.hud.message_label.text = ""
	for i: int in 60:
		world.hp = world._effective_max_hp()
		var before: int = world.hp
		world._on_player_hit(actor, 5, "melee")
		if world.hp < before: break
	return str(world.hud.message_label.text)

func attacked() -> void:
	var service: Variant = world.ai_users
	service.state.ensure_roster(1, 50, world.rng)
	var id: String = str(service.state.state.roster.keys()[0])
	var user: TwilightMonster = AI_SERVICE.AI_SCENE.instantiate()
	world.monsters_root.add_child(user)
	user.call("configure", service, world, service.state.member(id), service.stats_for(service.state.member(id)))
	user.set_physics_process(false)
	var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(monster)
	monster.setup({"name":"몬스터", "hp":90000, "lv":80, "mr":0, "ac":0, "ai":{"aggressive":false}}, world.player, world, null)
	monster.set_physics_process(false)
	world.field_map = null
	world.player.auto_enabled = true
	check(not hit(user).contains("공격을 받고"), "untouched: no alert")
	Prefs.store(Prefs.WARN_ATTACK_KEY, "on")
	check(hit(user).contains(user.monster_name + "의 공격을 받고"), "On: another player's hit during AUTO: " + str(world.hud.message_label.text))
	world.hud.message_label.text = ""
	world._on_player_hit(user, 5, "melee")
	check(WARNINGS.attacked(user.monster_name).is_empty(), "not again within ten seconds")
	check(not hit(monster).contains("공격을 받고"), "a monster's hit is no alert")
	world.player.auto_enabled = false
	check(not hit(user).contains("공격을 받고"), "AUTO off: no alert")
	user.free()
	monster.free()
	reset()
