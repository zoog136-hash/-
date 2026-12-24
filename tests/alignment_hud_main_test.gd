extends "res://tests/character_equipped_tap_detail_main_test.gd"
## The player's alignment on the original HUD (source_main_alignment): the
## number and the icon group of Hud_CharInfo Nd_Stat.
## Pack-free: the seven original AlignmentSection ranges, without a gap, and the
## purple groups. With the pack, actual Main: values set directly, a real PK of
## an AI user, save and reload; nothing is written while nothing changed, and
## the display changes neither stats nor the AI users' own judgement.
##   --align-shots=<absolute dir> saves pictures with a display (never committed).
const ALIGN=preload("res://scripts/ui/original_ui/source_main_alignment.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PLAYER="player"
var ran: bool=false

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ALIGNMENT_HUD_FAIL ",label)
	return ok

func run() -> void:
	ranges()
	snapshot_user("user://")
	if DisplayServer.get_name()=="headless":root.size=Vector2i(2000,897)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.save_timer=-100000
	var early: Variant=w.hud.get("original_main_ui_controller") if w.get("hud")!=null else null
	evidence["mounted_before_character_choice"]=is_instance_valid(early) and early._alignment!=null
	if PRESENCE.definitions() and check(QA.enter_game(w,"기사"),"actual Main map entry"):
		hud=w.hud
		var controller: Variant=hud.get("original_main_ui_controller")
		# When the one-time read happens: with which frame after the entry, and
		# whether the loading screen still covers the map.
		for i: int in range(1200):
			controller=hud.get("original_main_ui_controller")
			if is_instance_valid(controller) and controller._alignment!=null:
				evidence["mounted"]={"frames_after_entry":i,"loading":w.MAP_LOADING.busy(w),"map_active":w.current523_aden_source_active()}
				break
			await process_frame
		await QA.wait_for_aden_source(self,w)
		w.field_population.set_process(false);w.player.set_physics_process(false)
		w._clear_monsters();w._clear_drops()
		await frames(10)
		controller=hud.get("original_main_ui_controller")
		if check(is_instance_valid(controller) and is_instance_valid(controller._char_scene),"the original HUD is mounted"):
			ran=true
			await exercise(controller)
	w.queue_free()
	await frames(4)
	restore_user("user://")
	print("ALIGNMENT_HUD_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},ran,"original HUD on actual Main")))
	quit(0 if failures.is_empty() else 1)

func ranges() -> void:
	var next: int=-32768
	for row: Array in ALIGN.SECTIONS:
		check(int(row[1])==next,"section %d starts at %d" % [row[0],next])
		next=int(row[2])+1
	check(next==32768,"the sections end at 32767")
	for row: Array in [[-32768,"chaotic_high"],[-30000,"chaotic_high"],[-29999,"chaotic_medium"],[-20000,"chaotic_medium"],[-19999,"chaotic_low"],[-1,"chaotic_low"],[0,"neutral"],[499,"neutral"],[500,"lawful_low"],[19999,"lawful_low"],[20000,"lawful_medium"],[29999,"lawful_medium"],[30000,"lawful_high"],[32767,"lawful_high"]]:
		check(ALIGN.group_for(row[0],false)==row[1],"%d shows %s" % row)
	check(ALIGN.group_for(-25000,true)=="chaotic_purple" and ALIGN.group_for(0,true)=="neutral_purple" and ALIGN.group_for(600,true)=="lawful_purple","a purple name has its own three groups")
	for group: String in ALIGN.GROUPS:check(ALIGN.GROUPS[group].size()>=3,group+" has its text and picture")

## [groups drawn, the number drawn]
func shown(controller: Node) -> Array:
	var scene: Node2D=controller._alignment.scene
	var groups: Array=[]
	var text: String=""
	for group: String in ALIGN.GROUPS:
		var node: Node2D=scene.source_nodes.get(ALIGN.GROUPS[group][0])
		if node==null or not node.is_visible_in_tree():continue
		groups.append(group)
		text=str(scene.source_nodes[ALIGN.GROUPS[group][1]].get_meta("source_text").original_options.text)
	return [groups,text]

func picture(name: String) -> void:
	var dir: String=""
	for arg: String in args():
		if arg.begins_with("--align-shots="):dir=arg.trim_prefix("--align-shots=")
	if dir.is_empty() or DisplayServer.get_name()=="headless":return
	await frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(name+".png"))

func exercise(controller: Node) -> void:
	var state: RefCounted=w.ai_users.state
	w._publish_player_hud(false)
	if not check(is_instance_valid(controller._alignment.scene),"the alignment nodes mount: "+controller._alignment.problem):return
	check(shown(controller)==[["neutral"],"0"],"a new character shows neutral 0: "+str(shown(controller)))
	await picture("value_0")
	var stats: Array=[w._effective_defense(),w._effective_attack(),w._effective_max_hp()]
	# [value, shown group, armour the stage adds (Bonus 80762/80772/80782, 1097-1099)].
	for row: Array in [[-1,"chaotic_low",-1],[-499,"chaotic_low",-1],[-20000,"chaotic_medium",-3],[-30000,"chaotic_high",-5],[-32768,"chaotic_high",-5],[12345,"lawful_low",1],[25000,"lawful_medium",2],[32767,"lawful_high",3]]:
		state.set_alignment(PLAYER,row[0])
		w._publish_player_hud(false)
		check(shown(controller)==[[row[1]],str(row[0])],"%d is drawn as %s: %s" % [row[0],row[1],str(shown(controller))])
		await picture("value_%d" % row[0])
		var held: Array=[w._effective_defense(),w._effective_attack(),w._effective_max_hp()]
		check(held==[stats[0]+int(row[2]),stats[1],stats[2]],"%d changes only the armour, by %d: %s from %s" % [row[0],row[2],str(held),str(stats)])
	state.set_alignment(PLAYER,0)
	check([w._effective_defense(),w._effective_attack(),w._effective_max_hp()]==stats,"back at neutral every stat is as before: the display itself changes none")
	state.set_alignment(PLAYER,-499)
	check(not state.is_chaotic(PLAYER) and state.name_state(PLAYER)=="neutral","-499 is still neutral for the name colour and AI users")
	w._publish_player_hud(false)
	check(not controller._alignment.show_value(-499,false),"an unchanged value writes nothing")
	var scene: Node2D=controller._alignment.scene
	check(not scene.is_processing() and scene.find_children("*","",true,false).all(func(node: Node) -> bool:return not node.is_processing()),"nothing of it runs per frame")
	evidence["nodes"]=1+scene.find_children("*","",true,false).size()
	cost(controller)
	await draw_calls(scene)
	await player_kill(controller,state)
	await reload(controller)

func cost(controller: Node) -> void:
	# A second one measures what the first holds and what each step takes.
	var children: int=controller._coordinates.get_child_count()
	var started: int=Time.get_ticks_usec()
	var again: RefCounted=ALIGN.new()
	check(again.mount(controller._coordinates,controller._pack,controller.HEADER,controller.HEADER_PROJECT),"a second mount works")
	var read: int=Time.get_ticks_usec()
	again.show_value(-1,false)
	var built: int=Time.get_ticks_usec()
	evidence["mount"]={"read_ms":(read-started)/1000.0,"build_ms":(built-read)/1000.0}
	started=Time.get_ticks_usec()
	again.show_value(-20000,true)
	evidence["mount"]["group_change_ms"]=(Time.get_ticks_usec()-started)/1000.0
	started=Time.get_ticks_usec()
	for i: int in range(1000):again.show_value(-20000,true)
	evidence["mount"]["unchanged_us"]=(Time.get_ticks_usec()-started)/1000.0
	var held: int=OS.get_static_memory_usage()
	again.scene.free()
	again=null
	evidence["mount"]["kb"]=int((held-OS.get_static_memory_usage())/1024.0)
	# Without the records the HUD is as before.
	var missing: RefCounted=ALIGN.new()
	check(not missing.mount(controller._coordinates,controller._pack,controller.HEADER,controller.HEADER_PROJECT,"res://no_such_index.json") and not missing.show_value(5,false) and not missing.problem.is_empty(),"without the records nothing is mounted")
	check(controller._coordinates.get_child_count()==children,"and the HUD gets no node")

func draw_calls(scene: Node2D) -> void:
	if DisplayServer.get_name()=="headless":return
	w.set_process(false)
	var counts: Array=[]
	for on: bool in [true,false,true,false]:
		scene.visible=on
		await frames(5)
		await RenderingServer.frame_post_draw
		counts.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	scene.visible=true
	w.set_process(true)
	evidence["draw_calls_with_without"]=counts

func player_kill(controller: Node, state: RefCounted) -> void:
	state.set_alignment(PLAYER,0)
	state.ensure_roster(24,w.level,w.rng)
	# As spawn_one places them (the test stands in a village, which has none).
	var id: String=str(state.state.roster.keys()[0])
	var actor: Node=preload("res://scenes/AiUser.tscn").instantiate()
	w.monsters_root.add_child(actor)
	actor.configure(w.ai_users,w,state.member(id),w.ai_users.stats_for(state.member(id)))
	w.ai_users.actors[id]=actor
	state.set_alignment(actor.user_id,0)
	state.purple.clear();state.state.declared.clear();state.state.grudges.clear()
	var entry: Dictionary=state.member(actor.user_id)
	entry["clan"]=""
	# take_damage itself refuses a hit in the village: the same attack record,
	# then the actor's own death by the player.
	check(state.on_attack(PLAYER,actor.user_id),"attacking an innocent turns the name purple")
	w._publish_player_hud(false)
	check(shown(controller)==[["neutral_purple"],"0"],"the purple state is drawn: "+str(shown(controller)))
	await picture("purple")
	var expected: int=-(1000+50*int(actor.monster_level))
	actor.receive_damage(100000000,PLAYER)
	check(state.alignment(PLAYER)==expected,"the PK costs the same as before: %d" % state.alignment(PLAYER))
	w._publish_player_hud(false)
	check(shown(controller)==[["chaotic_purple"],str(expected)],"the PK is drawn: "+str(shown(controller)))
	state.tick(31.0)
	w._publish_player_hud(false)
	check(shown(controller)==[["chaotic_low"],str(expected)],"after the purple time the chaotic icon stays: "+str(shown(controller)))
	await picture("after_pk")
	evidence["pk"]=expected

func reload(controller: Node) -> void:
	var value: int=w.ai_users.state.alignment(PLAYER)
	if not check(value<0 and w._save_game(true)==OK,"save after the PK"):return
	w.ai_users.state.set_alignment(PLAYER,777)
	w._publish_player_hud(false)
	w._load_game(true)
	await frames(10)
	check(w.ai_users.state.alignment(PLAYER)==value and shown(controller)[1]==str(value),"the reloaded value is drawn: "+str(shown(controller)))
