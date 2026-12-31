extends SceneTree
## What the PLAYER sees in the skill window, for every class (2026-12-06
## "스킬은 100%구현해"). For every skill the skill window lists (전체 tab:
## class skills, passives, book-learned, card-bound 특수, 착용 equipment
## skills, polymorph/transform rows) this reads the original detail tooltip
## (Skill_ToolTip readout) and the existing detail view (상세 보기: text,
## cooldown line, 습득 / 스킬북 구입 / 스킬 사용 / 퀵슬롯 buttons with their
## tooltips) before and after learning, and fails on anything that tells the
## player a skill is not implemented, held back or waiting:
##   미구현, 보류, 지원 예정, 실행 대기, 미지원, 연결 확인/필요, 확인 필요, ...
## A learned active skill must have an enabled 스킬 사용 / 퀵슬롯 button (or a
## real reason: weapon, level), its press through the window's 스킬 사용 button
## (hud.job_skill_pressed, by name like a quick slot tap) must cast the same
## record, and a learned buff must change the character's stats.
## Runs with or without the private 523 pack (CI: without).
const QA := preload("res://tests/qa_class_selection.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
const RULES := preload("res://scripts/skill_rules.gd")
const DETAIL := preload("res://scripts/ui/original_ui/source_main_skill_detail.gd")
const WINDOW := preload("res://scripts/ui/original_ui/source_main_skill_window.gd")
const PROFILES := preload("res://scripts/skills/reference_profiles523.gd")
const SOURCE523 := preload("res://scripts/skills/player_skills523.gd")
## Words that tell the player a skill does not (yet) work. "준비됨" (ready) and
## "패시브는 직접 사용할 수 없습니다" are normal states and are not matched.
const FLAGS: Array[String] = ["미구현","보류","지원 예정","실행 대기","미지원","연결 확인","연결 필요","확인 필요","조회 전용","준비 중","미연결","대기 중","원본 대상 아님","사용할 수 없는 스킬","효과 없음","전투 미적용","연결 대기","소비자 미연결"]
## Skills that may keep a flag, id -> reason. Must stay empty.
const ALLOWLIST: Dictionary = {}

var checks: int = 0
var failures: Array[String] = []
var flagged: Array[String] = []
var metrics: Dictionary = {}
var dump: Array = []
var user_files: Dictionary = {}
var world: Node
var service

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("SKILL_WINDOW_PLAYER_VIEW_FAIL ", note)
	return ok

func flag(line: String) -> void:
	flagged.append(line)
	print("SKILL_WINDOW_FLAG ", line)

func frames(n: int = 2) -> void:
	for i: int in n: await process_frame

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full,FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

static func plain(text: String) -> String:
	var regex := RegEx.create_from_string("\\[[^\\]]*\\]")
	return regex.sub(text, "", true)

static func flags_in(text: String) -> Array[String]:
	var found: Array[String] = []
	for word: String in FLAGS:
		if text.contains(word): found.append(word)
	return found

func button_state(button: Button) -> Dictionary:
	return {"text":button.text,"disabled":button.disabled,"visible":button.visible,"tooltip":button.tooltip_text}

## The window's own view of the selected skill.
func read_view(panel: Control, index: int, record: Dictionary) -> Dictionary:
	panel.cards.select(index)
	panel.select(index)
	panel.clock = 0
	panel._process(0.2)
	var resolved: Dictionary = service.catalog.resolve(record)
	var readout: Array = DETAIL.readout(record, resolved if not resolved.is_empty() else record)
	var tooltip_lines: PackedStringArray = []
	for row: Array in readout: tooltip_lines.append(str(row[0]) + " " + str(row[1]))
	tooltip_lines.append(DETAIL.description(record, resolved if not resolved.is_empty() else record))
	return {
		"card":str(panel.cards.get_item_tooltip(index)),
		"detail":plain(panel.detail.text),
		"cooldown":panel.cooldown.text,
		"learn":button_state(panel.learn_button),
		"book":button_state(panel.book_button),
		"use":button_state(panel.use_button),
		"quick":button_state(panel.quick_button),
		"tooltip":"\n".join(tooltip_lines),
		# Release / playtest builds show the player text instead of the developer one.
		"player_detail":plain(SOURCE523.detail_text(resolved, false)) if resolved.has("source523") else "",
	}

func view_flags(view: Dictionary) -> Array[String]:
	var text: String = str(view.card) + "\n" + str(view.detail) + "\n" + str(view.player_detail) + "\n" + str(view.cooldown) + "\n" + str(view.tooltip)
	for key: String in ["learn","book","use","quick"]:
		var state: Dictionary = view[key]
		if state.visible: text += "\n" + str(state.text) + "\n" + str(state.tooltip)
	return flags_in(text)

## A player who uses the skill carries its MP and materials (a shortage is a
## real reason for a grey 스킬 사용 button, not a missing implementation).
func stock(record: Dictionary) -> void:
	world.patch523_npc_spells.player_buffs.clear() # 임페리얼 배리어 refuses every cast for 4 s
	var resolved: Dictionary = service.catalog.resolve(record)
	for field: String in ["items","proc_items"]:
		for item: String in resolved.get(field,{}):
			for key: Variant in SOURCE523.inventory_keys(resolved, item): world.inventory[str(key)] = 99999
	for item: String in ["화살","은 화살","탄환","총알","마력의 돌","정령옥","흑요석","정제석","인장석","신성석","영혼석","번개석","명예 코인","혈정석","흑마법 결정체","에테르 결정체"]:
		world.inventory[item] = maxi(99999, int(world.inventory.get(item,0)))
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	world.mp = maxi(world._effective_max_mp(), 100000)
	world.hp = world._effective_max_hp()
	# Valid refusals a player clears by playing, not missing implementation:
	# 블러드 투 소울 (HP→MP) refuses "MP가 이미 가득 참"; an earlier 디텍션
	# press locks the player's own re-stealth for 8s ("재은신 ... 후 가능").
	if str(resolved.get("mode","")) == "convert": world.mp = 0
	service.estimated_nodes.clear()
	# A previous press of a movement spell (플래시) keeps "원본 이동 효과 진행 중"
	# until its motion finishes; finish it as the frames a player waits would.
	for i: int in 20:
		if service.spell_move.busy(): service.spell_move.tick(0.5)

func open_panel() -> Control:
	world.hud.open_skills_workspace("")
	var panel: Control = world.hud.skills_view
	panel.class_filter.select(0)
	panel.type_filter.select(0)
	panel.grade_filter.select(0)
	panel.search.text = ""
	panel.refresh()
	return panel

func prepare_job(job: String) -> void:
	check(QA.enter_game(world, job), "enter " + job)
	await frames(2)
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world._clear_monsters()
	service.catalog.learned.clear(); service.catalog.seed_starters(); service.catalog.revision += 1
	service.toggles.clear()
	world.active_skill_buffs.clear()
	world.level = 90
	world.gold = 1000000000

## The player's own learning routes: the window's 스킬북 구입 + 습득, or the
## original skill book (skill merchant / drop) used from the bag.
var merchant_books: Dictionary = {}
func learn_through_window(panel: Control, index: int, record: Dictionary) -> String:
	var c = service.catalog
	if c.owned(record): return "owned"
	panel.cards.select(index); panel.select(index)
	if not panel.book_button.disabled:
		panel.book_button.pressed.emit()
		panel.select(index)
	if not panel.learn_button.disabled:
		panel.learn_button.pressed.emit()
		if c.owned(record): return "window"
	if merchant_books.is_empty():
		var contracts: Dictionary = preload("res://scripts/shop/source523_skill_books.gd")._contracts()
		for key: String in contracts: merchant_books[str(contracts[key].skill_id)] = str(contracts[key].name)
	var book: String = str(merchant_books.get(str(record.id), ""))
	if not book.is_empty():
		world.inventory[book] = int(world.inventory.get(book,0)) + 1
		preload("res://scripts/shop/source523_skill_books.gd").try_use(world, book)
		if c.owned(record): return "merchant_book"
	# Skill cards (deck 41: 스킬 카드 뽑기·합성·스킬서 드랍): owning the card learns it.
	if card_skills.is_empty() and world.get("skill_cards523") != null:
		card_skills["-"] = 0
		for raw: Dictionary in preload("res://scripts/resources/current523_definition_rows.gd").related("BuffCard", "BuffCardDeckID", 41):
			var key: String = world.skill_cards523.skill_key(int(raw.ID))
			if not key.is_empty() and not card_skills.has(key): card_skills[key] = int(raw.ID)
	# Original bag books (엘븐 그레비티): the window says "가방에서 원본 스킬서를
	# 사용하세요"; issue the physical original book and press the bag's use button.
	if bool(record.get("source_bag_book", false)):
		var GRAVITY: Script = preload("res://scripts/skills/elven_gravity523.gd")
		for book_id: int in [GRAVITY.BOOK, 131031]:
			var ok: Variant = preload("res://scripts/loot/patch523_item_inventory.gd").commit(world, [{"item_class_id":book_id, "amount":1, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
			var ref: String = ""
			for uid: String in world.item_instances:
				if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == book_id: ref = str(world.item_instances[uid].name) + "@@@" + uid
			if ref.is_empty():
				route_notes[str(record.id)] = "bag book %d not issued (%s)" % [book_id, str(ok)]
				continue
			var bag: Variant = world.hud.lineage_inventory_ui
			bag.set_character_state(world.hud.character_state); bag.inventory = world.inventory
			bag._select_item(ref)
			if bag.detail_action.disabled: route_notes[str(record.id)] = "bag book %d use disabled: %s" % [book_id, str(bag.detail_action.tooltip_text)]
			else: bag.detail_action.pressed.emit()
			if c.owned(record): return "bag_book"
			route_notes[str(record.id)] = "bag book %d: %s" % [book_id, str(world.hud.message_label.text)]
	var card: int = int(card_skills.get(str(record.id), 0))
	if card == 0 and str(record.id) == preload("res://scripts/skills/elven_gravity523.gd").SKILL: card = preload("res://scripts/skills/elven_gravity523.gd").CARD
	if card > 0:
		var got: Dictionary = world.skill_cards523.acquire([card])
		if c.owned(record): return "skill_card"
		route_notes[str(record.id)] = "card %d: %s" % [card, str(got.get("reason", got))]
	return ""
var route_notes: Dictionary = {}
var card_skills: Dictionary = {}

var weapon_by_type: Dictionary = {}
func equip_for(record: Dictionary) -> void:
	# RequiredEquipSlotID 19: 다크 스턴 and 다크 미러 are used with a shield.
	if bool(record.get("requires_shield523", false)): world.equipped_items["offhand"] = {"name":"검사 방패","type":"방패","slot":"offhand"}
	if weapon_by_type.is_empty():
		# Weapons come from the original 523 item registration (catalog_db 아이템)
		# since #1513 removed the Inven catalog from item_db; item_db is kept
		# for the pack-less fixture records.
		for rec: Variant in world.item_db + world.catalog_db.get("아이템", []):
			if rec is Dictionary and str(rec.get("slot","")) == "weapon" and not str(rec.get("name","")).is_empty():
				var t: String = world._normalized_weapon_type(str(rec.get("type","")))
				if not t.is_empty() and not weapon_by_type.has(t): weapon_by_type[t] = rec
	for t: String in weapon_by_type:
		var rec: Dictionary = weapon_by_type[t]
		world.equipped_items["weapon"] = {"name":str(rec.name),"type":str(rec.get("type","")),"slot":"weapon"}
		world._invalidate_equipment_static()
		if service.catalog.enabled(record): return
	for t: Variant in record.get("weapons",[]):
		world.equipped_items["weapon"] = {"name":"검사 " + str(t),"type":str(t),"slot":"weapon"}
		world._invalidate_equipment_static()
		if service.catalog.enabled(record): return
	var groups = world.get("spell_group_conversion")
	if groups != null and groups.members.has(groups.source_id(record)):
		var group: int = int(groups.members[groups.source_id(record)].SpellGroupID)
		if str(world.job_class) == "요정":
			for school: String in ["water","earth","wind","fire"]:
				service.catalog.schools["요정"] = school
				if groups.current_group() == group: break
		else:
			groups.state.classes[str(world.job_class)] = {"group":group,"count":0}
		service.catalog.revision += 1

func audit_job(job: String) -> void:
	await prepare_job(job)
	var c = service.catalog
	var panel: Control = open_panel()
	var listed: Array = panel.filtered.duplicate()
	metrics[job] = {"listed":listed.size()}
	# The original Skill_All window lists the same skills (전체 tab).
	var tabs: Dictionary = {}
	for name: String in WINDOW.tabs_for(job):
		tabs[name] = 0
		for record: Dictionary in listed:
			if WINDOW.in_tab(record, name): tabs[name] += 1
	metrics[job]["tabs"] = tabs
	var ids: Array = listed.map(func(r: Dictionary) -> String: return str(r.get("id",r.get("name",""))))
	# 1. Unlearned view.
	for index: int in listed.size():
		var record: Dictionary = listed[index]
		var view: Dictionary = read_view(panel, index, record)
		var found: Array[String] = view_flags(view)
		dump.append({"job":job,"state":"unlearned","id":str(record.id),"name":str(record.name),"view":view,"flags":found})
		if not found.is_empty() and not ALLOWLIST.has(str(record.id)):
			flag("%s %s(%s) unlearned %s" % [job, str(record.name), str(record.id), str(found)])
	# 2. Learn through the window / bag, several passes for 선행 스킬 chains.
	var routes: Dictionary = {}
	for pass_i: int in 4:
		for index: int in listed.size():
			var record: Dictionary = listed[index]
			if record.has("equipment_spell523") or record.has("map_spell523") or routes.has(str(record.id)): continue
			var route: String = learn_through_window(panel, index, record)
			if not route.is_empty(): routes[str(record.id)] = route
	var unlearnable: Array[String] = []
	for index: int in listed.size():
		var record: Dictionary = listed[index]
		# A map skill (GivenSpellClassID, df1750bb / e748ccf1) is owned through
		# its Land, never learned, like an equipment spell through its item.
		if record.has("equipment_spell523") or record.has("map_spell523") or c.owned(record): continue
		var view: Dictionary = read_view(panel, index, record)
		unlearnable.append("%s %s(%s): learn=%s book=%s %s" % [job, str(record.name), str(record.id), str(view.learn.tooltip), str(view.book.tooltip), str(route_notes.get(str(record.id), ""))])
	metrics[job]["learned"] = routes.size()
	metrics[job]["unlearnable"] = unlearnable.size()
	for line: String in unlearnable: flag(line + " · 습득 경로 없음")
	# 3. Learned view: buttons and texts of an owned skill. Read on the field's
	# combat ground: inside the safe starting village (64598c78 / 8191b97e)
	# 스킬 사용 is refused for every attack skill by design.
	place_player()
	for index: int in listed.size():
		var record: Dictionary = listed[index]
		if not c.owned(record): continue
		if not c.enabled(record): equip_for(record)
		stock(record)
		if not is_instance_valid(panel) or not panel.is_inside_tree() or panel.filtered.size() != listed.size():
			panel = open_panel()
		var view: Dictionary = read_view(panel, index, record)
		var found: Array[String] = view_flags(view)
		var resolved: Dictionary = c.resolve(record)
		var passive: bool = RULES.is_passive(resolved)
		if not passive and str(resolved.get("mode","")) != "upgrade":
			# 카운터 리벤지 is always on: its button only waits for an evasion.
			if resolved.has("reference_always_on"):
				if not view.use.disabled or str(view.use.text) != "패시브 · 자동 적용": found.append("상시 기술 표시: " + str(view.use))
			elif view.use.disabled and not str(view.use.tooltip).begins_with("Lv."): found.append("스킬 사용 비활성: " + str(view.use.tooltip))
			if view.quick.disabled: found.append("퀵슬롯 비활성: " + str(view.quick.tooltip))
			var registration: String = world._quickslot_registration_error("skill", str(record.name))
			if not registration.is_empty() and not (service.stackable.handles(resolved)): found.append("퀵슬롯 등록 오류: " + registration)
			# The window's 스킬 사용 and a quick slot press by name: same record.
			var by_name: Dictionary = world._skill_record(str(record.name))
			if str(by_name.get("id","")) != str(record.id): found.append("이름으로 다른 스킬 실행: " + str(by_name.get("id","")))
			# Press the window's 스킬 사용 (hud.job_skill_pressed, the quick slot route).
			if not view.use.disabled and str(resolved.get("mode","")) != "teleport":
				var pressed: Dictionary = await press_use(panel, record)
				view["press"] = pressed
				# 클리어 샷 (TargetKind 601, a party member other than oneself) has no
				# target in this game: its press must say exactly that.
				if str(record.id) == "m523:spell:17744": check(not pressed.accepted and str(pressed.msg).contains("파티원에게만"), "클리어 샷 says why it does nothing: " + str(pressed.msg))
				elif not pressed.accepted: found.append("스킬 사용 눌러도 시전 안 됨: " + str(pressed.msg))
				elif pressed.buff_stats and not pressed.stats_changed: found.append("버프 능력치 변화 없음")
		dump.append({"job":job,"state":"learned","id":str(record.id),"name":str(record.name),"view":view,"flags":found})
		if not found.is_empty() and not ALLOWLIST.has(str(record.id)):
			flag("%s %s(%s) learned %s" % [job, str(record.name), str(record.id), str(found)])
	world.hud._close_workspace()
	print("SKILL_WINDOW_PLAYER_VIEW_JOB ", job, " ", JSON.stringify(metrics[job]), " flagged_total=", flagged.size())

var base_position: Vector2 = Vector2.INF
func place_player() -> void:
	if not base_position.is_finite():
		if world.field_map != null:
			var point: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world,[Vector2(world.tile_size*0.3,0),Vector2(world.tile_size*3,0),Vector2(-50,0),Vector2(0,50),Vector2(0,-50)])
			if point.is_finite(): base_position = point
		if not base_position.is_finite():
			var grid := AStarGrid2D.new()
			grid.region = Rect2i(-17, -17, 38, 38)
			grid.cell_size = Vector2.ONE * world.tile_size
			grid.update()
			world.astar = grid
			base_position = Vector2.ONE * world.tile_size * 0.5
	world.player.global_position = base_position

## One press of the window's 스킬 사용 with a monster selected next to the
## player: accepted when the cast spent, started, toggled or applied something.
func press_use(panel: Control, record: Dictionary) -> Dictionary:
	for i: int in 20:
		if service.spell_move.busy(): service.spell_move.tick(0.5)
	service.summons.clear()
	world.active_skill_buffs.clear()
	world.player.cancel_attack()
	world.pending_attack.clear()
	for m: Node in world.monsters_root.get_children(): m.free()
	place_player()
	stock(record)
	var resolved: Dictionary = service.catalog.resolve(record)
	var target: TwilightMonster = MONSTER.instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"skill_window_target","hp":200000,"lv":1,"mr":0,"ac":0},world.player,world,null)
	target.set_physics_process(false)
	var far: bool = bool(resolved.get("reference_dash",false)) or bool(resolved.get("spell_move523",{}).get("ok",false)) or str(resolved.get("mode","")) == "summon"
	target.global_position = world.player.global_position + Vector2(world.tile_size*(3.0 if far else 0.3),0)
	target.undead = str(resolved.get("mode","")) == "turn_undead"
	if target.undead: target.monster_type = "언데드"
	if float(resolved.get("reference_execute_below",0)) > 0: target.hp = int(target.max_hp * float(resolved.reference_execute_below) * 0.5)
	world.selected_monster = target
	if str(resolved.get("mode","")) == "convert": world.mp = 0
	# Both 큐어 포이즌 and the heal-mode 리무브 커스 require a poison
	# to remove. Exercise the actual button and verify its effect below.
	var poison_cure: bool = resolved.get("mode") == "cleanse" or (resolved.get("mode") == "heal" and resolved.get("statuses", []).has("poison"))
	if poison_cure:
		world.player.apply_poison(30.0, 1)
		check(world.player.is_poisoned(), "%s starts with active poison" % str(record.name))
	world.hp = int(world._effective_max_hp() * 0.5)
	var stat_keys: Array = resolved.get("stats",{}).keys()
	var stats_before: Array = stat_keys.map(func(k: Variant) -> float: return service.stat(str(k)))
	# Damage-reduction buffs (이뮨 투 함) act through incoming_damage, not a stat sum.
	stats_before.append_array([service.incoming_damage(null, "melee", 1000), service.incoming_damage(null, "magic", 1000)])
	var before: Array = [world.mp, world.hp, hash(world.skill_cooldowns), hash(world.active_skill_buffs), hash(service.toggles), hash(service.progression.on), hash(service.local_runtime.export_state() if service.local_runtime.has_method("export_state") else {}), target.hp, service.summons.active(), world.player.global_position]
	world.hud.message_label.text = ""
	panel.use_button.pressed.emit()
	await frames(2)
	if poison_cure:
		check(not world.player.is_poisoned() and world.player.poison_tick_damage == 0,
			"%s removes poison and its tick damage through the skill window" % str(record.name))
	var started: bool = not world.pending_attack.is_empty()
	if started:
		var id: int = int(world.pending_attack.get("id",-1))
		world._release_player_attack(id)
		world._release_player_attack(id)
	var after: Array = [world.mp, world.hp, hash(world.skill_cooldowns), hash(world.active_skill_buffs), hash(service.toggles), hash(service.progression.on), hash(service.local_runtime.export_state() if service.local_runtime.has_method("export_state") else {}), target.hp if is_instance_valid(target) else -1, service.summons.active(), world.player.global_position]
	var stats_after: Array = stat_keys.map(func(k: Variant) -> float: return service.stat(str(k)))
	stats_after.append_array([service.incoming_damage(null, "melee", 1000), service.incoming_damage(null, "magic", 1000)])
	var out: Dictionary = {"accepted": started or before != after, "msg": str(world.hud.message_label.text),
		"buff_stats": str(resolved.get("mode","")) == "buff" and not stat_keys.is_empty(), "stats_changed": stats_before != stats_after}
	if world.hud.workspace.visible and str(world.hud.active_section) != "skills": world.hud._close_workspace()
	world.pending_attack.clear(); world.player.cancel_attack()
	for m: Node in world.monsters_root.get_children(): m.free()
	world.selected_monster = null
	return out

## Skills learned from the four original quest books (quest_reference_learning)
## are ordinary learned skills, not "원본 학습 완료 · 실행 대기".
func quest_learned_skills() -> void:
	var REF: Script = preload("res://scripts/quests/quest_reference_learning.gd")
	var c = service.catalog
	var seen: int = 0
	for item: int in REF.MAP:
		var key: String = str(REF.MAP[item].key)
		var record: Dictionary = c.record_for(key)
		if not check(not record.is_empty(), "quest-learned skill record " + key): continue
		await prepare_job(str(record.get("classes",[record.get("class","")])[0]))
		c.source_quest_knowledge[key] = REF.make_record(world, item)
		c.learned[key] = 1
		c.revision += 1
		seen += 1
		var panel: Control = open_panel()
		var index: int = panel.filtered.find_custom(func(r: Dictionary) -> bool: return str(r.get("id","")) == key)
		if check(index >= 0, "quest-learned skill listed " + str(record.name)):
			if not c.enabled(record): equip_for(record)
			stock(record)
			var view: Dictionary = read_view(panel, index, record)
			var found: Array[String] = view_flags(view)
			if not RULES.is_passive(c.resolve(record)) and view.use.disabled: found.append("스킬 사용 비활성: " + str(view.use.tooltip))
			if not found.is_empty(): flag("%s(%s) quest-learned %s" % [str(record.name), key, str(found)])
		check(c.owned(record) and c.source_learning_status(record).is_empty(), "quest-learned skill is owned and executable " + str(record.name))
		c.source_quest_knowledge.erase(key)
		world.hud._close_workspace()
	metrics["quest_learned"] = seen

func run() -> void:
	snapshot_user("user://")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "기사"), "actual Main entry")
	preload("res://tests/weightless_bag.gd").apply(world)
	await frames(8)
	service = world.original_skills
	metrics["pack"] = not service.catalog.source523.profiles.is_empty()
	# SKILL_WINDOW_JOBS="기사,군주" limits a local run to some classes (memory-
	# constrained machines); CI runs every class plus the quest-learned check.
	var only: PackedStringArray = OS.get_environment("SKILL_WINDOW_JOBS").split(",", false)
	for job: String in world.JOB_CLASS_ORDER:
		if only.is_empty() or only.has(job): await audit_job(job)
	if only.is_empty() or only.has("quest"): await quest_learned_skills()
	metrics["jobs"] = only
	metrics["flagged"] = flagged.size()
	check(flagged.is_empty(), "no skill window entry tells the player it is unimplemented, held or waiting: " + str(flagged))
	for id: String in ALLOWLIST: check(not str(ALLOWLIST[id]).is_empty(), "allowlist reason " + id)
	var dump_path: String = OS.get_environment("SKILL_WINDOW_DUMP")
	if not dump_path.is_empty():
		var out := FileAccess.open(dump_path, FileAccess.WRITE)
		if out != null: out.store_string(JSON.stringify({"metrics":metrics,"flagged":flagged,"dump":dump}, " ")); out.close()
	world.queue_free()
	await frames(2)
	restore_user("user://")
	print("SKILL_WINDOW_PLAYER_VIEW_RESULT ", JSON.stringify({"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures,"metrics":metrics}))
	quit(0 if failures.is_empty() else 1)
