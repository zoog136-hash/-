extends "res://tests/quickslot_auto_active_skills_main_test.gd"
## 요정 "엘리멘탈 웨폰" in real AUTO hunting with an original bow: with no arrow
## at all, and when the worn shop arrows run out on the way, normal attacks and
## 트리플 애로우 go on as 무형 화살. AUTO stays on and nobody goes home.
const EW_ID = "lmref_46c10825f5f82a80"
const TRIPLE = "트리플 애로우"
const EW_FLIGHT = preload("res://scripts/animation/current523_ammo_flight.gd")
const EW_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const EW_AMMO = preload("res://scripts/shop/source523_ammo.gd")
const EW_BOWS = preload("res://scripts/loot/patch523_ammo.gd")
const USE_UP_SECONDS = 120.0
var w: Node = null
var arrow_sprite: int = -1
var bad: Array[String] = []
var checks_done: int = 0
var evidence_ew: Dictionary = {}

func ok(value: bool, text: String) -> bool:
	checks_done += 1
	if not value:
		bad.append(text)
		print("ELEMENTAL_AUTO_FAIL: ", text)
	return value

func run() -> void:
	if PRESENCE.absent(self, "ELEMENTAL_AUTO_RESULT", "an original bow in AUTO hunting on actual Main"): return
	seed(5)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w
	for i: int in 1500:
		if bool(w.get("current523_aden_play_active")): break
		await process_frame
	QA.enter_game(w,"요정")
	await QA.wait_for_aden_source(self,w)
	w.save_timer = -100000; w.background_transactions_enabled = false
	w.level = 82
	# The HP this level really has: every level-up gives 45 (_check_level_up).
	# With the HP of level 1 one original strike killed the hunter: AUTO off.
	w.max_hp += 45 * 81
	# Their hits on the same monsters would count as this hunter's.
	w.ui_preferences[w.ai_users.SETTING_ENABLED] = false
	w.ai_users.clear_actors()
	var c: RefCounted = w.original_skills.catalog
	c.schools["요정"] = "wind"
	c.learned[EW_ID] = 1
	for r: Dictionary in c.class_records():
		if str(r.name) == TRIPLE: c.learned[str(r.id)] = 1
	c.revision += 1
	w._rebuild_skill_record_index()
	for row: Dictionary in w.catalog_db["아이템"]:
		if row.get("source_m_native_item") == true and int(row.get("source_weapon_type_id",0)) == 3 and w._weapon_allowed_for_job(row,"요정") and EW_BOWS.weapon_category(row) != 0:
			w.equipped_items["weapon"] = row.duplicate(true); break
	w._invalidate_equipment_static()
	for link: Dictionary in EW_ROWS.related("ItemBonus","ItemClassID",240901):
		var bonus: Dictionary = EW_ROWS.row("Bonus",int(link.BonusID))
		if str(EW_ROWS.row("BonusType",int(bonus.BonusTypeID)).Name) == "AmmoEffectSpriteID": arrow_sprite = int(bonus.Value)
	# 무형 화살 is drawn as the arrow of the chosen school where that picture is
	# installed (a phone, CI), and as itself where it is not.
	var school_sprite: int = int(c.record_for(EW_ID).weapon_effects[0].arrow.element_sprites["wind"])
	var bank: Dictionary = preload("res://scripts/resources/current523_source_bank.gd").options().options
	evidence_ew["school picture"] = EW_FLIGHT.SELECT._action(bank,school_sprite,0).get("ok",false)
	ok(arrow_sprite > 0 and school_sprite > 0 and school_sprite != arrow_sprite,"both pictures are named: %d, %d" % [arrow_sprite,school_sprite])
	if evidence_ew["school picture"]: arrow_sprite = school_sprite
	if not ok(_field(w),"a hunting field"): return finish()
	for i: int in 12: await process_frame
	w._on_quickslot_assignment_requested(0,"skill",TRIPLE)
	w._on_quickslot_edit_requested("auto_on",0,-1)
	for i: int in 12: await process_frame
	var shop: String = str(EW_AMMO._items()["337"].name)
	for setup: Array in [["none","",0,30.0],["shop arrows run out",shop,7,40.0],["화살 run out","화살",7,40.0],["carried, not worn",shop,50,20.0]]:
		await hunt(setup)
	finish()

func hunt(setup: Array) -> void:
	var label: String = setup[0]
	w.player.set_auto_enabled(false)
	for name: String in w.inventory.keys():
		if w._is_ammo_record(w._find_catalog_item_record(name)): w.inventory.erase(name)
	w.inventory.erase("화살")
	w.equipped_ammo = ""; w.ammo_unequipped = false
	if int(setup[2]) > 0: w.inventory[setup[1]] = int(setup[2])
	if label.contains("run out"): w.equipped_ammo = setup[1]
	w._invalidate_equipment_static()
	w.player.set_auto_enabled(true)
	# The field may be empty at first: the time starts with the first target.
	var waited: float = 0.0
	while not is_instance_valid(w.selected_monster) and waited < 120.0:
		await process_frame
		waited += root.get_process_delta_time()
		w.hp = w._effective_max_hp()
	if not ok(is_instance_valid(w.selected_monster),label+": AUTO finds a target"): return
	var start: Vector2 = w.player.global_position
	var last: int = -1; var t: float = 0.0; var gone: float = 0.0 if int(setup[2]) == 0 or label.begins_with("carried") else -1.0
	var used: float = 0.0
	var seen: Dictionary = {"평타":0,TRIPLE:0,"hits":0,"off":0,"far":0.0}
	var notes: Dictionary = {}; var sprites: Dictionary = {}; var stopped: Dictionary = {}; var hps: Dictionary = {}
	while t < float(setup[3]):
		await process_frame
		var d: float = root.get_process_delta_time()
		# The measured time starts when the last arrow is gone: seven arrows once
		# lasted 31 of 40 seconds, past the only part with MP for the skill.
		if gone >= 0.0: t += d
		else: used += d
		if used > USE_UP_SECONDS: break
		w.hp = w._effective_max_hp()
		# Without MP only normal attacks: the first and the last quarter.
		w.mp = w._effective_max_mp() if t > float(setup[3])*0.25 and t < float(setup[3])*0.75 else 0
		if gone < 0.0 and int(w.inventory.get(setup[1],0)) <= 0:
			gone = 0.0; hps.clear()
			last = int(w.pending_attack.get("id",-1)) # paid with the last real arrow, flies as that
		if not w.player.auto_enabled: seen.off += 1
		seen.far = maxf(seen.far,start.distance_to(w.player.global_position))
		var note: String = w.hud.message_label.text
		if gone >= 0.0 and t > gone+1.0 and (note.contains("화살") or note.contains("미착용") or note.contains("귀환")): notes[note] = true
		if gone < 0.0: continue
		if not w.pending_attack.is_empty() and int(w.pending_attack.get("id",-1)) != last:
			last = int(w.pending_attack.id)
			var name: String = str(w.pending_attack.get("original_skill",{}).get("name",""))
			seen[TRIPLE if name == TRIPLE else "평타"] += 1
			if name == TRIPLE: continue
			var action: Dictionary = w.pending_attack
			# The flight writes its picture here: without the mark a shot that was
			# stopped would count as the one before it, the first of all as 0.
			EW_FLIGHT.last_status = {"not released":last}
			await _flown(last)
			if EW_FLIGHT.last_status.has("not released"):
				var why: String = _stopped(action)
				stopped[why] = int(stopped.get(why,0))+1
				continue
			var id: int = int(EW_FLIGHT.last_status.get("flight",{}).get("sprite_id",0))
			if id != arrow_sprite: print("ELEMENTAL_AUTO_SHOT ",label," ",seen["평타"]," ",JSON.stringify(EW_FLIGHT.last_status))
			sprites[id] = int(sprites.get(id,0))+1
		for mob: Node in w.monsters_root.get_children():
			if not mob is TwilightMonster: continue
			var key: String = "%d:%s" % [mob.get_instance_id(),str(mob.life_id)]
			if hps.has(key) and int(mob.hp) < int(hps[key]): seen.hits += 1
			hps[key] = int(mob.hp)
	evidence_ew[label] = {"seen":seen,"notes":notes.keys(),"sprites":sprites,"stopped":stopped,"gone_at":snappedf(used,0.1) if gone >= 0.0 else -1.0,"died":w.death_recovery.blocked(),"left":int(w.inventory.get(setup[1],0))}
	print("ELEMENTAL_AUTO ",label," ",JSON.stringify(evidence_ew[label]))
	ok(gone >= 0.0,label+": the arrows are used up")
	ok(seen["평타"] > 0,label+": normal attacks go on")
	ok(seen[TRIPLE] > 0,label+": 트리플 애로우 goes on")
	ok(seen.hits > 0,label+": they hit")
	ok(sprites.size() == 1 and sprites.has(arrow_sprite),label+": normal attacks fly as 무형 화살 %s" % [sprites])
	ok(not stopped.has("") and int(stopped.values().reduce(func(sum: int, count: int) -> int: return sum+count,0)) <= maxi(2,int(seen["평타"]*0.2)),label+": a shot leaves the bow unless the game stops it: %s" % [stopped])
	ok(seen.off == 0,label+": AUTO stays on")
	ok(notes.is_empty(),label+": no arrow notice %s" % [notes.keys()])
	if label.begins_with("carried"): ok(int(w.inventory[setup[1]]) == int(setup[2]),label+": those arrows are kept")

## The picture is chosen when the arrow leaves the bow.
func _flown(action: int) -> void:
	for i: int in 60:
		if w.pending_attack.is_empty() or int(w.pending_attack.get("id",-1)) != action: return
		await process_frame

## Why world._on_player_attack_marker let no arrow fly ("" = no reason found).
func _stopped(action: Dictionary) -> String:
	if w.player.is_stunned() or w.player.is_feared(): return "stunned or feared"
	if int(action.generation) != w.combat_generation: return "moved to another place"
	if w.player.global_position.distance_to(action.start) > 12.0: return "walked on"
	var target: TwilightMonster = action.target.get_ref() as TwilightMonster
	if not is_instance_valid(target) or target.dead or target.life_id != int(action.get("target_life_id",target.life_id)): return "target gone"
	if not w._target_in_current_weapon_range(target): return "target out of range"
	if not w._has_line_of_sight_world(w.player.global_position,target.global_position): return "target out of sight"
	if not w.pending_attack.is_empty(): return "another action"
	print("ELEMENTAL_AUTO_STOPPED ",{"motion":w.player.motion.state if "state" in w.player.motion else "","hp":w.hp,"kind":action.get("kind"),"held":w.player.is_held(),"silenced":w.player.is_silenced()})
	return ""

func finish() -> void:
	print("ELEMENTAL_AUTO_RESULT ",JSON.stringify({"checks":checks_done,"evidence":evidence_ew,"failures":bad}))
	quit(0 if bad.is_empty() else 1)
