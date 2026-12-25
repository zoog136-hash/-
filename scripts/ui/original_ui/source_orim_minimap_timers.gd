extends RefCounted
## Read-only minimap timers for the five OrimsTrailNpcType roles with
## SendRemainingTime. Use only the three authored project slots. No local
## estimate of a queued actor's actual arrival time.
## Each slot plays its authored clips: Fx_Start when a countdown begins, and
## Fx_Appearance (boss) or Fx_Off (box, sphere) when the body arrives, then rests
## at Fx_Loop. TWILIGHT 근사: the icon stays, without its time, while that body
## stands; the arrival clips of the original end with an empty slot.
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const MapSource=preload("res://scripts/ui/original_ui/source_main_map_bindings.gd")
const MINI=MapSource.MINIMAP_MEMBER
const ANCHOR=816
const SLOTS={
	1444:["Hud_Minimap_OrimBoss","bf8414e9abbae98fe854ed7713fc299a517716551ccfd76d24b1eca5249b3459"],
	1152:["Hud_Minimap_OrimBox","87993199fe8cac570b49d5a2ea102089aca2b37015eb00a8a15c2449767c1c14"],
	876:["Hud_Minimap_OrimHealingSphere","628353379a05fccd22206ad03e8fbae4051341b6a80182637b8da183cc07015a"]}
## Never shown here: the greyed end state and the particles.
const LEFT_OUT: Array[String]=["Panel_17","Fx_Glow_Loop","SP_Icon","Img_Icon_Off","Label_Time_Off"]
const REST: float=75.0
# Project, variant, background, icon, frame, Label_Time.
const VARIANTS={
	"MiddleBoss":[1444,8920,16056,14580,13916,8992],
	"Boss":[1444,240,8300,6944,5544,316],
	"PointBox":[1152,8220,14900,13884,13220,8292],
	"OpalBox":[1152,236,7596,6644,5536,312],
	"HealingSphere":[876,188,7664,6644,5528,264]}
var root: Node2D
var views: Dictionary={}
var timeline: Array=[]
## slot -> [role, live] shown now.
var _states: Dictionary={}
var _reduced: bool=false
var _session: String=""
var _second: int=-1
var _owner: WeakRef

func close() -> void:
	if is_instance_valid(root):
		root.hide()
		root.queue_free()
	root=null
	views.clear()
	timeline.clear()
	_states.clear()
	_owner=null
	_session=""
	_second=-1

func _mount(pack: RefCounted, parent: Node2D) -> bool:
	var files: Dictionary=pack.manifest.get("files",{})
	if files.get(MINI,{}).get("sha256")!=MapSource.MINIMAP_SHA256:return false
	var layout:=Scene.new()
	if not layout.configure_project(pack,"UI/MainScene.csb",MapSource.MINIMAP_PROJECT,{},[ANCHOR]).ok or layout.source_member!=MINI or not layout.source_nodes.has(ANCHOR):
		layout.free()
		return false
	for slot: int in SLOTS:
		var member: String="UI/Main/"+SLOTS[slot][0]+".csb"
		if files.get(member,{}).get("sha256")!=SLOTS[slot][1]:continue
		var scope: Array[int]=[]
		var whole: Array[int]=[]
		var bindings: Dictionary={}
		for spec: Array in VARIANTS.values():
			if spec[0]!=slot:continue
			for i: int in range(2,6):scope.append(int(spec[i]))
			_offsets(Scene._node_at_offset(pack.scene(member).get("nodeTree",{}),int(spec[1])),whole)
			bindings[spec[5]]={"role":"source_text","text":""}
		var view:=Scene.new()
		var configured:=view.configure_project(pack,MINI,slot,bindings,whole)
		if not configured.ok:
			# Without a picture of the clips the marks themselves still stand.
			view.free()
			view=Scene.new()
			configured=view.configure_project(pack,MINI,slot,bindings,scope)
		if not configured.ok or view.source_member!=member:
			view.free()
			continue
		view.hide()
		layout.source_nodes[ANCHOR].add_child(view)
		views[slot]=view
		view.clip_finished.connect(func(_clip: String) -> void:view.seek_frame(REST))
	if views.is_empty():
		layout.free()
		return false
	root=layout
	root.name="OriginalOrimTimers"
	parent.add_child(root)
	return true

static func _offsets(node: Dictionary, found: Array[int]) -> void:
	var options: Dictionary=node.get("options",{})
	if str(options.get("widgetOptions",options.get("nodeOptions",{})).get("name","")) in LEFT_OUT:return
	found.append(int(node.get("_offset",-1)))
	for child: Dictionary in node.get("children",[]):_offsets(child,found)

func _play(slot: int, state: Dictionary) -> void:
	var now: Array=[state.role,state.live]
	if _states.get(slot)==now:return
	_states[slot]=now
	var clip: String="Fx_Start"
	if state.live:clip="Fx_Appearance" if slot==1444 else "Fx_Off"
	if _reduced or not views[slot].play(clip).get("ok",false):views[slot].seek_frame(REST)

func update(controller: Node, play: RefCounted, now: int) -> void:
	var run: Dictionary=play.state.active
	if run.get("status")!="active" or run.get("kind")!="orim" or run.get("orim",{}).is_empty() or not is_instance_valid(controller) or not is_instance_valid(controller.get("_coordinates")):
		if not _session.is_empty():close()
		return
	var session:=str(run.id)
	if _session!=session or _owner==null or _owner.get_ref()!=controller._coordinates:
		close()
		_session=session
		var settings: Variant=play.world.get("presentation_settings") if is_instance_valid(play.world) else null
		_reduced=settings is Dictionary and bool(settings.get("reduced_motion",false))
		_owner=weakref(controller._coordinates)
		if not _mount(controller._pack,controller._coordinates):return
		for row: Dictionary in play.timeline(int(run.stage_id)):
			var role: String=play.rules.orim_actor_types.get(int(row.NpcClassID),"")
			if not VARIANTS.has(role) or int(row.Second)>420:continue
			var token:=str(int(row.ID))+(":boss" if role=="Boss" else ":1")
			timeline.append({"slot":VARIANTS[role][0],"role":role,"token":token,"at":ceili(float(row.Second)*int(run.duration)/420.0)})
	if not is_instance_valid(root) or now==_second:return
	_second=now
	var elapsed:=maxi(0,now-int(run.started))
	var next: Dictionary={}
	for entry: Dictionary in timeline:
		if not views.has(entry.slot) or run.events.has(entry.token):continue
		# Final boss uses an independent priority slot, even if the earlier
		# middle boss was held by the population cap.
		if next.has(entry.slot) and entry.role!="Boss":continue
		var actor: Variant=play.actors.get(entry.token)
		var live: bool=is_instance_valid(actor) and not actor.is_queued_for_deletion() and not actor.dead and actor.get_meta("dungeon_play_run","")==session
		# A due wave blocked by the local population limit is neither a
		# live actor nor a future countdown. Do not advance past its slot.
		if next.has(entry.slot) and not live:continue
		var left: int=entry.at-elapsed
		next[entry.slot]={"role":entry.role,"seconds":left,"live":live}
	for slot: int in views:
		var view: Node2D=views[slot]
		var state: Dictionary=next.get(slot,{})
		view.visible=not state.is_empty() and (state.live or state.seconds>0) and elapsed<int(run.duration)
		if not view.visible:
			_states.erase(slot)
			continue
		_play(slot,state)
		for role: String in VARIANTS:
			var spec: Array=VARIANTS[role]
			if spec[0]!=slot:continue
			view.source_nodes[spec[1]].visible=role==state.role
			if role!=state.role:continue
			view.source_nodes[spec[5]].visible=not state.live
			if not state.live:
				var left: int=state.seconds
				if not view.set_bound_text(spec[5],"%02d:%02d" % [floori(left/60.0),left%60]).ok:view.hide()
