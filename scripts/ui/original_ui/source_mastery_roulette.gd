extends RefCounted
## The roulette of a committed 숙련 옵션 획득 / 변경 하기 over the window's option
## rows: Mastery_List_Option's own reels (Panel_Text_*) and lights, field by
## field, then the light of the stop (Fx_Roulette__End01_*) over the new row and,
## for a newly matched row, Fx_Mastery_List in its colour. The result is saved
## and mounted before it starts; `stop` leaves the rows as they are. Every
## touch goes to Bt_Compose_Touch (즉시 결과 확인), which ends it.
## 미확인 (the client code is not in the data): which of the three authored
## stops (Fx_Roulette_Stop1..3) and two ends the client picks; the shortest
## stop and the first end are played here.
const OPTION_ROW="UI/Mastery/Mastery_List_Option.csb"
const BONUS_LIGHT="UI/Mastery/Fx_Mastery_List.csb"
const START="Fx_Roulette_Start"
const SPIN="Fx_Roulette_Stop2"
const END="Fx_Roulette_End1"
const BONUS_CLIPS: Dictionary={2:"Fx_Bonus_Green",3:"Fx_Bonus_Blue",4:"Fx_Bonus_Red",5:"Fx_Bonus_Pulple"}
const REELS: Array[String]=["Panel_Text_Stat","Panel_Text_Stat_Num","Panel_Text_Stat_Symbol","Panel_Text_Stat_Symbol_Num"]
const LABELS: Array[String]=["Label_Stat","Label_Stat_Num","Label_Symbol_Name","Label_Symbol_Num"]
const VALUES: Array[String]=["1name","1value","2name","2value"]
const ENDS: Array[String]=["Stat","Stat_Num","Symbol","Symbol_Num"]
const LIGHTS="Fx_Roulette_Start_0%d"
## Fx_Mastery_List in Mastery_List_Option: its authored ProjectNode position
## (338, 36) from Panel_1's lower left (-437, -39).
const BONUS_AT=Vector2(-99.0,-3.0)
const Z_INDEX: int=160
const LIGHT_GAP: int=6
var touch: Node2D
var _window: RefCounted
var _list: Dictionary
var _rows: Array[Dictionary]
var _done: Callable
var _gap: int=0
var _left: int=0
var _lighting: bool=false
var _playing: Array[Node2D]=[]

func start(window: RefCounted, parent: Node, list: Dictionary, rows: Array[Dictionary], done: Callable) -> bool:
	_window=window
	_list=list
	_rows=rows
	_done=done
	_left=rows.size()
	# The first row spins in the press's own frame, each other one a frame after
	# the one above it: all of them at once held the press 0.2 s longer. Until
	# its reels are there a row keeps what it showed before.
	for row: Dictionary in rows.slice(1):
		row.waiting=true
		if not (row.before as Dictionary).is_empty():_window._keep_row(row.held,row.before)
	if not _with_trees(_spin.bind(rows[0])):return false
	var built: Dictionary=window._scene_of(window.SKIP,{"Bt_Touch":{"activate":_skip}},{})
	if not built.get("ok",false):return false
	touch=built.scene
	touch.position=window._root_position()
	parent.add_child(touch)
	touch.z_index=Z_INDEX
	touch.clip_finished.connect(func(clip: String) -> void:
		# A scene freed this frame may still finish its clip.
		if clip=="Start" and is_instance_valid(touch):touch.play("Loop",true))
	touch.play("Start")
	_next_frame(_spin_next)
	return true

func _next_frame(step: Callable) -> void:
	Engine.get_main_loop().process_frame.connect(step,CONNECT_ONE_SHOT)

func _spin_next() -> void:
	if touch==null:return
	for row: Dictionary in _rows:
		if not row.get("waiting",false):continue
		_reveal(row)
		if not _with_trees(_spin.bind(row)):_row_done()
		_next_frame(_spin_next)
		return

## The saved result goes onto a waiting row, under its reels.
func _reveal(row: Dictionary) -> void:
	row.waiting=false
	_window._keep_row(row.held,row.after)

## Builds with the records the open window already read.
func _with_trees(build: Callable) -> Variant:
	var trees: Variant=_window._stage_trees
	if trees==null:_window._stage_trees=_window._window_trees()
	var built: Variant=build.call()
	_window._stage_trees=trees
	return built

## The row's reels in place of its unlocked fields, still in the old colours.
func _spin(row: Dictionary) -> bool:
	var spec: Dictionary=row.spec.duplicate()
	for name: String in row.colors:spec[name]={"color":row.colors[name]}
	var fields: Array[int]=row.fields
	# Nothing of the row takes a press while it spins.
	for name: String in ["Panel_1/Btn_Normal","Panel_1/Btn_Pressed","Mastery_List_Bonus/Panel_1/Btn_Normal","Mastery_List_Bonus/Panel_1/Btn_Pressed"]:spec[name]={"exclude":true}
	spec[_window.BONUS_TEXT]={"role":"source_text","text":str(row.old.get(_window.BONUS_TEXT,{}).get("text",""))}
	for field: int in 4:
		spec["Nd_Contents/Nd_Lock_Btn0%d" % (field+1)]={"exclude":true}
		if field not in fields:continue
		var label: String="Nd_Contents/"+LABELS[field]
		var result: String=str(spec[label].text)
		spec[label]={"exclude":true}
		spec.erase("Nd_Contents/"+REELS[field])
		spec.erase("Nd_Contents/"+LIGHTS % (field+1))
		spec["Nd_Contents/"+LIGHTS % (field+1)]={"visible":true}
		# The reel ends on its sixth line and wraps to its first.
		var others: Array=row.values[VALUES[field]]
		for line: int in range(1,7):
			var text: String=result if line==6 or others.is_empty() else str(others[line%others.size()])
			if line==1 and not row.old.is_empty():text=str(row.old[label].text)
			spec["%s/Text_Dummy/Label_Dummy0%d" % [REELS[field],line]]={"role":"source_text","text":text}
	var out: Dictionary={}
	var built: Dictionary=_window._scene_of(OPTION_ROW,spec,out)
	if not built.get("ok",false):return false
	row.spin=built.scene
	row.out=out
	row.spin.position=row.scene.position
	_list.content.add_child(row.spin)
	row.scene.hide()
	_playing.append(row.spin)
	row.spin.clip_finished.connect(_clip_finished.bind(row))
	return row.spin.play(START).get("ok",false)

func _clip_finished(clip: String, row: Dictionary) -> void:
	if touch==null:return
	match clip:
		START:
			_stop_reels(row)
			if not _lighting:
				_lighting=true
				_prepare_lights()
		SPIN:_land(row)

func _stop_reels(row: Dictionary) -> void:
	for field: int in row.fields:
		var first: Dictionary=_window._locate(row.spin,row.out,"%s/Text_Dummy/Label_Dummy01" % REELS[field])
		if first.get("ok",false):first.player.set_bound_text(first.offset,str(row.spec["Nd_Contents/"+LABELS[field]].text))
		var light: Dictionary=_window._locate(row.spin,row.out,"Nd_Contents/"+LIGHTS % (field+1))
		if light.get("ok",false):light.player.set_bound_visible(light.offset,false)
	row.spin.play(SPIN)
	row.spin.skip_still()

## The lights of the stop are built while the reels turn, one row a few frames
## after the other: building all of them at the stop held one frame 280 ms.
func _prepare_lights() -> void:
	if touch==null:return
	for row: Dictionary in _rows:
		if row.has("end"):continue
		row.end=_with_trees(_end_light.bind(row))
		_gap=LIGHT_GAP
		_next_frame(_wait_light)
		return

func _wait_light() -> void:
	_gap-=1
	if _gap>0:_next_frame(_wait_light)
	else:_prepare_lights()

## The new row stands, with the light of the stop over its changed fields.
func _land(row: Dictionary) -> void:
	_playing.erase(row.spin)
	row.spin.hide()
	row.spin.queue_free()
	row.scene.show()
	var last: Node2D=row.end if row.has("end") else _with_trees(_end_light.bind(row))
	row.end=null
	if is_instance_valid(last):_light(last,row,END)
	if row.matched!=0 and str(row.old.get(_window.BONUS_TEXT,{}).get("text",""))!=str(row.spec[_window.BONUS_TEXT].text):
		var bonus: Dictionary=_window._scene_of(BONUS_LIGHT,{},{})
		if bonus.get("ok",false):
			_light(bonus.scene,row,BONUS_CLIPS[row.matched])
			bonus.scene.position+=Vector2(BONUS_AT.x,-BONUS_AT.y)
			last=bonus.scene
	if is_instance_valid(last):last.clip_finished.connect(func(_clip: String) -> void:_row_done(),CONNECT_ONE_SHOT)
	else:_row_done()

## The longest light of the last row ends the show.
func _row_done() -> void:
	_left-=1
	if _left<=0 and touch!=null:_done.call()

func _light(scene: Node2D, row: Dictionary, clip: String) -> void:
	scene.position=row.scene.position
	_list.content.add_child(scene)
	scene.play(clip)
	scene.skip_still()
	_playing.append(scene)

func _end_light(row: Dictionary) -> Node2D:
	var spec: Dictionary={}
	for name: String in ["Nd_Level","Nd_Bg","Btn_Normal","Btn_Pressed","Btn_Lock","Nd_NotApply","Fx_Panel","Mastery_List_Bonus","Fx_Line","Fx_Mastery_List"]:spec["Panel_1/"+name]={"exclude":true}
	for field: int in 4:
		for name: String in [LABELS[field],"Nd_Lock_Btn0%d" % (field+1),REELS[field],LIGHTS % (field+1),"Fx_Roulette__End02_"+ENDS[field]]:spec["Nd_Contents/"+name]={"exclude":true}
		spec["Nd_Contents/Fx_Roulette__End01_"+ENDS[field]]={"visible":true} if field in row.fields else {"exclude":true}
	var built: Dictionary=_window._scene_of(OPTION_ROW,spec,{})
	return built.scene if built.get("ok",false) else null

func _skip() -> Dictionary:
	preload("res://scripts/ui/touch_guard.gd").hold(touch)
	_done.call()
	return {"ok":true}

func _clear() -> void:
	for scene: Node2D in _playing:
		if is_instance_valid(scene):
			scene.hide()
			scene.queue_free()
	_playing.clear()

func stop() -> void:
	_clear()
	for row: Dictionary in _rows:
		if row.get("waiting",false):_reveal(row)
		if is_instance_valid(row.scene):row.scene.show()
		if is_instance_valid(row.get("end")):row.end.free()
		row.end=null
	if is_instance_valid(touch):
		touch.hide()
		touch.queue_free()
	touch=null
