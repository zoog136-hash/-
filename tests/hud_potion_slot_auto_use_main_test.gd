extends SceneTree
## Phone 2026-12-08 (OTA 523.1316): "물약 자동사용도 안 돼 (왼쪽 위)" - auto-hunt
## against 오르쿠스 at HP 891/12306 (~7%) with 1400 -> 1392 potions in the
## HUD potion slot (왼쪽 위 HP바 옆), none drunk. User rule: "물약은 그냥 등록만
## 되어 있으면 자동 사용이야". With the original 523 pack, actual Main:
## 1. the HUD slot holds 체력 회복제 (각인) #233 (chosen), no quickslot is
##    marked auto: below the HP auto threshold (default 70%) it is drunk by
##    itself - in the world's own frame loop, with AUTO hunt on and off;
## 2. the shared HP potion cooldown is respected (no bottle while it runs);
## 3. above the threshold nothing is drunk; with HP auto turned off nothing;
## 4. when the chosen potion runs out the slot's existing fallback potion is
##    drunk instead.
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY=preload("res://scripts/loot/patch523_item_inventory.gd")
const ORIGIN={"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
const POTION: int=233
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("HUD_POTION_AUTO_FAIL ",label)
	return ok

func finish(skipped: bool=false) -> void:
	print("HUD_POTION_AUTO_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

func held(w: Node, name_value: String) -> int:
	return int(w.inventory.get(name_value,0))

## One step: alive, HP at `fraction` of max, the HP potion cooldown set,
## then ~2 s of the world's own frames (the AUTO item pass runs on its 1 s
## slow tick; the original bottle lands after its 1000 ms consume delay).
## Returns the potion count before the step.
func stage(w: Node, potion: String, fraction: float, cooldown: float=0.0) -> int:
	if w.death_recovery.blocked(): w.death_recovery.resurrect()
	if cooldown>0.0: w.item_use_cooldowns[w.HP_POTION_COOLDOWN_KEY]=cooldown
	else: w.item_use_cooldowns.erase(w.HP_POTION_COOLDOWN_KEY)
	var before: int=held(w,potion)
	w.hp=maxi(1,int(w._effective_max_hp()*fraction))
	await run_frames(w,2.2)
	return before

## Real frames of the world loop (its _process runs the AUTO item pass).
## Field monsters (the population keeps spawning) and AI users are held
## still and harmless, so only the potion moves HP.
func run_frames(w: Node, seconds: float) -> void:
	var until: int=Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec()<until:
		for mob: Node in w.monsters_root.get_children():
			if mob is TwilightMonster:
				mob.set_physics_process(false); mob.set_process(false); (mob as TwilightMonster).attack_power=0
		if w.ai_users.has_method("clear_actors") and w.ai_users.get("actors") is Array and not (w.ai_users.actors as Array).is_empty(): w.ai_users.clear_actors()
		await process_frame

func _run() -> void:
	if SOURCE.not_installed():
		print("HUD_POTION_AUTO SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w); w.save_timer=-100000
	if not ck(QA.enter_game(w),"actual Main entry"):
		finish();return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.set_auto_enabled(false)
	w._clear_monsters()
	if w.death_recovery.blocked(): w.death_recovery.resurrect()
	var potion: String=str(w._catalog_item_from_source_id("m523:item:%d" % POTION).get("name",""))
	ck(potion.ends_with("원본#%d" % POTION),"the original HP potion: "+potion)
	w.inventory={}; w.item_instances={}
	var staged: Dictionary=INVENTORY.stage(w,[{"item_class_id":POTION,"amount":1400,"bless_raw":1,"enchant":0}],ORIGIN)
	if not ck(staged.get("ok",false),"1400 potions through the original supply owner "+str(staged.get("error",""))):
		finish();return
	w.inventory=staged.overrides.inventory; w.item_instances=staged.overrides.item_instances
	w._save_game(true)
	# No quickslot is marked auto: only the HUD slot holds the potion.
	for index: int in w.quickslots.size():w.quickslots[index]={}
	w.ui_preferences[w.HUD_POTION_KEY]=potion
	w.set_consumable_auto_settings({})
	var settings: Dictionary=w.get_consumable_auto_settings()
	evidence["settings"]=settings
	ck(bool(settings.hp_enabled) and int(settings.hp_percent)==70,"default HP auto threshold 70%")
	ck(w.hud_potion_name()==potion,"the HUD slot holds the chosen potion")
	var top: int=w._effective_max_hp()
	# Field AI users and monsters keep away: only the potion moves HP up.
	if w.ai_users.has_method("clear_actors"): w.ai_users.clear_actors()
	w._clear_monsters()
	# The first frames after entry are one long startup frame: settle first.
	w.hp=top
	await run_frames(w,2.0)
	# 1. The phone state: ~7% HP, the world's own loop (AUTO hunt off, then on).
	var before: int=await stage(w,potion,0.07)
	evidence["auto_off"]={"before":before,"after":held(w,potion),"hp":w.hp,"max":top}
	ck(held(w,potion)<before and w.hp>int(top*0.07),"below the threshold the HUD potion is drunk by the world loop: %s" % str(evidence.auto_off))
	w.player.set_auto_enabled(true)
	before=await stage(w,potion,0.07)
	evidence["auto_on"]={"before":before,"after":held(w,potion)}
	ck(held(w,potion)<before,"with AUTO hunt on it is drunk too: %s" % str(evidence.auto_on))
	w.player.set_auto_enabled(false)
	# 2. The shared HP potion cooldown: no bottle while it runs.
	before=await stage(w,potion,0.07,30.0)
	ck(held(w,potion)==before,"no bottle while the HP potion cooldown runs")
	# 3. Above the threshold, or HP auto off: nothing.
	before=await stage(w,potion,0.95)
	ck(held(w,potion)==before,"above the threshold nothing is drunk")
	w.set_consumable_auto_settings({"hp_enabled":false})
	before=await stage(w,potion,0.07)
	ck(held(w,potion)==before,"with HP auto off nothing is drunk")
	w.set_consumable_auto_settings({})
	# 4. The chosen potion is gone: the slot's fallback potion is drunk.
	w.ui_preferences[w.HUD_POTION_KEY]="없는 물약"
	ck(w.hud_potion_name()==potion,"a missing chosen potion falls back to the owned one")
	before=await stage(w,potion,0.07)
	ck(held(w,potion)<before,"the fallback potion is drunk: %d -> %d" % [before,held(w,potion)])
	w.queue_free()
	await process_frame
	finish()
