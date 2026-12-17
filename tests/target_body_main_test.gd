extends "res://tests/ai_users_test.gd"
## Input fixture: the texture answers a point query, no graphics are generated.
const TOWN=preload("res://scripts/npc/source523_town_npc_bodies.gd")
const PREVIEW=preload("res://scripts/animation/original_source_preview.gd")
const PICK=preload("res://scripts/input/displayed_body_pick.gd")

class ProbeTexture extends Texture2D:
	func _get_width() -> int:return 128
	func _get_height() -> int:return 144
	func _is_pixel_opaque(x: int,y: int) -> bool:return x>=2 and y>=2 and x<126 and y<142 and (y<80 or x>26)

class CombatFloor extends OpenField:
	var barrier:=false
	var attempts:=0
	func region_at(p: Vector2) -> Dictionary:
		var zone:=super.region_at(p)
		zone.name=zone.id
		return zone
	func line_clear(_a: Vector2,_b: Vector2) -> bool:return not barrier
	func path(_a: Vector2,b: Vector2) -> PackedVector2Array:
		attempts+=1
		return PackedVector2Array() if barrier else PackedVector2Array([b])

func body(sprite: Sprite2D) -> void:
	sprite.texture=ProbeTexture.new()
	sprite.centered=false
	sprite.offset=Vector2(-64,-144)
	sprite.position=Vector2.ZERO
	sprite.scale=Vector2.ONE
	sprite.show()

func touch(w: Node,sprite: Sprite2D,local: Vector2) -> void:
	var pos:=sprite.get_global_transform_with_canvas()*local
	check(not w.hud.blocks_world_input(pos),"pointer free from HUD")
	for down: bool in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=2
		e.position=pos
		e.pressed=down
		root.push_input(e,true)
		await process_frame

func run() -> void:
	root.size=Vector2i(1600,900)
	var w: TwilightWorld=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	w.save_timer=-100000
	check(QA.enter_game(w),"Main class confirmation")
	await QA.wait_for_aden_source(self,w)
	if w.current523_aden_play_active:w.close_current523_aden_play(false)
	w.player.set_physics_process(false)
	w.field_population.set_process(false)
	w._clear_monsters()
	var prior: Variant=w.field_map
	var map:=CombatFloor.new()
	map.data.npc_spawn=[]
	w.field_map=map
	map.cell_size=32
	w.player.global_position=Vector2(1600,1600)
	w.player.camera.reset_smoothing()
	w.player.source_523_movement_blocked=false
	w.player.movement_locked=false
	w.equipped_items["weapon"]={"name":"reach_fixture","type":"한손검","attackRangeCells":1}
	w.rng.seed=142
	w.ai_users.state.reset()
	w.ai_users.on_map_changed()
	var ai: TwilightAiUser=w.ai_users.actors.values()[0]
	for peer: TwilightAiUser in w.ai_users.actors.values():
		peer.set_physics_process(false)
		peer.global_position=Vector2(2200,2100)
	ai.detach_source_body()
	var target: TwilightMonster=w.MONSTER_SCENE.instantiate()
	w.monsters_root.add_child(target)
	target.setup({"name":"reach_fixture","hp":100000,"lv":1,"mr":0,"ac":0},w.player,w,null)
	target.set_physics_process(false)
	target.global_position=w.player.global_position+Vector2(192,0)
	body(target.sprite)
	ai.global_position=target.global_position+Vector2(0,12)
	body(ai.sprite)
	var inputs: Node=w.world_interactions
	for zoom: float in [0.85,1.2]:
		w.player.camera.zoom=Vector2.ONE*zoom
		await process_frame
		await touch(w,ai.sprite,Vector2(0,-130))
		check(w.selected_monster==ai,"front AI head in overlap")
		inputs.clear_selection()
		ai.hide()
		target.sprite.scale=Vector2(1.35,1.15) if zoom<1.0 else Vector2(0.85,0.9)
		await touch(w,target.sprite,Vector2(60,-92))
		check(w.selected_monster==target,"outer shoulder at zoom")
		inputs.clear_selection()
		var before: int=inputs.ground_click_count
		await touch(w,target.sprite,Vector2(-40,-24))
		check(w.selected_monster==null and inputs.ground_click_count==before+1,"transparent corner passes to terrain")
		w.player.clear_click_path()
		ai.show()
	target.sprite.scale=Vector2.ONE
	ai.hide()
	target.concealed523=true
	var service: RefCounted=w._aden_play_controller()
	var old: Node=service._town_npc_bodies
	var group:=TOWN.new()
	w.add_child(group)
	group.set_process(false)
	service._town_npc_bodies=group
	var holder:=Node2D.new()
	group.add_child(holder)
	holder.position=target.global_position
	holder.set_meta("source523_npc_id","probe")
	var preview:=PREVIEW.new()
	holder.add_child(preview)
	preview.set_process(false)
	var layer:=Sprite2D.new()
	preview.add_child(layer)
	preview._layers.append(layer)
	body(layer)
	holder.set_meta("preview",preview)
	group.bodies["probe"]=holder
	group._body_order.append(holder)
	map.data.npc_spawn=[{"id":"probe","role":"fixture","name":"probe","position":[holder.position.x,holder.position.y]}]
	await touch(w,layer,Vector2(-57,-112))
	check(inputs.primary_is_npc(),"NPC upper edge")
	inputs.clear_selection()
	w.player.clear_click_path()
	service._town_npc_bodies=old
	group.queue_free()
	map.data.npc_spawn=[]
	target.concealed523=false
	w.player.camera.zoom=Vector2.ONE
	await process_frame
	await touch(w,target.sprite,Vector2(0,-140))
	check(w.selected_monster==target,"monster head")
	w.player.set_auto_enabled(true)
	w.player.set_physics_process(true)
	w.auto_attack_timer=0
	var start:=w.player.global_position
	var mana:=w.mp
	var moved:=false
	var normal:=false
	var hit:=false
	for i in 600:
		await physics_frame
		w._process_frame(1.0/60.0)
		if start.distance_to(w.player.global_position)>10:moved=true
		if not normal and w.pending_attack.get("normal",false):
			normal=true
			check(w._target_in_current_weapon_range(target) and moved,"first strike after approach")
		if target.damage_hit_count>0:
			hit=true
			break
	check(moved and normal and hit and w.mp==mana,"touch to movement and ordinary hit %s"%[str([moved,normal,hit,w.mp,mana,start,w.player.global_position,target.global_position,w.player.click_path.size(),w.player.auto_enabled,w._skill_zone_blocked(),w._current_attack_kind(),w._weapon_cell_distance(target),w.auto_target==target,w.player.movement_locked,w.player.source_523_movement_blocked])])
	# Real skill owners, motion markers and timers. Do not reset either
	# cooldown, cancel an animation or force a hit during the sample.
	w.job_class="마법사"
	w.level=85
	w.max_mp=1000
	w.mp=1000
	w.quickslots=[]
	for skill_name: String in ["에너지 볼트","미티어 스트라이크"]:
		var spell: Dictionary=w.original_skills.catalog.record_for(skill_name)
		if spell.is_empty():
			check(false,"combat spell installed")
			continue
		w.original_skills.catalog.learned[str(spell.id)]=1
		w.quickslots.append({"kind":"skill","id":str(spell.id),"auto":true})
	w.original_skills.catalog.revision+=1
	var normal_starts: Array[int]=[]
	var spell_starts: Array[int]=[]
	var previous_id:=int(w.pending_attack.get("id",-1))
	var sample_hits:=target.damage_hit_count
	var interval:=w._normal_attack_interval()
	for frame: int in 420:
		await physics_frame
		w._process_frame(1.0/60.0)
		var attack_id:=int(w.pending_attack.get("id",-1))
		if attack_id<0 or attack_id==previous_id:continue
		previous_id=attack_id
		if w.pending_attack.get("normal",false):normal_starts.append(frame)
		else:spell_starts.append(frame)
	var sample:=[normal_starts,spell_starts,interval,w.mp,target.damage_hit_count-sample_hits]
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"sustained","frames":420,"actions":sample}))
	check(normal_starts.size()>=3 and spell_starts.size()>=2 and target.damage_hit_count>sample_hits and w.mp<1000,"sustained ordinary strikes and offensive slots %s"%[str(sample)])
	w.quickslots=[]
	w.player.set_physics_process(false)
	w.player.cancel_attack()
	w.pending_attack.clear()
	w.player.clear_click_path()
	map.barrier=true
	target.global_position=w.player.global_position+Vector2(224,0)
	var prior_count:=map.attempts
	w.auto_repath_timer=0
	for i in 30:w._run_auto_hunt()
	check(map.attempts-prior_count==1 and w.pending_attack.is_empty(),"bounded failed approach")
	map.barrier=false
	map.town=Rect2(target.global_position-Vector2.ONE*10,Vector2.ONE*20)
	w.auto_attack_timer=0
	w._run_auto_hunt()
	check(not w._auto_offense_ready(target) and w.pending_attack.is_empty() and w.player.click_path.is_empty(),"safe target")
	map.town=Rect2()
	target.global_position=w.player.global_position+Vector2(112,0)
	w.equipped_items["weapon"]={"name":"bow_fixture","type":"활","attackRangeCells":6}
	w.equipped_ammo=""
	w.inventory["화살"]=0
	w.ammo_unequipped=true
	check(not w._auto_attack_position(target),"no ranged offensive cast without ammo")
	w.inventory["화살"]=4
	w.ammo_unequipped=false
	w.equipped_ammo="화살"
	w.auto_attack_timer=0
	w._run_auto_hunt()
	check(w.pending_attack.get("kind")=="ranged" and w.pending_attack.get("normal",false) and w.inventory["화살"]==3 and w.player.click_path.is_empty(),"bow fires from range and pays one arrow")
	w.player.cancel_attack()
	w.pending_attack.clear()
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"touch.approach","hit":hit,"moved":moved,"normal":normal,"attempts":map.attempts-prior_count}))
	w.field_map=prior
	w.queue_free()
	await process_frame
	print("BODY_TARGET_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
