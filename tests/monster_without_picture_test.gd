extends "res://tests/original_second_form_main_test.gd"
## A monster whose original body cannot be drawn (a damaged file, or a cooked
## file without the asked action) stood there invisible and went on striking
## (measured 2026-12-24: 2,672 HP in 15 s). With an original pack installed it
## now neither strikes nor is picked by auto hunt, strikes at once when its
## body is back, and is put away and placed again when every retry failed.
## Without a pack every monster acts as before. The Main part breaks the body
## of real monsters on the original pack.
const MONSTER=preload("res://scripts/monster.gd")
const VIEW=preload("res://scripts/monsters/current523_source_bank_view.gd")
const NO_BODY: Dictionary={"ok":true,"applied":false,"record":{}}

class Released extends FieldPopulation:
	func _ready() -> void:pass
class WorldStub extends Node:
	var player: Node2D
	var selected_monster: Node
	var auto_target: Node
	var field_population: Node

func run() -> void:
	unit()
	await put_away_unit()
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else:check(not "--without-picture" in OS.get_cmdline_user_args(),"the original pack is required")
	print("MONSTER_WITHOUT_PICTURE_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},installed,"monsters without a picture on actual Main")))
	quit(0 if failures.is_empty() else 1)

func installed_bank() -> Dictionary:
	return {"current523_source_bank":{"enabled":true,"schema":1,"source_snapshot":"patch523","tables_zip":"user://absent.zip","manifest_path":"user://absent.json","manifest_sha256":"a".repeat(64)}}

func unit() -> void:
	var monster=MONSTER.new()
	check(not monster.source_view_withheld() and monster.permits_auto_selection(),"a monster without 523 inputs acts as before")
	monster._source_view_inputs=[{"current523_source_bank":{}},NO_BODY]
	check(monster.source_view_missing() and not monster.source_view_withheld() and monster.permits_auto_selection(),"without a pack a missing body changes nothing")
	monster._source_view_expected=-1
	monster._source_view_inputs=[installed_bank(),NO_BODY]
	check(monster.source_view_withheld() and not monster.permits_auto_selection(),"with a pack it is held back and not picked by auto hunt")
	var view=VIEW.new()
	monster.source_m_view=view
	monster.add_child(view)
	check(not monster.source_view_withheld() and monster.permits_auto_selection(),"it acts again the moment its body is shown")
	view.hide()
	check(monster.source_view_withheld(),"a body that hid itself after a failed frame counts as missing")
	monster.free()

func put_away_unit() -> void:
	var stub:=WorldStub.new()
	root.add_child(stub)
	var population:=Released.new()
	stub.add_child(population)
	population.set_process(false)
	population.world=stub
	stub.field_population=population
	population.field=PlayableField.new()
	population.field.data={"map_id":"m"}
	for boss: bool in [false,true]:
		var monster: TwilightMonster=load("res://scenes/Monster.tscn").instantiate()
		stub.add_child(monster)
		monster.set_physics_process(false)
		monster.set_meta("field_slot",0)
		monster.set_meta("population_generation",population.generation)
		monster.max_hp=100;monster.hp=40
		var region: Dictionary={"id":"r","boss_id":"b","mode":"boss" if boss else "normal","respawn_time":999}
		population.slots=[{"slot_id":0,"region":region,"monster":monster,"remaining":0.0,"form":"later"}]
		stub.selected_monster=monster;stub.auto_target=monster
		var deaths: Array=[]
		monster.died.connect(func(_m: Variant) -> void:deaths.append(1))
		monster.world_controller=stub
		monster._source_view_inputs=[installed_bank(),NO_BODY]
		monster._source_view_retry_attempts=MONSTER.SOURCE_VIEW_RETRY_SECONDS.size()-1
		monster._tick_source_view_recovery(1.0)
		check(population.slots[0].monster==monster,"%s: kept while an attempt is left"%region.mode)
		monster._source_view_retry_attempts=MONSTER.SOURCE_VIEW_RETRY_SECONDS.size()
		monster._tick_source_view_recovery(0.1)
		var slot: Dictionary=population.slots[0]
		check(slot.monster==null and slot.remaining==FieldPopulation.PUT_AWAY_SECONDS and slot.form=="later","%s: put away after the last attempt, its slot waits with its form"%region.mode)
		check(stub.selected_monster==null and stub.auto_target==null and deaths.is_empty(),"%s: no longer a target, and no death"%region.mode)
		if boss:
			var state: Dictionary=population.boss_director.state_for("m",region)
			check(state.phase=="alive" and int(state.hp)==40 and population.boss_director.can_spawn("m",region),"a boss keeps its life and HP and may return")
		check(not population.put_away(monster),"%s: only once"%region.mode)
		await process_frame
		check(not is_instance_valid(monster),"%s: gone"%region.mode)
	stub.queue_free()

## Breaks the body of a live monster the way a damaged file does.
func break_body(monster: TwilightMonster) -> Array:
	var inputs: Array=monster._source_view_inputs.duplicate()
	monster._clear_source_m_view()
	monster._source_view_inputs=[inputs[0],NO_BODY]
	return inputs

## This monster's own strikes: attacks whose blow was let go; its neighbours go
## on fighting meanwhile. An original attack row hurts the player directly and
## sends no player_hit (#2323), so the attack itself is watched. `_landed` counts
## the blows of its kind that were resolved on the player.
var _landed: int=0
func strikes(seconds: float,monster: TwilightMonster) -> int:
	var hits: Array=[]
	var note: Callable=func(_attacker: Variant,_damage: Variant,_kind: Variant) -> void:hits.append(1)
	monster.player_hit.connect(note)
	var service: Object=world.patch523_npc_spells
	var event: Dictionary=service.last_event
	var npc: int=monster.source_m_npc_id
	var counted: int=monster.motion.sequence
	var released: int=0
	_landed=0
	var until: int=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<until and is_instance_valid(monster):
		# Far above its maximum: a dead player would end the fight.
		world.hp=1000000
		await physics_frame
		if not is_instance_valid(monster):break
		if monster.motion.active and monster.motion.released and monster.motion.sequence!=counted:
			counted=monster.motion.sequence
			released+=1
		if not is_same(service.last_event,event):
			event=service.last_event
			if event.get("phase")=="impact" and int(event.get("npc",-1))==npc:_landed+=1
	if is_instance_valid(monster):monster.player_hit.disconnect(note)
	_landed+=hits.size()
	return maxi(released,hits.size())

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.level=99
	physics_frame.connect(func() -> void:
		if is_instance_valid(world):world.hp=1000000)
	# An ordinary monster struck by an AI user strikes that user back, not the
	# player: 69882 then released 9 strikes and landed none (2026-12-24).
	world.ui_preferences[world.ai_users.SETTING_ENABLED]=false
	world.ai_users.clear_actors()
	for life: Array in [[22792,17152,true],[47742,69882,false]]:
		var entered: Dictionary=await enter(life[0],life[1])
		if not check(entered.get("ok",false),"Land %d entered: %s"%[life[0],entered.get("reason","")]):continue
		for _i: int in 20:await process_frame
		var slot: Dictionary={}
		for row: Dictionary in world.field_population.slots:
			if FORMS.npc_of(str(row.region.get("source_m_key","")))==life[1]:slot=row;break
		if not check(not slot.is_empty(),"%d has a slot"%life[1]):continue
		await appears(slot)
		var monster: TwilightMonster=slot.monster
		if not check(is_instance_valid(monster) and is_instance_valid(monster.source_m_view),"%d stands with its body"%life[1]):continue
		world.player.global_position=monster.global_position+Vector2(24,0)
		var shown: int=await strikes(12.0,monster)
		check(shown>0 and _landed>0,"%d strikes with its body shown: %d, %d landed"%[life[1],shown,_landed])
		var inputs: Array=break_body(monster)
		for _i: int in 90:await process_frame # A strike already released still lands.
		var before: int=monster.motion.sequence
		var hidden: int=await strikes(12.0,monster)
		check(hidden==0 and monster.motion.sequence==before and not monster.motion.active,"%d does not strike without a body: %d"%[life[1],hidden])
		monster._source_view_inputs=inputs
		check(monster.retry_source_view() and not monster.source_view_withheld(),"%d gets its body back"%life[1])
		var again: int=await strikes(12.0,monster)
		check(again>0 and _landed>0,"%d strikes again: %d, %d landed"%[life[1],again,_landed])
		evidence[str(life[1])]={"shown":shown,"hidden":hidden,"again":again}
		break_body(monster)
		monster.hp=maxi(1,monster.max_hp/2)
		var kept: int=monster.hp
		var count: int=world.field_population.slots.size()
		var gold: int=world.gold
		monster._source_view_retry_attempts=MONSTER.SOURCE_VIEW_RETRY_SECONDS.size()
		for _i: int in 600:
			if not is_instance_valid(slot.get("monster")):break
			await process_frame
		check(not is_instance_valid(slot.get("monster")) and world.gold==gold,"%d is put away without a reward"%life[1])
		slot.remaining=0.0
		var problem: String=await until_alive(slot,life[1])
		check(problem.is_empty() and is_instance_valid(slot.monster) and is_instance_valid(slot.monster.source_m_view),"%d returns with its body: %s"%[life[1],problem])
		if life[2] and is_instance_valid(slot.monster):check(slot.monster.hp<=kept+slot.monster.max_hp/20,"the boss returns with the HP it had: %d of %d"%[slot.monster.hp,slot.monster.max_hp])
		check(world.field_population.slots.size()==count,"the number of places is unchanged")
	world.queue_free()
	await process_frame
